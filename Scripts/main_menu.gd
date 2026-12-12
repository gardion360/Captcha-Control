extends Control

## Start / Main Menu with Profiles & Load, Custom Content importer, Settings, Credits, and Quit.

const GAME_SCENE := "res://main.tscn"

const TEXT := Color("e2e2e4")
const ITEM := Color("1b1b1e")
const BORDER := Color("323236")
const RED := Color("ff4d4a")
const DARK_RED := Color("3b0202")

var _heading: Label
var _pages: Dictionary = {}
var _user_select: OptionButton
var _name_input: LineEdit
var _profile_status: Label
var _custom_status: Label
var _file_dialog: FileDialog
var _import_target_dir := "res://posters/"

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_show_page("main")

func _show_page(page_name: String) -> void:
	for k in _pages:
		_pages[k].visible = (k == page_name)
	var titles := {
		"main": "Main Menu",
		"profiles": "Profiles & Load",
		"custom": "Custom Content",
		"settings": "Settings",
		"credits": "Credits",
	}
	_heading.text = titles.get(page_name, "Main Menu")
	if page_name == "profiles":
		_refresh_profiles()

func _build() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	gradient.colors = PackedColorArray([
		Color("2b2f32"), Color("161c28"), Color("121215")
	])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_to = Vector2(1, 1)

	var bg := TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := _label("CAPTCHA\nCONTROL", 42, 7)
	title.position = Vector2(48, 36)
	bg.add_child(title)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 24)
	center.add_child(col)

	_heading = _label("Main Menu", 32, 0)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_heading)

	# Main page
	var main_p := _page(col)
	_pages["main"] = main_p
	_button(main_p, "Play", func(): get_tree().change_scene_to_file(GAME_SCENE))
	_button(main_p, "Profiles & Load", _show_page.bind("profiles"))
	_button(main_p, "Custom Content", _show_page.bind("custom"))
	_button(main_p, "Settings", _show_page.bind("settings"))
	_button(main_p, "Credits", _show_page.bind("credits"))
	_button(main_p, "Quit", get_tree().quit)

	# Profiles & Load page
	var prof_p := _page(col)
	_pages["profiles"] = prof_p
	_user_select = OptionButton.new()
	_user_select.custom_minimum_size = Vector2(320, 44)
	_user_select.item_selected.connect(_on_user_selected)
	prof_p.add_child(_user_select)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Enter new username..."
	_name_input.custom_minimum_size = Vector2(320, 44)
	_name_input.text_submitted.connect(_on_set_username)
	prof_p.add_child(_name_input)

	_button(prof_p, "Set User", func(): _on_set_username(_name_input.text))
	_button(prof_p, "Load Save & Play", _on_load_and_play)
	_button(prof_p, "Delete Save", _on_delete_save)
	_profile_status = _label("", 16, 0)
	prof_p.add_child(_profile_status)
	_button(prof_p, "Back", _show_page.bind("main"))

	# Custom Content page
	var cust_p := _page(col)
	_pages["custom"] = cust_p
	_button(cust_p, "Open Poster (Image/Video)", _open_file_picker.bind("res://posters/", PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp, *.ogv ; Media"])))
	_button(cust_p, "Open Music Track", _open_file_picker.bind("res://music/", PackedStringArray(["*.mp3, *.wav, *.ogg ; Audio"])))
	_button(cust_p, "Open Custom 3D Model", _open_file_picker.bind("res://models/", PackedStringArray(["*.glb, *.gltf ; 3D Models"])))
	_custom_status = _label("", 16, 0)
	cust_p.add_child(_custom_status)
	_button(cust_p, "Back", _show_page.bind("main"))

	# Settings page
	var set_p := _page(col)
	_pages["settings"] = set_p
	set_p.add_child(_label("Resolution", 18, 0))
	var res_opt := OptionButton.new()
	res_opt.custom_minimum_size = Vector2(320, 44)
	var resolutions := [
		["1280 x 720", Vector2i(1280, 720), false],
		["1600 x 900", Vector2i(1600, 900), false],
		["1920 x 1080", Vector2i(1920, 1080), false],
		["Fullscreen", Vector2i(1920, 1080), true],
	]
	for i in range(resolutions.size()):
		res_opt.add_item(resolutions[i][0], i)
	res_opt.item_selected.connect(func(idx: int):
		var entry = resolutions[idx]
		if entry[2]:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(entry[1])
	)
	set_p.add_child(res_opt)

	set_p.add_child(_label("Master Volume", 18, 0))
	var vol_slider := HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol_slider.custom_minimum_size = Vector2(320, 28)
	vol_slider.value_changed.connect(func(v: float):
		AudioServer.set_bus_volume_db(0, linear_to_db(max(v, 0.0001)))
	)
	set_p.add_child(vol_slider)

	set_p.add_child(_label("Controls:\n  Mouse: Look\n  Left Click: Interact\n  Right Click: Pick Up / Drop\n  Esc: Pause Menu", 16, 0))
	_button(set_p, "Back", _show_page.bind("main"))

	# Credits page
	var cred_p := _page(col)
	_pages["credits"] = cred_p
	cred_p.add_child(_label("Captcha Control\n\nDeveloped with Godot 4\nDeveloped by Giri Nitish, Bajaj Santosh and Samson Tan Yu Quan", 18, 0))
	_button(cred_p, "Back", _show_page.bind("main"))

	# FileDialog for importing custom files
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.size = Vector2i(700, 480)
	_file_dialog.file_selected.connect(_on_file_imported)
	add_child(_file_dialog)

func _refresh_profiles() -> void:
	_user_select.clear()
	var saves := SaveManager.list_saves()
	var current := SaveManager.get_username()
	if not saves.has(current):
		saves.insert(0, current)
	for i in range(saves.size()):
		_user_select.add_item(saves[i], i)
		if saves[i] == current:
			_user_select.select(i)
	_name_input.text = current

func _on_user_selected(idx: int) -> void:
	SaveManager.set_username(_user_select.get_item_text(idx))
	_name_input.text = SaveManager.get_username()
	_profile_status.text = "Selected: " + SaveManager.get_username()

func _on_set_username(new_name: String) -> void:
	SaveManager.set_username(new_name)
	_refresh_profiles()
	_profile_status.text = "Active user: " + SaveManager.get_username()

func _on_load_and_play() -> void:
	var data := SaveManager.load_game()
	if data.is_empty():
		_profile_status.text = "No save found for " + SaveManager.get_username()
		return
	var scene_path: String = data.get("scene", GAME_SCENE)
	get_tree().change_scene_to_file(scene_path)

func _on_delete_save() -> void:
	var user := SaveManager.get_username()
	var err := SaveManager.delete_save(user)
	_refresh_profiles()
	_profile_status.text = "Deleted " + user if err == OK else "No save for " + user

func _open_file_picker(target_dir: String, filters: PackedStringArray) -> void:
	_import_target_dir = target_dir
	_file_dialog.filters = filters
	_file_dialog.popup_centered()

func _on_file_imported(src_path: String) -> void:
	var dest := _import_target_dir + src_path.get_file()
	var err := DirAccess.copy_absolute(src_path, ProjectSettings.globalize_path(dest))
	_custom_status.text = "Imported: " + src_path.get_file() if err == OK else "Import failed (" + str(err) + ")"

func _page(parent: Control) -> VBoxContainer:
	var p := VBoxContainer.new()
	p.add_theme_constant_override("separation", 12)
	parent.add_child(p)
	return p

func _label(text: String, font_size: int, spacing: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", TEXT)
	return l

func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(320, 52)
	var normal := StyleBoxFlat.new()
	normal.bg_color = ITEM
	normal.border_color = BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 20
	var active := normal.duplicate()
	active.bg_color = DARK_RED
	active.border_color = RED
	b.add_theme_stylebox_override("normal", normal)
	for s in ["hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(s, active)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(s, TEXT)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
