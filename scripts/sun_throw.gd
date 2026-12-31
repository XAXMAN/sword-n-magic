extends Node2D
## «Бросок солнца» Эсканора: над головой героя вспыхивает солнце (растёт и парит),
## затем Эсканор хватает его и швыряет в сторону прицела по дуге.
## При попадании во врага или падении солнце взрывается по области.

var game: Node2D
var player: Node2D
var dmg := 85.0
var radius := 150.0
var range_dist := 420.0
var spawn_time := 0.35
var flight_time := 0.8
var arc_h := 110.0
var knock := 90.0
var color := Color(1, 0.82, 0.29)
var sfx := "sfx_fireball"

var _phase := "spawn"        # spawn -> fly -> (взрыв)
var _t := 0.0
var _spin := 0.0
var _dead := false
var _scale := 1.3
var _hand_offset := Vector2(0, -78)
var _start := Vector2.ZERO
var _target := Vector2.ZERO
var _dir := Vector2.RIGHT
var _emit_t := 0.0
var _sprite: Sprite2D
var _glow: Sprite2D


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	player = p.get("player", null)
	dmg = float(p.get("dmg", 85.0))
	radius = float(p.get("radius", 150.0))
	range_dist = float(p.get("range", 420.0))
	spawn_time = maxf(0.12, float(p.get("spawn_time", 0.35)))
	flight_time = maxf(0.2, float(p.get("flight_time", 0.8)))
	arc_h = float(p.get("arc", 110.0))
	knock = float(p.get("knock", 90.0))
	color = p.get("color", color)
	sfx = String(p.get("sfx", sfx))
	_scale = float(p.get("scale", 1.3))
	z_index = 14
	var tex: Texture2D = null
	var tex_name := String(p.get("sprite", "sun"))
	if ResourceLoader.exists(GameData.fx_path(tex_name)):
		tex = load(GameData.fx_path(tex_name))
	if tex != null:
		_sprite = Sprite2D.new()
		_sprite.texture = tex
		_sprite.scale = Vector2(0.2, 0.2)
		add_child(_sprite)
		# аддитивное свечение поверх солнца
		_glow = Sprite2D.new()
		_glow.texture = tex
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = mat
		_glow.scale = Vector2(0.3, 0.3)
		add_child(_glow)
	if is_instance_valid(player):
		global_position = player.global_position + _hand_offset
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dead or game == null or game.over:
		return
	_t += delta
	_spin += delta * (2.4 if _phase == "spawn" else 9.0)
	_animate()
	match _phase:
		"spawn":
			_hold_above_head(delta)
			if _t >= spawn_time:
				_throw()
		"fly":
			_fly(delta)
	queue_redraw()


## Солнце висит над головой героя, пока он «берёт» его в руки.
func _hold_above_head(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var want: Vector2 = player.global_position + _hand_offset
	global_position = global_position.lerp(want, clampf(delta * 18.0, 0.0, 1.0))


## Бросок: задаём цель по направлению прицела и время полёта.
func _throw() -> void:
	_phase = "fly"
	_t = 0.0
	_start = global_position
	if is_instance_valid(player) and player.has_method("aim_dir"):
		var aim: Vector2 = player.aim_dir()
		if aim.length() > 0.01:
			_dir = aim.normalized()
	_target = _start + _dir * range_dist
	_target.x = clampf(_target.x, 70.0, GameData.ARENA_SIZE - 70.0)
	_target.y = clampf(_target.y, 70.0, GameData.ARENA_SIZE - 70.0)
	AudioManager.play_sfx(sfx, -3.0, 0.95)
	if is_instance_valid(player):
		game.spawn_vfx("puff", {"pos": _start, "color": color, "radius": 54.0, "width": 5.0, "life": 0.3})
		game.spawn_vfx("ring", {"pos": _start, "color": color, "radius": 70.0, "width": 6.0, "life": 0.28})


## Полёт по параболе: подлёт к цели, искры-угли, взрыв при попадании.
func _fly(delta: float) -> void:
	var t := clampf(_t / flight_time, 0.0, 1.0)
	global_position = _start.lerp(_target, t) + Vector2(0.0, -arc_h * sin(PI * t))
	_emit_t -= delta
	if _emit_t <= 0.0:
		_emit_t = 0.05
		game.spawn_vfx("puff", {"pos": global_position, "color": Color(1.0, 0.65, 0.25, 0.9),
			"radius": 18.0, "width": 3.0, "life": 0.22})
	for e in game.enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		if global_position.distance_to(e.global_position) <= radius * 0.28 + e.body_radius:
			_explode()
			return
	if t >= 1.0:
		_explode()


func _explode() -> void:
	if _dead:
		return
	_dead = true
	var pos := global_position
	game.spawn_vfx("burst", {"pos": pos, "color": color, "radius": radius, "width": 14.0, "life": 0.55})
	game.spawn_vfx("ring", {"pos": pos, "color": Color(1.0, 0.92, 0.6, 0.95), "radius": radius * 1.12,
		"width": 10.0, "life": 0.5})
	game.spawn_vfx("burst", {"pos": pos, "color": Color(1.0, 0.55, 0.2, 0.9), "radius": radius * 0.55,
		"width": 9.0, "life": 0.45})
	AudioManager.play_sfx("sfx_explosion", -2.0, 0.85)
	game.shake(10.0, 0.32)
	game.splash(pos, radius, dmg, null, {"knock": knock, "from": pos, "stun": 0.25})
	queue_free()


func _animate() -> void:
	var k := 1.0
	if _phase == "spawn":
		var s := clampf(_t / spawn_time, 0.0, 1.0)
		k = 0.25 + 0.75 * (1.0 - pow(1.0 - s, 3.0))
	else:
		k = 1.0 + 0.06 * sin(_t * 22.0)
	if _sprite != null:
		_sprite.scale = Vector2(_scale * k, _scale * k)
		_sprite.rotation = _spin
	if _glow != null:
		_glow.scale = Vector2(_scale * k * 1.75, _scale * k * 1.75)
		_glow.rotation = -_spin * 0.6
		_glow.modulate = Color(1.0, 0.85, 0.5, 0.45 + 0.18 * sin(_t * 18.0))


func _draw() -> void:
	# пульсирующий ореол и лучи вокруг солнца
	var pulse := 0.85 + 0.15 * sin(_t * 16.0)
	var halo_a := 0.20 if _phase == "spawn" else 0.30
	draw_circle(Vector2.ZERO, radius * 0.30 * pulse, Color(color.r, color.g, color.b, halo_a))
	for i in range(12):
		var ang := _spin * 0.5 + TAU * float(i) / 12.0
		var r0 := radius * 0.14
		var r1 := radius * (0.26 + 0.06 * sin(_t * 12.0 + float(i)))
		draw_line(Vector2.RIGHT.rotated(ang) * r0, Vector2.RIGHT.rotated(ang) * r1,
			Color(1.0, 0.86, 0.45, 0.55), 4.0)
