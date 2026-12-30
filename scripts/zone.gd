extends Node2D
## Зона воздействия: круг или прямоугольник, который периодически ранит врагов.
## Умеет: следовать за игроком, притягивать, замедлять, замораживать, оглушать,
## а также рисовать красивое пульсирующее поле.

var game: Node2D
var _shape := "circle"
var _radius := 80.0
var _size := Vector2(160, 60)
var _duration := 1.0
var _tick := 0.4
var _dmg := 10.0
var _slow := 0.0
var _slow_time := 1.2
var _freeze := 0.0
var _stun := 0.0
var _knock := 0.0
var _pull := 0.0
var _follow := false
var _ring := false
var _color := Color(0.6, 0.8, 1.0, 0.4)
var _age := 0.0
var _tick_timer := 0.0
var _auto_slash := false
var _slash_timer := 0.0
var _rot := 0.0
var _enemy_owned := false
var _move := Vector2.ZERO
var _telegraph := false


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	global_position = p.get("pos", Vector2.ZERO)
	_shape = p.get("shape", "circle")
	_radius = p.get("radius", 80.0)
	_size = p.get("size", Vector2(160, 60))
	_duration = p.get("duration", 1.0)
	_tick = p.get("tick", 0.4)
	_dmg = p.get("dmg", 10.0)
	_slow = p.get("slow", 0.0)
	_slow_time = p.get("slow_time", 1.2)
	_freeze = p.get("freeze", 0.0)
	_stun = p.get("stun", 0.0)
	_knock = p.get("knock", 0.0)
	_pull = p.get("pull", 0.0)
	_follow = p.get("follow", false)
	_ring = p.get("ring", false)
	_auto_slash = p.get("auto_slash", false)
	_enemy_owned = p.get("enemy", false)
	_telegraph = p.get("telegraph", false)
	_color = p.get("color", Color(0.6, 0.8, 1.0, 0.4))
	_move = p.get("move", Vector2.ZERO)
	rotation = p.get("angle", 0.0)
	z_index = 4
	_tick_timer = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	_rot += delta * 1.6
	if _move != Vector2.ZERO and not _follow:
		global_position += _move * delta
	if _follow and is_instance_valid(game.player):
		global_position = game.player.global_position
	_tick_timer -= delta
	if _tick_timer <= 0.0 and not _telegraph:
		_tick_timer = _tick
		_damage_inside()
	if _auto_slash:
		_slash_timer -= delta
		if _slash_timer <= 0.0:
			_slash_timer = 0.35
			_auto_slash_target()
	queue_redraw()


func _inside(pos: Vector2) -> bool:
	if _shape == "circle":
		return global_position.distance_to(pos) <= _radius
	var d: Vector2 = (pos - global_position).rotated(-global_rotation)
	return absf(d.x) <= _size.x * 0.5 and absf(d.y) <= _size.y * 0.5


func _damage_inside() -> void:
	for e in game.enemies:
		if not is_instance_valid(e) or not _inside(e.global_position):
			continue
		e.take_hit(_dmg, {"knock": _knock, "from": global_position, "slow": _slow,
			"slow_time": _slow_time, "stun": _stun, "freeze": _freeze})
		if _pull > 0.0 or _pull < 0.0:
			var d: Vector2 = global_position - e.global_position
			if d.length() > 4.0:
				e.pull_by(d.normalized() * (_pull / 6.0))


func _auto_slash_target() -> void:
	var target: Node2D = null
	var bd := _radius
	for e in game.enemies:
		if not is_instance_valid(e):
			continue
		var d := global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			target = e
	if target != null:
		target.take_hit(_dmg, {"knock": 0.0})
		game.spawn_vfx("slash", {"pos": global_position, "angle": (target.global_position - global_position).angle(),
			"arc": 0.5, "radius": bd, "color": _color, "width": 5.0, "life": 0.2})


