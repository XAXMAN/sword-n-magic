extends Node2D
## Оркестратор забега: арена, камера, спавн врагов и босса, визуальные эффекты,
## применение всех способностей, опыт/уровни, музыка, финал.

const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const ProjScript := preload("res://scripts/projectile.gd")
const ZoneScript := preload("res://scripts/zone.gd")
const GemScript := preload("res://scripts/xp_gem.gd")
const VfxScript := preload("res://scripts/fx.gd")
const HudScript := preload("res://scripts/hud.gd")
const LevelUpScript := preload("res://scripts/level_up_ui.gd")
const SummonScript := preload("res://scripts/summon.gd")
const StandScript := preload("res://scripts/stand.gd")
const FlyLineScript := preload("res://scripts/fly_line.gd")
const StatueScript := preload("res://scripts/statue.gd")
const SunScript := preload("res://scripts/sun_throw.gd")
const PauseMenuScript := preload("res://scripts/pause_menu.gd")
const TouchScript := preload("res://scripts/touch_controls.gd")

var player: Node2D
var enemies: Array = []
var summons: Array = []
var loc_id := "forest"
var loc: Dictionary
var time := 0.0
var kills := 0
var over := false
var result := ""          # "" | "win" | "lose" (для тестов баланса)
var _last_choices: Array = []
var stat_levels := {}
var boss: Node2D = null
var boss_spawned := false
var water_time := 0.0
var water_dps := 0.0
## «Остановка времени» Дио: враги и их снаряды заморожены.
var time_stop_time := 0.0
## «Доппио»: враги не атакуют.
var no_attack_time := 0.0
## «Замедление времени» Диаволо: враги двигаются медленнее.
var enemy_slow_time := 0.0
var enemy_slow_factor := 0.5
var stand_node: Node2D = null
var _pending_knives: Array = []
var _stop_overlay: ColorRect
## Пауза забега (Esc / кнопка на экране).
var paused_by_user := false
## «Космическая локация» Диаволо: пол-космос + маленькая платформа под героем.
var _cosmic_alpha := 0.0
var _cosmic_ground: Sprite2D
var _cosmic_platform: Sprite2D
var _props: Array = []
var _pause_menu: CanvasLayer
var _touch: CanvasLayer

var _pending_levels := 0
var _choosing := false
var _spawn_timer := 2.2
var _meteor_t := 4.0
var _queue: Array = []
var _water_tick := 0.0
var _shake_t := 0.0
var _shake_mag := 0.0
var _shake_seed := 0.0

var _world: Node2D
var _enemies_root: Node2D
var _gems_root: Node2D
var _fx_root: Node2D
var _summons_root: Node2D
var _camera: Camera2D
var _hud: CanvasLayer
var _levelup: CanvasLayer
var _end_layer: CanvasLayer
var _vignette: CanvasLayer
var _water_overlay: ColorRect


func _ready() -> void:
	randomize()
	loc_id = GameData.selected_location if GameData.selected_location != "" else GameData.random_location()
	loc = GameData.locations[loc_id]
	_build_arena()

	_enemies_root = Node2D.new()
	add_child(_enemies_root)
	_gems_root = Node2D.new()
	add_child(_gems_root)
	_summons_root = Node2D.new()
	add_child(_summons_root)
	_fx_root = Node2D.new()
	add_child(_fx_root)

	player = Node2D.new()
	player.set_script(PlayerScript)
	player.setup(self, GameData.selected_class)
	player.position = Vector2.ONE * GameData.ARENA_SIZE * 0.5
	if loc.get("world_tree", false):
		player.position += Vector2(0, 440)
	add_child(player)
	player.hp_changed.connect(_hud_hp)
	player.xp_changed.connect(_hud_xp)
	player.leveled_up.connect(_on_leveled_up)
	player.died.connect(_on_died)

	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.75, 1.75)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 9.0
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(GameData.ARENA_SIZE)
	_camera.limit_bottom = int(GameData.ARENA_SIZE)
	player.add_child(_camera)
	_camera.make_current()

	_vignette = _build_vignette()
	_build_cosmic()

	_hud = CanvasLayer.new()
	_hud.set_script(HudScript)
	add_child(_hud)
	_hud.setup(player, self)
	_hud.set_info("%s · %s" % [loc.name, GameData.characters[GameData.selected_class].name])
	_hud.set_hp(player.hp, player.max_hp)
	_hud.set_xp(player.xp, player.xp_needed, player.level)
	_hud.set_kills(0)

	_levelup = CanvasLayer.new()
	_levelup.set_script(LevelUpScript)
	add_child(_levelup)
	_levelup.chosen.connect(_apply_upgrade)

	AudioManager.play_music(loc.music)
	say(player.global_position, loc.name, Color(1, 0.95, 0.7))

	# --- пауза (Esc / кнопка на экране телефона)
	_pause_menu = CanvasLayer.new()
	_pause_menu.set_script(PauseMenuScript)
	add_child(_pause_menu)
	_pause_menu.resume_pressed.connect(func() -> void: _set_paused(false))
	_pause_menu.restart_pressed.connect(_restart)
	_pause_menu.menu_pressed.connect(_to_menu)
	# --- тач-управление (только на устройствах с сенсорным экраном)
	if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile"):
		_touch = CanvasLayer.new()
		_touch.set_script(TouchScript)
		add_child(_touch)
		_touch.setup(self, player)



# ------------------------------------------------------------- арена
func _build_arena() -> void:
	_world = Node2D.new()
	add_child(_world)

	var ground := Sprite2D.new()
	ground.texture = _make_ground_texture(loc.ground, loc.ground2)
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.centered = false
	ground.position = Vector2.ZERO
	ground.region_enabled = true
	ground.region_rect = Rect2(0, 0, GameData.ARENA_SIZE / 4.0, GameData.ARENA_SIZE / 4.0)
	ground.scale = Vector2(4, 4)
	ground.z_index = -20
	_world.add_child(ground)

	var center := Vector2.ONE * GameData.ARENA_SIZE * 0.5
	if loc.poster_mode:
		_build_poster_room(center)
	else:
		_build_props(center)
	if loc.world_tree:
		_build_world_tree(center)


func _make_ground_texture(base: Color, accent: Color) -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(loc_id)) % 99991
	# крупные мягкие пятна (мох, снег, пыль)
	for i in range(52):
		var cx := rng.randi_range(0, size - 1)
		var cy := rng.randi_range(0, size - 1)
		var r := rng.randi_range(14, 40)
		var c: Color = base.lerp(accent, rng.randf_range(0.35, 1.0))
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var d2 := float(x * x + y * y) / float(r * r)
				if d2 > 1.0:
					continue
				var px := (cx + x + size) % size
				var py := (cy + y + size) % size
				img.set_pixel(px, py, img.get_pixel(px, py).lerp(c, (1.0 - d2) * 0.42))
	# средняя крошка (мягкие пятнышки мха/пыли) — низкий контраст, чтобы не было «сетки»
	for i in range(900):
		var x2 := rng.randi_range(0, size - 1)
		var y2 := rng.randi_range(0, size - 1)
		var c2: Color = base.lerp(accent, rng.randf()).lerp(Color(1, 1, 1), rng.randf_range(0.0, 0.08))
		img.set_pixel(x2, y2, img.get_pixel(x2, y2).lerp(c2, rng.randf_range(0.16, 0.30)))
	# редкие мелкие штрихи (травинки/камушки)
	for i in range(260):
		var x3 := rng.randi_range(0, size - 2)
		var y3 := rng.randi_range(0, size - 1)
		var c3: Color = base.lerp(accent, rng.randf()).lerp(Color(1, 1, 1), 0.05)
		img.set_pixel(x3, y3, img.get_pixel(x3, y3).lerp(c3, 0.30))
		img.set_pixel(x3 + 1, y3, img.get_pixel(x3 + 1, y3).lerp(c3, 0.18))
	return ImageTexture.create_from_image(img)


func _add_prop(prop_name: String, pos: Vector2, sc: float, alpha: float, rot := 0.0,
		tint := Color(1, 1, 1)) -> Sprite2D:
	var path := GameData.prop_path(prop_name)
	if not ResourceLoader.exists(path):
		return null
	var s := Sprite2D.new()
	s.texture = load(path)
	s.position = pos
	s.scale = Vector2(sc, sc)
	s.rotation = rot
	s.modulate = Color(tint.r, tint.g, tint.b, alpha)
	s.set_meta("base_alpha", alpha)
	s.z_index = -6
	_world.add_child(s)
	_props.append(s)
	return s


func _build_props(center: Vector2) -> void:
	var props: Array = loc.props
	var count := int(loc.prop_count)
	for i in range(count):
		var pos := Vector2(randf_range(70.0, GameData.ARENA_SIZE - 70.0),
			randf_range(70.0, GameData.ARENA_SIZE - 70.0))
		if pos.distance_to(center) < 170.0:
			continue
		var pname: String = props[randi() % props.size()]
		var sc := randf_range(0.85, 1.35)
		if pname == "boulder" or pname == "rock_big":
			sc = randf_range(0.72, 1.0)
		elif pname == "snow_patch" or pname == "rock_snow":
			sc = randf_range(0.65, 0.95)
		elif pname == "dead_tree" or pname == "ice_crystal":
			sc = randf_range(0.8, 1.1)
		_add_prop(pname, pos, sc, randf_range(0.82, 1.0), randf_range(-0.2, 0.2))


