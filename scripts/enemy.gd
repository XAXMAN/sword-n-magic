extends Node2D
## Враг: преследует игрока, бьёт касанием, стреляет снарядами (стрелки),
## летающие покачиваются, некоторые делают рывки. Боссы используют паттерны.

var game: Node2D
var player: Node2D
var data: Dictionary
var eid := ""
var hp := 20.0
var max_hp := 20.0
var speed := 80.0
var dmg := 10.0
var flying := false
var is_boss := false
var body_radius := 18.0
var xp_value := 1
var dead := false

var _hit_cd := 0.0
var _flash := 0.0
var _dot_t := 0.0
var _poison_t := 0.0
var _poison_dps := 0.0
var _burn_t := 0.0
var _burn_dps := 0.0
var _slow := 0.0
var _slow_timer := 0.0
var _stun := 0.0
var _freeze := 0.0
var _knock_vel := Vector2.ZERO
var _bob := 0.0
var _sprite: Sprite2D
var _shadow: Polygon2D
var _shoot_cd := 0.0
var _charge_cd := 3.0
var _charge_left := 0.0
var _charge_dir := Vector2.RIGHT
var _boss_timer := 3.0
var _boss_idx := 0
var _boss_charge_left := 0.0
var _alpha := 1.0
var _base_scale := 1.0
var _spawn_t := 0.0
const EF := 4          # кадров в полосе анимации врага
var _anim_t := 0.0
var _tele: Array = []  # отложенные атаки босса после телеграфа


func setup(g: Node2D, p: Node2D, id: String, hp_scale: float, dmg_scale: float) -> void:
	game = g
	player = p
	eid = id
	is_boss = GameData.bosses.has(id)
	data = GameData.bosses[id] if is_boss else GameData.enemies[id]
	max_hp = float(data.hp) * hp_scale
	hp = max_hp
	speed = float(data.speed)
	dmg = float(data.dmg) * dmg_scale
	flying = data.get("flying", false)
	xp_value = int(data.get("xp", 1))
	_alpha = data.get("alpha", 1.0)
	_base_scale = float(data.get("scale", 1.0))
	_bob = randf() * TAU
	_boss_timer = 2.5
	_charge_cd = randf_range(2.0, 4.5)
	_shoot_cd = randf_range(0.6, 2.2)
	_anim_t = randf() * 4.0
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.sprite_path(data.sprite))
	_sprite.hframes = EF
	_sprite.vframes = 1
	_sprite.frame = randi() % EF
	_sprite.scale = Vector2(_base_scale, _base_scale)
	_sprite.modulate.a = _alpha
	add_child(_sprite)
	body_radius = (_sprite.texture.get_width() / EF) * _base_scale * 0.32
	if flying:
		_shadow = Polygon2D.new()
		var pts := PackedVector2Array()
		for i in range(16):
			var a := TAU * float(i) / 16.0
			pts.append(Vector2(cos(a) * body_radius * 1.05, sin(a) * body_radius * 0.42))
		_shadow.polygon = pts
		_shadow.color = Color(0, 0, 0, 0.26)
		_shadow.position = Vector2(0, body_radius * 0.9 + 6.0)
		_shadow.z_index = -1
		add_child(_shadow)
	add_to_group("enemies")
	_spawn_t = 0.0
	game.spawn_vfx("ring", {"pos": global_position, "color": Color(0.8, 0.3, 0.5, 0.8),
		"radius": body_radius * 2.0, "width": 4.0, "life": 0.35})


