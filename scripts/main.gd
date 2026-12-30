extends Control
## Главное меню игры «Sword n Magic»: заставка, меню (Играть / Настройки),
## выбор персонажа и локации, настройки громкости музыки и звука.

var _screens := {}
var _cur := "splash"
var _splash_t := 0.0
var _splash_title: Label
var _splash_sub: Label
var _splash_sprites: Array = []
var _cur_class := "warrior"
var _cur_loc := ""
var _char_cards := {}
var _loc_buttons := {}
var _detail_name: Label
var _detail_desc: Label
var _detail_stats: Label
var _detail_abilities: VBoxContainer
var _detail_sprite: TextureRect
var _music_slider: HSlider
var _sfx_slider: HSlider
var _music_value: Label
var _sfx_value: Label
var _key_buttons := {}
var _awaiting_action := ""
## Слайдшоу фонов (assets/menu/*): экран -> {a, b, paths, idx, t, fading}
var _slides := {}
const SLIDE_INTERVAL := 6.5
const SLIDE_FADE := 1.6


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#0b0d14")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_screens["splash"] = _build_splash()
	_screens["menu"] = _build_menu()
	_screens["chars"] = _build_chars()
	_screens["settings"] = _build_settings()
	AudioManager.play_music("phonk_menu")
	_show("splash")
	_refresh_selection()


func _show(name: String) -> void:
	_cur = name
	for k in _screens:
		_screens[k].visible = (k == name)
	if name != "splash":
		AudioManager.play_sfx("sfx_ui", -8.0)


func _input(event: InputEvent) -> void:
	# --- переназначение клавиши в настройках
	if _awaiting_action != "" and event is InputEventKey and event.pressed and not event.echo:
		var kc: int = int(event.physical_keycode)
		if kc <= 0:
			kc = int(event.keycode)
		get_viewport().set_input_as_handled()
		if kc == KEY_ESCAPE:
			_awaiting_action = ""
			_refresh_key_buttons()
			return
		if kc > 0:
			var act := _awaiting_action
			_awaiting_action = ""
			AudioManager.set_keybind(act, kc)
			AudioManager.play_sfx("sfx_ui", -6.0, 1.2)
			_refresh_key_buttons()
		return
	if _cur == "splash":
		if event is InputEventMouseButton and event.pressed:
			_show("menu")
		elif event is InputEventKey and event.pressed and not event.echo:
			_show("menu")


func _process(delta: float) -> void:
	if _cur == "menu":
		_tick_slideshow("menu", delta)
	elif _cur == "splash":
		_tick_slideshow("splash", delta)
	if _cur == "splash":
		_splash_t += delta
		for i in range(_splash_sprites.size()):
			var s: TextureRect = _splash_sprites[i]
			s.position.y += sin(_splash_t * 2.0 + i) * 0.35
			s.rotation = sin(_splash_t * 1.4 + i * 1.3) * 0.05
		_splash_title.modulate.a = clampf(_splash_t / 0.45, 0.0, 1.0)
		_splash_sub.modulate.a = clampf((_splash_t - 0.35) / 0.5, 0.0, 1.0)
		if _splash_t > 4.0:
			_show("menu")


# ------------------------------------------------------------- фоны-слайдшоу
## Добавляет на экран два слоя с картинками меню, которые плавно сменяют друг друга.
func _add_slideshow(root: Control, screen: String, dim := 0.0) -> void:
	var paths := []
	for nm in GameData.MENU_BACKGROUNDS:
		var p := "res://assets/menu/%s.png" % nm
		if ResourceLoader.exists(p):
			paths.append(p)
	if paths.is_empty():
		return
	var a := TextureRect.new()
	var b := TextureRect.new()
	for tr in [a, b]:
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.scale = Vector2(1.06, 1.06)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.modulate = Color(1, 1, 1, 0)
		root.add_child(tr)
	a.texture = load(paths[0])
	a.modulate = Color(1, 1, 1, 1)
	if dim > 0.0:
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.03, 0.06, dim)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(shade)
	_slides[screen] = {"a": a, "b": b, "paths": paths, "idx": 0, "t": 0.0, "fading": 0.0}


