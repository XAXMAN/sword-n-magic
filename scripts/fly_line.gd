extends Node2D
## Летящая линия-разрез (Эсканор): тонкий луч проносится через всю карту
## и ранит всех, кого пересекает.

var game: Node2D
var dir := Vector2.RIGHT
var speed := 1500.0
var travel := 2600.0
var tail := 520.0
var width := 46.0
var dmg := 60.0
var color := Color(1, 0.85, 0.3)
var knock := 80.0
var travelled := 0.0
var _hit := {}


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	global_position = p.get("pos", Vector2.ZERO)
	dir = (p.get("dir", Vector2.RIGHT) as Vector2).normalized()
	speed = p.get("speed", 1500.0)
	travel = p.get("length", 2600.0)
	width = p.get("width", 46.0)
	dmg = p.get("dmg", 60.0)
	color = p.get("color", Color(1, 0.85, 0.3))
	knock = p.get("knock", 80.0)
	tail = p.get("tail", 520.0)
	z_index = 12


func _physics_process(delta: float) -> void:
	if game == null:
		return
	travelled += speed * delta
	var seg_a := travelled - tail
	var seg_b := travelled
	var perp := dir.orthogonal()
	for e in game.enemies:
		if not is_instance_valid(e) or _hit.has(e):
			continue
		var rel: Vector2 = e.global_position - global_position
		var along := rel.dot(dir)
		var side := absf(rel.dot(perp))
		if along > seg_a - e.body_radius and along < seg_b + e.body_radius \
				and side < width * 0.5 + e.body_radius:
			_hit[e] = true
			e.take_hit(dmg, {"knock": knock, "from": global_position + dir * along})
			game.spawn_vfx("hit", {"pos": e.global_position, "color": color, "radius": 54.0,
				"life": 0.25, "angle": dir.angle()})
			game.spawn_vfx("line", {"pos": e.global_position, "angle": dir.angle() + PI * 0.5,
				"length": 110.0, "width": 12.0, "color": color, "life": 0.2})
	if travelled - tail >= travel:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var seg_a := maxf(travelled - tail, 0.0)
	var seg_b := minf(travelled, travel)
	if seg_b <= seg_a:
		return
	var a := dir * seg_a
	var b := dir * seg_b
	var perp := dir.orthogonal()
	draw_line(a, b, Color(color.r, color.g, color.b, 0.30), width)
	draw_line(a, b, Color(color.r, color.g, color.b, 0.85), width * 0.45)
	draw_line(a, b, Color(1, 1, 1, 0.95), maxf(3.0, width * 0.14))
	draw_line(a + perp * width * 0.42, b + perp * width * 0.42,
		Color(color.r, color.g, color.b, 0.14), width * 0.55)
	draw_line(a - perp * width * 0.42, b - perp * width * 0.42,
		Color(color.r, color.g, color.b, 0.14), width * 0.55)
	draw_circle(b, width * 0.36, Color(color.r, color.g, color.b, 0.9))
	draw_circle(b, width * 0.2, Color(1, 1, 1, 0.95))