func _build_poster_room(center: Vector2) -> void:
	# стены плотно заклеены постерами с аниме-тянками и играми
	var girls := ["poster_girl_1", "poster_girl_2", "poster_girl_3", "poster_girl_4", "poster_girl_5",
		"poster_girl_6"]
	var games := ["poster_game_1", "poster_game_2", "poster_game_3", "poster_game_4", "poster_game_5"]
	var step := 148.0
	var x := 90.0
	while x < GameData.ARENA_SIZE - 90.0:
		var y := 90.0
		while y < GameData.ARENA_SIZE - 90.0:
			var pos := Vector2(x + randf_range(-14.0, 14.0), y + randf_range(-14.0, 14.0))
			if pos.distance_to(center) > 190.0:
				var pname: String = girls[randi() % girls.size()] if randf() < 0.62 else games[randi() % games.size()]
				_add_prop(pname, pos, randf_range(0.95, 1.25), randf_range(0.7, 0.92),
					randf_range(-0.12, 0.12), Color(0.76, 0.76, 0.84))
			y += step
		x += step
	var furniture := ["shelf", "tv", "pc_desk", "sofa", "figures"]
	for i in range(34):
		var pos2 := Vector2(randf_range(120.0, GameData.ARENA_SIZE - 120.0),
			randf_range(120.0, GameData.ARENA_SIZE - 120.0))
		if pos2.distance_to(center) < 240.0:
			continue
		_add_prop(furniture[randi() % furniture.size()], pos2, randf_range(0.85, 1.2),
			randf_range(0.8, 0.95), randf_range(-0.1, 0.1))


func _build_world_tree(center: Vector2) -> void:
	var glow := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(Vector2(cos(a), sin(a)) * 300.0)
	glow.polygon = pts
	glow.color = Color(0.3, 0.9, 0.6, 0.10)
	glow.position = center
	glow.z_index = -8
	_world.add_child(glow)
	_add_prop("world_tree", center, 1.15, 0.88)


func _build_vignette() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var rect := TextureRect.new()
	rect.texture = _make_vignette_texture()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	# слой «воды» (3-й акт Кьёраку)
	_water_overlay = ColorRect.new()
	_water_overlay.color = Color(0.2, 0.55, 0.95, 0.0)
	_water_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_water_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_water_overlay)
	# слой остановленного времени (Дио)
	_stop_overlay = ColorRect.new()
	_stop_overlay.color = Color(0.45, 0.62, 1.0, 0.0)
	_stop_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stop_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_stop_overlay)
	return layer


func _make_vignette_texture() -> ImageTexture:
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var dx := (float(x) / size - 0.5) * 2.0
			var dy := (float(y) / size - 0.5) * 2.0
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf((d - 0.62) / 0.7, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.02, 0.02, 0.04, a * 0.62))
	return ImageTexture.create_from_image(img)



## «Космическая локация» Диаволо: пол арены становится звёздным космосом,
## а под героем появляется маленькая парящая платформа.
func _build_cosmic() -> void:
	_cosmic_ground = Sprite2D.new()
	_cosmic_ground.texture = _make_cosmic_texture()
	_cosmic_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_cosmic_ground.centered = false
	_cosmic_ground.position = Vector2.ZERO
	_cosmic_ground.region_enabled = true
	_cosmic_ground.region_rect = Rect2(0, 0, GameData.ARENA_SIZE / 4.0, GameData.ARENA_SIZE / 4.0)
	_cosmic_ground.scale = Vector2(4, 4)
	_cosmic_ground.z_index = -19
	_cosmic_ground.modulate = Color(1, 1, 1, 0.0)
	add_child(_cosmic_ground)
	_cosmic_platform = Sprite2D.new()
	_cosmic_platform.texture = _make_platform_texture()
	_cosmic_platform.scale = Vector2(1.05, 1.05)
	_cosmic_platform.z_index = -3
	_cosmic_platform.modulate = Color(1, 1, 1, 0.0)
	_cosmic_platform.visible = false
	add_child(_cosmic_platform)


## Процедурная бесшовная (тайлится) текстура космоса: туманности и звёзды.
func _make_cosmic_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.025, 0.02, 0.07))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var neb_colors := [Color(0.45, 0.2, 0.75), Color(0.2, 0.45, 0.85),
		Color(0.8, 0.25, 0.6), Color(0.2, 0.7, 0.75)]
	for i in range(16):
		var cx := rng.randi_range(0, size - 1)
		var cy := rng.randi_range(0, size - 1)
		var r := rng.randi_range(22, 52)
		var col: Color = neb_colors[rng.randi() % neb_colors.size()]
		var a := rng.randf_range(0.10, 0.24)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var d2 := float(x * x + y * y) / float(r * r)
				if d2 > 1.0:
					continue
				var px := (cx + x + size) % size
				var py := (cy + y + size) % size
				img.set_pixel(px, py, img.get_pixel(px, py).lerp(col, (1.0 - d2) * (1.0 - d2) * a))
	# звёзды (яркие — с крестом)
	for i in range(260):
		var sx := rng.randi_range(0, size - 1)
		var sy := rng.randi_range(0, size - 1)
		var b := rng.randf_range(0.35, 1.0)
		var sc := Color(0.9, 0.95, 1.0) if rng.randf() < 0.75 else Color(1.0, 0.9, 0.75)
		img.set_pixel(sx, sy, img.get_pixel(sx, sy).lerp(sc, b))
		if b > 0.93:
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = (sx + o.x + size) % size
				var ny: int = (sy + o.y + size) % size
				img.set_pixel(nx, ny, img.get_pixel(nx, ny).lerp(sc, b * 0.45))
	return ImageTexture.create_from_image(img)


## Процедурная текстура «парящей в космосе» каменной платформы.
func _make_platform_texture() -> ImageTexture:
	var w := 320
	var h := 150
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var rx := 146.0
	var ry := 52.0
	for y in range(h):
		for x in range(w):
			var nx := (float(x) - cx) / rx
			var ny := (float(y) - cy) / ry
			var d := sqrt(nx * nx + ny * ny)
			var top := clampf((cy - float(y)) / ry, -1.0, 1.0)
			if d <= 1.0:
				var edge := clampf((1.0 - d) * 4.0, 0.0, 1.0)
				var base := Color(0.30, 0.32, 0.44).lerp(Color(0.55, 0.58, 0.75),
					clampf(0.5 + 0.5 * top, 0.0, 1.0))
				var vein := 0.5 + 0.5 * sin(float(x) * 0.11 + sin(float(y) * 0.23) * 2.0)
				base = base.lerp(Color(0.42, 0.4, 0.62), vein * 0.25)
				if top < -0.35:
					base = base.lerp(Color(0.12, 0.12, 0.2), clampf((-0.35 - top) * 1.6, 0.0, 0.75))
				elif top > 0.55:
					base = base.lerp(Color(0.8, 0.86, 1.0), clampf((top - 0.55) * 1.6, 0.0, 0.6))
				img.set_pixel(x, y, Color(base.r, base.g, base.b, edge))
			else:
				var g := clampf(1.0 - (d - 1.0) * 2.2, 0.0, 1.0)
				if g > 0.0:
					img.set_pixel(x, y, Color(0.45, 0.65, 1.0, g * g * 0.20))
	return ImageTexture.create_from_image(img)


## Плавно включает/выключает космический пол, платформу и прячет декор (замедление Диаволо).
func _apply_cosmic() -> void:
	if _cosmic_ground != null:
		_cosmic_ground.modulate = Color(1, 1, 1, _cosmic_alpha)
	for p in _props:
		if is_instance_valid(p):
			p.modulate.a = float(p.get_meta("base_alpha", 1.0)) * (1.0 - _cosmic_alpha)
	if _cosmic_platform != null:
		if _cosmic_alpha > 0.01 and is_instance_valid(player):
			if not _cosmic_platform.visible:
				_cosmic_platform.global_position = player.global_position + Vector2(0, 34)
			_cosmic_platform.visible = true
			_cosmic_platform.modulate = Color(1, 1, 1, _cosmic_alpha)
		elif _cosmic_alpha <= 0.01:
			_cosmic_platform.visible = false


# ------------------------------------------------------------- пауза
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if over or _choosing:
			return
		get_viewport().set_input_as_handled()
		_toggle_pause()


## Переключает паузу забега (Esc или кнопка на экране телефона).
func _toggle_pause() -> void:
	if over or _choosing:
		return
	_set_paused(not paused_by_user)


func _set_paused(p: bool) -> void:
	if over:
		return
	if p and _choosing:
		return
	paused_by_user = p
	get_tree().paused = p
	AudioManager.set_game_paused(p)
	AudioManager.play_sfx("sfx_ui", -8.0 if p else -10.0, 0.9 if p else 1.15)
	if _pause_menu != null:
		if p:
			_pause_menu.open()
		else:
			_pause_menu.close()
	if _touch != null:
		_touch.visible = not p


