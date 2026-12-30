extends Node2D
## Vfx — одноразовый визуальный эффект: дуга удара, луч, кольцо, взрыв,
## вспышка телепорта, шлейф рывка (afterimage) и всплывающий текст.
## Рисуется кодом через _draw(), поэтому не требует ассетов и всегда чёткий.

var kind := "ring"
var color := Color(1, 1, 1)
var angle := 0.0
var arc := 1.4
var radius := 60.0
var width := 8.0
var length := 200.0
var life := 0.4
var big := false
var text := ""
var font_size := 26
var hold := false
var depth := 60.0
var _age := 0.0
var _tex: Texture2D = null
var _tex_scale := 1.0
var _flip := false


func setup(p_kind: String, p: Dictionary) -> void:
	kind = p_kind
	global_position = p.get("pos", Vector2.ZERO)
	color = p.get("color", Color(1, 1, 1))
	angle = p.get("angle", 0.0)
	arc = p.get("arc", 1.4)
	radius = p.get("radius", 60.0)
	width = p.get("width", 8.0)
	length = p.get("length", 200.0)
	life = p.get("life", 0.4)
	big = p.get("big", false)
	text = p.get("text", "")
	font_size = p.get("font_size", 26)
	hold = p.get("hold", false)
	depth = p.get("depth", 60.0)
	_tex_scale = p.get("scale", 1.0)
	_flip = p.get("flip", false)
	if p.has("tex"):
		_tex = p["tex"]
	match kind:
		"slash":
			z_index = 12
		"beam":
			z_index = 11
		"line":
			z_index = 13
		"cleave_plane":
			z_index = 3
		"sprite":
			z_index = 12
		"drop":
			z_index = 20
		"punch":
			z_index = 13
		"ring", "burst":
			z_index = 6
		"charge":
			z_index = 9
		"flash":
			z_index = 14
		"afterimage":
			z_index = 1
		"text":
			z_index = 40
		_:
			z_index = 8
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / maxf(life, 0.001), 0.0, 1.0)
	var a := 1.0 - t
	var c := Color(color.r, color.g, color.b, color.a * a)
	match kind:
		"slash":
			# размашистая светящаяся дуга: широкая тусклая + узкая яркая
			var sweep_from := angle - arc * 0.5
			var sweep_to := angle + arc * 0.5
			var r := radius * (0.82 + 0.18 * t)
			draw_arc(Vector2.ZERO, r, sweep_from, sweep_to, 28,
				Color(c.r, c.g, c.b, 0.30 * a), width * (2.4 if big else 1.8))
			draw_arc(Vector2.ZERO, r, sweep_from, sweep_to, 28, c, width)
			draw_arc(Vector2.ZERO, r * 0.78, sweep_from, sweep_to, 28,
				Color(1, 1, 1, 0.55 * a), width * 0.45)
			# блик на конце дуги
			var tip := Vector2.RIGHT.rotated(sweep_to) * r
			draw_circle(tip, width * 0.8, Color(1, 1, 1, 0.7 * a))
		"beam":
			var dir := Vector2.RIGHT.rotated(angle)
			var half := width * 0.5
			var tip_x := length
			var pts := PackedVector2Array([
				-dir * 10 + dir.orthogonal() * half * 0.5,
				dir * tip_x + dir.orthogonal() * half,
				dir * tip_x - dir.orthogonal() * half,
				-dir * 10 - dir.orthogonal() * half * 0.5,
			])
			draw_colored_polygon(pts, Color(c.r, c.g, c.b, 0.55 * a))
			var inner := PackedVector2Array([
				-dir * 10 + dir.orthogonal() * half * 0.2,
				dir * tip_x + dir.orthogonal() * half * 0.45,
				dir * tip_x - dir.orthogonal() * half * 0.45,
				-dir * 10 - dir.orthogonal() * half * 0.2,
			])
			draw_colored_polygon(inner, Color(1, 1, 1, 0.55 * a))
			draw_line(Vector2.ZERO, dir * tip_x, Color(1, 1, 1, 0.8 * a), maxf(2.0, width * 0.12))
		"ring":
			var r2 := radius * (0.35 + 0.65 * t)
			draw_arc(Vector2.ZERO, r2, 0, TAU, 40, c, width * (1.0 - t * 0.4))
			draw_arc(Vector2.ZERO, r2 * 0.7, 0, TAU, 32, Color(c.r, c.g, c.b, 0.5 * a), width * 0.5)
		"burst":
			var r3 := radius * (0.2 + 0.8 * t)
			draw_circle(Vector2.ZERO, r3, Color(c.r, c.g, c.b, 0.32 * a))
			draw_arc(Vector2.ZERO, r3, 0, TAU, 40, Color(1, 1, 1, 0.75 * a), width * (1.0 - t * 0.5))
			for i in range(8):
				var ang := TAU * float(i) / 8.0 + angle
				var p0 := Vector2.RIGHT.rotated(ang) * r3 * 0.85
				var p1 := Vector2.RIGHT.rotated(ang) * r3 * 1.15
				draw_line(p0, p1, Color(c.r, c.g, c.b, 0.6 * a), width * 0.6)
		"puff":
			for i in range(3):
				var rr := radius * (0.3 + 0.22 * i) * (0.5 + 0.5 * t)
				draw_arc(Vector2.ZERO, rr, 0, TAU, 24, Color(c.r, c.g, c.b, 0.5 * a), width * 0.6)
			draw_circle(Vector2.ZERO, radius * 0.35 * (1.0 - t), Color(1, 1, 1, 0.6 * a))
		"hit":
			var r4 := radius * (0.5 + 0.5 * t)
			draw_circle(Vector2.ZERO, r4 * 0.5, Color(1, 1, 1, 0.7 * a))
			for i in range(4):
				var ang2 := angle + PI * 0.5 * float(i)
				draw_line(Vector2.RIGHT.rotated(ang2) * r4 * 0.4,
					Vector2.RIGHT.rotated(ang2) * r4 * 1.2, c, 3.0)
		"charge":
			# подготовка способности: стягивающиеся кольца, лучи и пульсирующая аура
			var k_in := t  # 0 -> 1 накопление
			var pulse := 0.75 + 0.25 * sin(_age * 34.0)
			var rr2 := radius * (1.0 - 0.72 * k_in)
			draw_circle(Vector2.ZERO, radius * 0.42 * pulse, Color(c.r, c.g, c.b, 0.10))
			draw_arc(Vector2.ZERO, rr2, 0, TAU, 40, Color(c.r, c.g, c.b, 0.75), 4.0 * pulse)
			draw_arc(Vector2.ZERO, rr2 * 1.45, 0, TAU, 40, Color(c.r, c.g, c.b, 0.35), 2.0)
			# лучи-линии, бегущие к центру
			for i in range(10):
				var a_ray := angle + TAU * float(i) / 10.0 + _age * 2.2
				var d0 := radius * (1.25 - 0.85 * k_in)
				var d1 := d0 + radius * 0.30
				draw_line(Vector2.RIGHT.rotated(a_ray) * d0, Vector2.RIGHT.rotated(a_ray) * d1,
					Color(1, 1, 1, 0.55 * pulse), 3.0)
			# искры вверх
			for i in range(6):
				var ph := fmod(_age * 1.8 + float(i) / 6.0, 1.0)
				var sp := Vector2(cos(float(i) * 1.7 + angle) * radius * 0.35,
					sin(float(i) * 1.7) * radius * 0.2 - ph * radius * 0.95)
				draw_circle(sp, 3.0 * (1.0 - ph), Color(1, 1, 1, 0.85 * (1.0 - ph) * a))
			draw_circle(Vector2.ZERO, radius * 0.10 * pulse, Color(1, 1, 1, 0.6))
		"flash":
			# короткая вспышка выброса способности
			var fr := radius * (0.5 + 0.9 * t)
			draw_circle(Vector2.ZERO, fr * 0.55, Color(1, 1, 1, 0.55 * a))
			draw_circle(Vector2.ZERO, fr * 0.9, Color(c.r, c.g, c.b, 0.22 * a))
			var dir2 := Vector2.RIGHT.rotated(angle)
			var perp := dir2.orthogonal()
			draw_colored_polygon(PackedVector2Array([dir2 * fr * 1.5, perp * fr * 0.28,
				-perp * fr * 0.28]), Color(1, 1, 1, 0.7 * a))
			draw_colored_polygon(PackedVector2Array([-dir2 * fr * 0.6, perp * fr * 0.18,
				-perp * fr * 0.18]), Color(1, 1, 1, 0.35 * a))
			for i in range(6):
				var a_f := angle + TAU * float(i) / 6.0
				draw_line(Vector2.RIGHT.rotated(a_f) * fr * 0.6, Vector2.RIGHT.rotated(a_f) * fr * 1.3,
					Color(c.r, c.g, c.b, 0.75 * a), 4.0)
		"line":
			# тонкий прямой разрез-линия (Сукуна, Эсканор): растёт и гаснет
			var ldir := Vector2.RIGHT.rotated(angle)
			var grow := clampf(t / 0.35, 0.0, 1.0)
			var ln := length * (0.2 + 0.8 * grow)
			var a_pt := -ldir * ln * 0.08
			var b_pt := ldir * ln
			draw_line(a_pt, b_pt, Color(c.r, c.g, c.b, 0.30 * a), width * 2.4)
			draw_line(a_pt, b_pt, Color(c.r, c.g, c.b, 0.9 * a), width)
			draw_line(a_pt, b_pt, Color(1, 1, 1, 0.95 * a), maxf(2.0, width * 0.34))
			draw_circle(b_pt, width * 0.7, Color(1, 1, 1, 0.85 * a))
		"cleave_plane":
			# горизонтальный разрез в плоскости земли: сплющенный веер + тонкая линия
			var squash := clampf(depth / maxf(length, 1.0), 0.16, 0.6)
			draw_set_transform(Vector2.ZERO, angle, Vector2(1.0, squash))
			var rr := length * (0.35 + 0.65 * t)
			var half := arc if arc > 0.05 else 0.55
			draw_arc(Vector2.ZERO, rr, -half, half, 26, Color(c.r, c.g, c.b, 0.24 * a), 9.0)
			draw_arc(Vector2.ZERO, rr * 0.82, -half, half, 26, Color(1, 1, 1, 0.5 * a), 3.0)
			draw_line(Vector2.ZERO, Vector2(rr, 0), Color(c.r, c.g, c.b, 0.30 * a), 12.0)
			draw_line(Vector2.ZERO, Vector2(rr, 0), Color(1, 1, 1, 0.95 * a), 4.0)
			for i in range(7):
				var u := -half + 2.0 * half * float(i) / 6.0
				draw_line(Vector2(cos(u), sin(u)) * rr * 0.32, Vector2(cos(u), sin(u)) * rr,
					Color(c.r, c.g, c.b, 0.32 * a), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 1))
		"sprite":
			if _tex != null:
				var sz2 := _tex.get_size() * _tex_scale
				var spr_a := c.a * 0.96
				if hold:
					# держим спрайт полностью видимым и растворяем в самом конце
					spr_a = (color.a * 0.96) if t < 0.86 else clampf((1.0 - t) / 0.14, 0.0, 1.0) * color.a
				draw_set_transform(Vector2.ZERO, angle, Vector2(1, 1) if not _flip else Vector2(1, -1))
				draw_texture_rect(_tex, Rect2(-sz2 * 0.5, sz2), false, Color(c.r, c.g, c.b, spr_a))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 1))
		"drop":
			# спрайт падает сверху (асфальтоукладчик Дио)
			if _tex != null:
				var sz3 := _tex.get_size() * _tex_scale
				var fall := 1.0 - clampf(t / 0.82, 0.0, 1.0)
				draw_set_transform(Vector2(0.0, -width * fall * fall), angle * fall, Vector2(1, 1))
				draw_texture_rect(_tex, Rect2(-sz3 * 0.5, sz3), false, Color(1, 1, 1, 1))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 1))
		"punch":
			var rp := radius * (0.6 + 0.4 * t)
			draw_circle(Vector2.ZERO, rp * 0.42, Color(1, 1, 1, 0.85 * a))
			for i in range(6):
				var ang3 := angle + TAU * float(i) / 6.0
				draw_line(Vector2.RIGHT.rotated(ang3) * rp * 0.3, Vector2.RIGHT.rotated(ang3) * rp * 1.15,
					Color(c.r, c.g, c.b, 0.9 * a), 5.0)
		"afterimage":
			if _tex != null:
				var sz := _tex.get_size() * _tex_scale
				var rect := Rect2(-sz * 0.5, sz)
				if _flip:
					draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
					rect = Rect2(Vector2(-sz.x * 0.5, -sz.y * 0.5), sz)
				draw_texture_rect(_tex, rect, false, Color(color.r, color.g, color.b, color.a * a * 0.75))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 1))
		"text":
			var font := ThemeDB.fallback_font
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
			var y_off := -40.0 * t
			draw_string_outline(font, Vector2(-w * 0.5, y_off), text, HORIZONTAL_ALIGNMENT_CENTER, -1,
				font_size, 6, Color(0, 0, 0, a * 0.85))
			draw_string(font, Vector2(-w * 0.5, y_off), text, HORIZONTAL_ALIGNMENT_CENTER, -1,
				font_size, Color(c.r, c.g, c.b, a))
		_:
			draw_circle(Vector2.ZERO, radius * t, c)