func _tick_slideshow(screen: String, delta: float) -> void:
	if not _slides.has(screen):
		return
	var s: Dictionary = _slides[screen]
	s.t = float(s.t) + delta
	var a: TextureRect = s.a
	var b: TextureRect = s.b
	if float(s.fading) > 0.0:
		s.fading = maxf(0.0, float(s.fading) - delta)
		var k := 1.0 - float(s.fading) / SLIDE_FADE
		b.modulate.a = k
		a.modulate.a = 1.0 - k
		if float(s.fading) <= 0.0:
			a.texture = b.texture
			a.modulate.a = 1.0
			b.modulate.a = 0.0
	# лёгкое «дыхание» картинки, чтобы фон не выглядел статичным
	var yy := -6.0 + sin(float(s.t) * 0.35) * 4.0
	a.position.y = yy
	b.position.y = yy
	if float(s.t) >= SLIDE_INTERVAL and float(s.fading) <= 0.0:
		s.t = 0.0
		s.idx = (int(s.idx) + 1) % s.paths.size()
		b.texture = load(s.paths[int(s.idx)])
		b.modulate.a = 0.0
		s.fading = SLIDE_FADE


# ------------------------------------------------------------- заставка
func _build_splash() -> Control:
	var root := Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#0d1018")
	bg.position = Vector2.ZERO
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	_add_slideshow(root, "splash", 0.42)
	# мягкий градиент снизу (подсветка «сцены»)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.22, 0.18, 0.42, 0.0))
	grad.set_color(1, Color(0.22, 0.18, 0.42, 0.85))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	var band := TextureRect.new()
	band.texture = gtex
	band.position = Vector2(0, 280)
	band.size = Vector2(1280, 440)
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)

	# герои по сторонам (не перекрывают текст)
	var sprites := ["warrior", "dio", "gojo", "sukuna", "diavolo", "sung"]
	for i in range(sprites.size()):
		var path := GameData.sprite_path(sprites[i])
		if not ResourceLoader.exists(path):
			continue
		var tr := TextureRect.new()
		tr.texture = GameData.frame_tex(sprites[i], 8, 4)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size = Vector2(110, 110)
		var left_side := i < 3
		var idx := i % 3
		var x := 56.0 + idx * 10.0 if left_side else 1114.0 - idx * 10.0
		tr.position = Vector2(x, 372.0 + idx * 112.0)
		tr.modulate = Color(1, 1, 1, 0.95)
		root.add_child(tr)
		_splash_sprites.append(tr)

	var title := Label.new()
	title.text = "SWORD n MAGIC"
	title.position = Vector2(140, 150)
	title.size = Vector2(1000, 100)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 86)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.04))
	title.add_theme_constant_override("outline_size", 14)
	root.add_child(title)
	_splash_title = title

	var sub := Label.new()
	sub.text = "Выживи в лесах, горах и комнате отаку — и победи босса\nWASD — движение · Q — рывок · 1–5 — способности"
	sub.position = Vector2(140, 258)
	sub.size = Vector2(1000, 80)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", Color(0.86, 0.9, 0.98))
	root.add_child(sub)
	_splash_sub = sub

	var hint := Label.new()
	hint.text = "нажми любую клавишу / кликни мышью"
	hint.position = Vector2(340, 660)
	hint.size = Vector2(600, 40)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.66, 0.7, 0.8))
	root.add_child(hint)
	return root



# ------------------------------------------------------------- меню
func _build_menu() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("#10131d")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	# фоны-слайдшоу: аниме-тянка, битва с боссом, домен, стенды
	_add_slideshow(root, "menu", 0.5)
	var glow := ColorRect.new()
	glow.color = Color(0.06, 0.07, 0.16, 0.34)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(glow)

	var title := Label.new()
	title.text = "SWORD n MAGIC"
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-420, 70)
	title.size = Vector2(840, 80)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 68)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.04))
	title.add_theme_constant_override("outline_size", 12)
	root.add_child(title)

	var sub := Label.new()
	sub.text = "Экшен-рогалик: 13 персонажей, 4 локации, 4 босса"
	sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	sub.position = Vector2(-420, 156)
	sub.size = Vector2(840, 30)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	root.add_child(sub)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vb.position = Vector2(-160, -40)
	vb.size = Vector2(320, 260)
	vb.add_theme_constant_override("separation", 18)
	root.add_child(vb)
	var play := _big_button("ИГРАТЬ", Color(0.95, 0.8, 0.4))
	play.pressed.connect(func() -> void: _show("chars"))
	vb.add_child(play)
	var settings := _big_button("НАСТРОЙКИ", Color(0.7, 0.8, 0.95))
	settings.pressed.connect(_open_settings)
	vb.add_child(settings)
	var quit := _big_button("ВЫХОД", Color(0.85, 0.5, 0.5))
	quit.pressed.connect(func() -> void: get_tree().quit())
	vb.add_child(quit)

	var foot := Label.new()
	foot.text = "WASD — движение · Q — рывок/телепорт · 1–5 — способности · обычная атака автоматическая"
	foot.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	foot.position = Vector2(-500, -60)
	foot.size = Vector2(1000, 30)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_font_size_override("font_size", 16)
	foot.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78))
	root.add_child(foot)
	return root