# ------------------------------------------------------------- основной цикл
func _physics_process(delta: float) -> void:
	if over:
		return
	time += delta
	_hud.set_time(time)
	_update_time_fx(delta)
	_update_water(delta)
	_update_shield_repel(delta)
	_update_passives(delta)
	_process_queue(delta)

	if not boss_spawned and time >= GameData.BOSS_TIME:
		_spawn_boss()
	if time >= GameData.RUN_TIME:
		_end(true)
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = _spawn_interval()
		_spawn_batch()
	_update_shake(delta)
	# платформа в космосе следует за героем (замедление времени Диаволо)
	if _cosmic_platform != null and _cosmic_platform.visible and is_instance_valid(player):
		var want_pos: Vector2 = player.global_position + Vector2(0, 34)
		_cosmic_platform.global_position = _cosmic_platform.global_position.lerp(want_pos,
			clampf(delta * 9.0, 0.0, 1.0))


## Интервал спавна: в начале мобы появляются редко, дальше — всё чаще (плавно).
func _spawn_interval() -> float:
	var k := clampf(time / GameData.BOSS_TIME, 0.0, 1.0)
	return lerpf(3.2, 1.85, pow(k, 1.5))


## Сила «волны» спавна: 1 в начале, 2 (со 140 с), 3 (с 250 с) — растянуто под босса на 5:00.
func _spawn_batch_size() -> int:
	if time < 140.0:
		return 1
	if time < 250.0:
		return 2
	return 3


## Тряска камеры (способности, боссы).
func shake(mag: float, t: float) -> void:
	_shake_mag = maxf(_shake_mag, mag)
	_shake_t = maxf(_shake_t, t)


func _update_shake(delta: float) -> void:
	if _camera == null:
		return
	if _shake_t > 0.0:
		_shake_t -= delta
		_shake_seed += delta * 60.0
		var k := clampf(_shake_t / 0.2, 0.0, 1.0)
		_camera.offset = Vector2(sin(_shake_seed * 1.7), cos(_shake_seed * 2.3)) * _shake_mag * k
		if _shake_t <= 0.0:
			_camera.offset = Vector2.ZERO
			_shake_mag = 0.0


## «Кат-ин» способности в стиле аниме (баннер с названием).
func hud_cutin(text: String, color: Color, idx: int) -> void:
	if _hud != null and _hud.has_method("cutin"):
		_hud.cutin(text, color, idx)


func _delay(t: float, cb: Callable) -> void:
	_queue.append({"t": t, "fn": "call", "args": [cb]})


## Планирует вызов одного из методов игры через t секунд (без bind — надёжнее).
func _schedule(t: float, fn: String, args: Array) -> void:
	_queue.append({"t": t, "fn": fn, "args": args})


func _process_queue(delta: float) -> void:
	if _queue.is_empty():
		return
	var keep := []
	for item in _queue:
		item.t -= delta
		if item.t <= 0.0:
			_run_scheduled(item)
		else:
			keep.append(item)
	_queue = keep


func _run_scheduled(item: Dictionary) -> void:
	var args: Array = item.args
	match String(item.fn):
		"multi_slash":
			if is_instance_valid(args[0]):
				_do_multi_slash_at(args[0], float(args[1]), args[2],
					bool(args[3]) if args.size() > 3 else false)
		"melee_repeat":
			if is_instance_valid(args[0]):
				_melee_repeat(args[0], float(args[1]), args[2], float(args[3]))
		"exec_tick":
			_exec_tick(int(args[0]), args[1])
		"boss_line":
			if is_instance_valid(args[0]):
				say(args[0].global_position, String(args[1]), args[2])
		"steamroller_drop":
			_steamroller_drop(args[0], float(args[1]), float(args[2]), args[3])
		"steamroller_hit":
			_steamroller_hit(args[0], float(args[1]), float(args[2]), args[3])
		"punch_fx":
			_punch_burst(args[0], float(args[1]), args[2])
		"basic_again":
			# «Двойной удар»: повторная обычная атака
			if is_instance_valid(args[0]) and not over:
				var tgt = args[1]
				if not is_instance_valid(tgt):
					tgt = args[0]._nearest_enemy(float(args[0].basic.range))
				if tgt != null:
					args[0]._do_basic_attack(tgt, true)
		"meteor_drop":
			_meteor_drop(args[0], float(args[1]), float(args[2]))
		"meteor_hit":
			_meteor_hit(args[0], float(args[1]), float(args[2]))
		"end_win":
			_end(true)
		_:
			var cb: Callable = args[0]
			if cb.is_valid():
				cb.call()


func _update_water(delta: float) -> void:
	if water_time > 0.0:
		water_time -= delta
		_water_tick -= delta
		if water_time <= 0.0:
			water_dps = 0.0
		if _water_tick <= 0.0:
			_water_tick = 0.5
			var dmg := water_dps * 0.5
			for e in enemies.duplicate():
				if is_instance_valid(e) and not e.dead:
					e.take_hit(dmg, {"slow": 0.35, "slow_time": 1.0})
	var target_a := 0.32 if water_time > 0.0 else 0.0
	if _water_overlay != null:
		var c: Color = _water_overlay.color
		c.a = move_toward(c.a, target_a, delta * 0.7)
		_water_overlay.color = c


func _update_shield_repel(delta: float) -> void:
	if not is_instance_valid(player) or player.shield_time <= 0.0 or player.shield_repel <= 0.0:
		return
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var to: Vector2 = e.global_position - player.global_position
		var d := to.length()
		if d < 210.0 and d > 1.0:
			e.pull_by(-to.normalized() * player.shield_repel * delta * 3.4)


## Таймеры эффектов времени: остановка (Дио), «Доппио», замедление (Диаволо).
func _update_time_fx(delta: float) -> void:
	if time_stop_time > 0.0:
		time_stop_time = maxf(0.0, time_stop_time - delta)
		if time_stop_time <= 0.0:
			# время пошло дальше: всё, что висело в воздухе, летит в цели
			AudioManager.play_sfx("sfx_teleport", -5.0, 0.75)
			if is_instance_valid(player):
				spawn_vfx("ring", {"pos": player.global_position, "color": Color(1.0, 0.86, 0.4, 0.9),
					"radius": 170.0, "width": 9.0, "life": 0.45})
			_launch_knives()
	if no_attack_time > 0.0:
		no_attack_time = maxf(0.0, no_attack_time - delta)
	if enemy_slow_time > 0.0:
		enemy_slow_time = maxf(0.0, enemy_slow_time - delta)
	if _stop_overlay != null:
		var target_a := 0.16 if time_stop_time > 0.0 else 0.0
		var c: Color = _stop_overlay.color
		c.a = move_toward(c.a, target_a, delta * 1.6)
		_stop_overlay.color = c
	# «космическая локация» Диаволо: пока идёт замедление — фон космоса и платформа
	var cosmic_target := 1.0 if enemy_slow_time > 0.0 else 0.0
	if _cosmic_alpha != cosmic_target:
		_cosmic_alpha = move_toward(_cosmic_alpha, cosmic_target, delta * 1.5)
		_apply_cosmic()


## Пассивные эффекты карточек: «Метеоритный дождь» (легендарная).
func _update_passives(delta: float) -> void:
	if over or not is_instance_valid(player):
		return
	if player.meteor_level > 0:
		_meteor_t -= delta
		if _meteor_t <= 0.0:
			_meteor_t = 8.0
			_spawn_meteor()


func _spawn_meteor() -> void:
	var pool := []
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			pool.append(e)
	if pool.is_empty():
		return
	var tgt: Node2D = pool[randi() % pool.size()]
	var pos: Vector2 = tgt.global_position
	var rad := 120.0
	# урон растёт с уровнем карточки
	var dmg_v: float = (55.0 + float(player.basic.dmg) * 1.2) * player.total_dmg_mult()
	dmg_v *= 1.0 + 0.45 * float(player.meteor_level - 1)
	spawn_zone({"pos": pos, "shape": "circle", "radius": rad, "duration": 0.5, "telegraph": true,
		"color": Color(1.0, 0.55, 0.2, 0.55)})
	_schedule(0.5, "meteor_drop", [pos, rad, dmg_v])


func _meteor_drop(pos: Vector2, rad: float, dmg_v: float) -> void:
	if over:
		return
	var tp := GameData.fx_path("meteor")
	if ResourceLoader.exists(tp):
		spawn_vfx("drop", {"pos": pos, "tex": load(tp), "scale": 1.9, "angle": 0.5,
			"width": 480.0, "life": 0.3, "color": Color(1, 1, 1)})
	_schedule(0.3, "meteor_hit", [pos, rad, dmg_v])


func _meteor_hit(pos: Vector2, rad: float, dmg_v: float) -> void:
	if over:
		return
	spawn_vfx("burst", {"pos": pos, "color": Color(1.0, 0.55, 0.22, 0.95), "radius": rad, "width": 14.0,
		"life": 0.5})
	spawn_vfx("ring", {"pos": pos, "color": Color(1.0, 0.78, 0.35, 0.9), "radius": rad * 1.08, "width": 8.0,
		"life": 0.45})
	AudioManager.play_sfx("sfx_explosion", -4.0, 0.9)
	shake(8.0, 0.28)
	for e in enemies.duplicate():
		if not is_instance_valid(e):
			continue
		if e.global_position.distance_to(pos) <= rad + e.body_radius:
			e.take_hit(dmg_v, {"knock": 120.0, "from": pos, "stun": 0.4})


