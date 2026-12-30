extends Node
## Смоук-тест: прогоняет все 11 персонажей, их 5 способностей, рывок,
## спавн мобов и босса. Запуск:
##   godot --headless --path . res://tools/smoke_test.tscn
## Ловит ошибки времени выполнения в GDScript (вывод в консоль/лог).

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	_check_keybinds()
	var chars: Array = GameData.characters.keys()
	var locs: Array = GameData.locations.keys()
	for i in range(chars.size()):
		await _run_case(String(chars[i]), String(locs[i % locs.size()]), true)
	for i in range(locs.size()):
		await _run_case("warrior", String(locs[i]), false)
	print("SMOKE: done, chars=", GameData.characters.size(), " locs=", GameData.locations.size())
	get_tree().quit()


## Проверка переназначения клавиш (настройки → управление).
func _check_keybinds() -> void:
	var before: int = int(AudioManager.keybinds.get("dash", 0))
	AudioManager.set_keybind("dash", KEY_E)
	var evs: Array = InputMap.action_get_events("dash")
	var ok := evs.size() > 0 and (evs[0] as InputEventKey).physical_keycode == KEY_E
	if not ok:
		print("SMOKE FAIL: keybind dash -> E not applied")
	AudioManager.set_keybind("dash", before)
	var evs2: Array = InputMap.action_get_events("dash")
	if evs2.size() == 0 or (evs2[0] as InputEventKey).physical_keycode != before:
		print("SMOKE FAIL: keybind restore failed")
	print("SMOKE ok: keybinds (dash=", OS.get_keycode_string(before), ")")


func _run_case(cls: String, loc: String, fast: bool) -> void:
	GameData.selected_class = cls
	GameData.selected_location = loc
	var ps: PackedScene = load("res://scenes/game.tscn")
	if ps == null:
		print("SMOKE FAIL: no game.tscn")
		return
	var g = ps.instantiate()
	add_child(g)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pl = g.player
	if pl == null:
		print("SMOKE FAIL: no player for ", cls, " / ", loc)
		g.queue_free()
		return
	# уровень не мешает тесту (иначе игра встанет на паузе выбора карточки)
	pl.xp_needed = 999999
	# применяем все карточки прокачки — проверка новых механик (крит, яд, щит, метеор и т.д.)
	for id in GameData.upgrades:
		var u: Dictionary = GameData.upgrades[id]
		pl.apply_stat(String(u.stat), float(u.value))
	# мобы всех типов локации
	var ids: Array = g.loc.enemies
	for i in range(15):
		var pos: Vector2 = pl.global_position + Vector2.RIGHT.rotated(TAU * float(i) / 15.0) * randf_range(90.0, 220.0)
		g.spawn_enemy_at(ids[i % ids.size()], pos)
	await get_tree().physics_frame
	# все 5 способностей по очереди (подготовка → срабатывание)
	# у Дио/Диаволо способности 1-4 требуют призванный стенд — сначала жмём 5
	var order := [0, 1, 2, 3, 4]
	for ab in pl.abilities:
		if ab.get("needs_stand", false):
			order = [4, 0, 1, 2, 3]
			break
	for i in order:
		pl.ability_cd[i] = 0.0
		pl._try_ability(i)
		await get_tree().physics_frame
		await get_tree().physics_frame
		if pl._cast_left > 0.0:
			pl._cast_left = 0.001  # ускоряем «зарядку» в тесте
		for k in range(4):
			await get_tree().physics_frame
		if pl._dash_left > 0.0:
			for k in range(30):
				await get_tree().physics_frame
				if pl._dash_left <= 0.0:
					break
	# после призыва стенда он должен быть активен
	if cls in ["dio", "diavolo"] and not pl.stand_active:
		print("SMOKE FAIL: stand not active for ", cls)
	# кадр-перемотка не должна ломать врагов (Диаволо, способность 1)
	if g.time_stop_time > 0.0 or g.no_attack_time > 0.0:
		print("SMOKE ok: time fx ", cls, " stop=", g.time_stop_time, " noatk=", g.no_attack_time)
	# РЕГРЕССИЯ: после рывка-способности обычный рывок обязан работать
	if pl._dash_strike:
		print("SMOKE FAIL: _dash_strike stuck after ability ", cls)
	pl.dash_cd = 0.0
	pl._dash_left = 0.0
	pl._try_dash(Vector2.RIGHT)
	if pl.dash_cd <= 0.0:
		print("SMOKE FAIL: dash blocked after abilities for ", cls)
	for k in range(20):
		await get_tree().physics_frame
	# обычная атака (несколько циклов)
	for k in range(60):
		await get_tree().physics_frame
	# босс и его паттерны
	if not g.boss_spawned:
		g._spawn_boss()
	if not fast:
		for k in range(420):
			await get_tree().physics_frame
			if g.over:
				break
	else:
		for k in range(30):
			await get_tree().physics_frame
	# принудительное завершение
	if not g.over:
		if is_instance_valid(g.boss):
			g._on_boss_killed(g.boss)
		else:
			g._end(true)
	await get_tree().process_frame
	g.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	get_tree().paused = false
	print("SMOKE ok: ", cls, " / ", loc)
