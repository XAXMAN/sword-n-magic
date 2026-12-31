extends Node2D
## Игрок: движение, рывок/телепорт на Q (с анимацией и шлейфом), обычная
## авто-атака и 5 способностей на клавиши 1..5 с перезарядкой.

signal hp_changed(hp: float, max_hp: float)
signal xp_changed(xp: int, needed: int, level: int)
signal leveled_up(level: int)
signal died

const DASH_COLORS := {
	"dash": Color(0.7, 0.9, 1.0), "teleport": Color(0.8, 0.6, 1.0),
}
## Полоса кадров спрайта героя: 0..3 — ходьба, 4 — стойка, 5..6 — удар, 7 — подготовка способности.
const FRAMES := 8
const F_IDLE := 4
const F_ATK_A := 5
const F_ATK_B := 6
const F_CAST := 7
## Сколько персонаж «заряжается» перед способностью (сек) по типу способности.
const CAST_TIME := {
	"melee": 0.14, "wave": 0.24, "beam": 0.30, "orb": 0.18, "nova": 0.26, "zone": 0.28,
	"wall": 0.28, "dash_strike": 0.30, "pull_target": 0.26, "shield": 0.22, "buff": 0.34,
	"summon": 0.40, "clone": 0.30, "teleport_strike": 0.28, "multi_slash": 0.36,
	"global_dot": 0.55, "exec_stream": 0.50, "exec_all": 0.75, "reflect": 0.26, "bankai": 0.85,
	"cleave_plane": 0.22, "line": 0.36, "sun_throw": 0.34, "time_stop": 0.46, "time_stop_knives": 0.56,
	"steamroller": 0.50, "punch_barrage": 0.30, "summon_stand": 0.50, "time_skip": 0.58,
	"invuln": 0.20, "global_slow": 0.44, "doppio": 0.50,
}

var game: Node2D
var cls := "warrior"
var data: Dictionary
var basic: Dictionary
var dash_data: Dictionary
var abilities: Array = []

var move_mult := 1.0
var atk_mult := 1.0
var dmg_mult := 1.0
var max_hp := 120.0
var hp := 120.0
var magnet := 80.0
var regen := 0.0
var cd_mult := 1.0
var dash_mult := 1.0
var area_mult := 1.0
# --- бонусы карточек прокачки
var xp_mult := 1.0
var crit_chance := 0.0        # шанс крита (урон x3)
var lifesteal := 0.0          # доля урона в лечение
var hit_slow := 0.0           # замедление от попаданий
var poison_frac := 0.0        # яд: доля базового урона в сек
var burn_frac := 0.0          # поджог: доля базового урона в сек
var chain_chance := 0.0       # шанс взрыва при убийстве
var hit_shield_level := 0     # щит-поглотитель удара
var shield_charge := 0.0
var double_chance := 0.0      # шанс двойного удара
var bloodthirst := 0.0        # +урон при HP < 50%
var rage := 0.0               # +скорость атаки при HP < 30%
var magnet_field := 0.0       # притяжение опыта в радиусе (Эпик)
var blood_feast := 0.0        # лечение за убийство (доля от макс. HP)
var immortal_level := 0
var immortal_cd_left := 0.0
var meteor_level := 0
var rewind_level := 0
var rewind_cd_left := 0.0
var _hp_hist: Array = []
var _hp_hist_t := 0.0
# --- статистика для баланс-тестов
var stat_dmg_dealt := 0.0
var stat_dmg_taken := 0.0
var stat_healed := 0.0

var level := 1
var xp := 0
var xp_needed := 8

var ability_cd := [0.0, 0.0, 0.0, 0.0, 0.0]
var dash_cd := 0.0
var silence := 0.0
var buff_dmg := 1.0
var buff_speed := 1.0
var shield_time := 0.0
var shield_reduce := 0.0
var shield_repel := 0.0
var reflect_time := 0.0
var bankai_active := false
var bankai_next := 1
var invuln := 0.0
## «Бесконечность» Годжо: пока shield_time > 0 и shield_invuln — урона нет.
var shield_invuln := false
## Стенд (Дио / Диаволо): без него способности с "needs_stand" не работают.
var stand_active := false
var stand_kind := ""
## Смена личности (Доппио): временный спрайт.
var persona := ""
var persona_time := 0.0
## Прицел для ботов баланс-теста (Vector2.ZERO — обычный прицел по мыши).
var aim_override := Vector2.ZERO
## Тач-управление (Android): вектор движения с левого джойстика и прицел с правого.
var touch_move := Vector2.ZERO
var touch_aim := Vector2.ZERO
var use_touch := false
## «Благословение Солнца» Эсканора: мышцы растут, пока активен бафф (0..1).
var muscle := 0.0
var _grow_body := false

