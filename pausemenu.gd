extends CanvasLayer


const MAIN_MENU_PATH := "res://main_menu.tscn" 
const SAVE_PATH := "user://settings.cfg"

const TEXT := Color("e2e2e4")
const ITEM := Color("1b1b1e")
const BORDER := Color("323236")
const RED := Color("ff4d4a")
const DARK_RED := Color("3b0202")

const MODES := ["Windowed", "Fullscreen", "Borderless"]
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const BUSES := {"master": "Master", "music": "Music", "sfx": "SFX"}

var _settings := {"master": 100, "music": 100, "sfx": 100, "mode": 0, "res": 1}

var _heading: Label
var _main_page: VBoxContainer
var _settings_page: VBoxContainer
var _resume_button: Button
var _menu_button: Button
var _first_slider: HSlider
var _mode_button: Button
var _res_button: Button
var _old_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS 
	layer = 100
	visible = false
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_load_settings()
	_build()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not visible:
			_pause()
		elif _settings_page.visible:
			_show_page(false)
		else:
			_resume()


func _pause() -> void:
	_old_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	visible = true
	_menu_button.text = "Main Menu"
	_show_page(false)


func _resume() -> void:
	_save_settings()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _old_mouse_mode


func _show_page(settings: bool) -> void:
	if not settings:
		_save_settings()
	_main_page.visible = not settings
	_settings_page.visible = settings
	_heading.text = "Settings" if settings else "Game Paused"
	if settings:
		_first_slider.grab_focus()
	else:
		_resume_button.grab_focus()


func _go_to_main_menu() -> void:
	if not ResourceLoader.exists(MAIN_MENU_PATH):
		_menu_button.text = "No main menu yet"
		return
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_PATH)


 
func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _apply_volume(key: String) -> void:
	var index := AudioServer.get_bus_index(BUSES[key])
	if index == -1:
		return
	var amount := int(_settings[key]) / 100.0
	AudioServer.set_bus_mute(index, amount <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(amount, 0.0001)))


func _apply_display() -> void:
	match int(_settings["mode"]):
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var window_size: Vector2i = RESOLUTIONS[int(_settings["res"])]
			DisplayServer.window_set_size(window_size)
			var origin := DisplayServer.screen_get_position()
			DisplayServer.window_set_position(origin + (DisplayServer.screen_get_size() - window_size) / 2)
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _load_settings() -> void:
	var config := ConfigFile.new()
	var found := config.load(SAVE_PATH) == OK
	if found:
		for key in _settings:
			_settings[key] = int(config.get_value("settings", key, _settings[key]))
		_settings["mode"] = clampi(int(_settings["mode"]), 0, MODES.size() - 1)
		_settings["res"] = clampi(int(_settings["res"]), 0, RESOLUTIONS.size() - 1)
	else:
	
		var best := 1000000
		for i in RESOLUTIONS.size():
			var gap := absi(RESOLUTIONS[i].x - DisplayServer.window_get_size().x)
			if gap < best:
				best = gap
				_settings["res"] = i
	for key in BUSES:
		_apply_volume(key)
	if found:
		_apply_display()


func _save_settings() -> void:
	var config := ConfigFile.new()
	for key in _settings:
		config.set_value("settings", key, _settings[key])
	config.save(SAVE_PATH)


func _refresh_display_buttons() -> void:
	var size: Vector2i = RESOLUTIONS[int(_settings["res"])]
	_mode_button.text = "Display Mode:  %s" % MODES[int(_settings["mode"])]
	_res_button.text = "Resolution:  %d x %d" % [size.x, size.y]
	if int(_settings["mode"]) != 0:
		_res_button.text += "  (windowed only)"




