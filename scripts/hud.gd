extends CanvasLayer
## HUD: здоровье, опыт/уровень, таймер, убийства, полоса босса,
## панель способностей (1..5) с иконками и перезарядкой, индикатор рывка (Q).

var _hp: ProgressBar
var _hp_label: Label
var _xp: ProgressBar
var _lvl: Label
var _time: Label
var _kills: Label
var _info: Label
var _state: Label
var _boss_box: VBoxContainer
var _boss_bar: ProgressBar
var _boss_name: Label
var _slots: Array = []
var _dash_slot: Dictionary = {}
var _player: Node2D
var _game: Node2D
var _silence: Label
var _cutin_band: ColorRect
var _cutin_band2: ColorRect
var _cutin_label: Label
var _cutin_t := 0.0
var _cutin_dur := 1.15


func setup(player: Node2D, game: Node2D) -> void:
	_player = player
	_game = game
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- левый верх: HP / XP / уровень
	var left := VBoxContainer.new()
	left.position = Vector2(16, 12)
	left.add_theme_constant_override("separation", 3)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	_hp = _bar(Color(0.85, 0.22, 0.28), Vector2(320, 22))
	left.add_child(_hp)
	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 14)
	left.add_child(_hp_label)
	_xp = _bar(Color(0.35, 0.75, 0.95), Vector2(320, 12))
	left.add_child(_xp)
	_lvl = Label.new()
	_lvl.text = "Уровень 1"
	_lvl.add_theme_font_size_override("font_size", 15)
	_lvl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.45))
	left.add_child(_lvl)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 13)
	_info.add_theme_color_override("font_color", Color(0.72, 0.82, 0.75))
	left.add_child(_info)

	# --- таймер по центру сверху
	_time = Label.new()
	_time.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_time.position = Vector2(-170, 10)
	_time.add_theme_font_size_override("font_size", 32)
	root.add_child(_time)

	# --- полоса босса
	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_box.position = Vector2(-250, 54)
	_boss_box.add_theme_constant_override("separation", 2)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	root.add_child(_boss_box)
	_boss_name = Label.new()
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.add_theme_font_size_override("font_size", 18)
	_boss_name.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_boss_box.add_child(_boss_name)
	_boss_bar = _bar(Color(0.9, 0.25, 0.2), Vector2(500, 18))
	_boss_box.add_child(_boss_bar)

	# --- правый верх
	var right := VBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-320, 12)
	right.add_theme_constant_override("separation", 2)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(right)
	_kills = Label.new()
	_kills.text = "Убийств: 0"
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_kills)
	_state = Label.new()
	_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_state.add_theme_font_size_override("font_size", 14)
	_state.add_theme_color_override("font_color", Color(0.85, 0.8, 1.0))
	right.add_child(_state)

	# --- панель способностей снизу
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.position = Vector2(-206, -92)
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	_dash_slot = _make_slot(_key_text("dash", "Q"), "icon_dash", Color(0.75, 0.9, 1.0), bar)
	var abilities: Array = player.abilities
	for i in range(abilities.size()):
		var ab: Dictionary = abilities[i]
		var slot := _make_slot(_key_text("ability_%d" % (i + 1), str(i + 1)), ab.get("icon", "icon_orb"),
			ab.get("color", Color.WHITE), bar)
		slot["cd_max"] = float(ab.get("cd", 5.0))
		slot["ability"] = ab
		_slots.append(slot)

	# --- «кат-ин» способности (баннер как в аниме)
	_cutin_band = ColorRect.new()
	_cutin_band.position = Vector2(-200, 196)
	_cutin_band.size = Vector2(900, 46)
	_cutin_band.rotation = -0.045
	_cutin_band.color = Color(0.1, 0.1, 0.16, 0.82)
	_cutin_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_band.visible = false
	root.add_child(_cutin_band)
	_cutin_band2 = ColorRect.new()
	_cutin_band2.position = Vector2(-200, 236)
	_cutin_band2.size = Vector2(900, 8)
	_cutin_band2.rotation = -0.045
	_cutin_band2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_band2.visible = false
	root.add_child(_cutin_band2)
	_cutin_label = Label.new()
	_cutin_label.position = Vector2(0, 200)
	_cutin_label.size = Vector2(900, 40)
	_cutin_label.rotation = -0.045
	_cutin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cutin_label.add_theme_font_size_override("font_size", 28)
	_cutin_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_cutin_label.add_theme_constant_override("outline_size", 8)
	_cutin_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_label.visible = false
	root.add_child(_cutin_label)

	_silence = Label.new()
	_silence.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_silence.position = Vector2(-170, -128)
	_silence.add_theme_font_size_override("font_size", 18)
	_silence.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	_silence.text = ""
	root.add_child(_silence)