func _physics_process(delta: float) -> void:
	if dead or game == null or not is_instance_valid(player):
		return
	if game.over:
		return
	# «Остановка времени» Дио: враг полностью замирает (ни движения, ни атак).
	if game.time_stop_time > 0.0:
		_sprite.modulate = Color(0.55, 0.78, 1.15, _alpha)
		return

	if _flash > 0.0:
		_flash -= delta
	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow = 0.0
	if _stun > 0.0:
		_stun -= delta
	if _freeze > 0.0:
		_freeze -= delta
	if _hit_cd > 0.0:
		_hit_cd -= delta
	_tick_dots(delta)
	if dead:
		return  # мог умереть от яда/поджога

	if _spawn_t < 0.25:
		_spawn_t += delta
		var k := 0.6 + 0.4 * clampf(_spawn_t / 0.25, 0.0, 1.0)
		_sprite.scale = Vector2(_base_scale, _base_scale) * k

	var to: Vector2 = player.global_position - global_position
	var dist := to.length()
	var dir := to.normalized() if dist > 0.001 else Vector2.RIGHT
	var frozen := _stun > 0.0 or _freeze > 0.0

	# --- перемещение
	if not frozen:
		var spd := speed * (1.0 - _slow)
		# «Замедление времени» Диаволо: все враги вдвое медленнее
		if game.enemy_slow_time > 0.0:
			spd *= game.enemy_slow_factor
		if _charge_left > 0.0:
			_charge_left -= delta
			global_position += _charge_dir * spd * 2.5 * delta
		elif _boss_charge_left > 0.0:
			_boss_charge_left -= delta
			global_position += _charge_dir * spd * 3.0 * delta
		elif dist > 18.0:
			# «Бесконечность» Годжо: враги не могут приблизиться к нему
			if not (player.shield_time > 0.0 and dist < 200.0):
				global_position += dir * spd * delta
		if data.get("behavior", "chase") == "charge":
			_charge_cd -= delta
			if _charge_cd <= 0.0 and dist < 420.0 and dist > 90.0:
				_charge_cd = randf_range(3.2, 5.0)
				_charge_left = 0.55
				_charge_dir = dir
				game.spawn_vfx("puff", {"pos": global_position, "color": Color(1, 0.8, 0.6, 0.8),
					"radius": body_radius * 1.4, "width": 3.0, "life": 0.3})

	# --- отбрасывание
	if _knock_vel.length() > 6.0:
		global_position += _knock_vel * delta
		_knock_vel = _knock_vel.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))

	global_position.x = clampf(global_position.x, 30.0, GameData.ARENA_SIZE - 30.0)
	global_position.y = clampf(global_position.y, 30.0, GameData.ARENA_SIZE - 30.0)

	# --- визуал
	_sprite.flip_h = to.x < 0.0
	# покадровая анимация (ходьба/полёт); заморозка и оглушение её останавливают
	if not frozen:
		_anim_t += delta
		_sprite.frame = int(_anim_t * (6.0 + speed * 0.05)) % EF
	if flying:
		_bob += delta * 4.2
		_sprite.position.y = sin(_bob) * 4.0 - 6.0
		if _shadow != null:
			_shadow.position.y = body_radius * 0.9 + 6.0 - sin(_bob) * 1.4
	if _flash > 0.0:
		_sprite.modulate = Color(2.4, 1.5, 1.5, _alpha)
	elif _freeze > 0.0:
		_sprite.modulate = Color(0.6, 0.85, 1.4, _alpha)
	elif _stun > 0.0:
		_sprite.modulate = Color(1.25, 1.25, 0.8, _alpha)
	else:
		_sprite.modulate = Color(1, 1, 1, _alpha)

	# --- контактный урон
	if dist < body_radius + 20.0 and _hit_cd <= 0.0 and not frozen and game.no_attack_time <= 0.0:
		_hit_cd = 0.85
		player.take_damage(dmg, global_position)

	if data.has("shooter"):
		_tick_shooter(delta, dir, dist)
	if is_boss:
		_tick_boss(delta, dir, dist)


func _tick_shooter(delta: float, dir: Vector2, dist: float) -> void:
	var sh: Dictionary = data.shooter
	if dist > float(sh.get("range", 420)) or _stun > 0.0 or _freeze > 0.0 or game.no_attack_time > 0.0:
		return
	_shoot_cd -= delta
	if _shoot_cd > 0.0:
		return
	_shoot_cd = float(sh.get("cd", 2.0)) * randf_range(0.85, 1.2)
	var params := {
		"pos": global_position, "dir": dir, "speed": float(sh.get("speed", 320.0)) * 0.62,
		"dmg": float(sh.get("dmg", 10)) * (dmg / maxf(1.0, float(data.dmg))),
		"life": float(sh.get("range", 420)) / (float(sh.get("speed", 320.0)) * 0.62),
		"sprite": sh.get("sprite", "dagger"), "scale": sh.get("scale", 0.6),
		"enemy": true, "homing": 0.0,  # самонаводки у врагов нет
		"tint": sh.get("tint", Color(1, 0.85, 0.7)),
	}
	game.spawn_projectile(params)
	AudioManager.play_sfx("sfx_shoot", -12.0, 0.8)