func _build() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	gradient.colors = PackedColorArray([
		Color("2b2f32", 0.97), Color("161c28", 0.97), Color("121215", 0.97)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(1, 1)

	var background := TextureRect.new()
	background.texture = texture
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	background.draw.connect(_draw_grid.bind(background))
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	
	var game_name := _label("CAPTCHA\nCONTROL", 36, 7)
	background.add_child(game_name)
	game_name.position = Vector2(40, 32)

	
	var center := CenterContainer.new()
	background.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 34)
	center.add_child(column)

	_heading = _label("Game Paused", 32, 0)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_heading)

	_main_page = _page(column)
	_resume_button = _button(_main_page, "Resume Game", _resume)
	_button(_main_page, "Settings", _show_page.bind(true))
	_menu_button = _button(_main_page, "Main Menu", _go_to_main_menu)
	_button(_main_page, "Quit", get_tree().quit.bind(0))

	
	
	_settings_page = _page(column)
	_settings_page.custom_minimum_size.x = 460
	_first_slider = _slider_row(_settings_page, "Master Volume", "master")
	_slider_row(_settings_page, "Music", "music")
	_slider_row(_settings_page, "Sound Effects", "sfx")

	_mode_button = _button(_settings_page, "", Callable(), 460)
	_mode_button.pressed.connect(func():
		_settings["mode"] = (int(_settings["mode"]) + 1) % MODES.size()
		_apply_display()
		_refresh_display_buttons())

	_res_button = _button(_settings_page, "", Callable(), 460)
	_res_button.pressed.connect(func():
		_settings["res"] = (int(_settings["res"]) + 1) % RESOLUTIONS.size()
		_apply_display()
		_refresh_display_buttons())

	_refresh_display_buttons()
	_button(_settings_page, "Back", _show_page.bind(false), 460)


func _page(parent: Control) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 13)
	parent.add_child(page)
	return page


func _font(weight: int, spacing: int) -> FontVariation:
	var base := SystemFont.new()
	base.font_names = PackedStringArray(["Google Sans", "Segoe UI", "sans-serif"])
	base.font_weight = weight
	var font := FontVariation.new()
	font.base_font = base
	font.spacing_glyph = spacing
	return font


func _label(text: String, font_size: int, spacing: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _font(400, spacing))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT)
	return label

func _button(parent: Control, text: String, action: Callable, width: int = 300) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(width, 57)

	var normal := _box(ITEM, BORDER)
	normal.content_margin_left = 23

	
	var active := _box(DARK_RED, RED)
	active.content_margin_left = 31
	active.expand_margin_left = -8
	active.expand_margin_right = 8
	active.shadow_color = Color(RED, 0.22)
	active.shadow_size = 12

	button.add_theme_stylebox_override("normal", normal)
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, active)

	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, TEXT)
	button.add_theme_font_override("font", _font(700, 0))
	button.add_theme_font_size_override("font_size", 20)

	button.draw.connect(_draw_button_marks.bind(button))
	button.mouse_entered.connect(button.grab_focus) 
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button



func _slider_row(parent: Control, text: String, key: String) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.custom_minimum_size.y = 50
	parent.add_child(row)

	var name_label := _label(text, 20, 0)
	name_label.custom_minimum_size.x = 150
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = int(_settings[key])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(200, 26)
	_style_slider(slider)
	row.add_child(slider)

	var value_label := _label("%d%%" % int(_settings[key]), 20, 0)
	value_label.custom_minimum_size.x = 56
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value_label)

	slider.value_changed.connect(func(value: float):
		_settings[key] = int(value)
		value_label.text = "%d%%" % int(value)
		_apply_volume(key))
	slider.mouse_entered.connect(slider.grab_focus)
	return slider


func _style_slider(slider: HSlider) -> void:
	var track := _box(ITEM, BORDER)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := _box(RED, RED)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)

	var knob := _circle(24, TEXT)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", _circle(24, Color.WHITE))
	slider.add_theme_icon_override("grabber_disabled", knob)


func _circle(diameter: int, color: Color) -> ImageTexture:
	var image := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var middle := (diameter - 1) / 2.0
	for x in diameter:
		for y in diameter:
			var edge := clampf(middle + 0.5 - Vector2(x, y).distance_to(Vector2(middle, middle)), 0.0, 1.0)
			image.set_pixel(x, y, Color(color, edge))
	return ImageTexture.create_from_image(image)


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(20)
	return box


func _draw_button_marks(button: Button) -> void:
	var middle := button.size.y / 2.0
	if button.has_focus():
		button.draw_circle(Vector2(button.size.x - 20, middle), 4.0, RED, true, -1.0, true)
		button.draw_rect(Rect2(9, 11, 4, button.size.y - 22), RED)
	else:
		button.draw_circle(Vector2(button.size.x - 28, middle), 4.0, BORDER, true, -1.0, true)


func _draw_grid(background: Control) -> void:
	var color := Color(1, 1, 1, 0.025)
	for x in range(0, int(background.size.x), 49):
		background.draw_line(Vector2(x, 0), Vector2(x, background.size.y), color)
	for y in range(0, int(background.size.y), 49):
		background.draw_line(Vector2(0, y), Vector2(background.size.x, y), color)
