extends Node
## Авто-прогон для проверки баланса: бот сам бегает, бьёт, кастует способности
## и выбирает карточки прокачки. Печатает статистику по каждому персонажу.
## Запуск:  godot --headless --path . res://tools/balance_test.tscn -- [time_scale] [locs]
##   time_scale — ускорение симуляции (по умолчанию 5.0)
##   locs       — дополнительно прогнать воина по всем локациям

const PICK_PRIORITY := [
	"crit", "double", "meteor", "immortal", "rewind", "vampirism", "power", "haste",
	"rage", "bloodthirst", "chain", "hit_shield", "burn", "poison", "hit_slow",
	"blood_feast", "collector", "vitality", "wisdom", "reach", "swift",
	"magnet_field", "magnet", "regen", "agility",
]

var _args: Array = []
var _tscale := 5.0
var _strafe_side := 1.0
var _strafe_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_args = OS.get_cmdline_user_args()
	if _args.size() > 0:
		_tscale = float(String(_args[0]))
	Engine.time_scale = _tscale
	await get_tree().process_frame
	var chars: Array = GameData.characters.keys()
	var locs: Array = GameData.locations.keys()
	print("BALANCE start scale=", _tscale)
	for i in range(chars.size()):
		await _run_case(String(chars[i]), String(locs[i % locs.size()]))
	if _args.size() > 1 and String(_args[1]) == "locs":
		for li in range(locs.size()):
			await _run_case("warrior", String(locs[li]))
	Engine.time_scale = 1.0
	print("BALANCE: done")
	get_tree().quit()


func _run_case(cls: String, loc: String) -> void:
	GameData.selected_class = cls
	GameData.selected_location = loc
	var g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pl = g.player
	var min_hp: float = float(pl.hp)
	var max_enemies := 0
	var boss_seen_at := -1.0
	while not g.over and g.time < 340.0:
		await get_tree().physics_frame
		if g._choosing:
			_auto_pick(g)
			continue
		if not is_instance_valid(pl):
			break
		_bot_step(g, pl)
		min_hp = minf(min_hp, pl.hp)
		max_enemies = maxi(max_enemies, g.enemies.size())
		if boss_seen_at < 0.0 and is_instance_valid(g.boss):
			boss_seen_at = g.time
	var res := String(g.result)
	if res == "":
		res = "timeout"
	var cards := 0
	for k in g.stat_levels:
		cards += int(g.stat_levels[k])
	var boss_hp := 0.0
	if is_instance_valid(g.boss):
		boss_hp = float(g.boss.hp)
	print("BAL %-8s %-9s | %-7s | t=%5.1f | lvl=%2d | kills=%3d | boss_at=%5.1f | boss_hp=%5.0f | cards=%2d | enemies_max=%3d | dealt=%7.0f | taken=%6.0f | healed=%5.0f | min_hp=%5.1f/%d" % [
		cls, loc, res, g.time, pl.level if is_instance_valid(pl) else 0, g.kills, boss_seen_at,
		boss_hp, cards, max_enemies, pl.stat_dmg_dealt if is_instance_valid(pl) else 0.0,
		pl.stat_dmg_taken if is_instance_valid(pl) else 0.0,
		pl.stat_healed if is_instance_valid(pl) else 0.0, min_hp,
		int(pl.max_hp) if is_instance_valid(pl) else 0])
	g.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	get_tree().paused = false


func _auto_pick(g) -> void:
	var best := ""
	var best_rank := 999
	for ch in g._last_choices:
		var r := PICK_PRIORITY.find(String(ch.id))
		if r < 0:
			r = 99
		if r < best_rank:
			best_rank = r
			best = String(ch.id)
	if best != "":
		g._apply_upgrade(best)