const TELE_COL := Color(1.0, 0.12, 0.10, 0.55)


func _tick_boss(delta: float, dir: Vector2, dist: float) -> void:
	if _stun > 0.0 or game.no_attack_time > 0.0:
		return
	if not _tele.is_empty():
		var keep := []
		for it in _tele:
			it.t -= delta
			if it.t <= 0.0:
				_boss_exec(String(it.pat), it.dir)
			else:
				keep.append(it)
		_tele = keep
	_boss_timer -= delta
	if _boss_timer > 0.0:
		return
	var patterns: Array = data.get("patterns", [])
	if patterns.is_empty():
		_boss_timer = 4.0
		return
	var pat: String = patterns[_boss_idx % patterns.size()]
	_boss_idx += 1
	_boss_timer = randf_range(4.0, 5.2)
	_boss_telegraph(pat, dir, dist)


func _tele_circle(pos: Vector2, radius: float, t: float) -> void:
	game.spawn_zone({"pos": pos, "shape": "circle", "radius": radius, "duration": t,
		"telegraph": true, "color": TELE_COL})


func _tele_rect(pos: Vector2, length: float, width: float, dir: Vector2, t: float) -> void:
	game.spawn_zone({"pos": pos + dir * length * 0.5, "shape": "rect",
		"size": Vector2(length, width), "angle": dir.angle(), "duration": t,
		"telegraph": true, "color": TELE_COL})


func _queue(pat: String, dir: Vector2, t: float) -> void:
	_tele.append({"t": t, "pat": pat, "dir": dir})
	AudioManager.play_sfx("sfx_warn", -7.0, 1.0)


## Красная зона-телеграф + отложенная атака: видно, куда придётся удар.
func _boss_telegraph(pat: String, dir: Vector2, dist: float) -> void:
	var pp: Vector2 = player.global_position
	match pat:
		"charge":
			_tele_rect(global_position, clampf(dist + 200.0, 260.0, 780.0), 160.0, dir, 0.7)
			_queue("charge", dir, 0.7)
		"dive":
			_tele_circle(pp, 195.0, 0.8)
			_queue("dive", (pp - global_position).normalized(), 0.8)
		"slam":
			_tele_circle(pp, 170.0, 0.68)
			_queue("slam", dir, 0.68)
		"roar":
			_tele_circle(global_position, 270.0, 0.55)
			_queue("roar", dir, 0.55)
		"volley":
			_tele_rect(global_position, 600.0, 440.0, dir, 0.6)
			_queue("volley", dir, 0.6)
		"breath":
			_tele_rect(global_position, 520.0, 270.0, dir, 0.7)
			_queue("breath", dir, 0.7)
		"fireball":
			_tele_rect(global_position, 580.0, 210.0, dir, 0.55)
			_queue("fireball", dir, 0.55)
		"throw_figures":
			_tele_rect(global_position, 560.0, 320.0, dir, 0.55)
			_queue("throw_figures", dir, 0.55)
		_:
			_boss_exec(pat, dir)


