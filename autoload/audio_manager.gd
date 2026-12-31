extends Node
## AudioManager — автозагрузка. Плавная смена музыки (кроссфейд),
## пул звуковых эффектов, громкость музыки/звука с сохранением в настройки.

const AUDIO_DIR := "res://assets/audio/"
const SETTINGS_PATH := "user://settings.cfg"

## Действия, которые игрок может переназначить в настройках.
const KEY_ACTIONS := ["dash", "ability_1", "ability_2", "ability_3", "ability_4", "ability_5"]
const DEFAULT_KEYS := {
	"dash": KEY_Q, "ability_1": KEY_1, "ability_2": KEY_2,
	"ability_3": KEY_3, "ability_4": KEY_4, "ability_5": KEY_5,
}
const KEY_LABELS := {
	"dash": "Рывок / телепорт", "ability_1": "Способность 1", "ability_2": "Способность 2",
	"ability_3": "Способность 3", "ability_4": "Способность 4", "ability_5": "Способность 5",
}

var music_volume := 0.65      # 0..1
var sfx_volume := 0.8         # 0..1
var keybinds := {
	"dash": KEY_Q, "ability_1": KEY_1, "ability_2": KEY_2,
	"ability_3": KEY_3, "ability_4": KEY_4, "ability_5": KEY_5,
}

var _music_players: Array = []
var _sfx_players: Array = []
var _voice_players: Array = []
## Фокус на реплику: пока > 0, музыка и звуки игры приглушены (слышны только реплики).
var voice_focus_time := 0.0
## Короткое «заглушение» SFX на время способности без реплики (музыка не трогается).
var sfx_mute_time := 0.0
var _duck := 1.0              # 0..1 плавный коэффициент громкости музыки/SFX
var _paused := false
var _cur := 0
var _cur_name := ""
var _cache := {}
var _missing := {}
var _sfx_next := 0
var _last_sfx := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		_music_players.append(p)
	for i in range(16):
		var s := AudioStreamPlayer.new()
		add_child(s)
		_sfx_players.append(s)
	# отдельные каналы для длинных аниме-реплик способностей (не крадут SFX-пул)
	for i in range(3):
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voice_players.append(v)
	load_settings()
	apply_keybinds()


## Переносит сохранённые клавиши в InputMap — игра читает действия как обычно.
func apply_keybinds() -> void:
	for action in KEY_ACTIONS:
		var kc: int = int(keybinds.get(action, DEFAULT_KEYS[action]))
		if kc <= 0:
			kc = int(DEFAULT_KEYS[action])
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = kc
		InputMap.action_add_event(action, ev)


## Назначает клавишу действию и сразу применяет.
func set_keybind(action: String, keycode: int) -> void:
	if not DEFAULT_KEYS.has(action):
		return
	keybinds[action] = keycode
	apply_keybinds()
	save_settings()


func key_name(action: String) -> String:
	var kc: int = int(keybinds.get(action, DEFAULT_KEYS.get(action, 0)))
	var s := OS.get_keycode_string(kc)
	return s if s != "" else "?"


## Сбрасывает все клавиши на стандартные (Q, 1..5).
func reset_keybinds() -> void:
	for action in KEY_ACTIONS:
		keybinds[action] = int(DEFAULT_KEYS[action])
	apply_keybinds()
	save_settings()


func _process(delta: float) -> void:
	if voice_focus_time > 0.0:
		voice_focus_time = maxf(0.0, voice_focus_time - delta)
	if sfx_mute_time > 0.0:
		sfx_mute_time = maxf(0.0, sfx_mute_time - delta)
	# плавно глушим музыку, пока звучит реплика способности
	var duck_target := 0.0 if voice_focus_time > 0.0 else 1.0
	_duck = move_toward(_duck, duck_target, delta * 7.0)
	var target := _vol_to_db(music_volume * _duck)
	for i in range(_music_players.size()):
		var p: AudioStreamPlayer = _music_players[i]
		var want := target if i == _cur else -80.0
		if p.volume_db != want:
			p.volume_db = move_toward(p.volume_db, want, delta * 62.0)
			if p.volume_db <= -79.0 and p.playing and i != _cur:
				p.stop()


## Глушит музыку и звуки игры на dur секунд — чтобы было слышно реплику способности.
func voice_focus(dur: float) -> void:
	voice_focus_time = maxf(voice_focus_time, dur)


## Глушит только звуки игры (SFX) на dur секунд — для способностей без реплики.
func sfx_mute(dur: float) -> void:
	sfx_mute_time = maxf(sfx_mute_time, dur)


## Длительность аудиофайла в секундах (0, если файла нет).
func voice_length(audio_name: String) -> float:
	var st := _load_stream(audio_name, false)
	return st.get_length() if st != null else 0.0


