extends Node2D
## Призыв (союзник): тени Сон Джин Ву, чёрный муравей Бер, Рыцарь Игрис,
## а также иллюзорный клон Айзена. Ищет ближайшего врага и бьёт его.

var game: Node2D
var kind := "shadow"
var lifetime := 7.0
var dmg_mult := 1.0
var color := Color("#a88aff")
var attack_cd := 0.6
var attack_range := 62.0
var move_speed := 210.0
var base_dmg := 0.0
var _age := 0.0
var _atk_timer := 0.0
var _sprite: Sprite2D
var _shadow: Polygon2D
var _dead := false
var _bob := 0.0


func setup(g: Node2D, p: Dictionary) -> void:
	game = g
	kind = p.get("kind", "shadow")
	global_position = p.get("pos", Vector2.ZERO)
	lifetime = p.get("duration", 7.0)
	dmg_mult = p.get("dmg_mult", 1.0)
	color = p.get("color", Color("#a88aff"))
	var spr := "summon_shadow"
	var sc := 0.66
	attack_cd = 0.55
	attack_range = 66.0
	move_speed = 220.0
	match kind:
		"ber":
			spr = "summon_ber"
			sc = 0.82
			attack_cd = 0.5
			attack_range = 80.0
			move_speed = 250.0
		"igris":
			spr = "summon_igris"
			sc = 0.86
			attack_cd = 0.45
			attack_range = 84.0
			move_speed = 240.0
		"clone":
			spr = p.get("sprite", "aizen")
			sc = 0.72
			attack_cd = 0.5
			move_speed = 215.0
	_sprite = Sprite2D.new()
	_sprite.texture = load(GameData.sprite_path(spr))
	_sprite.hframes = 8 if kind == "clone" else 4
	_sprite.vframes = 1
	_sprite.frame = 4 if kind == "clone" else 0
	_sprite.scale = Vector2(sc, sc)
	_sprite.modulate = Color(1, 1, 1, 0.94) if kind == "clone" else color
	if kind != "clone":
		_sprite.modulate = Color(1, 1, 1, 0.95)
		# подкрашиваем силуэт (кроме спрайтов, уже окрашенных в фиолетовый)
		_sprite.modulate = color.lerp(Color.WHITE, 0.45)
	add_child(_sprite)
	_shadow = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(14):
		var a := TAU * float(i) / 14.0
		pts.append(Vector2(cos(a) * 22.0, sin(a) * 9.0))
	_shadow.polygon = pts
	_shadow.color = Color(0, 0, 0, 0.22)
	_shadow.position = Vector2(0, 30)
	_shadow.z_index = -1
	add_child(_shadow)
	z_index = 3
	game.spawn_vfx("puff", {"pos": global_position, "color": color, "radius": 46.0, "width": 4.0,
		"life": 0.45})


func _physics_process(delta: float) -> void:
	if _dead or game == null:
		return
	_age += delta
	if _age >= lifetime:
		_expire()
		return
	_atk_timer -= delta
	# исчезает мигая в последнюю секунду
	if lifetime - _age < 1.0:
		_sprite.modulate.a = 0.45 + 0.45 * absf(sin(_age * 14.0))
	var target := _find_target()
	if target == null:
		# без цели держимся рядом с игроком
		if is_instance_valid(game.player):
			var to_player: Vector2 = game.player.global_position - global_position
			if to_player.length() > 90.0:
				global_position += to_player.normalized() * move_speed * 0.8 * delta
		return
	var to: Vector2 = target.global_position - global_position
	var dist := to.length()
	_sprite.flip_h = to.x < 0.0
	if kind != "clone":
		_sprite.frame = int(_age * 9.0) % 4
	_bob += delta * 6.0
	_sprite.position.y = sin(_bob) * 2.0
	if dist > attack_range:
		global_position += to.normalized() * move_speed * delta
	else:
		global_position += to.normalized() * move_speed * 0.35 * delta
	if dist <= attack_range + 12.0 and _atk_timer <= 0.0:
		_atk_timer = attack_cd
		var dmg := base_dmg * dmg_mult * float(game.player.total_dmg_mult())
		target.take_hit(dmg, {"knock": 40.0, "from": global_position})
		game.spawn_vfx("slash", {"pos": global_position, "angle": to.angle(), "arc": 1.3,
			"radius": attack_range * 0.9, "color": color, "width": 5.0, "life": 0.18})
		AudioManager.play_sfx("sfx_slash", -14.0, 1.3)


func _find_target() -> Node2D:
	var best: Node2D = null
	var bd := 700.0
	for e in game.enemies:
		if not is_instance_valid(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	return best


func _expire() -> void:
	_dead = true
	game.spawn_vfx("puff", {"pos": global_position, "color": color, "radius": 46.0, "width": 4.0,
		"life": 0.4})
	game.on_summon_expired(self)
	queue_free()