func _make_slot(key: String, icon_name: String, color: Color, parent: Node) -> Dictionary:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(64, 64)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.12, 0.82)
	bg.size = Vector2(64, 64)
	holder.add_child(bg)
	var border := ColorRect.new()
	border.color = Color(color.r, color.g, color.b, 0.9)
	border.position = Vector2(0, 60)
	border.size = Vector2(64, 4)
	holder.add_child(border)
	var path := GameData.icon_path(icon_name)
	if ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.texture = load(path)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(6, 6)
		icon.size = Vector2(52, 52)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(icon)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.68)
	shade.position = Vector2(0, 0)
	shade.size = Vector2(64, 64)
	holder.add_child(shade)
	var cd_label := Label.new()
	cd_label.position = Vector2(0, 16)
	cd_label.size = Vector2(64, 26)
	cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_label.add_theme_font_size_override("font_size", 20)
	cd_label.add_theme_color_override("font_color", Color(1, 1, 1))
	holder.add_child(cd_label)
	var key_label := Label.new()
	key_label.text = key
	key_label.position = Vector2(4, 40)
	key_label.add_theme_font_size_override("font_size", 15)
	key_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.6))
	holder.add_child(key_label)
	return {"holder": holder, "shade": shade, "label": cd_label, "cd_max": 2.5, "ability": {}}


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_tick_cutin(_delta)
	var reduced: float = _player.cd_mult
	for i in range(_slots.size()):
		var slot: Dictionary = _slots[i]
		var cd: float = _player.ability_cd[i]
		var cd_max: float = float(slot.cd_max) * reduced
		var frac := clampf(cd / maxf(cd_max, 0.01), 0.0, 1.0)
		slot.shade.size.y = 64.0 * frac
		slot.shade.position.y = 64.0 - 64.0 * frac
		slot.label.text = ("%.1f" % cd) if cd > 0.05 else ""
	var dcd: float = _player.dash_cd
	var dmax: float = float(_player.dash_data.get("cd", 2.5)) * _player.dash_mult
	var dfrac := clampf(dcd / maxf(dmax, 0.01), 0.0, 1.0)
	_dash_slot.shade.size.y = 64.0 * dfrac
	_dash_slot.shade.position.y = 64.0 - 64.0 * dfrac
	_dash_slot.label.text = ("%.1f" % dcd) if dcd > 0.05 else ""

	var st := []
	if _player.buff_dmg > 1.005:
		st.append("Бафф урона x%.2f" % _player.buff_dmg)
	if _player.shield_time > 0.0:
		st.append("Бесконечность %.1f" % _player.shield_time)
	if _player.stand_active:
		st.append("Стенд активен")
	if _player.persona != "":
		st.append("Доппио %.1f" % _player.persona_time)
	if _game != null and _game.time_stop_time > 0.0:
		st.append("Время остановлено %.1f" % _game.time_stop_time)
	if _game != null and _game.enemy_slow_time > 0.0:
		st.append("Время замедлено %.1f" % _game.enemy_slow_time)
	if _game != null and _game.no_attack_time > 0.0:
		st.append("Враги не атакуют %.1f" % _game.no_attack_time)
	if _player.reflect_time > 0.0:
		st.append("Отражение %.1f" % _player.reflect_time)
	if _game != null and _game.water_time > 0.0:
		st.append("Вода %.1f" % _game.water_time)
	if _player.data.get("bankai", false):
		if _player.bankai_active:
			st.append("Банкай активен: следующий акт %d" % (_player.bankai_next + 1))
		else:
			st.append("Банкай не активен")
	if _player.cls == "escanor":
		st.append("Время суток: %s" % _player.day_label())
	_state.text = "\n".join(st)

	if _player.silence > 0.05:
		_silence.text = "Способности заблокированы: %.1f с" % _player.silence
	else:
		_silence.text = ""

	if _boss_box.visible:
		if _game != null and is_instance_valid(_game.boss):
			_boss_bar.max_value = _game.boss.max_hp
			_boss_bar.value = _game.boss.hp
		else:
			_boss_box.visible = false


