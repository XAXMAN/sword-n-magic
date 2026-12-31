extends CanvasLayer
## Экран паузы забега: «Продолжить», «Заново», «Выйти в меню».
## Работает при get_tree().paused = true (process_mode ALWAYS), ловит Esc/кнопку «Назад».

signal resume_pressed
signal restart_pressed
signal menu_pressed

var _root: Control
var _panel: VBoxContainer


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 18)
	center.add_child(_panel)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.45))
	_panel.add_child(title)

	var hint := Label.new()
	hint.text = "Esc — продолжить забег"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.66, 0.72, 0.82))
	_panel.add_child(hint)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 8)
	_panel.add_child(gap)

	_panel.add_child(_button("ПРОДОЛЖИТЬ", Color(0.6, 0.95, 0.7), resume_pressed))
	_panel.add_child(_button("НАЧАТЬ ЗАНОВО", Color(0.75, 0.85, 1.0), restart_pressed))
	_panel.add_child(_button("ВЫЙТИ В МЕНЮ", Color(1.0, 0.62, 0.55), menu_pressed))


func _button(text: String, color: Color, sig: Signal) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 62)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", color)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("sfx_ui", -6.0)
		sig.emit())
	return b


## Открывает экран паузы.
func open() -> void:
	visible = true
	if _panel != null:
		_panel.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_panel, "modulate:a", 1.0, 0.14)


func close() -> void:
	visible = false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Esc (действие pause) — снять паузу
	if event.is_action_pressed("pause") or (event is InputEventKey and event.pressed and not event.echo
			and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("sfx_ui", -8.0)
		resume_pressed.emit()