var _atk_timer := 0.0
var _face := 1.0
var _sprite: Sprite2D
var _shadow: Polygon2D
var _hurt_flash := 0.0
var _dash_left := 0.0
var _dash_total := 0.0
var _dash_dir := Vector2.RIGHT
var _dash_kind := "dash"
var _dash_speed := 0.0
var _dash_color := Color.WHITE
var _dash_hit_done := {}
var _dash_dmg := 0.0
var _dash_width := 60.0
var _dash_strike := false
var _after_t := 0.0
var _knock_vel := Vector2.ZERO
var _bob := 0.0
var _buff_time := 0.0
var _buff_hp_bonus := 0.0
var _regen_acc := 0.0
var _step_t := 0.0
var _walk_t := 0.0
var _frame := F_IDLE
var _atk_anim := 0.0
var _atk_anim_total := 0.2
var _cast_left := 0.0
var _cast_total := 0.0
var _cast_idx := -1
var _sprite_frames := 96
var _body_tex: AtlasTexture = null


func setup(g: Node2D, c: String) -> void:
	game = g
	cls = c
	data = GameData.characters[c]
	basic = data.basic
	dash_data = data.dash
	abilities = data.abilities
	max_hp = float(data.hp)
	hp = max_hp
	var dash_color: Color = dash_data.get("color", Color(0.8, 0.9, 1.0))
	_shadow = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		pts.append(Vector2(cos(a) * 30.0, sin(a) * 13.0))
	_shadow.polygon = pts
	_shadow.color = Color(0, 0, 0, 0.32)
	_shadow.position = Vector2(0, 30)
	_shadow.z_index = -2
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.sprite_path(data.sprite))
	_sprite.hframes = FRAMES
	_sprite.vframes = 1
	_sprite.frame = F_IDLE
	_sprite.scale = Vector2(0.74, 0.74)
	add_child(_sprite)
	_sprite_frames = _sprite.texture.get_width() / FRAMES
	add_to_group("player")
	_dash_color = dash_color
	hp_changed.emit(hp, max_hp)
	xp_changed.emit(xp, xp_needed, level)


func _draw() -> void:
	# мягкое кольцо-подсветка под персонажем: помогает читаемости на любом фоне
	var pulse := 0.6 + 0.15 * sin(Time.get_ticks_msec() * 0.004)
	var c := Color(_dash_color.r, _dash_color.g, _dash_color.b, 0.55 * pulse)
	draw_arc(Vector2(0, 30), 42.0, 0, TAU, 40, Color(0, 0, 0, 0.38), 7.0)
	draw_arc(Vector2(0, 30), 42.0, 0, TAU, 40, c, 4.0)
	if shield_time > 0.0:
		draw_arc(Vector2.ZERO, 54.0, 0, TAU, 48, Color(0.55, 0.88, 1.0, 0.75), 5.0)
		draw_arc(Vector2.ZERO, 62.0, 0, TAU, 48, Color(0.8, 0.95, 1.0, 0.35), 3.0)
	if reflect_time > 0.0:
		draw_arc(Vector2.ZERO, 58.0, 0, TAU, 48, Color(0.63, 0.85, 1.0, 0.55), 4.0)
	if bankai_active:
		draw_arc(Vector2.ZERO, 66.0, 0, TAU, 48, Color(1.0, 0.6, 0.75, 0.45), 3.0)
	if stand_active:
		draw_arc(Vector2.ZERO, 70.0, 0, TAU, 48, Color(1.0, 0.86, 0.35, 0.5), 3.0)
		draw_arc(Vector2.ZERO, 77.0, 0, TAU, 48, Color(1.0, 0.9, 0.5, 0.2), 7.0)
	if invuln > 0.5 and not shield_invuln:
		draw_arc(Vector2.ZERO, 58.0, 0, TAU, 48, Color(1.0, 0.35, 0.45, 0.6), 4.0)
	if persona != "":
		draw_arc(Vector2.ZERO, 64.0, 0.0, PI, 24, Color(0.75, 0.5, 1.0, 0.55), 4.0)
	# карточка «Щит»: кольцо заряжается и вспыхивает, когда готово поглотить удар
	if hit_shield_level > 0:
		var sk := clampf(shield_charge / maxf(hit_shield_cd(), 0.1), 0.0, 1.0)
		draw_arc(Vector2.ZERO, 50.0, -PI * 0.5, -PI * 0.5 + TAU * sk, 36,
			Color(0.55, 0.85, 1.0, 0.65 if sk < 1.0 else 0.9), 4.0)