## Редкая карточка «Цепная реакция»: взрыв при убийстве врага.
func _chain_explosion(pos: Vector2, src_radius: float) -> void:
	var rad := 100.0 + src_radius * 1.4
	var dmg_v: float = maxf(28.0, float(player.basic.dmg) * player.total_dmg_mult() * 1.1)
	spawn_vfx("burst", {"pos": pos, "color": Color(1.0, 0.6, 0.25, 0.95), "radius": rad, "width": 10.0,
		"life": 0.4})
	AudioManager.play_sfx("sfx_explosion", -9.0, 1.3)
	for o in enemies.duplicate():
		if not is_instance_valid(o) or o.dead:
			continue
		if o.global_position.distance_to(pos) <= rad + o.body_radius:
			o.set_meta("no_chain", true)
			o.take_hit(dmg_v, {"knock": 90.0, "from": pos})


# ------------------------------------------------------------- спавн врагов
func _spawn_batch() -> void:
	if enemies.size() > 130:
		return
	var batch := _spawn_batch_size()
	for i in range(batch):
		var id := ""
		var roll := randf()
		if roll < 0.38:
			id = loc.flying[randi() % loc.flying.size()]
		elif roll < 0.55:
			id = loc.shooter
		else:
			id = loc.enemies[randi() % loc.enemies.size()]
		_spawn_enemy(id)


func _spawn_enemy(id: String) -> void:
	var ang := randf() * TAU
	var rad := randf_range(460.0, 560.0)
	spawn_enemy_at(id, player.global_position + Vector2.RIGHT.rotated(ang) * rad)


func spawn_enemy_at(id: String, pos: Vector2) -> Node2D:
	pos.x = clampf(pos.x, 40.0, GameData.ARENA_SIZE - 40.0)
	pos.y = clampf(pos.y, 40.0, GameData.ARENA_SIZE - 40.0)
	var e := Node2D.new()
	e.set_script(EnemyScript)
	# рост силы мобов растянут вдвое: босс теперь приходит на 5-й минуте
	var hp_scale := 1.0 + time / 180.0 * 0.30
	var dmg_scale := 1.0 + time / 300.0 * 0.25
	e.setup(self, player, id, hp_scale, dmg_scale)
	e.global_position = pos
	_enemies_root.add_child(e)
	enemies.append(e)
	return e



func _spawn_boss() -> void:
	boss_spawned = true
	var bid: String = loc.boss
	var ang := randf() * TAU
	var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * 420.0
	boss = spawn_enemy_at(bid, pos)
	boss.xp_value = 0
	_hud.set_boss(boss)
	AudioManager.play_music(loc.boss_music)
	AudioManager.play_sfx("sfx_boss_roar", 0.0, 0.85)
	var bdata: Dictionary = GameData.bosses[bid]
	var lines: Array = bdata.get("lines", ["!"])
	say(boss.global_position, "☠ " + String(bdata.name), Color(1, 0.35, 0.35))
	_schedule(1.8, "boss_line", [boss, String(lines[randi() % lines.size()]), Color(1, 0.85, 0.4)])
	spawn_vfx("burst", {"pos": pos, "color": Color(1, 0.3, 0.3, 0.9), "radius": 260.0,
		"width": 14.0, "life": 0.8})


func on_enemy_killed(e: Node2D) -> void:
	enemies.erase(e)
	kills += 1
	_hud.set_kills(kills)
	if e.xp_value > 0:
		var gem := Node2D.new()
		gem.set_script(GemScript)
		gem.setup(self, e.global_position, e.xp_value)
		_gems_root.add_child(gem)
	spawn_vfx("burst", {"pos": e.global_position, "color": Color(1, 0.85, 0.5, 0.85),
		"radius": maxf(28.0, e.body_radius * 2.0), "width": 5.0, "life": 0.35})
	if is_instance_valid(player):
		# «Кровавый пир» (эпик): убийства лечат на 1% макс. HP за уровень
		if player.blood_feast > 0.0:
			player.heal(player.max_hp * player.blood_feast)
		# «Цепная реакция» (редкая): шанс взрыва при убийстве
		if player.chain_chance > 0.0 and not e.has_meta("no_chain") and randf() < player.chain_chance:
			_chain_explosion(e.global_position, float(e.body_radius))
	if e == boss:
		_on_boss_killed(e)


func _on_boss_killed(e: Node2D) -> void:
	boss = null
	AudioManager.play_sfx("sfx_explosion", 0.0, 0.7)
	spawn_vfx("burst", {"pos": e.global_position, "color": Color(1, 0.6, 0.3, 0.95), "radius": 420.0,
		"width": 18.0, "life": 1.2})
	for i in range(12):
		var ang := TAU * float(i) / 12.0
		spawn_vfx("ring", {"pos": e.global_position + Vector2.RIGHT.rotated(ang) * 120.0,
			"color": Color(1, 0.85, 0.5, 0.9), "radius": 130.0, "width": 7.0, "life": 0.7})
	say(e.global_position, "БОСС ПОВЕРЖЕН!", Color(1, 0.9, 0.4))
	_schedule(1.5, "end_win", [])


func on_summon_expired(s: Node2D) -> void:
	summons.erase(s)


# ------------------------------------------------------------- стенды (Дио, Диаволо)

## Призывает стенд рядом с игроком (пока активен — доступны способности 1–4).
func spawn_stand(kind: String, duration: float, color: Color) -> void:
	if is_instance_valid(stand_node):
		stand_node.queue_free()
		stand_node = null
	var s := Node2D.new()
	s.set_script(StandScript)
	s.setup(self, {"kind": kind, "duration": duration, "color": color,
		"pos": player.global_position + Vector2(0, -20)})
	_summons_root.add_child(s)
	stand_node = s
	if is_instance_valid(player):
		player.stand_active = true
		player.stand_kind = kind
		player.queue_redraw()


func on_stand_expired(s: Node2D) -> void:
	if s == stand_node:
		stand_node = null
		if is_instance_valid(player):
			player.clear_stand()


# ------------------------------------------------------------- остановка времени (Дио)

func _stop_time(dur: float) -> void:
	var first := time_stop_time <= 0.0
	time_stop_time = maxf(time_stop_time, dur)
	if first and is_instance_valid(player):
		spawn_vfx("ring", {"pos": player.global_position, "color": Color(1.0, 0.88, 0.45, 0.95),
			"radius": 300.0, "width": 14.0, "life": 0.7})
		spawn_vfx("burst", {"pos": player.global_position, "color": Color(1.0, 0.88, 0.45, 0.8),
			"radius": 220.0, "width": 10.0, "life": 0.6})
		shake(7.0, 0.3)


## Ножи Дио: зависают в воздухе на время остановки и летят в цели, когда время идёт.
func _spawn_pending_knives(count: int, dmg_v: float, _col: Color) -> void:
	if not is_instance_valid(player):
		return
	var pool := []
	for e in enemies:
		if is_instance_valid(e) and e.global_position.distance_to(player.global_position) <= 950.0:
			pool.append(e)
	var ktex: Texture2D = null
	var kp := GameData.fx_path("knife")
	if ResourceLoader.exists(kp):
		ktex = load(kp)
	for i in range(count):
		var target := player.global_position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(200.0, 420.0)
		if not pool.is_empty():
			var e2: Node2D = pool[i % pool.size()]
			target = e2.global_position
		var a2 := randf() * TAU
		var pos: Vector2 = target + Vector2.RIGHT.rotated(a2) * randf_range(150.0, 250.0)
		pos.x = clampf(pos.x, 40.0, GameData.ARENA_SIZE - 40.0)
		pos.y = clampf(pos.y, 40.0, GameData.ARENA_SIZE - 40.0)
		var kdir: Vector2 = (target - pos).normalized()
		_pending_knives.append({"pos": pos, "dir": kdir, "dmg": dmg_v})
		if ktex != null:
			spawn_vfx("sprite", {"pos": pos, "tex": ktex, "angle": kdir.angle(), "scale": 1.15,
				"life": time_stop_time + 0.05, "color": Color(1, 1, 1), "hold": true})
	AudioManager.play_sfx("sfx_knife", -4.0, 1.1)


func _launch_knives() -> void:
	if _pending_knives.is_empty():
		return
	AudioManager.play_sfx("sfx_knife", -2.0, 1.0)
	for k in _pending_knives:
		var pos: Vector2 = k.pos
		var kdir: Vector2 = k.dir
		spawn_vfx("puff", {"pos": pos, "color": Color(1.0, 0.9, 0.55, 0.9), "radius": 28.0,
			"width": 4.0, "life": 0.2})
		spawn_projectile({"pos": pos, "dir": kdir, "speed": 1250.0, "dmg": float(k.dmg), "pierce": 0,
			"life": 1.4, "sprite": "knife", "scale": 1.15, "tint": Color(1, 1, 1), "homing": 0.0,
			"radius": 18.0, "knock": 60.0})
	_pending_knives.clear()


# ------------------------------------------------------------- перемотка времени (Диаволо)

