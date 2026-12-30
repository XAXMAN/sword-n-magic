extends Node2D
## Золотая статуя Гуаньинь Нетеро: появляется во время атаки и проигрывает
## анимацию удара (4 кадра: покой → замах → удар ладонью → удар вниз).

var color := Color(1, 0.9, 0.55)
var kind := "kick"
var _age := 0.0
var _life := 0.66
var _sprite: Sprite2D
var _k := 1.0


func setup(p: Dictionary) -> void:
	global_position = p.get("pos", Vector2.ZERO)
	color = p.get("color", Color(1, 0.9, 0.55))
	kind = p.get("kind", "kick")
	_k = float(p.get("scale", 0.92))
	z_index = 9
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.sprite_path("statue"))
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.scale = Vector2(_k, _k)
	_sprite.flip_h = bool(p.get("flip", false))
	add_child(_sprite)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	var t := clampf(_age / _life, 0.0, 1.0)
	if t < 0.18:
		_sprite.frame = 0
	elif t < 0.42:
		_sprite.frame = 1
	elif t < 0.68:
		_sprite.frame = 2
	else:
		_sprite.frame = 3
	var grow := 0.72 + 0.28 * clampf(t / 0.2, 0.0, 1.0)
	_sprite.scale = Vector2(_k * grow, _k * grow)
	var fade := 1.0 if t < 0.72 else clampf((1.0 - t) / 0.28, 0.0, 1.0)
	_sprite.modulate = Color(color.r, color.g, color.b, fade)