func _physics_process(delta: float) -> void:
	if game == null or game.over:
		return
	_tick_timers(delta)
	_tick_cast(delta)
	_tick_movement(delta)
	_tick_basic_attack(delta)
	_tick_input()
	_tick_anim(delta)
	queue_redraw()


## Подготовка способности: персонаж «заряжается», потом эффект срабатывает.
func _tick_cast(delta: float) -> void:
	if _cast_left <= 0.0:
		return
	_cast_left -= delta
	if _cast_left > 0.0:
		return
	var i := _cast_idx
	_cast_idx = -1
	_cast_left = 0.0
	if i >= 0:
		_resolve_ability(i)


func _tick_timers(delta: float) -> void:
	for i in range(ability_cd.size()):
		if ability_cd[i] > 0.0:
			ability_cd[i] = maxf(0.0, ability_cd[i] - delta)
	if dash_cd > 0.0:
		dash_cd = maxf(0.0, dash_cd - delta)
	if silence > 0.0:
		silence = maxf(0.0, silence - delta)
	if shield_time > 0.0:
		shield_time = maxf(0.0, shield_time - delta)
		if shield_time <= 0.0:
			shield_invuln = false
			shield_repel = 0.0
	if reflect_time > 0.0:
		reflect_time = maxf(0.0, reflect_time - delta)
	if invuln > 0.0:
		invuln = maxf(0.0, invuln - delta)
	if persona_time > 0.0:
		persona_time = maxf(0.0, persona_time - delta)
		if persona_time <= 0.0:
			_restore_persona()
	# --- карточки прокачки: щит, бессмертие, «Время назад»
	if hit_shield_level > 0:
		shield_charge = minf(hit_shield_cd(), shield_charge + delta)
	if immortal_cd_left > 0.0:
		immortal_cd_left = maxf(0.0, immortal_cd_left - delta)
	if rewind_cd_left > 0.0:
		rewind_cd_left = maxf(0.0, rewind_cd_left - delta)
	_tick_hp_history(delta)
	if _buff_time > 0.0:
		_buff_time -= delta
		if _buff_time <= 0.0:
			buff_dmg = 1.0
			buff_speed = 1.0
			_grow_body = false
			# временный бонус HP (например, «Благословение Солнца») снимается вместе с баффом
			if _buff_hp_bonus > 0.0:
				max_hp = maxf(1.0, max_hp - _buff_hp_bonus)
				_buff_hp_bonus = 0.0
				hp = minf(hp, max_hp)
				hp_changed.emit(hp, max_hp)
	# Эсканор: пока бафф «Благословения Солнца» активен — тело и мускулатура растут
	var muscle_target := 1.0 if (_buff_time > 0.0 and _grow_body) else 0.0
	muscle = move_toward(muscle, muscle_target, delta * 1.5)
	if _shadow != null:
		_shadow.scale = Vector2(1.0 + 0.22 * muscle, 1.0 + 0.22 * muscle)
	if _hurt_flash > 0.0:
		_hurt_flash -= delta
	if regen > 0.0 and hp < max_hp:
		_regen_acc += regen * delta
		if _regen_acc >= 1.0:
			hp = minf(max_hp, hp + _regen_acc)
			_regen_acc = 0.0
			hp_changed.emit(hp, max_hp)


func _tick_movement(delta: float) -> void:
	var dir := _move_vector()
	var speed := GameData.BASE_SPEED * float(data.speed) * move_mult * buff_speed
	var casting := _cast_left > 0.0

	if _dash_left > 0.0:
		_dash_left -= delta
		global_position += _dash_dir * _dash_speed * delta
		# шлейф из полупрозрачных копий
		_after_t -= delta
		if _after_t <= 0.0:
			_after_t = 0.022
			game.spawn_afterimage(global_position, body_texture(), _dash_color, 0.74, _sprite.flip_h)
		if _dash_strike:
			_dash_damage_check()
		# сжатие/растяжение спрайта во время рывка
		_sprite.scale = _body_scale(1.16, 0.84)
		if _dash_left <= 0.0:
			_sprite.scale = _body_scale()
			_dash_strike = false  # ВАЖНО: сбрасываем, иначе Q-рывок перестаёт работать
	else:
		if dir.length() > 0.0 and not casting:
			global_position += dir.normalized() * speed * delta
			_bob += delta * 12.0
			_step_t -= delta
			if _step_t <= 0.0:
				_step_t = 0.28
		# персонаж всегда смотрит в сторону курсора
		var aim := _mouse_vec()
		if absf(aim.x) > 0.12:
			_face = signf(aim.x)

	# отбрасывание уроном
	if _knock_vel.length() > 8.0:
		global_position += _knock_vel * delta
		_knock_vel = _knock_vel.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))

	global_position.x = clampf(global_position.x, 50.0, GameData.ARENA_SIZE - 50.0)
	global_position.y = clampf(global_position.y, 50.0, GameData.ARENA_SIZE - 50.0)
	_sprite.flip_h = _face < 0.0
	if _dash_left <= 0.0:
		if casting:
			_sprite.position.y = sin(Time.get_ticks_msec() * 0.02) * 1.2 - 2.0
		else:
			_sprite.position.y = sin(_bob) * 1.6 if dir.length() > 0.0 else 0.0
	else:
		_sprite.position.y = 0.0
	if _hurt_flash > 0.0:
		_sprite.modulate = Color(2.0, 0.7, 0.7)
	elif invuln > 0.0:
		_sprite.modulate = Color(1.35, 1.35, 1.5)
	elif casting:
		_sprite.modulate = Color(1.25, 1.2, 1.35)
	else:
		_sprite.modulate = Color(1, 1, 1)