## Симулирует sec секунд игры и перематывает время вперёд:
## враги успевают подойти и получить удары, приходят новые, таймер бежит дальше.
func _skip_time(sec: float) -> void:
	if over or not is_instance_valid(player):
		return
	var ppos: Vector2 = player.global_position
	var dps: float = player.base_dmg()
	var atk_rate: float = player.total_atk_mult() / maxf(float(player.basic.cd), 0.05)
	var reach: float = float(player.basic.range) * float(player.area_mult) + 60.0
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead:
			continue
		var to: Vector2 = ppos - e.global_position
		var dist := to.length()
		if dist > 90.0:
			var travel: float = float(e.speed) * sec * 0.75
			var step: float = minf(travel, dist - 90.0)
			e.global_position += to.normalized() * step
		if e.global_position.distance_to(ppos) <= reach:
			var dmg_v: float = dps * atk_rate * sec * 0.5
			e.take_hit(dmg_v, {"from": ppos, "knock": 30.0})
	# приходят враги, которые успели бы появиться за это время
	var to_spawn: int = maxi(2, int(round(sec * 0.85)))
	for i in range(to_spawn):
		var ang := randf() * TAU
		var rad := randf_range(430.0, 560.0)
		spawn_enemy_at(String(loc.enemies[randi() % loc.enemies.size()]),
			ppos + Vector2.RIGHT.rotated(ang) * rad)
	# само время уходит вперёд
	time += sec
	if _hud != null:
		_hud.set_time(time)


# ------------------------------------------------------------- каток Дио и удары стенда

func _steamroller_drop(pos: Vector2, rad: float, dmg_v: float, col: Color) -> void:
	var tex_path := GameData.fx_path("steamroller")
	if ResourceLoader.exists(tex_path):
		spawn_vfx("drop", {"pos": pos, "tex": load(tex_path), "scale": 2.4, "angle": 0.22,
			"width": 430.0, "life": 0.32, "color": Color(1, 1, 1)})
	_schedule(0.32, "steamroller_hit", [pos, rad, dmg_v, col])


func _steamroller_hit(pos: Vector2, rad: float, dmg_v: float, col: Color) -> void:
	if over:
		return
	spawn_vfx("burst", {"pos": pos, "color": col, "radius": rad, "width": 16.0, "life": 0.6})
	spawn_vfx("ring", {"pos": pos, "color": Color(1, 0.92, 0.6, 0.95), "radius": rad * 1.08,
		"width": 10.0, "life": 0.5})
	AudioManager.play_sfx("sfx_explosion", -2.0, 0.8)
	shake(14.0, 0.45)
	for e in enemies.duplicate():
		if not is_instance_valid(e):
			continue
		if e.global_position.distance_to(pos) <= rad + e.body_radius:
			e.take_hit(dmg_v, {"knock": 240.0, "from": pos, "stun": 1.2})
			spawn_vfx("punch", {"pos": e.global_position, "color": col, "radius": 70.0, "life": 0.25,
				"angle": randf() * TAU})
	var tp := GameData.fx_path("steamroller")
	if ResourceLoader.exists(tp):
		spawn_vfx("sprite", {"pos": pos, "tex": load(tp), "scale": 2.4, "angle": 0.14, "life": 1.1,
			"color": Color(1, 1, 1, 0.9), "hold": true})


## Удар стенда в случайной точке зоны (МУДА МУДА МУДА!).
func _punch_burst(center: Vector2, rad: float, col: Color) -> void:
	if over:
		return
	var a := randf() * TAU
	var rr := sqrt(randf()) * rad * 0.85
	spawn_vfx("punch", {"pos": center + Vector2.RIGHT.rotated(a) * rr, "color": col,
		"radius": randf_range(46.0, 88.0), "life": 0.18, "angle": randf() * TAU})
	if randf() < 0.35:
		AudioManager.play_sfx("sfx_punch", -11.0, 1.25)


## Золотая статуя Нетеро: является на время атаки и проигрывает анимацию удара.
func _spawn_statue(pp: Vector2, dir: Vector2, col: Color) -> void:
	var pos: Vector2 = pp + dir * 88.0 + Vector2(0, -12)
	pos.x = clampf(pos.x, 60.0, GameData.ARENA_SIZE - 60.0)
	pos.y = clampf(pos.y, 60.0, GameData.ARENA_SIZE - 60.0)
	var st := Node2D.new()
	st.set_script(StatueScript)
	st.setup({"pos": pos, "color": col, "scale": 1.0, "flip": dir.x < -0.15})
	_fx_root.add_child(st)
	spawn_vfx("ring", {"pos": pos, "color": Color(1.0, 0.88, 0.5, 0.85), "radius": 110.0,
		"width": 7.0, "life": 0.35})


# ------------------------------------------------------------- помощники эффектов
func spawn_vfx(kind: String, params: Dictionary) -> void:
	var v := Node2D.new()
	v.set_script(VfxScript)
	v.setup(kind, params)
	_fx_root.add_child(v)


func spawn_afterimage(pos: Vector2, tex: Texture2D, color: Color, scale: float, flip: bool) -> void:
	spawn_vfx("afterimage", {"pos": pos, "tex": tex, "color": color, "scale": scale, "flip": flip,
		"life": 0.28})


func say(pos: Vector2, text: String, color: Color) -> void:
	spawn_vfx("text", {"pos": pos, "text": text, "color": color, "life": 1.5, "font_size": 15})


func spawn_projectile(p: Dictionary) -> void:
	var pr := Node2D.new()
	pr.set_script(ProjScript)
	pr.setup(self, p)
	_fx_root.add_child(pr)


func spawn_zone(p: Dictionary) -> void:
	var z := Node2D.new()
	z.set_script(ZoneScript)
	z.setup(self, p)
	_fx_root.add_child(z)


func spawn_summon(params: Dictionary) -> void:
	var s := Node2D.new()
	s.set_script(SummonScript)
	s.setup(self, params)
	_summons_root.add_child(s)
	summons.append(s)


func splash(pos: Vector2, radius: float, dmg: float, exclude: Node2D, opts := {}) -> void:
	for e in enemies:
		if not is_instance_valid(e) or e == exclude:
			continue
		if e.global_position.distance_to(pos) <= radius + e.body_radius:
			var o := opts.duplicate()
			if not o.has("from"):
				o["from"] = pos
			e.take_hit(dmg, o)


func reflect_damage(pos: Vector2, amount: float) -> void:
	var hit_any := false
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if e.global_position.distance_to(pos) <= 90.0 + e.body_radius:
			e.take_hit(amount * 0.85, {"from": pos})
			hit_any = true
	if hit_any:
		spawn_vfx("ring", {"pos": pos, "color": Color(0.63, 0.85, 1.0, 0.9), "radius": 90.0,
			"width": 6.0, "life": 0.3})


func _nearest_enemy_to(pos: Vector2, rng: float) -> Node2D:
	var best: Node2D = null
	var bd := rng
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var d: float = pos.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	return best


func _cluster_center() -> Vector2:
	var best := player.global_position
	var bn := -1
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var n := 0
		for o in enemies:
			if is_instance_valid(o) and e.global_position.distance_to(o.global_position) < 110.0:
				n += 1
		if n > bn:
			bn = n
			best = e.global_position
	return best


## Взмах обычной атаки: визуал дуги + урон по конусу.
func melee_swing(pos: Vector2, angle: float, params: Dictionary, dmg: float, pl: Node2D) -> void:
	var am: float = pl.area_mult if pl != null else 1.0
	var rng := float(params.get("range", 96.0)) * am
	var arc := deg_to_rad(float(params.get("arc", 105.0)))
	var col: Color = params.get("color", Color(1, 1, 1))
	spawn_vfx("slash", {"pos": pos, "angle": angle, "arc": arc, "radius": rng, "color": col,
		"width": 9.0, "life": 0.2, "big": params.get("big", false)})
	if params.get("sun", false):
		spawn_vfx("ring", {"pos": pos, "color": Color(1, 0.85, 0.35, 0.8), "radius": rng * 1.15,
			"width": 5.0, "life": 0.28})
	AudioManager.play_sfx(params.get("sfx", "sfx_slash"), -8.0)
	var knock := float(params.get("knock", 0.0))
	var half := arc * 0.5
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var to: Vector2 = e.global_position - pos
		if to.length() <= rng + e.body_radius:
			if absf(wrapf(to.angle() - angle, -PI, PI)) <= half + 0.12:
				e.take_hit(dmg, {"knock": knock, "from": pos})



