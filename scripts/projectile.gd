extends Node2D
## Снаряд (игрока или врага): свечение, шлейф, наведение, бумеранг,
## пробитие, splash, замедление/заморозка/оглушение и отбрасывание.

var game: Node2D
var _dir := Vector2.RIGHT
var _speed := 400.0
var _dmg := 10.0
var _pierce := 0
var _life := 1.0
var _age := 0.0
var _aoe := 0.0
var _slow := 0.0
var _slow_time := 1.5
var _stun := 0.0
var _freeze := 0.0
var _knock := 0.0
var _homing := 0.0
var _boomerang := false
var _spin := 0.0
var _scale := 1.0
var _radius := 12.0
var _color := Color(1, 1, 1)
var _enemy_owned := false
var _hit := {}
var _sprite: Sprite2D
var _trail: Array = []
var _trail_t := 0.0
var _dead := false


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	global_position = p.get("pos", Vector2.ZERO)
	_dir = p.get("dir", Vector2.RIGHT)
	_speed = p.get("speed", 400.0)
	_dmg = p.get("dmg", 10.0)
	_pierce = p.get("pierce", 0)
	_life = p.get("life", 1.0)
	_aoe = p.get("aoe", 0.0)
	_slow = p.get("slow", 0.0)
	_slow_time = p.get("slow_time", 1.6)
	_stun = p.get("stun", 0.0)
	_freeze = p.get("freeze", 0.0)
	_knock = p.get("knock", 0.0)
	_homing = p.get("homing", 0.0)
	_boomerang = p.get("boomerang", false)
	_spin = p.get("spin", 0.0)
	_scale = p.get("scale", 1.0)
	_enemy_owned = p.get("enemy", false)
	var spr_name: String = p.get("sprite", "magic_orb")
	_color = p.get("tint", p.get("color", Color.WHITE))
	_radius = p.get("radius", 13.0 * _scale)

	var tex: Texture2D = null
	if ResourceLoader.exists(GameData.fx_path(spr_name)):
		tex = load(GameData.fx_path(spr_name))
	if tex != null:
		_sprite = Sprite2D.new()
		_sprite.texture = tex
		_sprite.scale = Vector2(_scale, _scale)
		_sprite.modulate = _color
		if p.get("rotate", spr_name in ["arrow", "dagger", "ice_shard", "shadow_bolt", "knife"]):
			_sprite.rotation = _dir.angle()
		add_child(_sprite)
		# светящийся слой (аддитивный)
		var glow := Sprite2D.new()
		glow.texture = tex
		glow.scale = Vector2(_scale * 1.7, _scale * 1.7)
		glow.modulate = Color(_color.r, _color.g, _color.b, 0.5)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = mat
		add_child(glow)
		if _sprite.rotation != 0.0:
			glow.rotation = _sprite.rotation
	z_index = 12


func _physics_process(delta: float) -> void:
	if _dead:
		return
	# «Остановка времени» Дио: снаряды врагов застывают в воздухе
	if _enemy_owned and game.time_stop_time > 0.0:
		return
	_age += delta
	if _age >= _life:
		_expire()
		return

	# --- наведение
	if _homing > 0.0:
		var target := _homing_target()
		if target != null:
			var want := (target.global_position - global_position).normalized()
			var cur := _dir.angle()
			var want_ang := want.angle()
			_dir = Vector2.RIGHT.rotated(cur + clampf(wrapf(want_ang - cur, -PI, PI),
				-_homing * delta, _homing * delta))
	if _boomerang and _age > _life * 0.45 and is_instance_valid(game.player):
		_dir = (game.player.global_position - global_position).normalized()

	global_position += _dir * _speed * delta
	if _spin != 0.0 and _sprite != null:
		_sprite.rotation += _spin * delta

	# --- шлейф
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.035
		_trail.append({"p": global_position, "t": 0.0})
	queue_redraw()

	if _enemy_owned:
		_check_player()
	else:
		_check_enemies()


func _homing_target() -> Node2D:
	if _enemy_owned:
		return game.player if is_instance_valid(game.player) else null
	var best: Node2D = null
	var bd := 900.0
	for e in game.enemies:
		if not is_instance_valid(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	return best


func _check_player() -> void:
	if not is_instance_valid(game.player):
		return
	if global_position.distance_to(game.player.global_position) < _radius + 20.0:
		game.player.take_damage(_dmg)
		game.spawn_vfx("hit", {"pos": global_position, "color": _color, "radius": 26.0, "life": 0.25})
		_die()


func _check_enemies() -> void:
	for e in game.enemies:
		if not is_instance_valid(e) or _hit.has(e):
			continue
		if global_position.distance_to(e.global_position) > _radius + e.body_radius:
			continue
		_hit[e] = true
		e.take_hit(_dmg, {"knock": _knock, "from": global_position, "slow": _slow,
			"slow_time": _slow_time, "stun": _stun, "freeze": _freeze, "crit": false})
		game.spawn_vfx("hit", {"pos": global_position, "color": _color, "radius": 26.0, "life": 0.22,
			"angle": _dir.angle()})
		AudioManager.play_sfx("sfx_hit", -8.0, 1.2)
		if _aoe > 0.0:
			_explode()
			return
		if _pierce > 0:
			_pierce -= 1
		else:
			_die()
			return


func _expire() -> void:
	if _aoe > 0.0:
		_explode()
		return
	_die()


func _explode() -> void:
	game.splash(global_position, _aoe, _dmg * 0.75, null,
		{"knock": _knock * 0.6, "slow": _slow, "slow_time": _slow_time, "freeze": _freeze})
	game.spawn_vfx("burst", {"pos": global_position, "color": _color, "radius": _aoe,
		"life": 0.45, "width": 10.0})
	AudioManager.play_sfx("sfx_explosion", -6.0, 1.1)
	_die()


func _die() -> void:
	_dead = true
	queue_free()


func _draw() -> void:
	# затухающий шлейф
	var keep := []
	for i in range(_trail.size()):
		var item: Dictionary = _trail[i]
		item.t += 0.016
		if item.t < 0.28:
			var a: float = 1.0 - float(item.t) / 0.28
			var local: Vector2 = item.p - global_position
			draw_circle(local, _radius * 0.75 * a, Color(_color.r, _color.g, _color.b, 0.34 * a))
			keep.append(item)
	_trail = keep
