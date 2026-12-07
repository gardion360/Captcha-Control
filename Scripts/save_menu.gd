extends CanvasLayer

## In-game UI for setting the save username and triggering save/load.

var _panel: PanelContainer
var _name_input: LineEdit
var _status_label: Label
var _user_badge: Button

func _ready() -> void:
	layer = 10
	_build_ui()
	_refresh_ui()

func _build_ui() -> void:
	# Small top-left badge to open/close the save profile panel
	_user_badge = Button.new()
	_user_badge.position = Vector2(16, 16)
	_user_badge.pressed.connect(_toggle_panel)
	add_child(_user_badge)

	# Popup panel
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.position = Vector2(16, 56)
	_panel.custom_minimum_size = Vector2(280, 0)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Save Profile"
	vbox.add_child(title)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Enter username..."
	_name_input.text_submitted.connect(_on_set_username)
	vbox.add_child(_name_input)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	var set_btn := Button.new()
	set_btn.text = "Set User"
	set_btn.pressed.connect(func(): _on_set_username(_name_input.text))
	btn_row.add_child(set_btn)

	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.pressed.connect(_on_save_pressed)
	btn_row.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "Load"
	load_btn.pressed.connect(_on_load_pressed)
	btn_row.add_child(load_btn)

	_status_label = Label.new()
	_status_label.text = ""
	vbox.add_child(_status_label)

func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_refresh_ui()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_ui() -> void:
	var user := SaveManager.get_username()
	_user_badge.text = "User: " + user + " [Profile]"
	_name_input.text = user

func _on_set_username(new_name: String) -> void:
	SaveManager.set_username(new_name)
	_refresh_ui()
	_status_label.text = "Active user: " + SaveManager.get_username()

func _on_save_pressed() -> void:
	var err := SaveManager.save_game({"last_saved_scene": get_tree().current_scene.scene_file_path})
	_status_label.text = "Saved!" if err == OK else "Save failed (" + str(err) + ")"

func _on_load_pressed() -> void:
	var data := SaveManager.load_game()
	_status_label.text = "Loaded!" if not data.is_empty() else "No save found for " + SaveManager.get_username()