func _big_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 64)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", color)
	b.pressed.connect(func() -> void: AudioManager.play_sfx("sfx_ui", -6.0))
	return b



# ------------------------------------------------------------- настройки
func _build_settings() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("#10131d")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var title := Label.new()
	title.text = "НАСТРОЙКИ"
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-300, 40)
	title.size = Vector2(600, 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	root.add_child(title)

	# --- левая колонка: звук
	var panel := VBoxContainer.new()
	panel.position = Vector2(56, 150)
	panel.size = Vector2(560, 300)
	panel.add_theme_constant_override("separation", 22)
	root.add_child(panel)
	var audio_head := Label.new()
	audio_head.text = "ЗВУК"
	audio_head.add_theme_font_size_override("font_size", 22)
	audio_head.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	panel.add_child(audio_head)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 14)
	panel.add_child(row1)
	var l1 := Label.new()
	l1.text = "Музыка"
	l1.custom_minimum_size = Vector2(140, 32)
	l1.add_theme_font_size_override("font_size", 22)
	row1.add_child(l1)
	_music_slider = HSlider.new()
	_music_slider.min_value = 0
	_music_slider.max_value = 100
	_music_slider.step = 1
	_music_slider.value = int(AudioManager.music_volume * 100.0)
	_music_slider.custom_minimum_size = Vector2(330, 32)
	_music_slider.value_changed.connect(_on_music_changed)
	row1.add_child(_music_slider)
	_music_value = Label.new()
	_music_value.text = "%d%%" % int(AudioManager.music_volume * 100.0)
	_music_value.custom_minimum_size = Vector2(70, 32)
	_music_value.add_theme_font_size_override("font_size", 20)
	row1.add_child(_music_value)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	panel.add_child(row2)
	var l2 := Label.new()
	l2.text = "Звуки"
	l2.custom_minimum_size = Vector2(140, 32)
	l2.add_theme_font_size_override("font_size", 22)
	row2.add_child(l2)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0
	_sfx_slider.max_value = 100
	_sfx_slider.step = 1
	_sfx_slider.value = int(AudioManager.sfx_volume * 100.0)
	_sfx_slider.custom_minimum_size = Vector2(330, 32)
	_sfx_slider.value_changed.connect(_on_sfx_changed)
	row2.add_child(_sfx_slider)
	_sfx_value = Label.new()
	_sfx_value.text = "%d%%" % int(AudioManager.sfx_volume * 100.0)
	_sfx_value.custom_minimum_size = Vector2(70, 32)
	_sfx_value.add_theme_font_size_override("font_size", 20)
	row2.add_child(_sfx_value)

	var row3 := HBoxContainer.new()
	row3.alignment = BoxContainer.ALIGNMENT_CENTER
	row3.add_theme_constant_override("separation", 18)
	panel.add_child(row3)
	var test := Button.new()
	test.text = "Проверить звук"
	test.custom_minimum_size = Vector2(220, 52)
	test.add_theme_font_size_override("font_size", 18)
	test.pressed.connect(func() -> void:
		AudioManager.play_sfx("sfx_explosion", 0.0, 1.0)
		AudioManager.play_sfx("sfx_magic", 0.0, 1.0))
	row3.add_child(test)

	# --- правая колонка: назначение клавиш
	var keys_panel := VBoxContainer.new()
	keys_panel.position = Vector2(668, 150)
	keys_panel.size = Vector2(560, 400)
	keys_panel.add_theme_constant_override("separation", 8)
	root.add_child(keys_panel)
	var keys_head := Label.new()
	keys_head.text = "КЛАВИШИ"
	keys_head.add_theme_font_size_override("font_size", 22)
	keys_head.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	keys_panel.add_child(keys_head)
	var hint := Label.new()
	hint.text = "Нажмите на кнопку и затем нужную клавишу. Esc — отмена."
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78))
	keys_panel.add_child(hint)
	for action in AudioManager.KEY_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		keys_panel.add_child(row)
		var lbl := Label.new()
		lbl.text = String(AudioManager.KEY_LABELS.get(action, action))
		lbl.custom_minimum_size = Vector2(300, 34)
		lbl.add_theme_font_size_override("font_size", 18)
		row.add_child(lbl)
		var kb := Button.new()
		kb.custom_minimum_size = Vector2(200, 38)
		kb.focus_mode = Control.FOCUS_NONE
		kb.add_theme_font_size_override("font_size", 18)
		kb.text = AudioManager.key_name(action)
		kb.pressed.connect(_start_rebind.bind(action))
		row.add_child(kb)
		_key_buttons[action] = kb

	# --- нижняя строка кнопок
	var bottom := HBoxContainer.new()
	bottom.position = Vector2(56, 628)
	bottom.add_theme_constant_override("separation", 18)
	root.add_child(bottom)
	var reset := Button.new()
	reset.text = "Сбросить клавиши (Q, 1–5)"
	reset.custom_minimum_size = Vector2(280, 52)
	reset.add_theme_font_size_override("font_size", 17)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		_awaiting_action = ""
		AudioManager.reset_keybinds()
		_refresh_key_buttons()
		AudioManager.play_sfx("sfx_ui", -8.0))
	bottom.add_child(reset)
	var back := Button.new()
	back.text = "Назад"
	back.custom_minimum_size = Vector2(220, 52)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(func() -> void:
		_awaiting_action = ""
		_refresh_key_buttons()
		AudioManager.save_settings()
		_show("menu"))
	bottom.add_child(back)
	return root


