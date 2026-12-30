extends CanvasLayer
## Экран выбора улучшения при повышении уровня. Работает на паузе.

signal chosen(id: String)

var _root: Control
var _cards: HBoxContainer


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.68)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 18)
	center.add_child(panel)
	var title := Label.new()
	title.text = "НОВЫЙ УРОВЕНЬ!  Выбери улучшение"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.4))
	panel.add_child(title)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 16)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(_cards)


func hide_choices() -> void:
	if _root != null:
		_root.visible = false


func show_choices(choices: Array) -> void:
	for c in _cards.get_children():
		c.queue_free()
	for ch in choices:
		_cards.add_child(_card(ch))
	_root.visible = true


func _card(ch: Dictionary) -> Button:
	var id: String = ch.id
	var u: Dictionary = GameData.upgrades[id]
	var b := Button.new()
	b.custom_minimum_size = Vector2(240, 250)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	b.add_child(vb)
	var tex := TextureRect.new()
	var path := GameData.icon_path(u.get("icon", "icon_orb"))
	if ResourceLoader.exists(path):
		tex.texture = load(path)
	tex.custom_minimum_size = Vector2(64, 64)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tc := CenterContainer.new()
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.add_child(tex)
	vb.add_child(tc)
	var nm := Label.new()
	nm.text = u.name
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 19)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(nm)
	var lv := Label.new()
	lv.text = "Уровень %d / %d" % [ch.next_level, u.max]
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_font_size_override("font_size", 13)
	lv.add_theme_color_override("font_color", Color(0.6, 0.85, 0.9))
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lv)
	var ds := Label.new()
	ds.text = u.desc
	ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ds.add_theme_font_size_override("font_size", 13)
	ds.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(ds)
	b.pressed.connect(_on_pick.bind(id))
	return b


func _on_pick(id: String) -> void:
	AudioManager.play_sfx("sfx_ui", -6.0)
	_root.visible = false
	chosen.emit(id)