func _bot_step(g, pl) -> void:
	var delta: float = get_physics_process_delta_time()
	var ppos: Vector2 = pl.global_position
	var move := Vector2.ZERO
	var nearest := 1e9
	var near_pos := Vector2.INF
	var has_boss: bool = is_instance_valid(g.boss) and not g.boss.dead
	var boss_pos := Vector2.INF
	if has_boss:
		boss_pos = g.boss.global_position
	for e in g.enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var to: Vector2 = ppos - e.global_position
		var d := to.length()
		if d < nearest:
			nearest = d
			near_pos = e.global_position
		if d < 250.0 and d > 0.5:
			var w := 1.9
			if has_boss:
				w = 0.5 if e == g.boss else 1.1
			move += to / d * pow((250.0 - d) / 250.0, 1.2) * w
	# бой с боссом: держим дистанцию своей атаки и кружим вокруг (уклонение от зон)
	if has_boss:
		var tb: Vector2 = boss_pos - ppos
		var bd2 := tb.length()
		var want := minf(float(pl.basic.range) * 0.86, maxf(float(pl.basic.range) * 0.72, 100.0))
		if bd2 > want:
			move += tb.normalized() * 1.5 * clampf((bd2 - want) / 180.0, 0.25, 1.0)
		_strafe_t += delta
		if _strafe_t > 2.4:
			_strafe_t = 0.0
			_strafe_side = -_strafe_side
		if bd2 < 260.0:
			move += tb.orthogonal().normalized() * 1.1 * _strafe_side
	var c := Vector2.ONE * GameData.ARENA_SIZE * 0.5
	var tc: Vector2 = c - ppos
	if tc.length() > 1250.0:
		move += tc.normalized() * 0.9
	# подбор опыта: бежим к ближайшему кристаллу (если не прижали враги)
	var gem_best = null
	var bd := 900.0
	if g._gems_root != null:
		for gem in g._gems_root.get_children():
			var d2: float = ppos.distance_to(gem.global_position)
			if d2 < bd:
				bd = d2
				gem_best = gem
	if gem_best != null:
		var gw := 1.6 if not has_boss else 0.75
		if nearest < 60.0:
			gw = 0.2
		move += (gem_best.global_position - ppos).normalized() * gw
	# уклонение от телеграф-зон босса (красные круги/полосы)
	if g._fx_root != null:
		for z in g._fx_root.get_children():
			if z.get("_telegraph") != true:
				continue
			var zr: float = float(z._radius) if z._shape == "circle" else 0.0
			var zc: Vector2 = z.global_position
			if z._shape != "circle":
				zr = float(z._size.length()) * 0.5
			var dz: float = ppos.distance_to(zc)
			if dz < zr + 38.0 and dz > 0.5:
				move += (ppos - zc).normalized() * 3.6
		# уклонение от вражеских снарядов (уходим вбок от траектории)
		for p in g._fx_root.get_children():
			if p.get("_enemy_owned") != true or p.get("_dead") == true or p.get("_dir") == null:
				continue
			var pp: Vector2 = p.global_position
			var dp: float = ppos.distance_to(pp)
			if dp < 200.0:
				var pdir: Vector2 = p._dir
				var perp := pdir.orthogonal()
				var side := signf((ppos - pp).dot(perp))
				if absf(side) < 0.01:
					side = 1.0
				move += perp * side * 1.5
				if dp < 85.0:
					move += (ppos - pp).normalized() * 1.4
	if move.length() > 0.01:
		var spd: float = GameData.BASE_SPEED * float(pl.data.speed) * pl.move_mult * pl.buff_speed
		pl.global_position += move.normalized() * spd * delta
	# рывок/телепорт (Q) от опасности — как делал бы живой игрок
	if pl.dash_cd <= 0.0 and pl._cast_left <= 0.0 and pl._dash_left <= 0.0:
		var danger := nearest < 72.0
		if not danger and g._fx_root != null:
			for z in g._fx_root.get_children():
				if z.get("_telegraph") == true and z._shape == "circle" \
						and ppos.distance_to(z.global_position) < float(z._radius) * 0.92:
					danger = true
					break
		if danger:
			var away := Vector2.RIGHT
			if near_pos != Vector2.INF:
				away = (ppos - near_pos).normalized()
			if move.length() > 0.01:
				away = (away + move.normalized() * 0.6).normalized()
			pl.aim_override = away
			pl._try_dash(away)
	# прицел: босс, иначе ближайший враг (вместо мыши, которой нет в headless)
	if has_boss:
		pl.aim_override = (boss_pos - ppos).normalized()
	elif near_pos != Vector2.INF:
		pl.aim_override = (near_pos - ppos).normalized()
	else:
		pl.aim_override = Vector2.ZERO
	# способности: кастуем, когда враг близко (или стенд/бафф — сразу)
	if pl._cast_left <= 0.0 and pl._dash_left <= 0.0 and not pl.stand_active:
		var idx := _find_stand_ability(pl)
		if idx >= 0 and pl.ability_cd[idx] <= 0.0:
			pl._try_ability(idx)
			return
	if pl._cast_left <= 0.0 and pl._dash_left <= 0.0:
		for i in range(pl.abilities.size()):
			if pl.ability_cd[i] > 0.0:
				continue
			var ab: Dictionary = pl.abilities[i]
			if ab.get("needs_stand", false) and not pl.stand_active:
				continue
			var kind := String(ab.get("kind", ""))
			var always := kind in ["buff", "summon_stand"]
			if always or nearest < 360.0:
				pl._try_ability(i)
				break


func _find_stand_ability(pl) -> int:
	for i in range(pl.abilities.size()):
		if String(pl.abilities[i].get("kind", "")) == "summon_stand":
			return i
	return -1