## Начинает переназначение клавиши: следующее нажатие будет записано.
func _start_rebind(action: String) -> void:
	_awaiting_action = action
	AudioManager.play_sfx("sfx_ui", -8.0)
	_refresh_key_buttons()


func _refresh_key_buttons() -> void:
	for action in _key_buttons:
		var b: Button = _key_buttons[action]
		if action == _awaiting_action:
			b.text = "Нажмите клавишу…"
			b.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
		else:
			b.text = AudioManager.key_name(action)
			b.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0))


func _open_settings() -> void:
	_music_slider.value = int(AudioManager.music_volume * 100.0)
	_sfx_slider.value = int(AudioManager.sfx_volume * 100.0)
	_refresh_key_buttons()
	_show("settings")


func _on_music_changed(v: float) -> void:
	AudioManager.set_music_volume(v / 100.0)
	_music_value.text = "%d%%" % int(v)
	AudioManager.save_settings()


func _on_sfx_changed(v: float) -> void:
	AudioManager.set_sfx_volume(v / 100.0)
	_sfx_value.text = "%d%%" % int(v)
	AudioManager.save_settings()



# ------------------------------------------------------------- выбор персонажа
func _build_chars() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("#0e1119")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var title := Label.new()
	title.text = "ВЫБОР ПЕРСОНАЖА"
	title.position = Vector2(24, 14)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	root.add_child(title)

	# --- сетка персонажей
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 62)
	scroll.size = Vector2(770, 500)
	root.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for cls in GameData.characters:
		grid.add_child(_char_card(cls))

	# --- панель деталей
	var panel := PanelContainer.new()
	panel.position = Vector2(806, 62)
	panel.size = Vector2(454, 500)
	root.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	panel.add_child(pv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	pv.add_child(head)
	_detail_sprite = TextureRect.new()
	_detail_sprite.custom_minimum_size = Vector2(110, 110)
	_detail_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_detail_sprite)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 22)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(_detail_name)
	_detail_stats = Label.new()
	_detail_stats.add_theme_font_size_override("font_size", 14)
	_detail_stats.add_theme_color_override("font_color", Color(0.7, 0.9, 0.75))
	hv.add_child(_detail_stats)
	_detail_desc = Label.new()
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 13)
	_detail_desc.add_theme_color_override("font_color", Color(0.78, 0.8, 0.85))
	pv.add_child(_detail_desc)
	_detail_abilities = VBoxContainer.new()
	_detail_abilities.add_theme_constant_override("separation", 3)
	pv.add_child(_detail_abilities)

	# --- локации + кнопки
	var loc_label := Label.new()
	loc_label.text = "Локация:"
	loc_label.position = Vector2(20, 580)
	loc_label.add_theme_font_size_override("font_size", 20)
	root.add_child(loc_label)
	var loc_row := HBoxContainer.new()
	loc_row.position = Vector2(140, 576)
	loc_row.add_theme_constant_override("separation", 8)
	root.add_child(loc_row)
	_add_loc_button(loc_row, "", "Случайно")
	for lid in GameData.locations:
		_add_loc_button(loc_row, lid, String(GameData.locations[lid].name))

	var back := Button.new()
	back.text = "Назад"
	back.position = Vector2(20, 640)
	back.size = Vector2(180, 54)
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(func() -> void: _show("menu"))
	root.add_child(back)
	var start := Button.new()
	start.text = "НАЧАТЬ ЗАБЕГ"
	start.position = Vector2(980, 632)
	start.size = Vector2(280, 62)
	start.add_theme_font_size_override("font_size", 24)
	start.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	start.pressed.connect(_start)
	root.add_child(start)
	return root