## Анимация кадров: ходьба / стойка / удар / подготовка способности.
func _tick_anim(delta: float) -> void:
	if _atk_anim > 0.0:
		_atk_anim -= delta
	if _cast_left > 0.0:
		_set_frame(F_CAST)
		var k := 1.0 - clampf(_cast_left / maxf(_cast_total, 0.01), 0.0, 1.0)
		_sprite.scale = _body_scale() * (1.0 + 0.10 * k)
		return
	if _dash_left > 0.0:
		_walk_t += delta
		_set_frame(int(_walk_t * 16.0) % 4)
		return
	_sprite.scale = _body_scale()
	var dir := _move_vector()
	if _atk_anim > 0.0:
		_set_frame(F_ATK_A if _atk_anim > _atk_anim_total * 0.5 else F_ATK_B)
	elif _dash_left > 0.0 or dir.length() > 0.05:
		_walk_t += delta
		_set_frame(int(_walk_t * 11.0) % 4)
	else:
		_set_frame(F_IDLE)


## Вектор движения: с клавиатуры или с тач-джойстика (Android).
func _move_vector() -> Vector2:
	if use_touch:
		return touch_move.limit_length(1.0) if touch_move.length() > 0.12 else Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Базовый масштаб спрайта героя с учётом «роста мышц» (Эсканор, «Благословение Солнца»).
func _body_scale(x_mul := 1.0, y_mul := 1.0) -> Vector2:
	return Vector2(0.74 * x_mul, 0.74 * y_mul) * Vector2(1.0 + 0.16 * muscle, 1.0 + 0.30 * muscle)


func _set_frame(f: int) -> void:
	if f == _frame:
		return
	_frame = f
	if _sprite != null:
		_sprite.frame = f



func _tick_basic_attack(delta: float) -> void:
	_atk_timer -= delta
	if _atk_timer > 0.0:
		return
	var target := _nearest_enemy(float(basic.range))
	if target == null:
		return
	_atk_timer = float(basic.cd) / total_atk_mult()
	_do_basic_attack(target)


func _do_basic_attack(target: Node2D, extra := false) -> void:
	var dmg := base_dmg()
	var to: Vector2 = target.global_position - global_position
	_atk_anim = 0.2
	_atk_anim_total = 0.2
	var kind: String = basic.get("kind", "melee")
	if kind == "melee":
		game.melee_swing(global_position, to.angle(), basic, dmg, self)
	else:
		var color: Color = basic.get("color", Color.WHITE)
		game.spawn_projectile({
			"pos": global_position + to.normalized() * 26.0, "dir": to.normalized(),
			"speed": float(basic.get("speed", 600)), "dmg": dmg, "pierce": int(basic.get("pierce", 0)),
			"life": float(basic.range) / float(basic.get("speed", 600)),
			"sprite": basic.get("sprite", "arrow"), "scale": float(basic.get("scale", 1.0)),
			"tint": color, "aoe": float(basic.get("aoe", 0.0)), "radius": 14.0 * float(basic.get("scale", 1.0)),
		})
		AudioManager.play_sfx(basic.get("sfx", "sfx_shoot"), -8.0)
		game.spawn_vfx("puff", {"pos": global_position + to.normalized() * 30.0, "color": color,
			"radius": 18.0, "width": 3.0, "life": 0.18})
	# «Двойной удар»: шанс нанести удар дважды
	if not extra and double_chance > 0.0 and randf() < double_chance:
		game.spawn_vfx("text", {"pos": global_position + Vector2(0, -58), "text": "x2",
			"color": Color(1.0, 0.82, 0.95), "life": 0.45, "font_size": 14})
		game._schedule(0.09, "basic_again", [self, target])


