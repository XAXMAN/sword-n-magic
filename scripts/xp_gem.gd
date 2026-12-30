extends Node2D
## Кристалл опыта: притягивается в радиусе магнита игрока, даёт опыт при касании.

var game: Node2D
var value := 1
var _vel := Vector2.ZERO
var _sprite: Sprite2D
var _t := 0.0


func setup(g: Node2D, pos: Vector2, v: int) -> void:
	game = g
	global_position = pos
	value = v
	_vel = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 70.0
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.fx_path("xp_gem"))
	var sc := 0.42
	if value >= 4:
		sc = 0.62
		_sprite.modulate = Color(1.0, 0.85, 0.35)
	elif value >= 2:
		sc = 0.5
	_sprite.scale = Vector2(sc, sc)
	add_child(_sprite)
	z_index = 2


func _physics_process(delta: float) -> void:
	_t += delta
	if _sprite != null:
		_sprite.position.y = sin(_t * 4.0) * 2.5
		_sprite.rotation = sin(_t * 2.0) * 0.2
	if not is_instance_valid(game.player):
		return
	var to: Vector2 = game.player.global_position - global_position
	var dist := to.length()
	if dist < maxf(game.player.magnet, game.player.magnet_field):
		_vel = _vel.lerp(to.normalized() * 460.0, clampf(delta * 8.0, 0.0, 1.0))
		global_position += _vel * delta
	else:
		_vel = _vel.lerp(Vector2.ZERO, clampf(delta * 4.0, 0.0, 1.0))
		global_position += _vel * delta
	if dist < 24.0:
		game.player.add_xp(value)
		AudioManager.play_sfx("sfx_pickup", -20.0, 1.1)
		queue_free()