func _char_card(cls: String) -> Button:
	var data: Dictionary = GameData.characters[cls]
	var b := Button.new()
	b.custom_minimum_size = Vector2(182, 152)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 4
	vb.offset_top = 4
	vb.offset_right = -4
	vb.offset_bottom = -4
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)
	b.add_child(vb)
	var tex := TextureRect.new()
	tex.texture = GameData.frame_tex(data.sprite, 8, 4)
	tex.custom_minimum_size = Vector2(84, 84)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tc := CenterContainer.new()
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.add_child(tex)
	vb.add_child(tc)
	var nm := Label.new()
	nm.text = String(data.name)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 14)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(nm)
	var un := Label.new()
	un.text = String(data.universe)
	un.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	un.add_theme_font_size_override("font_size", 11)
	un.add_theme_color_override("font_color", Color(0.65, 0.72, 0.85))
	un.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(un)
	b.pressed.connect(_select_class.bind(cls))
	_char_cards[cls] = b
	return b



func _add_loc_button(parent: Node, loc_id: String, text: String) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(180, 44)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(_select_location.bind(loc_id))
	parent.add_child(b)
	_loc_buttons[loc_id] = b


func _select_class(cls: String) -> void:
	_cur_class = cls
	for c in _char_cards:
		_char_cards[c].button_pressed = (c == cls)
	_refresh_selection()


func _select_location(loc_id: String) -> void:
	_cur_loc = loc_id
	for l in _loc_buttons:
		_loc_buttons[l].button_pressed = (l == loc_id)
	AudioManager.play_sfx("sfx_ui", -10.0)


func _refresh_selection() -> void:
	var data: Dictionary = GameData.characters[_cur_class]
	_detail_sprite.texture = GameData.frame_tex(data.sprite, 8, 4)
	_detail_name.text = "%s\n%s" % [String(data.name), String(data.universe)]
	_detail_stats.text = "Скорость %.2f · HP %d" % [float(data.speed), int(data.hp)]
	_detail_desc.text = String(data.desc)
	for ch in _detail_abilities.get_children():
		ch.queue_free()
	# обычная атака и рывок
	_detail_abilities.add_child(_ability_row("icon_sword", "Обычная атака: %s" % data.basic.name,
		"авто", Color(0.85, 0.9, 1.0)))
	_detail_abilities.add_child(_ability_row(String(data.dash.get("icon", "icon_dash")),
		"%s: %s" % [AudioManager.key_name("dash"), data.dash.name], "%.1f с" % float(data.dash.cd),
		Color(0.85, 0.9, 1.0)))
	var abilities: Array = data.abilities
	for i in range(abilities.size()):
		var ab: Dictionary = abilities[i]
		_detail_abilities.add_child(_ability_row(String(ab.get("icon", "icon_orb")),
			"%s: %s" % [AudioManager.key_name("ability_%d" % (i + 1)), String(ab.name)],
			"%.1f с" % float(ab.cd), ab.get("color", Color.WHITE)))
	for c in _char_cards:
		_char_cards[c].button_pressed = (c == _cur_class)
	for l in _loc_buttons:
		_loc_buttons[l].button_pressed = (l == _cur_loc)


func _ability_row(icon_name: String, text: String, right_text: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var tex := TextureRect.new()
	var path := GameData.icon_path(icon_name)
	if ResourceLoader.exists(path):
		tex.texture = load(path)
	tex.custom_minimum_size = Vector2(30, 30)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(tex)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(color.r, color.g, color.b).lerp(Color.WHITE, 0.35))
	row.add_child(l)
	var r := Label.new()
	r.text = right_text
	r.add_theme_font_size_override("font_size", 12)
	r.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	row.add_child(r)
	return row


func _start() -> void:
	GameData.selected_class = _cur_class
	GameData.selected_location = _cur_loc
	AudioManager.play_sfx("sfx_cast", -4.0)
	get_tree().change_scene_to_file("res://scenes/game.tscn")