func _boss_exec(pat: String, dir: Vector2) -> void:
	var pp: Vector2 = player.global_position
	var dist := global_position.distance_to(pp)
	match pat:
		"charge":
			_boss_charge_left = 1.1
			_charge_dir = dir
			AudioManager.play_sfx("sfx_boss_roar", -6.0, 0.9)
			game.spawn_vfx("puff", {"pos": global_position, "color": Color(1, 0.4, 0.4, 0.9),
				"radius": body_radius * 2.2, "width": 5.0, "life": 0.4})
			game.shake(5.0, 0.25)
		"dive":
			_boss_charge_left = 1.4
			_charge_dir = dir
			AudioManager.play_sfx("sfx_boss_roar", -6.0, 1.15)
			game.shake(5.0, 0.25)
		"slam":
			game.spawn_zone({"pos": pp, "radius": 170.0, "duration": 0.45, "tick": 0.22,
				"dmg": dmg * 1.4, "enemy": true, "color": Color(1, 0.3, 0.2, 0.55), "stun": 0.6})
			game.spawn_vfx("burst", {"pos": pp, "color": Color(1, 0.5, 0.2, 0.95), "radius": 190.0,
				"width": 12.0, "life": 0.5})
			game.shake(7.0, 0.3)
			AudioManager.play_sfx("sfx_explosion", -4.0, 0.85)
		"roar":
			game.spawn_vfx("burst", {"pos": global_position, "color": Color(1, 0.45, 0.35, 0.9),
				"radius": 270.0, "width": 12.0, "life": 0.6})
			if dist < 310.0:
				player.knockback((pp - global_position).normalized() * 420.0)
			game.shake(6.0, 0.25)
			AudioManager.play_sfx("sfx_boss_roar", -2.0, 0.9)
		"volley":
			for i in range(7):
				var a := dir.angle() + (i - 3) * 0.19
				game.spawn_projectile({"pos": global_position, "dir": Vector2.RIGHT.rotated(a),
					"speed": 215.0, "dmg": dmg * 0.75, "life": 3.0, "sprite": "shadow_bolt",
					"scale": 0.6, "enemy": true, "homing": 0.0, "tint": Color("#b06aff")})
			AudioManager.play_sfx("sfx_shoot", -6.0, 0.9)
		"teleport":
			var off := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(150.0, 220.0)
			game.spawn_vfx("puff", {"pos": global_position, "color": Color(0.7, 0.4, 1.0, 0.9),
				"radius": body_radius * 2.0, "width": 5.0, "life": 0.4})
			global_position = pp - off
			global_position.x = clampf(global_position.x, 60.0, GameData.ARENA_SIZE - 60.0)
			global_position.y = clampf(global_position.y, 60.0, GameData.ARENA_SIZE - 60.0)
			game.spawn_vfx("puff", {"pos": global_position, "color": Color(0.7, 0.4, 1.0, 0.9),
				"radius": body_radius * 2.0, "width": 5.0, "life": 0.4})
			AudioManager.play_sfx("sfx_teleport", -6.0, 0.9)
		"summon":
			for i in range(3):
				var a2 := TAU * float(i) / 3.0 + randf()
				game.spawn_enemy_at("wisp", global_position + Vector2.RIGHT.rotated(a2) * 110.0)
			game.say(global_position, "Восстаньте, слуги леса!", Color(0.8, 0.5, 1.0))
		"breath":
			for i in range(9):
				var a3 := dir.angle() + (i - 4) * 0.14
				game.spawn_projectile({"pos": global_position, "dir": Vector2.RIGHT.rotated(a3),
					"speed": 250.0, "dmg": dmg * 0.6, "life": 1.8, "sprite": "fireball",
					"scale": 0.55, "enemy": true, "aoe": 70.0, "homing": 0.0})
			AudioManager.play_sfx("sfx_fireball", -4.0, 0.9)
		"fireball":
			for i in range(3):
				var a4 := dir.angle() + (i - 1) * 0.25
				game.spawn_projectile({"pos": global_position, "dir": Vector2.RIGHT.rotated(a4),
					"speed": 220.0, "dmg": dmg * 0.9, "life": 3.2, "sprite": "fireball",
					"scale": 0.8, "enemy": true, "aoe": 95.0, "homing": 0.0})
			AudioManager.play_sfx("sfx_fireball", -4.0, 0.85)
		"throw_figures":
			for i in range(5):
				var a5 := dir.angle() + (i - 2) * 0.22
				game.spawn_projectile({"pos": global_position, "dir": Vector2.RIGHT.rotated(a5),
					"speed": 215.0, "dmg": dmg * 0.7, "life": 3.2, "sprite": "heart",
					"scale": 0.7, "enemy": true, "homing": 0.0})
			AudioManager.play_sfx("sfx_shoot", -6.0, 0.9)
		"scream":
			var lines: Array = data.get("lines", ["!"])
			game.say(global_position, String(lines[randi() % lines.size()]), Color(1, 0.9, 0.4))
			game.spawn_vfx("burst", {"pos": global_position, "color": Color(1, 0.85, 0.3, 0.9),
				"radius": 240.0, "width": 10.0, "life": 0.5})
			AudioManager.play_sfx("sfx_boss_roar", -3.0, 1.3)


