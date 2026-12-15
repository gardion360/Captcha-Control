# The phone screen: a home screen with large app icons, plus app pages.
# Add this script to an empty Control under your UI CanvasLayer. Everything else is built in code.
# Optional icons: res://icons/phone/<app id>.png  (music, messages, contacts, photos, settings)
class_name PhoneUI
extends Control

signal closed

@export var ui_theme: Theme                  # e.g. your existing body_theme.tres
@export var columns := 3
@export var icon_size := 110
@export var phone_max_size := Vector2(420, 760)

const ICON_DIR := "res://icons/phone/"

# To add an app: add a line here, then handle its id in _open_app()
var apps := [
	{"id": "music", "label": "Music", "color": Color("e5486b")},
	{"id": "connect", "label": "Connect", "color": Color("55c27a")},
	{"id": "messages", "label": "Messages", "color": Color("3ba7e0")},
	{"id": "photos", "label": "Photos", "color": Color("e0a43b")},
	{"id": "settings", "label": "Settings", "color": Color("8a8fa3")},
]

var _clock: Label
var _home: Control
var _music: MusicApp
var _connect: ConnectApp
var _placeholder: VBoxContainer
var _placeholder_label: Label
var _nav_button: Button
var _page := "home"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ui_theme:
		theme = ui_theme
	_build()
	_route_music_audio.call_deferred()
	get_tree().node_added.connect(_on_node_added)
	hide()

func open() -> void:
	show()
	go_home()

func close() -> void:
	hide()

func go_home() -> void:
	_page = "home"
	_home.show()
	_music.hide()
	_connect.hide()
	_placeholder.hide()
	_nav_button.text = "Close"

func _open_app(id: String) -> void:
	_page = id
	_home.hide()
	_music.hide()
	_connect.hide()
	_placeholder.hide()
	match id:
		"music":
			_music.show()
		"connect":
			_connect.show()
		_:
			_placeholder_label.text = "%s\n\nComing soon" % _label_for(id)
			_placeholder.show()
	_nav_button.text = "Home"

func _label_for(id: String) -> String:
	for app in apps:
		if app["id"] == id:
			return app["label"]
	return id

func _on_nav_pressed() -> void:
	if _page == "home":
		closed.emit()
	else:
		go_home()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_on_nav_pressed()          # Esc: back to home, or close from the home screen
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if visible:
		_clock.text = Time.get_time_string_from_system().substr(0, 5)

# ------------------------------------------------------------------- sound
# Sends everything the Music app plays through the "Music" bus,
# so the Music and Master sliders in the pause menu settings control it.

func _ensure_music_bus() -> void:
	if AudioServer.get_bus_index("Music") != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, "Music")
	AudioServer.set_bus_send(index, "Master")

func _route_music_audio() -> void:
	_ensure_music_bus()
	var roots: Array[Node] = [_music]
	var autoload := get_node_or_null("/root/Music")   # the global Music node
	if autoload:
		roots.append(autoload)
	for root in roots:
		for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
			player.bus = "Music"
		if root is AudioStreamPlayer:
			(root as AudioStreamPlayer).bus = "Music"

# Also catches players created later, for example when the song changes
func _on_node_added(node: Node) -> void:
	if not node is AudioStreamPlayer:
		return
	var autoload := get_node_or_null("/root/Music")
	if (_music and _music.is_ancestor_of(node)) or (autoload and (autoload == node or autoload.is_ancestor_of(node))):
		_ensure_music_bus()
		(node as AudioStreamPlayer).bus = "Music"

# ---------------------------------------------------------------- building

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var phone_height := minf(phone_max_size.y, get_viewport_rect().size.y - 30.0)
	var body := PanelContainer.new()
	body.custom_minimum_size = Vector2(phone_max_size.x, phone_height)
	var body_style := StyleBoxFlat.new()
	body_style.bg_color = Color(0.06, 0.06, 0.08)
	body_style.border_color = Color(0.25, 0.25, 0.30)
	body_style.set_border_width_all(3)
	body_style.set_corner_radius_all(40)
	body.add_theme_stylebox_override("panel", body_style)
	center.add_child(body)

	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	body.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	_clock = Label.new()
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_clock)

	var pages := VBoxContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(pages)

	_home = _build_home()
	pages.add_child(_home)

	_music = MusicApp.new()
	_music.cover_size = int(clampf(phone_height * 0.28, 120.0, 260.0))
	_music.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_music.hide()
	pages.add_child(_music)

	_connect = ConnectApp.new()
	_connect.qr_size = int(clampf(phone_height * 0.34, 140.0, 260.0))
	_connect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connect.hide()
	pages.add_child(_connect)

	_placeholder = VBoxContainer.new()
	_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_placeholder.alignment = BoxContainer.ALIGNMENT_CENTER
	_placeholder.hide()
	pages.add_child(_placeholder)
	_placeholder_label = Label.new()
	_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_label.add_theme_font_size_override("font_size", 24)
	_placeholder.add_child(_placeholder_label)

	_nav_button = Button.new()
	_nav_button.custom_minimum_size = Vector2(0, 46)
	_nav_button.pressed.connect(_on_nav_pressed)
	column.add_child(_nav_button)

	go_home()

func _build_home() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 26)
	box.add_child(grid)
	for app in apps:
		grid.add_child(_make_app_icon(app))
	return box

func _make_app_icon(app: Dictionary) -> Control:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 6)

	var button := Button.new()
	button.custom_minimum_size = Vector2(icon_size, icon_size)
	var style := StyleBoxFlat.new()
	style.bg_color = app["color"]
	style.set_corner_radius_all(24)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = style.bg_color.lightened(0.15)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = style.bg_color.darkened(0.2)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var path := ICON_DIR + str(app["id"]) + ".png"
	if ResourceLoader.exists(path):
		button.icon = load(path)
		button.expand_icon = true
	else:
		button.text = str(app["label"]).substr(0, 1)      # big first letter until you add an icon
		button.add_theme_font_size_override("font_size", 52)
	button.pressed.connect(_open_app.bind(str(app["id"])))
	holder.add_child(button)

	var label := Label.new()
	label.text = app["label"]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(label)
	return holder