func _draw() -> void:
	if _telegraph:
		_draw_telegraph()
		return
	var life := clampf(1.0 - _age / _duration, 0.0, 1.0)
	var pulse := 0.86 + 0.14 * sin(_age * 9.0)
	var a := _color.a * life
	var c := Color(_color.r, _color.g, _color.b, a)
	if _shape == "circle":
		if _ring:
			draw_circle(Vector2.ZERO, _radius, Color(_color.r, _color.g, _color.b, a * 0.12))
			draw_arc(Vector2.ZERO, _radius * pulse, 0.0, TAU, 60, c, 6.0)
			draw_arc(Vector2.ZERO, _radius * 0.7 * pulse, 0.0, TAU, 48,
				Color(c.r, c.g, c.b, a * 0.7), 3.0)
			for i in range(8):
				var ang := _rot + TAU * float(i) / 8.0
				var p0 := Vector2.RIGHT.rotated(ang) * _radius * 0.3
				var p1 := Vector2.RIGHT.rotated(ang) * _radius * 0.95
				draw_line(p0, p1, Color(c.r, c.g, c.b, a * 0.35), 2.0)
		else:
			draw_circle(Vector2.ZERO, _radius, Color(_color.r, _color.g, _color.b, a * 0.45))
			draw_arc(Vector2.ZERO, _radius * pulse, 0.0, TAU, 60, c, 5.0)
			draw_arc(Vector2.ZERO, _radius * 0.6, _rot, _rot + PI * 1.4, 32,
				Color(1, 1, 1, a * 0.55), 3.0)
			draw_arc(Vector2.ZERO, _radius * 0.35, -_rot, -_rot + PI * 1.2, 24,
				Color(1, 1, 1, a * 0.4), 2.0)
	else:
		var rect := Rect2(-_size * 0.5, _size)
		draw_rect(rect, Color(_color.r, _color.g, _color.b, a * 0.42))
		draw_rect(rect, c, false, 4.0)
		for i in range(5):
			var x := -_size.x * 0.5 + fmod(_age * 90.0 + i * _size.x / 5.0, _size.x)
			draw_line(Vector2(x, -_size.y * 0.45), Vector2(x, _size.y * 0.45),
				Color(1, 1, 1, a * 0.35), 3.0)


## Красная зона-телеграф атаки босса: контур + растущая заливка + «бегущие» полосы.
func _draw_telegraph() -> void:
	var prog := clampf(_age / maxf(_duration, 0.01), 0.0, 1.0)
	var pulse := 0.65 + 0.35 * sin(_age * 26.0)
	var r := _color.r
	var g := _color.g
	var b := _color.b
	var a_edge := 0.85 * (0.55 + 0.45 * pulse)
	var a_fill := 0.20 + 0.35 * prog
	if _shape == "circle":
		draw_circle(Vector2.ZERO, _radius, Color(r, g, b, a_fill * 0.75))
		draw_circle(Vector2.ZERO, _radius * prog, Color(r + 0.1, g, b, a_fill))
		draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 56, Color(r, g, b, a_edge), 5.0)
		draw_arc(Vector2.ZERO, _radius * 0.55, -_rot, -_rot + PI * 1.2, 28, Color(1, 0.85, 0.8, a_edge * 0.7), 3.0)
		draw_arc(Vector2.ZERO, _radius * 0.9, _rot, _rot + PI * 1.1, 32, Color(1, 0.85, 0.8, a_edge * 0.6), 2.0)
	else:
		var rect := Rect2(-_size * 0.5, _size)
		draw_rect(rect, Color(r, g, b, a_fill * 0.7))
		draw_rect(Rect2(-_size.x * 0.5 * prog, -_size.y * 0.5, _size.x * prog, _size.y),
			Color(r + 0.1, g, b, a_fill * 0.9))
		draw_rect(rect, Color(r, g, b, a_edge), false, 5.0)
		var n := 7
		for i in range(n):
			var x := -_size.x * 0.5 + fmod(_age * 420.0 + i * _size.x / float(n), _size.x)
			draw_line(Vector2(x, -_size.y * 0.46), Vector2(x, _size.y * 0.46),
				Color(1, 0.9, 0.85, a_edge * 0.5), 3.0)