# ------------------------------------------------------------- способности
func cast_ability(ab: Dictionary, pl: Node2D, _idx: int) -> bool:
	var kind: String = ab.get("kind", "")
	var col: Color = ab.get("color", Color(1, 1, 1))
	var pp: Vector2 = pl.global_position
	var dir: Vector2 = pl.aim_dir()
	var am: float = pl.area_mult
	var dmg: float = float(ab.get("dmg", 0.0)) * pl.total_dmg_mult()
	var knock := float(ab.get("knock", 0.0))
	var slow := float(ab.get("slow", 0.0))
	var freeze := float(ab.get("freeze", 0.0))
	var stun := float(ab.get("stun", 0.0))
	# Нетеро: перед атакой статуи она появляется и «проигрывает» удар
	if ab.get("statue", false):
		_spawn_statue(pp, dir, col)
	# аниме-реплика способности (mp3), если задана
	if ab.has("voice"):
		AudioManager.play_voice(String(ab.voice), -2.0)
	match kind:
		"melee":
			var rng := float(ab.get("range", 110.0)) * am
			var p_ab := ab.duplicate()
			p_ab["range"] = rng
			var times := int(ab.get("repeats", 1))
			var gap := float(ab.get("repeat_delay", 0.13))
			for i in range(times):
				var ang := dir.angle() + ((0.55 if i % 2 == 0 else -0.55) if i > 0 else 0.0)
				if i == 0:
					melee_swing(pp, ang, p_ab, dmg, pl)
				else:
					_schedule(gap * i, "melee_repeat", [pl, ang, p_ab, dmg])
		"wave":
			AudioManager.play_sfx(ab.get("sfx", "sfx_beam"), -4.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 66.0, "width": 8.0, "life": 0.3})
			spawn_projectile({"pos": pp + dir * 30.0, "dir": dir, "speed": float(ab.get("speed", 430.0)),
				"dmg": dmg, "pierce": int(ab.get("pierce", 99)), "life": float(ab.get("life", 0.8)),
				"sprite": "magic_orb", "scale": float(ab.get("width", 30.0)) / 20.0, "tint": col,
				"knock": knock, "radius": float(ab.get("width", 30.0)) * 0.85})
		"beam":
			var length := float(ab.get("length", 400.0)) * am
			var width := float(ab.get("width", 70.0)) * am
			AudioManager.play_sfx(ab.get("sfx", "sfx_beam"), -3.0)
			if ab.get("thin", false):
				# тонкая прямая линия-разрез (Сукуна)
				spawn_vfx("line", {"pos": pp + dir * 16.0, "angle": dir.angle(), "length": length,
					"width": 13.0, "color": col, "life": 0.34})
				for k in range(3):
					var off := (float(k) - 1.0) * width * 0.34
					spawn_vfx("line", {"pos": pp + dir * 16.0 + dir.orthogonal() * off * 0.5,
						"angle": dir.angle(), "length": length * (0.86 + 0.1 * float(k % 2)),
						"width": 5.0, "color": col, "life": 0.26})
			else:
				spawn_vfx("beam", {"pos": pp + dir * 20.0, "angle": dir.angle(), "length": length,
					"width": width, "color": col, "life": 0.4})
			_beam_hit(pp, dir, length, width, dmg, knock, stun, col)
		"orb":
			var count := int(ab.get("count", 1))
			var spread := float(ab.get("spread", 0.0))
			var spr: String = ab.get("sprite", "magic_orb")
			var tint: Color = ab.get("tint", col)
			for i in range(count):
				var a := dir.angle() + (float(i) - float(count - 1) * 0.5) * spread
				spawn_projectile({
					"pos": pp + Vector2.RIGHT.rotated(a) * 28.0, "dir": Vector2.RIGHT.rotated(a),
					"speed": float(ab.get("speed", 500.0)), "dmg": dmg, "pierce": int(ab.get("pierce", 0)),
					"life": float(ab.get("life", 1.1)), "aoe": float(ab.get("aoe", 0.0)) * am,
					"sprite": spr, "scale": float(ab.get("scale", 0.9)), "tint": tint,
					"slow": slow, "freeze": freeze, "stun": stun, "knock": knock,
					"homing": float(ab.get("homing", 0.0)), "boomerang": ab.get("boomerang", false),
					"spin": float(ab.get("spin", 0.0)), "radius": 14.0 * float(ab.get("scale", 0.9)),
					"color": col,
				})
			AudioManager.play_sfx(ab.get("sfx", "sfx_shoot"), -5.0)
			spawn_vfx("puff", {"pos": pp + dir * 30.0, "color": col, "radius": 28.0, "width": 4.0,
				"life": 0.22})
		"nova":
			var radius := float(ab.get("radius", 160.0)) * am
			AudioManager.play_sfx(ab.get("sfx", "sfx_explosion"), -3.0)
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": radius, "width": 12.0, "life": 0.5})
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": radius * 1.05, "width": 8.0,
				"life": 0.45})
			for e in enemies.duplicate():
				if not is_instance_valid(e):
					continue
				if e.global_position.distance_to(pp) <= radius + e.body_radius:
					e.take_hit(dmg, {"knock": knock, "from": pp, "slow": slow, "slow_time": 2.0,
						"freeze": freeze, "stun": stun})
					if ab.get("lift", false):
						spawn_vfx("ring", {"pos": e.global_position, "color": col, "radius": 60.0,
							"width": 5.0, "life": 0.5})
		"zone":
			var at: String = ab.get("at", "")
			var pos := pp
			match at:
				"forward":
					pos = pp + dir * float(ab.get("offset", 110.0))
				"nearest":
					var tgt := _nearest_enemy_to(pp, float(ab.get("offset", 150.0)) * 2.5)
					pos = tgt.global_position if tgt != null else pp + dir * float(ab.get("offset", 120.0)) * am
				"cluster":
					pos = _cluster_center()
			var zrad := float(ab.get("radius", 120.0)) * am
			var zsize: Vector2 = ab.get("size", Vector2(180, 60))
			spawn_zone({
				"pos": pos, "shape": ab.get("shape", "circle"), "radius": zrad, "size": zsize * am,
				"duration": float(ab.get("duration", 1.5)), "tick": float(ab.get("tick", 0.3)),
				"dmg": dmg, "slow": slow, "stun": stun, "freeze": freeze, "knock": knock,
				"pull": float(ab.get("pull", 0.0)), "follow": ab.get("follow", false),
				"ring": ab.get("ring", false), "auto_slash": ab.get("auto_slash", false), "color": col,
				"grid": ab.get("grid", false), "shrine": ab.get("shrine", false),
				"castle": ab.get("castle", false), "void_img": ab.get("void_img", false),
				"thin_cuts": ab.get("thin_cuts", false),
			})
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -5.0)
			spawn_vfx("puff", {"pos": pos, "color": col, "radius": zrad * 0.8, "width": 6.0, "life": 0.4})
		"wall":
			var wsize := Vector2(float(ab.get("width", 260.0)) * am, float(ab.get("thickness", 70.0)) * am)
			spawn_zone({
				"pos": pp + dir * 40.0, "shape": "rect", "size": wsize,
				"duration": float(ab.get("duration", 1.5)), "tick": float(ab.get("tick", 0.25)),
				"dmg": dmg, "color": col, "move": dir * float(ab.get("speed", 320.0)),
				"angle": dir.angle() + PI * 0.5,
			})
			AudioManager.play_sfx(ab.get("sfx", "sfx_slash"), -4.0)

		"dash_strike":
			pl.start_dash_strike(float(ab.get("dist", 280.0)) * am, float(ab.get("width", 80.0)) * am,
				dmg, col)
			AudioManager.play_sfx(ab.get("sfx", "sfx_dash"), -3.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 70.0, "width": 7.0, "life": 0.3})
		"pull_target":
			var tgt := _nearest_enemy_to(pp, float(ab.get("range", 500.0)))
			if tgt == null:
				return false
			var dest: Vector2 = tgt.global_position + (pp - tgt.global_position).normalized() * (float(tgt.body_radius) + 46.0)
			spawn_vfx("beam", {"pos": pp, "angle": (tgt.global_position - pp).angle(),
				"length": pp.distance_to(tgt.global_position), "width": 12.0, "color": col, "life": 0.28})
			for i in range(4):
				spawn_afterimage(pp.lerp(dest, float(i) / 3.0), pl.body_texture(), col, 0.74, false)
			pl.global_position = dest
			pl.invuln = maxf(pl.invuln, 0.25)
			spawn_vfx("puff", {"pos": dest, "color": col, "radius": 44.0, "width": 5.0, "life": 0.35})
			spawn_vfx("slash", {"pos": dest, "angle": (tgt.global_position - dest).angle(), "arc": 2.2,
				"radius": 96.0, "color": col, "width": 9.0, "life": 0.25, "big": true})
			tgt.take_hit(dmg, {"from": pp, "knock": 60.0})
			AudioManager.play_sfx("sfx_dash", -3.0)
		"shield":
			pl.shield_time = float(ab.get("duration", 5.0))
			pl.shield_reduce = float(ab.get("dmg_reduce", 0.5))
			pl.shield_repel = float(ab.get("repel", 120.0))
			pl.shield_invuln = bool(ab.get("invuln", false))
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -4.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 130.0, "width": 9.0, "life": 0.5})
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 90.0, "width": 7.0, "life": 0.4})
			say(pp, String(ab.name), col)
		"buff":
			var dm := float(ab.get("dmg_mult", 1.3))
			var sm := float(ab.get("speed_mult", 1.2))
			var hb := float(ab.get("hp_bonus", 0.0))
			var extra_txt := ""
			if ab.get("time_scaled", false):
				var f: float = pl.day_factor()
				dm = 1.0 + (dm - 1.0) * (0.4 + 1.4 * f)
				sm = 1.0 + (sm - 1.0) * (0.4 + 1.4 * f)
				hb = hb * (0.4 + 1.4 * f)
				extra_txt = " · %s" % pl.day_label()
			pl.apply_buff(dm, sm, float(ab.get("duration", 6.0)), hb, bool(ab.get("grow_body", false)))
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -4.0)
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 120.0, "width": 9.0, "life": 0.5})
			say(pp, "%s +%d%% урона%s" % [String(ab.name), int((dm - 1.0) * 100.0), extra_txt], col)
		"summon":
			var count := int(ab.get("count", 1))
			for i in range(count):
				var a := TAU * float(i) / maxf(1.0, float(count)) + randf() * 0.6
				spawn_summon({"kind": ab.get("summon", "shadow"),
					"pos": pl.global_position + Vector2.RIGHT.rotated(a) * 74.0,
					"duration": float(ab.get("duration", 8.0)),
					"dmg_mult": float(ab.get("dmg_mult", 1.0)), "color": col, "base_dmg": 45.0})
			AudioManager.play_sfx(ab.get("sfx", "sfx_summon"), -3.0)
			say(pp, String(ab.name), col)
		"clone":
			spawn_summon({"kind": "clone", "pos": pl.global_position + Vector2(-46, 0),
				"duration": float(ab.get("duration", 8.0)), "dmg_mult": 0.7, "color": col,
				"base_dmg": float(pl.basic.dmg), "sprite": pl.data.sprite})
			AudioManager.play_sfx("sfx_summon", -3.0)
			say(pp, "Клон!", col)
		"teleport_strike":
			var tgt2 := _nearest_enemy_to(pp, 640.0)
			if tgt2 == null:
				return false
			var behind: Vector2 = tgt2.global_position + (pp - tgt2.global_position).normalized() * (float(tgt2.body_radius) + 44.0)
			spawn_vfx("puff", {"pos": pp, "color": col, "radius": 46.0, "width": 5.0, "life": 0.4})
			for i in range(3):
				spawn_afterimage(pp.lerp(behind, float(i + 1) / 3.0), pl.body_texture(), col, 0.74, false)
			pl.global_position = behind
			spawn_vfx("puff", {"pos": behind, "color": col, "radius": 54.0, "width": 6.0, "life": 0.4})
			var tr := float(ab.get("radius", 95.0)) * am
			spawn_vfx("slash", {"pos": behind, "angle": (tgt2.global_position - behind).angle(),
				"arc": 2.4, "radius": tr, "color": col, "width": 9.0, "life": 0.25, "big": true})
			splash(tgt2.global_position, tr, dmg, null, {"knock": 80.0})
			AudioManager.play_sfx(ab.get("sfx", "sfx_teleport"), -3.0)

		"multi_slash":
			var cnt := int(ab.get("count", 6))
			var mr := float(ab.get("radius", 420.0))
			var pool := []
			for e in enemies:
				if is_instance_valid(e) and e.global_position.distance_to(pp) <= mr:
					pool.append(e)
			if pool.is_empty():
				return false
			pool.sort_custom(func(a, b): return pp.distance_to(a.global_position) < pp.distance_to(b.global_position))
			for i in range(mini(cnt, pool.size())):
				_schedule(0.06 * i, "multi_slash", [pool[i], dmg, col, bool(ab.get("thin", false))])
			say(pp, String(ab.name), col)
		"global_dot":
			water_time = float(ab.get("duration", 10.0))
			water_dps = float(ab.get("dps", 20.0)) * pl.total_dmg_mult()
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -3.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 320.0, "width": 10.0, "life": 0.9})
			say(pp, String(ab.name) + ": вода заливает арену!", col)
		"exec_stream":
			var per := int(ab.get("per_sec", 5))
			for t in range(int(ab.get("duration", 5.0))):
				_schedule(float(t), "exec_tick", [per, col])
			say(pp, String(ab.name), col)
		"exec_all":
			AudioManager.play_sfx(ab.get("sfx", "sfx_explosion"), 0.0, 0.7)
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 760.0, "width": 20.0, "life": 1.0})
			for e in enemies.duplicate():
				if not is_instance_valid(e):
					continue
				spawn_vfx("slash", {"pos": e.global_position, "angle": randf() * TAU, "arc": 2.0,
					"radius": 96.0, "color": col, "width": 8.0, "life": 0.35})
				if e.is_boss:
					e.take_hit(e.max_hp * 0.25, {})
				else:
					e.hp = 0.0
					e.die()
			say(pp, String(ab.name) + "!", col)
		"reflect":
			pl.reflect_time = float(ab.get("duration", 8.0))
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -4.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 96.0, "width": 8.0, "life": 0.5})
			say(pp, String(ab.name), col)
		"bankai":
			AudioManager.play_sfx("sfx_boss_roar", -6.0, 1.25)
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 180.0, "width": 12.0, "life": 0.7})
			for i in range(6):
				var a2 := TAU * float(i) / 6.0
				spawn_vfx("ring", {"pos": pp + Vector2.RIGHT.rotated(a2) * 70.0, "color": col,
					"radius": 80.0, "width": 5.0, "life": 0.6})
			say(pp, "Банкай: Караматцу Синдзю!", col)
		"cleave_plane":
			# горизонтальный разрез в плоскости земли: тонкая линия + веер по земле
			var clen := float(ab.get("length", 400.0)) * am
			var cdepth := float(ab.get("depth", 170.0)) * am
			var cang := dir.angle()
			AudioManager.play_sfx(ab.get("sfx", "sfx_cleave"), -3.0)
			spawn_vfx("cleave_plane", {"pos": pp, "angle": cang, "length": clen, "depth": cdepth,
				"arc": 0.62, "color": col, "life": 0.42})
			for e in enemies.duplicate():
				if not is_instance_valid(e):
					continue
				var rel: Vector2 = (e.global_position - pp).rotated(-cang)
				if rel.x > -12.0 and rel.x < clen + e.body_radius \
						and absf(rel.y) < cdepth * 0.5 + e.body_radius:
					e.take_hit(dmg, {"knock": knock, "from": pp, "stun": 0.15})
					spawn_vfx("line", {"pos": e.global_position, "angle": cang, "length": 180.0,
						"width": 9.0, "color": col, "life": 0.24})
		"line":
			# летящая линия через всю карту (Эсканор)
			var fl := Node2D.new()
			fl.set_script(FlyLineScript)
			fl.setup(self, {"pos": pp + dir * 30.0, "dir": dir,
				"length": float(ab.get("length", 2600.0)) * am,
				"width": float(ab.get("width", 46.0)) * am,
				"speed": float(ab.get("speed", 1500.0)), "dmg": dmg, "knock": knock, "color": col})
			_fx_root.add_child(fl)
			AudioManager.play_sfx(ab.get("sfx", "sfx_holy"), -2.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 96.0, "width": 9.0, "life": 0.35})
			spawn_vfx("flash", {"pos": pp + dir * 30.0, "color": col, "angle": dir.angle(),
				"radius": 92.0, "life": 0.32})
		"sun_throw":
			# Эсканор: солнце вспыхивает над головой, затем летит по дуге и взрывается
			var sun := Node2D.new()
			sun.set_script(SunScript)
			sun.setup(self, {"player": pl, "dmg": dmg,
				"radius": float(ab.get("radius", 150.0)) * am,
				"range": float(ab.get("range", 520.0)) * am,
				"spawn_time": float(ab.get("spawn_time", 0.35)),
				"flight_time": float(ab.get("flight_time", 0.8)),
				"arc": float(ab.get("arc", 110.0)) * am,
				"knock": knock,
				"scale": float(ab.get("scale", 1.3)),
				"sprite": ab.get("sprite", "sun"), "color": col,
				"sfx": String(ab.get("sfx", "sfx_fireball"))})
			_fx_root.add_child(sun)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 96.0, "width": 8.0, "life": 0.4})
			AudioManager.play_sfx("sfx_cast", -5.0, 1.1)
			say(pp, String(ab.name), col)
		"time_stop":
			# активация способности синхронна со звуком таймстопа: звук и заморозка — в один кадр
			AudioManager.play_sfx(ab.get("sfx", "sfx_timestop"), -1.0, 1.0, true)
			_stop_time(float(ab.get("duration", 3.0)))
			AudioManager.play_sfx("sfx_wryyy", -3.0, 1.0, true)
			say(pp, "ZA WARUDO! Время остановлено!", col)
		"time_stop_knives":
			AudioManager.play_sfx(ab.get("sfx", "sfx_timestop"), -3.0, 1.0, true)
			_stop_time(float(ab.get("duration", 3.0)))
			_spawn_pending_knives(int(ab.get("count", 12)), dmg, col)
			AudioManager.play_sfx("sfx_wryyy", -4.0, 1.05, true)
			say(pp, "ZA WARUDO! Ножи уже в воздухе…", col)
		"steamroller":
			var starget := _cluster_center()
			var srad := float(ab.get("radius", 185.0)) * am
			spawn_zone({"pos": starget, "shape": "circle", "radius": srad, "duration": 0.75,
				"telegraph": true, "color": Color(1.0, 0.75, 0.25, 0.55)})
			_schedule(0.75, "steamroller_drop", [starget, srad, dmg, col])
			AudioManager.play_sfx(ab.get("sfx", "sfx_roadroller"), -2.0, 1.0)
			say(pp, "РОАДО РОЛЛЕРО ДА!", col)
		"punch_barrage":
			var prad := float(ab.get("radius", 170.0)) * am
			var pdur := float(ab.get("duration", 1.3))
			var ptick := float(ab.get("tick", 0.075))
			var center: Vector2 = pp + dir * prad * 0.55
			var n_punches := int(pdur / maxf(ptick, 0.02))
			AudioManager.play_sfx(ab.get("sfx", "sfx_muda"), -2.0, 1.05)
			spawn_zone({"pos": center, "shape": "circle", "radius": prad, "duration": pdur, "tick": 0.13,
				"dmg": dmg, "color": col, "knock": 26.0, "ring": true})
			for i in range(n_punches):
				_schedule(ptick * float(i), "punch_fx", [center, prad, col])
			say(pp, "МУДА МУДА МУДА!", col)
		"summon_stand":
			spawn_stand(String(ab.get("stand", "stand_world")), float(ab.get("duration", 18.0)), col)
			AudioManager.play_sfx(ab.get("sfx", "sfx_stand"), -2.0)
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 140.0, "width": 9.0, "life": 0.5})
			say(pp, String(ab.name) + "!", col)
		"time_skip":
			AudioManager.play_sfx(ab.get("sfx", "sfx_timeskip"), -2.0)
			spawn_vfx("flash", {"pos": pp, "color": col, "angle": 0.0, "radius": 150.0, "life": 0.35})
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 420.0, "width": 14.0, "life": 0.7})
			shake(9.0, 0.4)
			say(pp, "Время стёрто!", col)
			_skip_time(float(ab.get("seconds", 10.0)))
		"invuln":
			var idur := float(ab.get("duration", 5.0))
			pl.invuln = maxf(pl.invuln, idur)
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -4.0)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 130.0, "width": 9.0, "life": 0.6})
			spawn_vfx("burst", {"pos": pp, "color": col, "radius": 100.0, "width": 7.0, "life": 0.45})
			say(pp, "Неуязвимость %.0f с" % idur, col)
		"global_slow":
			var sdur := float(ab.get("duration", 8.0))
			enemy_slow_time = maxf(enemy_slow_time, sdur)
			enemy_slow_factor = clampf(float(ab.get("slow", 0.5)), 0.15, 1.0)
			AudioManager.play_sfx(ab.get("sfx", "sfx_timeskip"), -4.0, 0.8)
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 700.0, "width": 16.0, "life": 0.9})
			say(pp, "Время замедлено!", col)
		"doppio":
			var ddur := float(ab.get("duration", 5.0))
			no_attack_time = maxf(no_attack_time, ddur)
			pl.set_persona("doppio", ddur)
			AudioManager.play_sfx(ab.get("sfx", "sfx_cast"), -4.0, 1.15)
			spawn_vfx("flash", {"pos": pp, "color": col, "angle": 0.0, "radius": 110.0, "life": 0.3})
			spawn_vfx("ring", {"pos": pp, "color": col, "radius": 150.0, "width": 8.0, "life": 0.5})
			say(pp, "Доппио! Враги не атакуют %.0f с" % ddur, col)
		_:
			return false
	return true


