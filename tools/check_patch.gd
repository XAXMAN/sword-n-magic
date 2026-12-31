extends Node
## Быстрая проверка правок версии 1.3.0: пауза, домен Сукуны, замедление Диаволо
## (космос + скорость героя не меняется), синхронизация Дио, рост мышц Эсканора, босс на 5:00.
## Запуск:  godot --headless --path . res://tools/check_patch.tscn

var fails := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("CHECK ok: ", msg)
	else:
		fails += 1
		print("CHECK FAIL: ", msg)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	# --- данные способностей и таймеров
	_ok(absf(GameData.BOSS_TIME - 300.0) < 0.01, "BOSS_TIME = 300 (босс на 5:00)")
	var suk: Dictionary = GameData.characters["sukuna"].abilities[2]
	_ok(float(suk.duration) > 11.0, "домен Сукуны длится весь звук (%.2f c)" % float(suk.duration))
	var dia: Dictionary = GameData.characters["diavolo"].abilities[2]
	_ok(absf(float(dia.slow) - 0.25) < 0.001, "замедление Диаволо сильнее вдвое (slow=%.2f)" % float(dia.slow))
	_ok(absf(float(dia.duration) - 8.0) < 0.001, "замедление Диаволо 8 секунд")
	_ok(bool(dia.get("cosmic", false)), "у замедления Диаволо есть космическая локация")
	_ok(bool(GameData.characters["escanor"].abilities[4].get("grow_body", false)), "бафф Эсканора растит тело")

	# --- забег за Эсканора: мышцы растут от 5-й способности
	GameData.selected_class = "escanor"
	GameData.selected_location = "forest"
	var g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pl = g.player
	pl.xp_needed = 999999
	var base_scale: Vector2 = pl._sprite.scale
	pl.ability_cd[4] = 0.0
	pl._try_ability(4)
	pl._cast_left = 0.001
	for i in range(120):
		await get_tree().physics_frame
	var grown: Vector2 = pl._sprite.scale
	_ok(grown.y > base_scale.y * 1.2, "тело Эсканора выросло (%.2f -> %.2f)" % [base_scale.y, grown.y])

	# --- пауза
	g._set_paused(true)
	_ok(get_tree().paused and g.paused_by_user and g._pause_menu.visible, "пауза включается")
	g._set_paused(false)
	_ok(not get_tree().paused and not g._pause_menu.visible, "пауза снимается")

	# --- скорость героя до замедления времени
	var d1 := await _run_distance(pl, 30)
	# --- замедление Диаволо: враги медленнее, космос, скорость героя та же
	g.cast_ability(dia, pl, 2)
	_ok(absf(g.enemy_slow_factor - 0.25) < 0.001, "множитель скорости врагов 0.25")
	_ok(g.enemy_slow_time > 7.5, "таймер замедления %.2f c" % g.enemy_slow_time)
	var d2 := await _run_distance(pl, 30)
	_ok(absf(d1 - d2) < d1 * 0.03, "скорость героя не изменилась (%.1f vs %.1f px)" % [d1, d2])
	_ok(g._cosmic_alpha > 0.5, "космический фон включился (alpha=%.2f)" % g._cosmic_alpha)
	_ok(g._cosmic_platform.visible, "платформа под героем видна")

	# --- Дио: заморозка стартует сразу вместе со звуком таймстопа
	var dio_ab: Dictionary = GameData.characters["dio"].abilities[0]
	var before: float = g.time_stop_time
	g.cast_ability(dio_ab, pl, 0)
	_ok(g.time_stop_time > before and g.time_stop_time > 2.0,
		"заморозка Дио включилась синхронно (%.2f c)" % g.time_stop_time)
	# --- Эсканор, 3-я способность: солнце вспыхивает над головой и летит во врага
	pl.aim_override = Vector2.RIGHT
	var target_enemy: Node2D = g.spawn_enemy_at("rat", pl.global_position + Vector2(540, -78))
	for i in range(2):
		await get_tree().physics_frame
	var rat_hp: float = target_enemy.hp
	pl.ability_cd[2] = 0.0
	pl._try_ability(2)
	pl._cast_left = 0.001
	for i in range(8):
		await get_tree().physics_frame
	var sun_node: Node2D = null
	for ch in g._fx_root.get_children():
		if ch.get("_phase") == "spawn":
			sun_node = ch
			break
	_ok(sun_node != null, "«Бросок солнца»: солнце появилось (фаза spawn)")
	if sun_node != null:
		var above: float = pl.global_position.y - sun_node.global_position.y
		_ok(above > 40.0, "солнце висит над головой (выше на %.0f px)" % above)
		for i in range(20):
			await get_tree().physics_frame
		_ok(sun_node.get("_phase") == "fly", "солнце брошено (фаза fly)")
		for i in range(70):
			await get_tree().physics_frame
		_ok(not is_instance_valid(sun_node), "солнце взорвалось и исчезло")
	_ok(not is_instance_valid(target_enemy) or target_enemy.hp < rat_hp,
		"взрыв солнца ранил врага")
	pl.aim_override = Vector2.ZERO
	print("CHECK: done, fails=", fails)
	g.queue_free()
	await get_tree().process_frame
	get_tree().paused = false
	get_tree().quit()


## Гоняет героя по прямой touch-джойстиком и возвращает пройденное расстояние.
func _run_distance(pl: Node2D, frames: int) -> float:
	pl.use_touch = true
	pl.touch_move = Vector2(1, 0)
	pl.touch_aim = Vector2(1, 0)
	var start: Vector2 = pl.global_position
	for i in range(frames):
		await get_tree().physics_frame
	var moved: float = pl.global_position.x - start.x
	pl.touch_move = Vector2.ZERO
	return moved