# ------------------------------------------------------------- боевые множители

## Итоговый множитель урона (баффы + «Жажда крови» при HP < 50%).
func total_dmg_mult() -> float:
	var m := dmg_mult * buff_dmg
	if bloodthirst > 0.0 and hp < max_hp * 0.5:
		m *= 1.0 + bloodthirst
	return m


## Итоговый множитель скорости обычной атаки (баффы + «Ярость» при HP < 30%).
func total_atk_mult() -> float:
	var a := atk_mult
	if rage > 0.0 and hp < max_hp * 0.3:
		a *= 1.0 + rage
	return a


## Базовый урон обычной атаки со всеми множителями.
func base_dmg() -> float:
	return float(basic.dmg) * total_dmg_mult()


## Урон в секунду для яда/поджога: доля от базового урона.
func dot_dps(frac: float) -> float:
	return base_dmg() * frac


func hit_shield_cd() -> float:
	return 7.0 if hit_shield_level >= 2 else 10.0


func immortal_cd_total() -> float:
	return 40.0 if immortal_level >= 2 else 60.0


func rewind_cd_total() -> float:
	return 30.0 if rewind_level >= 2 else 45.0


## «Время назад» (легендарная карточка): откат HP к значению 5 секунд назад.
func _tick_hp_history(delta: float) -> void:
	if rewind_level <= 0:
		return
	_hp_hist_t -= delta
	if _hp_hist_t <= 0.0:
		_hp_hist_t = 0.25
		_hp_hist.append({"t": float(game.time), "hp": hp})
		while _hp_hist.size() > 48:
			_hp_hist.pop_front()
	if rewind_cd_left > 0.0:
		return
	var old_t: float = float(game.time) - 5.0
	var old_hp := hp
	for item in _hp_hist:
		if float(item.t) <= old_t:
			old_hp = float(item.hp)
			break
	if old_hp > hp + 2.0:
		rewind_cd_left = rewind_cd_total()
		hp = minf(max_hp, old_hp)
		_hp_hist.clear()
		hp_changed.emit(hp, max_hp)
		AudioManager.play_sfx("sfx_timeskip", -3.0, 0.85)
		game.spawn_vfx("ring", {"pos": global_position, "color": Color(0.72, 0.86, 1.0, 0.9),
			"radius": 130.0, "width": 8.0, "life": 0.5})
		game.say(global_position, "Время назад!", Color(0.78, 0.9, 1.0))


func _tick_input() -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if Input.is_action_just_pressed("dash"):
		_try_dash(dir)
	for i in range(5):
		if Input.is_action_just_pressed("ability_%d" % (i + 1)):
			_try_ability(i)


func _try_dash(_dir_unused: Vector2) -> void:
	if dash_cd > 0.0 or _dash_left > 0.0:
		return
	if _cast_left > 0.0:
		return
	var d := dash_data
	# рывок направлен в сторону курсора (а не движения)
	var dir := _mouse_vec()
	if dir.length() < 0.15:
		dir = Vector2(_face, 0.0)
	dir = dir.normalized()
	var dist := float(d.get("dist", 220.0)) * (1.0 + (area_mult - 1.0) * 0.5)
	var kind: String = d.get("type", "dash")
	var col: Color = d.get("color", Color(0.8, 0.9, 1.0))
	dash_cd = float(d.get("cd", 2.5)) * dash_mult
	invuln = 0.38
	AudioManager.play_sfx(d.get("sfx", "sfx_dash"), -4.0)
	_face = signf(dir.x) if absf(dir.x) > 0.05 else _face
	if kind == "teleport":
		var from := global_position
		var to := from + dir * dist
		to.x = clampf(to.x, 50.0, GameData.ARENA_SIZE - 50.0)
		to.y = clampf(to.y, 50.0, GameData.ARENA_SIZE - 50.0)
		for i in range(5):
			game.spawn_afterimage(from.lerp(to, float(i) / 4.0), body_texture(), col, 0.74, dir.x < 0.0)
		game.spawn_vfx("puff", {"pos": from, "color": col, "radius": 44.0, "width": 5.0, "life": 0.42})
		global_position = to
		game.spawn_vfx("puff", {"pos": to, "color": col, "radius": 52.0, "width": 6.0, "life": 0.45})
		game.spawn_vfx("burst", {"pos": to, "color": col, "radius": 70.0, "width": 7.0, "life": 0.32})
	else:
		_dash_left = 0.17
		_dash_total = 0.17
		_dash_dir = dir
		_dash_speed = dist / 0.17
		_dash_strike = false
		game.spawn_vfx("ring", {"pos": global_position, "color": col, "radius": 52.0, "width": 6.0,
			"life": 0.3})
		game.spawn_vfx("puff", {"pos": global_position - dir * 20.0, "color": col, "radius": 30.0,
			"width": 4.0, "life": 0.3})


