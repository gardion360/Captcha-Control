extends CanvasLayer


const MAIN_MENU_PATH := "res://main_menu.tscn" 

const TEXT := Color("e2e2e4")
const ITEM := Color("1b1b1e")
const BORDER := Color("323236")
const RED := Color("ff4d4a")
const DARK_RED := Color("3b0202")

var _heading: Label
var _main_page: VBoxContainer
var _settings_page: VBoxContainer
var _save_page: VBoxContainer
var _resume_button: Button
var _menu_button: Button
var _back_button: Button
var _name_input: LineEdit
var _user_select: OptionButton
var _save_status: Label
var _old_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS 
	layer = 100
	visible = false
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
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _old_mouse_mode


func _show_page(settings: bool) -> void:
	_main_page.visible = not settings
	_settings_page.visible = settings
	_save_page.visible = false
	_heading.text = "Settings" if settings else "Game Paused"
	if settings:
		_back_button.grab_focus()
	else:
		_resume_button.grab_focus()

func _show_save_page() -> void:
	_main_page.visible = false
	_settings_page.visible = false
	_save_page.visible = true
	_heading.text = "Save Profile"
	_refresh_user_list()
	_name_input.text = SaveManager.get_username()
	_save_status.text = ""
	_name_input.grab_focus()


func _refresh_user_list() -> void:
	_user_select.clear()
	var saves := SaveManager.list_saves()
	var current := SaveManager.get_username()
	if not saves.has(current):
		saves.insert(0, current)
	for i in range(saves.size()):
		_user_select.add_item(saves[i], i)
		if saves[i] == current:
			_user_select.select(i)


func _on_user_selected(idx: int) -> void:
	var chosen := _user_select.get_item_text(idx)
	SaveManager.set_username(chosen)
	_name_input.text = SaveManager.get_username()
	_save_status.text = "Switched to: " + SaveManager.get_username()


func _on_set_username(new_name: String) -> void:
	SaveManager.set_username(new_name)
	_refresh_user_list()
	_name_input.text = SaveManager.get_username()
	_save_status.text = "Active user: " + SaveManager.get_username()


func _on_save_pressed() -> void:
	var root := get_tree().current_scene
	var state := {"scene": root.scene_file_path}
	var cam := root.get_node_or_null("player/Camera3D")
	if cam:
		state["camera_yaw"] = cam.get("yaw")
		state["camera_pitch"] = cam.get("pitch")
	var light := root.get_node_or_null("RoomLight")
	if light:
		state["room_light_on"] = light.visible
	var err := SaveManager.save_game(state)
	_refresh_user_list()
	_save_status.text = "Saved for " + SaveManager.get_username() + "!" if err == OK else "Save failed (" + str(err) + ")"


func _on_load_pressed() -> void:
	var data := SaveManager.load_game()
	if data.is_empty():
		_save_status.text = "No save found for " + SaveManager.get_username()
		return
	var root := get_tree().current_scene
	var cam := root.get_node_or_null("player/Camera3D")
	if cam and data.has("camera_yaw") and data.has("camera_pitch"):
		cam.set("yaw", float(data["camera_yaw"]))
		cam.set("pitch", float(data["camera_pitch"]))
		cam.rotation = cam.get("base_rotation") + Vector3(float(data["camera_pitch"]), float(data["camera_yaw"]), 0)
	var light := root.get_node_or_null("RoomLight")
	if light and data.has("room_light_on"):
		light.visible = bool(data["room_light_on"])
	_save_status.text = "Loaded " + SaveManager.get_username() + "!"


func _on_delete_pressed() -> void:
	var user := SaveManager.get_username()
	var err := SaveManager.delete_save(user)
	_refresh_user_list()
	_save_status.text = "Deleted " + user if err == OK else "No save to delete for " + user


func _go_to_main_menu() -> void:
	if not ResourceLoader.exists(MAIN_MENU_PATH):
		_menu_button.text = "No main menu yet"
		return
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_PATH)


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
	_button(_main_page, "Save Profile", _show_save_page)
	_button(_main_page, "Settings", _show_page.bind(true))
	_menu_button = _button(_main_page, "Main Menu", _go_to_main_menu)
	_button(_main_page, "Quit", get_tree().quit.bind(0))

	_settings_page = _page(column)
	_back_button = _button(_settings_page, "Back", _show_page.bind(false))

	_save_page = _page(column)
	_user_select = OptionButton.new()
	_user_select.custom_minimum_size = Vector2(300, 44)
	_user_select.item_selected.connect(_on_user_selected)
	_save_page.add_child(_user_select)
	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Enter username..."
	_name_input.custom_minimum_size = Vector2(300, 44)
	_name_input.text_submitted.connect(_on_set_username)
	_save_page.add_child(_name_input)
	_button(_save_page, "Set User", func(): _on_set_username(_name_input.text))
	_button(_save_page, "Save", _on_save_pressed)
	_button(_save_page, "Load", _on_load_pressed)
	_button(_save_page, "Delete Save", _on_delete_pressed)
	_save_status = _label("", 16, 0)
	_save_page.add_child(_save_status)
	_button(_save_page, "Back", _show_page.bind(false))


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


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(300, 57)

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
	button.pressed.connect(action)
	parent.add_child(button)
	return button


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