func _beam_hit(pos: Vector2, dir: Vector2, length: float, width: float, dmg: float, knock: float,
		stun: float, col: Color) -> void:
	var perp := dir.orthogonal()
	for e in enemies.duplicate():
		if not is_instance_valid(e):
			continue
		var rel: Vector2 = e.global_position - pos
		var along := rel.dot(dir)
		var side := absf(rel.dot(perp))
		if along > -20.0 and along < length + e.body_radius and side < width * 0.5 + e.body_radius:
			e.take_hit(dmg, {"knock": knock, "from": pos, "stun": stun})
			spawn_vfx("hit", {"pos": e.global_position, "color": col, "radius": 46.0, "life": 0.25})


func _melee_repeat(pl: Node2D, ang: float, p_ab: Dictionary, dmg: float) -> void:
	if is_instance_valid(pl) and not over:
		melee_swing(pl.global_position, ang, p_ab, dmg, pl)


func _do_multi_slash_at(tgt: Node2D, dmg: float, col: Color, thin := false) -> void:
	if not is_instance_valid(tgt) or not is_instance_valid(player) or over:
		return
	var ang := (tgt.global_position - player.global_position).angle() + randf_range(-0.6, 0.6)
	if thin:
		# тонкие прямые разрезы (Сукуна)
		spawn_vfx("line", {"pos": tgt.global_position, "angle": ang, "length": 230.0, "width": 10.0,
			"color": col, "life": 0.24})
		spawn_vfx("line", {"pos": tgt.global_position, "angle": ang + PI * 0.5, "length": 190.0,
			"width": 8.0, "color": col, "life": 0.24})
	else:
		spawn_vfx("slash", {"pos": tgt.global_position, "angle": ang, "arc": 1.7, "radius": 104.0,
			"color": col, "width": 8.0, "life": 0.22, "big": true})
	tgt.take_hit(dmg, {"knock": 20.0, "from": player.global_position})
	AudioManager.play_sfx("sfx_cleave" if thin else "sfx_slash", -8.0, 1.25)