## Рывок-удар (способность): персонаж проносится вперёд, раня всех на пути.
func start_dash_strike(dist: float, width: float, dmg: float, color: Color) -> void:
	_dash_left = 0.22
	_dash_total = 0.22
	_dash_dir = _aim_dir()
	_dash_speed = dist / 0.22
	_dash_strike = true
	_dash_dmg = dmg
	_dash_width = width
	_dash_color = color
	_dash_hit_done.clear()
	invuln = maxf(invuln, 0.35)
	_face = signf(_dash_dir.x) if absf(_dash_dir.x) > 0.05 else _face


func _dash_damage_check() -> void:
	for e in game.enemies:
		if not is_instance_valid(e) or _dash_hit_done.has(e):
			continue
		if global_position.distance_to(e.global_position) <= _dash_width * 0.5 + e.body_radius:
			_dash_hit_done[e] = true
			e.take_hit(_dash_dmg, {"knock": 120.0, "from": global_position})
			game.spawn_vfx("slash", {"pos": global_position, "angle": _dash_dir.angle(), "arc": 1.6,
				"radius": _dash_width * 0.8, "color": _dash_color, "width": 7.0, "life": 0.2})
			AudioManager.play_sfx("sfx_slash", -6.0)



func _try_ability(i: int) -> void:
	if i < 0 or i >= abilities.size():
		return
	if _cast_left > 0.0:
		return
	if ability_cd[i] > 0.0 or silence > 0.0 or _dash_left > 0.0:
		AudioManager.play_sfx("sfx_ui", -14.0, 0.7)
		return
	var ab: Dictionary = abilities[i]
	var is_kyoraku: bool = data.get("bankai", false)
	if is_kyoraku and i > 0:
		if not bankai_active or bankai_next != i:
			AudioManager.play_sfx("sfx_ui", -12.0, 0.7)
			game.say(global_position, "Сначала активируй банкай и применяй акты по порядку",
				Color(1.0, 0.75, 0.85))
			return
	if ab.get("needs_stand", false) and not stand_active:
		AudioManager.play_sfx("sfx_ui", -12.0, 0.7)
		game.say(global_position, "Сначала призови стенд (%s)!" % AudioManager.key_name("ability_%d" % (i + 1)),
			Color(1.0, 0.85, 0.4))
		return
	# --- подготовка (как в аниме): аура, стягивающиеся кольца, поза «зарядки»
	var windup := float(ab.get("cast", -1.0))
	if windup < 0.0:
		windup = float(CAST_TIME.get(String(ab.get("kind", "")), 0.2))
	windup = maxf(windup, 0.08)
	# на время способности звуки игры молчат, а если есть реплика — приглушается и музыка
	var vname := String(ab.get("voice", ""))
	if vname != "":
		AudioManager.voice_focus(windup + AudioManager.voice_length(vname) + 0.2)
	else:
		AudioManager.sfx_mute(windup + 0.35)
	var col: Color = ab.get("color", Color(1, 1, 1))
	_cast_idx = i
	_cast_left = windup
	_cast_total = windup
	var aim := _aim_dir()
	if absf(aim.x) > 0.1:
		_face = signf(aim.x)
	game.spawn_vfx("charge", {"pos": global_position, "color": col, "radius": 84.0,
		"life": windup, "angle": aim.angle()})
	AudioManager.play_sfx("sfx_charge", -9.0, 0.9 + 0.15 * float(i))
	game.hud_cutin(String(ab.name), col, i)
	queue_redraw()


