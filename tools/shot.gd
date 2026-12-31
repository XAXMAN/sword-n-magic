extends Node
## Снимает скриншот игровой сцены (для визуальной проверки).
## Запуск:  godot --path . res://tools/shot.tscn -- <класс> <локация> <файл.png>

var _args: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_args = OS.get_cmdline_user_args()
	var cls := "warrior"
	var loc := "forest"
	var out_path := "C:/Users/HP/shot.png"
	if _args.size() > 0:
		cls = String(_args[0])
	if _args.size() > 1:
		loc = String(_args[1])
	if _args.size() > 2:
		out_path = String(_args[2])
	GameData.selected_class = cls
	GameData.selected_location = loc
	if cls == "menu" or cls == "chars" or cls == "settings" or cls == "splash":
		var m = load("res://scenes/main.tscn").instantiate()
		add_child(m)
		if cls == "splash":
			for i in range(6):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var simg: Image = get_viewport().get_texture().get_image()
			if simg != null:
				simg.save_png(out_path)
				print("SHOT saved ", out_path, " ", simg.get_size())
			get_tree().quit()
			return
		for i in range(30):
			await get_tree().process_frame
		if cls == "chars":
			m._show("chars")
		elif cls == "settings":
			m._open_settings()
		for i in range(20):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var mimg: Image = get_viewport().get_texture().get_image()
		if mimg != null:
			mimg.save_png(out_path)
			print("SHOT saved ", out_path, " ", mimg.get_size())
		get_tree().quit()
		return
	# режим "pause": открыть экран паузы забега
	if cls == "pause":
		GameData.selected_class = "warrior"
		GameData.selected_location = "forest"
		var g3 = load("res://scenes/game.tscn").instantiate()
		add_child(g3)
		for i in range(20):
			await get_tree().physics_frame
		g3._set_paused(true)
		for i in range(20):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var pimg: Image = get_viewport().get_texture().get_image()
		if pimg != null:
			pimg.save_png(out_path)
			print("SHOT saved ", out_path, " ", pimg.get_size())
		get_tree().quit()
		return
	# режим "levelup": показать экран выбора карточек (обычные уже взяты — видны редкие+)
	if cls == "levelup":
		GameData.selected_class = "warrior"
		GameData.selected_location = "forest"
		var g2 = load("res://scenes/game.tscn").instantiate()
		add_child(g2)
		g2.player.xp_needed = 999999
		for i in range(20):
			await get_tree().physics_frame
		for id in GameData.upgrades:
			if String(GameData.upgrades[id].get("rarity", "common")) == "common":
				g2.stat_levels[id] = int(GameData.upgrades[id].max)
		g2._pending_levels = 1
		g2._start_choice()
		for i in range(12):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var limg: Image = get_viewport().get_texture().get_image()
		if limg != null:
			limg.save_png(out_path)
			print("SHOT saved ", out_path, " ", limg.get_size())
		get_tree().quit()
		return
	var g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	g.player.max_hp = 99999.0
	g.player.hp = 99999.0
	g.player.xp_needed = 999999
	# 4-й аргумент: "boss" — дождаться телеграфа босса, "ability:N" — какая способность
	var cast_idx := 0
	var want_boss := false
	if _args.size() > 3:
		var extra := String(_args[3])
		if extra.begins_with("ability:"):
			cast_idx = clampi(int(extra.split(":")[1]), 0, 4)
		elif extra == "boss":
			want_boss = true
	await get_tree().physics_frame
	for i in range(20):
		await get_tree().physics_frame
	# мобы вокруг и босс
	var ids: Array = g.loc.enemies
	for i in range(7):
		var ang := TAU * float(i) / 7.0
		var pos: Vector2 = g.player.global_position + Vector2.RIGHT.rotated(ang) * randf_range(170.0, 250.0)
		g.spawn_enemy_at(ids[i % ids.size()], pos)
	if want_boss:
		g._spawn_boss()
		var waited := 0
		while waited < 700:
			await get_tree().physics_frame
			waited += 1
			if is_instance_valid(g.boss) and g.boss._tele.size() > 0:
				break
		for i in range(10):
			await get_tree().physics_frame
	# если способность требует стенд — сначала призываем его
	if cast_idx < g.player.abilities.size() and g.player.abilities[cast_idx].get("needs_stand", false):
		g.player.ability_cd[4] = 0.0
		g.player._try_ability(4)
		for i in range(3):
			await get_tree().physics_frame
		g.player._cast_left = 0.001
		for i in range(8):
			await get_tree().physics_frame
	# способность: сначала кадр подготовки («зарядка» + кат-ин), потом выброс
	g.player.ability_cd[cast_idx] = 0.0
	g.player._try_ability(cast_idx)
	for i in range(6):
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	var cimg: Image = get_viewport().get_texture().get_image()
	if cimg != null:
		cimg.save_png(out_path.replace(".png", "_cast.png"))
	for i in range(2):
		await get_tree().physics_frame
	if g.player._cast_left > 0.0:
		g.player._cast_left = 0.001
	g.player.dash_cd = 0.0
	for i in range(8):
		await get_tree().physics_frame
	# дать эффектам способности устояться (космос Диаволо, рост мышц Эсканора и т.п.)
	for i in range(70):
		await get_tree().physics_frame
	g.player._try_dash(Vector2(1, -0.2))
	for i in range(10):
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SHOT saved ", out_path, " ", img.get_size())
	else:
		print("SHOT failed: no image")
	get_tree().quit()
