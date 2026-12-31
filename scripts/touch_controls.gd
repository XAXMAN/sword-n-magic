extends CanvasLayer
## Экранное тач-управление (Android): два джойстика (левый — движение, правый — прицел)
## и кнопки: рывок, способности 1–5, пауза. Кнопки/джойстики рисуются кодом.
## Создаётся только на устройствах с сенсорным экраном.

const JOY_L := Vector2(176, 548)     # центр левого джойстика (логические 1280x720)
const JOY_R := Vector2(1104, 548)    # центр правого джойстика (прицел)
const JOY_RADIUS := 96.0
const KNOB_RADIUS := 38.0
const DASH_POS := Vector2(336, 604)
const DASH_RADIUS := 48.0
const ABILITY_Y := 382.0
const ABILITY_X0 := 866.0
const ABILITY_STEP := 76.0
const ABILITY_RADIUS := 35.0
const PAUSE_POS := Vector2(1216, 300)
const PAUSE_RADIUS := 30.0

var game: Node2D
var player: Node2D
var _canvas: Control
var _buttons: Array = []
var _icons := {}
var _move_id := -1
var _aim_id := -1
var _move_origin := Vector2.ZERO
var _aim_origin := Vector2.ZERO
var _move_vec := Vector2.ZERO
var _aim_vec := Vector2.ZERO
var _move_pos := Vector2.ZERO
var _aim_pos := Vector2.ZERO
var _pressed := {}          # action -> время подсветки
var _pressed_ids := {}      # index касания -> true (нажатие на кнопку)


func setup(g: Node2D, pl: Node2D) -> void:
	game = g
	player = pl
	layer = 12
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.draw.connect(_on_draw)
	_build_buttons()
	if is_instance_valid(player):
		player.use_touch = true


func _build_buttons() -> void:
	_buttons.clear()
	_buttons.append({"pos": DASH_POS, "r": DASH_RADIUS, "action": "dash", "icon": "icon_dash",
		"color": Color(0.75, 0.9, 1.0), "label": "РЫВОК"})
	var abilities: Array = player.abilities if is_instance_valid(player) else []
	for i in range(mini(5, abilities.size())):
		var ab: Dictionary = abilities[i]
		_buttons.append({"pos": Vector2(ABILITY_X0 + ABILITY_STEP * float(i), ABILITY_Y),
			"r": ABILITY_RADIUS, "action": "ability_%d" % (i + 1),
			"icon": String(ab.get("icon", "icon_orb")), "color": ab.get("color", Color.WHITE),
			"label": str(i + 1)})
	_buttons.append({"pos": PAUSE_POS, "r": PAUSE_RADIUS, "action": "pause", "icon": "",
		"color": Color(0.96, 0.86, 0.45), "label": ""})
	for b in _buttons:
		var icon_name := String(b.icon)
		if icon_name != "" and not _icons.has(icon_name):
			var path := GameData.icon_path(icon_name)
			if ResourceLoader.exists(path):
				_icons[icon_name] = load(path)


func _process(delta: float) -> void:
	for k in _pressed.keys():
		_pressed[k] = float(_pressed[k]) - delta
		if float(_pressed[k]) <= 0.0:
			_pressed.erase(k)
	if is_instance_valid(player):
		player.use_touch = true
		player.touch_move = _move_vec
		player.touch_aim = _aim_vec
	if _canvas != null:
		_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or game == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_drag(event.index, event.position)


func _touch_down(index: int, pos: Vector2) -> void:
	for b in _buttons:
		if pos.distance_to(b.pos) <= float(b.r) + 14.0:
			_pressed_ids[index] = true
			_press(String(b.action))
			return
	var half: float = 640.0
	if pos.x < half:
		if _move_id == -1:
			_move_id = index
			_move_origin = pos
			_move_pos = pos
			_move_vec = Vector2.ZERO
	else:
		if _aim_id == -1:
			_aim_id = index
			_aim_origin = pos
			_aim_pos = pos


func _touch_drag(index: int, pos: Vector2) -> void:
	if index == _move_id:
		_move_pos = pos
		_move_vec = ((pos - _move_origin) / JOY_RADIUS).limit_length(1.0)
	elif index == _aim_id:
		_aim_pos = pos
		_aim_vec = ((pos - _aim_origin) / JOY_RADIUS).limit_length(1.0)


func _touch_up(index: int) -> void:
	_pressed_ids.erase(index)
	if index == _move_id:
		_move_id = -1
		_move_vec = Vector2.ZERO
	elif index == _aim_id:
		_aim_id = -1
		# прицел остаётся в последнем направлении, пока игрок снова не тронет джойстик


func _press(action: String) -> void:
	_pressed[action] = 0.14
	match action:
		"pause":
			if game.has_method("_toggle_pause"):
				game._toggle_pause()
		"dash":
			player._try_dash(Vector2.ZERO)
		_:
			if action.begins_with("ability_"):
				player._try_ability(int(action.get_slice("_", 1)) - 1)


# ------------------------------------------------------------- отрисовка
func _on_draw() -> void:
	if _canvas == null:
		return
	# --- левый джойстик (движение)
	var lc: Vector2 = JOY_L if _move_id == -1 else _move_origin
	_draw_stick(lc, _move_vec, Color(0.55, 0.9, 1.0))
	# --- правый джойстик (прицел)
	var rc: Vector2 = JOY_R if _aim_id == -1 else _aim_origin
	_draw_stick(rc, _aim_vec, Color(1.0, 0.72, 0.62))
	for b in _buttons:
		_draw_button(b)


func _draw_stick(center: Vector2, vec: Vector2, col: Color) -> void:
	var active := _move_id != -1 or _aim_id != -1
	var base_a := 0.10 if active else 0.06
	_canvas.draw_circle(center, JOY_RADIUS, Color(col.r, col.g, col.b, base_a))
	_canvas.draw_arc(center, JOY_RADIUS, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.35), 3.0)
	var knob: Vector2 = center + vec * JOY_RADIUS
	_canvas.draw_circle(knob, KNOB_RADIUS, Color(col.r, col.g, col.b, 0.34))
	_canvas.draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 3.0)


func _draw_button(b: Dictionary) -> void:
	var pos: Vector2 = b.pos
	var r := float(b.r)
	var col: Color = b.color
	var action := String(b.action)
	var hot := _pressed.has(action)
	var fill := Color(0.09, 0.10, 0.15, 0.80 if not hot else 0.95)
	_canvas.draw_circle(pos, r, fill)
	_canvas.draw_arc(pos, r, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.95 if hot else 0.6), 3.5)
	if action == "pause":
		# значок «пауза» — две вертикальные полосы
		_canvas.draw_rect(Rect2(pos.x - 12.0, pos.y - 14.0, 8.0, 28.0), col)
		_canvas.draw_rect(Rect2(pos.x + 4.0, pos.y - 14.0, 8.0, 28.0), col)
		return
	var tex: Texture2D = _icons.get(String(b.icon), null)
	var font := ThemeDB.fallback_font
	if tex != null:
		var side := r * 1.36
		_canvas.draw_texture_rect(tex, Rect2(pos.x - side * 0.5, pos.y - side * 0.5, side, side), false)
	if font == null:
		return
	var label := String(b.label)
	if tex == null:
		_canvas.draw_string(font, Vector2(pos.x - r, pos.y + 8.0), label,
			HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 20, col.lerp(Color.WHITE, 0.3))
	_canvas.draw_string(font, Vector2(pos.x - r, pos.y + r + 16.0), label,
		HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 14, Color(0.92, 0.93, 1.0, 0.85))