func _key_text(action: String, fallback: String) -> String:
	var kc: int = int(AudioManager.keybinds.get(action, 0))
	if kc <= 0:
		return fallback
	var s := OS.get_keycode_string(kc)
	return s if s != "" else fallback


## Показывает «кат-ин» с названием способности.
func cutin(text: String, color: Color, idx: int) -> void:
	if _cutin_label == null:
		return
	_cutin_dur = 0.95 + 0.1 * float(idx)
	_cutin_t = _cutin_dur
	var y := 176.0 + 10.0 * float(idx % 3)
	_cutin_band.position.y = y
	_cutin_band2.position.y = y + 40.0
	_cutin_label.position.y = y + 4.0
	_cutin_band.color = Color(0.07, 0.07, 0.12, 0.86)
	_cutin_band2.color = color
	_cutin_label.text = text
	_cutin_label.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.45))
	_cutin_band.visible = true
	_cutin_band2.visible = true
	_cutin_label.visible = true


func _tick_cutin(delta: float) -> void:
	if _cutin_t <= 0.0 or _cutin_band == null:
		return
	_cutin_t -= delta
	if _cutin_t <= 0.0:
		_cutin_band.visible = false
		_cutin_band2.visible = false
		_cutin_label.visible = false
		return
	var t := 1.0 - clampf(_cutin_t / maxf(_cutin_dur, 0.01), 0.0, 1.0)  # 0 -> 1
	# выезд слева с ускорением + плавное растворение в конце
	var slide := 1.0 - pow(1.0 - clampf(t / 0.22, 0.0, 1.0), 3.0)
	var x := -420.0 + 470.0 * slide
	var a := 1.0 if t < 0.7 else clampf((1.0 - t) / 0.3, 0.0, 1.0)
	_cutin_band.position.x = x
	_cutin_band2.position.x = x + 40.0 * (1.0 - slide)
	_cutin_label.position.x = x + 34.0
	_cutin_band.modulate.a = a
	_cutin_band2.modulate.a = a
	_cutin_label.modulate.a = a


func _bar(color: Color, size: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = size
	b.max_value = 100
	b.value = 100
	b.show_percentage = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.09, 0.12, 0.85)
	sb.border_color = Color(0, 0, 0, 0.6)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", sb)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	b.add_theme_stylebox_override("fill", fill)
	return b


func set_hp(hp: float, max_hp: float) -> void:
	_hp.max_value = max_hp
	_hp.value = hp
	_hp_label.text = "%d / %d" % [ceili(hp), ceili(max_hp)]


func set_xp(xp: int, needed: int, level: int) -> void:
	_xp.max_value = needed
	_xp.value = xp
	_lvl.text = "Уровень %d" % level


func set_time(t: float) -> void:
	var text := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if _game != null and not _game.boss_spawned:
		var left := int(maxf(0.0, GameData.BOSS_TIME - t))
		text += "   босс через %d:%02d" % [left / 60, left % 60]
	_time.text = text


func set_kills(k: int) -> void:
	_kills.text = "Убийств: %d" % k


func set_info(text: String) -> void:
	_info.text = text


func set_boss(b: Node2D) -> void:
	if b == null:
		_boss_box.visible = false
		return
	_boss_box.visible = true
	_boss_name.text = String(b.data.get("name", "БОСС"))
	_boss_bar.max_value = b.max_hp
	_boss_bar.value = b.hp