## Срабатывание способности после подготовки.
func _resolve_ability(i: int) -> void:
	if i < 0 or i >= abilities.size():
		return
	var ab: Dictionary = abilities[i]
	var is_kyoraku: bool = data.get("bankai", false)
	var col: Color = ab.get("color", Color(1, 1, 1))
	var aim := _aim_dir()
	var ok: bool = game.cast_ability(ab, self, i)
	if not ok:
		return
	# вспышка выброса в сторону прицела
	game.spawn_vfx("flash", {"pos": global_position + aim * 26.0, "color": col,
		"angle": aim.angle(), "radius": 72.0, "life": 0.28})
	game.shake(3.0 + 3.0 * clampf(float(ab.get("dmg", 0.0)) / 120.0, 0.0, 1.0), 0.18)
	var base_cd := float(ab.get("cd", 5.0))
	ability_cd[i] = base_cd if ab.get("kind", "") == "bankai" else base_cd * cd_mult
	if is_kyoraku:
		if i == 0:
			bankai_active = true
			bankai_next = 1
		elif i == bankai_next:
			bankai_next += 1
			if bankai_next > 4:
				bankai_active = false
	if ab.has("self_silence"):
		silence = float(ab.self_silence)
		AudioManager.play_sfx("sfx_silence", -4.0, 0.9)
		game.say(global_position, "Способности заблокированы на 5 сек!", Color(1.0, 0.6, 0.4))
	queue_redraw()


func aim_dir() -> Vector2:
	return _aim_dir()


## Текстура тела (кадр «стойка») — для шлейфа рывка и клонов.
func body_texture() -> Texture2D:
	if _body_tex == null and _sprite != null and _sprite.texture != null:
		var at := AtlasTexture.new()
		at.atlas = _sprite.texture
		at.region = Rect2(F_IDLE * _sprite_frames, 0, _sprite_frames, _sprite.texture.get_height())
		_body_tex = at
	return _body_tex if _body_tex != null else _sprite.texture


## Вектор от игрока к курсору мыши (в мировых координатах).
## aim_override используется ботами в баланс-тестах (вместо мыши).
func _mouse_vec() -> Vector2:
	if aim_override != Vector2.ZERO:
		return aim_override
	if use_touch:
		# правый джойстик — прицел; если он отпущен, целимся в ближайшего врага
		if touch_aim.length() > 0.25:
			return touch_aim
		var tgt := _nearest_enemy(430.0)
		if tgt != null:
			return tgt.global_position - global_position
		return Vector2.ZERO
	var m := get_global_mouse_position() - global_position
	if m.length() < 0.0001:
		return Vector2.ZERO
	return m


## Направление применения способностей — всегда на курсор.
func _aim_dir() -> Vector2:
	var m := _mouse_vec()
	if m.length() > 6.0:
		return m.normalized()
	return Vector2(_face, 0.0)


