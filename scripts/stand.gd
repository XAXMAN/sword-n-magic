extends Node2D
## Стенд (The World / King Crimson): парит рядом с игроком, пока активен.
## Сам не атакует — он лишь позволяет персонажу применять способности.

var game: Node2D
var kind := "stand_world"
var lifetime := 18.0
var color := Color(1.0, 0.85, 0.3)
var _age := 0.0
var _sprite: Sprite2D
var _shadow: Polygon2D
var _dead := false
var _bob := 0.0
var _base_scale := 0.84
var _side := 1.0


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	kind = p.get("kind", "stand_world")
	lifetime = p.get("duration", 18.0)
	color = p.get("color", Color(1.0, 0.85, 0.3))
	global_position = p.get("pos", Vector2.ZERO)
	_side = 1.0 if randf() < 0.5 else -1.0
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.sprite_path(kind))
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.scale = Vector2(_base_scale, _base_scale)
	add_child(_sprite)
	_shadow = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(14):
		var a := TAU * float(i) / 14.0
		pts.append(Vector2(cos(a) * 24.0, sin(a) * 9.0))
	_shadow.polygon = pts
	_shadow.color = Color(0, 0, 0, 0.22)
	_shadow.position = Vector2(0, 46)
	_shadow.z_index = -1
	add_child(_shadow)
	z_index = 4
	game.spawn_vfx("ring", {"pos": global_position, "color": color, "radius": 92.0, "width": 8.0,
		"life": 0.5})


func _physics_process(delta: float) -> void:
	if _dead or game == null:
		return
	_age += delta
	if _age >= lifetime:
		_expire()
		return
	var pl: Node2D = game.player
	if is_instance_valid(pl):
		var aim := Vector2.RIGHT
		if pl.has_method("aim_dir"):
			aim = pl.aim_dir()
		# стенд держится за спиной игрока
		var want: Vector2 = pl.global_position - aim * 64.0 + Vector2(0, -36) + Vector2(_side * 24.0, 0)
		global_position = global_position.lerp(want, clampf(delta * 6.5, 0.0, 1.0))
		_sprite.flip_h = aim.x < 0.0
	_bob += delta * 4.4
	_sprite.position.y = sin(_bob) * 5.0 - 6.0
	_sprite.frame = int(_age * 8.0) % 4
	if lifetime - _age < 1.0:
		_sprite.modulate = Color(1, 1, 1, 0.5 + 0.45 * absf(sin(_age * 14.0)))
	elif game.time_stop_time > 0.0:
		_sprite.modulate = Color(1.4, 1.35, 0.95)
	else:
		_sprite.modulate = Color(1, 1, 1)


func _expire() -> void:
	if _dead:
		return
	_dead = true
	game.spawn_vfx("puff", {"pos": global_position, "color": color, "radius": 60.0, "width": 5.0,
		"life": 0.4})
	game.on_stand_expired(self)
	queue_free()