func take_hit(amount: float, opts := {}) -> void:
	if dead:
		return
	var pl = game.player if game != null else null
	var is_dot: bool = opts.get("dot", false)
	# Редкая карточка «Критический удар»: шанс нанести x3 урон
	var is_crit := false
	if pl != null and not is_dot and float(pl.crit_chance) > 0.0 and randf() < float(pl.crit_chance):
		amount *= 3.0
		is_crit = true
	var hp_before := hp
	hp -= amount
	if not is_dot:
		_flash = 0.18 if is_crit else 0.12
	if is_crit and game != null:
		game.spawn_vfx("text", {"pos": global_position + Vector2(0, -34), "text": "КРИТ!",
			"color": Color(1.0, 0.86, 0.32), "life": 0.45, "font_size": 13})
		AudioManager.play_sfx("sfx_hit", -10.0, 1.5)
	var resist := 0.35 if is_boss else 1.0
	if opts.has("knock") and float(opts.knock) > 0.0:
		var from: Vector2 = opts.get("from", global_position)
		var dir := global_position - from
		if dir.length() < 0.01:
			dir = Vector2.RIGHT.rotated(randf() * TAU)
		_knock_vel += dir.normalized() * float(opts.knock) * resist * (1.0 - _slow * 0.5)
	if opts.has("slow") and float(opts.slow) > 0.0:
		apply_slow(float(opts.slow), float(opts.get("slow_time", 1.6)))
	if opts.has("freeze") and float(opts.freeze) > 0.0:
		_freeze = maxf(_freeze, float(opts.freeze) * resist)
	if opts.has("stun") and float(opts.stun) > 0.0:
		_stun = maxf(_stun, float(opts.stun) * resist)
	if pl != null:
		pl.stat_dmg_dealt += amount
		if not is_dot:
			# «Вампиризм»: доля реально нанесённого урона идёт в лечение
			if float(pl.lifesteal) > 0.0:
				pl.heal(minf(amount, maxf(hp_before, 0.0)) * float(pl.lifesteal))
			# «Замедление»: попадания замедляют врага на 15% на 1 сек
			if float(pl.hit_slow) > 0.0:
				apply_slow(float(pl.hit_slow), 1.0)
			# «Ядовитость» и «Поджог»: DoT от базового урона
			if float(pl.poison_frac) > 0.0:
				_poison_dps = maxf(_poison_dps, pl.dot_dps(float(pl.poison_frac)))
				_poison_t = 3.0
			if float(pl.burn_frac) > 0.0:
				_burn_dps = maxf(_burn_dps, pl.dot_dps(float(pl.burn_frac)))
				_burn_t = 2.0
	if hp <= 0.0:
		die()


## Тики яда и поджога (каждые 0.5 с).
func _tick_dots(delta: float) -> void:
	if _poison_t <= 0.0 and _burn_t <= 0.0:
		return
	if _poison_t > 0.0:
		_poison_t -= delta
		if _poison_t <= 0.0:
			_poison_dps = 0.0
	if _burn_t > 0.0:
		_burn_t -= delta
		if _burn_t <= 0.0:
			_burn_dps = 0.0
	_dot_t -= delta
	if _dot_t > 0.0:
		return
	_dot_t = 0.5
	var d := (_poison_dps + _burn_dps) * 0.5
	if d <= 0.0 or dead:
		return
	var col := Color(0.55, 1.0, 0.45, 0.85) if _poison_dps >= _burn_dps else Color(1.0, 0.6, 0.22, 0.9)
	game.spawn_vfx("puff", {"pos": global_position, "color": col, "radius": maxf(16.0, body_radius * 1.1),
		"width": 3.0, "life": 0.28})
	take_hit(d, {"dot": true})


func apply_slow(amount: float, duration: float) -> void:
	_slow = maxf(_slow, minf(amount, 0.92))
	_slow_timer = maxf(_slow_timer, duration)


func pull_by(vec: Vector2) -> void:
	if is_boss:
		_knock_vel += vec * 0.15
	else:
		_knock_vel += vec * 6.0


func die() -> void:
	if dead:
		return
	dead = true
	game.on_enemy_killed(self)
	queue_free()