func _nearest_enemy(rng: float) -> Node2D:
	var best: Node2D = null
	var bd := rng
	for e in game.enemies:
		if not is_instance_valid(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	return best


func take_damage(amount: float, from_pos := Vector2.INF) -> void:
	if game.over or invuln > 0.0:
		return
	# «Бесконечность» Годжо: урон не проходит вообще
	if shield_time > 0.0 and shield_invuln:
		game.spawn_vfx("ring", {"pos": global_position, "color": Color(0.6, 0.92, 1.0, 0.9),
			"radius": 74.0, "width": 6.0, "life": 0.22})
		return
	# Карточка «Щит»: раз в N секунд поглощает один удар
	if hit_shield_level > 0 and shield_charge >= hit_shield_cd():
		shield_charge = 0.0
		invuln = 0.25
		AudioManager.play_sfx("sfx_infinity", -9.0, 1.35)
		game.spawn_vfx("ring", {"pos": global_position, "color": Color(0.55, 0.85, 1.0, 0.95),
			"radius": 70.0, "width": 7.0, "life": 0.35})
		game.say(global_position, "Щит!", Color(0.62, 0.88, 1.0))
		return
	var dmg_in := amount
	if shield_time > 0.0:
		dmg_in *= (1.0 - shield_reduce)
	if reflect_time > 0.0 and from_pos != Vector2.INF:
		game.reflect_damage(from_pos, amount)
	hp -= dmg_in
	stat_dmg_taken += dmg_in
	_hurt_flash = 0.14
	invuln = 0.2
	hp_changed.emit(hp, max_hp)
	AudioManager.play_sfx("sfx_hurt", -8.0)
	game.spawn_vfx("hit", {"pos": global_position, "color": Color(1, 0.3, 0.3), "radius": 42.0,
		"life": 0.22})
	if from_pos != Vector2.INF:
		knockback((global_position - from_pos).normalized() * 150.0)
	if hp <= 0.0:
		# Легендарная карточка «Бессмертие»: раз в 60 сек при смертельном уроне остаётся 1 HP
		if immortal_level > 0 and immortal_cd_left <= 0.0:
			immortal_cd_left = immortal_cd_total()
			hp = 1.0
			invuln = maxf(invuln, 0.6)
			hp_changed.emit(hp, max_hp)
			AudioManager.play_sfx("sfx_levelup", -3.0, 0.6)
			game.spawn_vfx("burst", {"pos": global_position, "color": Color(1.0, 0.9, 0.45, 0.95),
				"radius": 150.0, "width": 10.0, "life": 0.6})
			game.say(global_position, "Бессмертие!", Color(1.0, 0.9, 0.45))
			return
		hp = 0.0
		AudioManager.play_sfx("sfx_death", -2.0)
		died.emit()


func knockback(vec: Vector2) -> void:
	_knock_vel += vec


func heal(amount: float) -> void:
	if amount <= 0.0 or hp >= max_hp:
		return
	var before := hp
	hp = minf(max_hp, hp + amount)
	stat_healed += hp - before
	hp_changed.emit(hp, max_hp)


func apply_buff(dmg_mult_v: float, speed_mult_v: float, duration: float, hp_bonus := 0.0,
		grow_body := false) -> void:
	buff_dmg = maxf(buff_dmg, dmg_mult_v)
	buff_speed = maxf(buff_speed, speed_mult_v)
	_buff_time = maxf(_buff_time, duration)
	_grow_body = grow_body
	if hp_bonus > 0.0:
		# бонус HP действует только пока активен бафф (не копится навсегда)
		if _buff_hp_bonus > 0.0:
			max_hp = maxf(1.0, max_hp - _buff_hp_bonus)
		_buff_hp_bonus = hp_bonus
		max_hp += hp_bonus
		hp = minf(max_hp, hp + hp_bonus)
		hp_changed.emit(hp, max_hp)


## Эсканор: 0 — глубокая ночь, 1 — полдень. Зависит от игрового времени.
func day_factor() -> float:
	var t: float = float(game.time) if game != null else 0.0
	return 0.5 + 0.5 * sin(t * TAU / 140.0)


func day_label() -> String:
	var f := day_factor()
	if f > 0.85:
		return "Полдень"
	if f > 0.6:
		return "День"
	if f > 0.35:
		return "Закат"
	if f > 0.15:
		return "Сумерки"
	return "Ночь"


## Смена личности на Доппио (способность Диаволо): временно подменяет спрайт.
func set_persona(sprite_name: String, duration: float) -> void:
	persona = sprite_name
	persona_time = duration
	_apply_body_texture(sprite_name)


func _restore_persona() -> void:
	if persona == "":
		return
	persona = ""
	_apply_body_texture(String(data.sprite))


func _apply_body_texture(sprite_name: String) -> void:
	if _sprite == null:
		return
	var path := GameData.sprite_path(sprite_name)
	if not ResourceLoader.exists(path):
		return
	_sprite.texture = load(path)
	_sprite.hframes = FRAMES
	_sprite.vframes = 1
	_sprite.frame = _frame
	_body_tex = null
	_sprite_frames = maxi(1, int(_sprite.texture.get_width() / FRAMES))


## Стенд исчез (истёк) — способности с "needs_stand" снова заблокированы.
func clear_stand() -> void:
	stand_active = false
	stand_kind = ""
	queue_redraw()


func apply_stat(stat: String, value: float) -> void:
	match stat:
		"move":
			move_mult += value
		"atk":
			atk_mult += value
		"dmg":
			dmg_mult += value
		"hp":
			max_hp += value
			hp = minf(max_hp, hp + value)
			hp_changed.emit(hp, max_hp)
		"magnet":
			magnet *= (1.0 + value)
		"regen":
			regen += value
		"cooldown":
			cd_mult = maxf(0.35, cd_mult * (1.0 - value))
		"dash":
			dash_mult = maxf(0.25, dash_mult * (1.0 - value))
		"area":
			area_mult += value
		"xp":
			xp_mult += value
		"crit":
			crit_chance += value
		"lifesteal":
			lifesteal += value
		"hit_slow":
			hit_slow += value
		"poison":
			poison_frac += value
		"burn":
			burn_frac += value
		"chain":
			chain_chance += value
		"hit_shield":
			hit_shield_level += 1
			shield_charge = hit_shield_cd()
		"double":
			double_chance += value
		"bloodthirst":
			bloodthirst += value
		"rage":
			rage += value
		"magnet_field":
			magnet_field += value
		"blood_feast":
			blood_feast += value
		"immortal":
			immortal_level += 1
		"meteor":
			meteor_level += 1
		"rewind":
			rewind_level += 1


func add_xp(amount: int) -> void:
	xp += int(round(float(amount) * xp_mult))
	while xp >= xp_needed:
		xp -= xp_needed
		level += 1
		xp_needed = 8 + (level - 1) * 5
		leveled_up.emit(level)
	xp_changed.emit(xp, xp_needed, level)