## Пауза забега: замораживает музыку, звуки и реплики, не сбрасывая позицию.
func set_game_paused(p: bool) -> void:
	_paused = p
	for arr in [_music_players, _sfx_players, _voice_players]:
		for pl in arr:
			pl.stream_paused = p


## Обрывает все реплики (например, при выходе из забега в меню).
func stop_voices() -> void:
	for v in _voice_players:
		v.stop()
	voice_focus_time = 0.0


func _vol_to_db(v: float) -> float:
	if v <= 0.002:
		return -80.0
	return linear_to_db(clampf(v, 0.0, 1.0))


func _load_stream(audio_name: String, loop: bool) -> AudioStream:
	var key := audio_name + ("#loop" if loop else "")
	if _cache.has(key):
		return _cache[key]
	if _missing.has(audio_name):
		return null
	var st: AudioStream = null
	for ext in [".wav", ".mp3", ".ogg"]:
		var path: String = AUDIO_DIR + audio_name + ext
		if ResourceLoader.exists(path):
			st = load(path)
			break
	if st == null:
		_missing[audio_name] = true
		push_warning("AudioManager: не найден файл " + AUDIO_DIR + audio_name + ".*")
		return null
	if loop and st is AudioStreamWAV:
		var wav: AudioStreamWAV = st
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_cache[key] = st
	return st


## Плавно (кроссфейд) переключает музыку. Повторный вызов с тем же именем — no-op.
func play_music(audio_name: String) -> void:
	if audio_name == _cur_name:
		return
	_cur_name = audio_name
	if audio_name == "":
		_cur = -1
		return
	var st := _load_stream(audio_name, true)
	if st == null:
		return
	var next := 1 - _cur
	if next < 0 or next >= _music_players.size():
		next = 0
	_cur = next
	var p: AudioStreamPlayer = _music_players[_cur]
	p.stream = st
	p.volume_db = -80.0
	p.play()


func stop_music() -> void:
	_cur_name = ""
	_cur = -1
	voice_focus_time = 0.0


func current_music() -> String:
	return _cur_name


## Проигрывает короткий звук. pitch — множитель высоты (небольшой рандом для живости).
## force = true — играет даже во время «фокуса на реплику» (важные звуки способностей).
func play_sfx(audio_name: String, volume_db := 0.0, pitch := 1.0, force := false) -> void:
	# пока игрок «в способности» — звуки игры молчат, чтобы было слышно реплику
	if not force and (voice_focus_time > 0.0 or sfx_mute_time > 0.0):
		return
	# не даём одному и тому же звуку спамиться чаще, чем раз в 40 мс
	var now := Time.get_ticks_msec()
	if _last_sfx.has(audio_name) and now - int(_last_sfx[audio_name]) < 40:
		return
	_last_sfx[audio_name] = now
	var st := _load_stream(audio_name, false)
	if st == null:
		return
	var p: AudioStreamPlayer = null
	for i in range(_sfx_players.size()):
		var idx := (_sfx_next + i) % _sfx_players.size()
		if not _sfx_players[idx].playing:
			p = _sfx_players[idx]
			_sfx_next = (idx + 1) % _sfx_players.size()
			break
	if p == null:
		p = _sfx_players[_sfx_next % _sfx_players.size()]
		_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stream = st
	p.volume_db = _vol_to_db(sfx_volume) + volume_db
	p.pitch_scale = clampf(pitch * randf_range(0.95, 1.06), 0.4, 2.5)
	p.play()


## Проигрывает длинную аниме-реплику способности (mp3/wav) без искажения высоты.
## Использует отдельные голосовые каналы, чтобы не обрывать короткие SFX.
func play_voice(audio_name: String, volume_db := -3.0) -> void:
	if audio_name == "":
		return
	var st := _load_stream(audio_name, false)
	if st == null:
		return
	var p: AudioStreamPlayer = null
	for v in _voice_players:
		if not v.playing:
			p = v
			break
	if p == null:
		# все каналы заняты — переиспользуем первый (самый старый)
		p = _voice_players[0]
		p.stop()
	p.stream = st
	p.volume_db = _vol_to_db(sfx_volume) + volume_db
	p.pitch_scale = 1.0
	p.play()
	# пока звучит реплика — музыка и звуки игры приглушены
	voice_focus(st.get_length() + 0.15)


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	for action in KEY_ACTIONS:
		cfg.set_value("keys", action, int(keybinds.get(action, DEFAULT_KEYS[action])))
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		for action in KEY_ACTIONS:
			var kc := int(cfg.get_value("keys", action, int(DEFAULT_KEYS[action])))
			if kc > 0:
				keybinds[action] = kc