func _exec_tick(per: int, col: Color) -> void:
	if over or not is_instance_valid(player):
		return
	var pool := []
	for e in enemies:
		if is_instance_valid(e) and not e.is_boss:
			pool.append(e)
	var ppos: Vector2 = player.global_position
	pool.sort_custom(func(a, b): return ppos.distance_to(a.global_position) < ppos.distance_to(b.global_position))
	for i in range(mini(per, pool.size())):
		var e2: Node2D = pool[i]
		spawn_vfx("slash", {"pos": e2.global_position, "angle": randf() * TAU, "arc": 1.8,
			"radius": 90.0, "color": col, "width": 7.0, "life": 0.3})
		e2.hp = 0.0
		e2.die()
	for e3 in enemies:
		if is_instance_valid(e3) and e3.is_boss:
			e3.take_hit(e3.max_hp * 0.02, {})
	AudioManager.play_sfx("sfx_slash", -6.0, 0.85)



# ------------------------------------------------------------- уровни и HUD
func _hud_hp(hp: float, max_hp: float) -> void:
	_hud.set_hp(hp, max_hp)


func _hud_xp(xp: int, needed: int, level: int) -> void:
	_hud.set_xp(xp, needed, level)


func _on_leveled_up(_level: int) -> void:
	_pending_levels += 1
	AudioManager.play_sfx("sfx_levelup", -6.0)
	if not _choosing:
		_start_choice()


func _start_choice() -> void:
	var choices := _roll_choices()
	if choices.is_empty():
		_pending_levels = 0
		return
	_last_choices = choices
	_choosing = true
	get_tree().paused = true
	_levelup.show_choices(choices)


func _roll_choices() -> Array:
	# Взвешенный выбор по редкости: обычные попадаются часто, легендарные — редко.
	# Чем выше уровень героя, тем чуть чаще выпадают редкие/эпические/легендарные.
	var avail := []
	for id in GameData.upgrades:
		var u: Dictionary = GameData.upgrades[id]
		var lv := int(stat_levels.get(id, 0))
		if lv >= int(u.max):
			continue
		var rarity := String(u.get("rarity", "common"))
		var w: float = float(GameData.RARITY_WEIGHTS.get(rarity, 100.0))
		if rarity != "common":
			w *= 1.0 + float(player.level) * 0.02
		avail.append({"id": id, "next_level": lv + 1, "weight": w})
	var out := []
	while out.size() < 3 and not avail.is_empty():
		var total := 0.0
		for a in avail:
			total += float(a.weight)
		var roll := randf() * total
		var pick := 0
		for i in range(avail.size()):
			roll -= float(avail[i].weight)
			if roll <= 0.0:
				pick = i
				break
		out.append({"id": avail[pick].id, "next_level": avail[pick].next_level})
		avail.remove_at(pick)
	return out


func _apply_upgrade(id: String) -> void:
	var u: Dictionary = GameData.upgrades[id]
	player.apply_stat(u.stat, float(u.value))
	stat_levels[id] = int(stat_levels.get(id, 0)) + 1
	_pending_levels -= 1
	if _pending_levels > 0:
		_start_choice()
	else:
		_choosing = false
		get_tree().paused = false


func _on_died() -> void:
	_end(false)


# ------------------------------------------------------------- финал
func _end(win: bool) -> void:
	if over:
		return
	over = true
	result = "win" if win else "lose"
	paused_by_user = false
	if _pause_menu != null:
		_pause_menu.close()
	if _touch != null:
		_touch.visible = false
	AudioManager.set_game_paused(false)
	get_tree().paused = true
	if _levelup != null and _levelup.has_method("hide_choices"):
		_levelup.hide_choices()
	AudioManager.stop_music()
	AudioManager.play_sfx("sfx_levelup" if win else "sfx_death", -2.0)
	_end_layer = CanvasLayer.new()
	_end_layer.layer = 30
	_end_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_end_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	center.add_child(vb)
	var title := Label.new()
	title.text = "ПОБЕДА!" if win else "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.98, 0.85, 0.4) if win else Color(0.92, 0.3, 0.3))
	vb.add_child(title)
	var stats := Label.new()
	stats.text = "Время: %02d:%02d   Убийств: %d   Уровень: %d\nЛокация: %s · Персонаж: %s" % [
		int(time) / 60, int(time) % 60, kills, player.level, loc.name,
		GameData.characters[GameData.selected_class].name]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 20)
	vb.add_child(stats)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	var again := Button.new()
	again.text = "Ещё раз"
	again.custom_minimum_size = Vector2(180, 52)
	again.add_theme_font_size_override("font_size", 20)
	again.pressed.connect(_restart)
	row.add_child(again)
	var menu := Button.new()
	menu.text = "В меню"
	menu.custom_minimum_size = Vector2(180, 52)
	menu.add_theme_font_size_override("font_size", 20)
	menu.pressed.connect(_to_menu)
	row.add_child(menu)


func _restart() -> void:
	paused_by_user = false
	AudioManager.set_game_paused(false)
	AudioManager.stop_voices()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _to_menu() -> void:
	paused_by_user = false
	AudioManager.set_game_paused(false)
	AudioManager.stop_voices()
	AudioManager.stop_music()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")







