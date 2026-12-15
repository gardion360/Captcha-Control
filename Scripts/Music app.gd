
# Music player page for the phone. Built entirely in code; used by phone_ui.gd.
# Button icons: res://icons/music/{play,pause,prev,next,shuffle,loop_off,loop_all,loop_one}.png
class_name MusicApp
extends VBoxContainer
 
@export var cover_size := 220
 
const ICON_DIR := "res://icons/music/"
 
var _cover_art: TextureRect
var _title: Label
var _counter: Label
var _progress: HSlider
var _time_now: Label
var _time_total: Label
var _shuffle: Button
var _prev: Button
var _play: Button
var _next: Button
var _loop: Button
var _list: ItemList
var _dragging := false
 
func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build()
 
	Music.track_changed.connect(_on_track_changed)
	Music.state_changed.connect(_refresh_buttons)
	Music.library_changed.connect(_on_library_changed)
 
	_on_library_changed()
	_refresh_buttons()
 
func _build() -> void:
	var header := Label.new()
	header.text = "Music"
	header.add_theme_font_size_override("font_size", 26)
	add_child(header)
 
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(cover_size, cover_size)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.13, 0.13, 0.17)
	frame_style.set_corner_radius_all(18)
	frame.add_theme_stylebox_override("panel", frame_style)
	add_child(frame)
 
	_cover_art = TextureRect.new()
	_cover_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(_cover_art)
 
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.add_theme_font_size_override("font_size", 22)
	add_child(_title)
 
	_counter = Label.new()
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.modulate = Color(1, 1, 1, 0.6)
	add_child(_counter)
 
	_progress = HSlider.new()
	_progress.step = 0.1
	_progress.max_value = 1.0
	_progress.scrollable = false
	_progress.drag_started.connect(_on_drag_started)
	_progress.drag_ended.connect(_on_drag_ended)
	_progress.value_changed.connect(_on_slider_changed)
	add_child(_progress)
 
	var times := HBoxContainer.new()
	add_child(times)
	_time_now = Label.new()
	_time_now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	times.add_child(_time_now)
	_time_total = Label.new()
	_time_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	times.add_child(_time_total)
 
	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	controls.add_theme_constant_override("separation", 12)
	add_child(controls)
	_shuffle = _make_button("shuffle", "Shuf", 56)
	_prev = _make_button("prev", "|<", 56)
	_play = _make_button("play", ">", 72)
	_next = _make_button("next", ">|", 56)
	_loop = _make_button("loop_off", "Loop", 56)   # icon and text are updated in _refresh_buttons()
	for b: Button in [_shuffle, _prev, _play, _next, _loop]:
		controls.add_child(b)
	_shuffle.pressed.connect(Music.toggle_shuffle)
	_prev.pressed.connect(Music.previous)
	_play.pressed.connect(Music.toggle_play)
	_next.pressed.connect(Music.next)
	_loop.pressed.connect(Music.cycle_loop)
 
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size = Vector2(0, 60)
	_list.item_selected.connect(_on_list_selected)
	add_child(_list)
 
func _make_button(icon_name: String, fallback_text: String, side: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	var path := ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		b.icon = load(path)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		b.text = fallback_text
	return b
 
# ----------------------------------------------------------------
# Updating
 
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var length := Music.get_length()
	_progress.max_value = maxf(length, 0.1)
	var t := _progress.value if _dragging else Music.get_time()
	if not _dragging:
		_progress.set_value_no_signal(t)
	_time_now.text = _fmt(t)
	_time_total.text = _fmt(length)
 
func _on_library_changed() -> void:
	_list.clear()
	for song in Music.songs:
		_list.add_item(song["title"])
	_on_track_changed(Music.current)
 
func _on_track_changed(index: int) -> void:
	if Music.songs.is_empty():
		_title.text = "No songs yet"
		_counter.text = "Put .mp3 or .ogg files in the music folder"
		_cover_art.texture = null
		return
	if index < 0 or index >= Music.songs.size():
		_title.text = "Pick a song"
		_counter.text = "%d songs" % Music.songs.size()
		_cover_art.texture = null
		_list.deselect_all()
		return
	_title.text = Music.songs[index]["title"]
	_counter.text = "%d / %d" % [index + 1, Music.songs.size()]
	_cover_art.texture = Music.get_cover(index)
	_list.select(index)
	_list.ensure_current_is_visible()
 
func _refresh_buttons() -> void:
	_set_play_visual(Music.is_playing())
	_shuffle.modulate = Color.WHITE if Music.shuffle else Color(1, 1, 1, 0.45)
 
	# loop button: its own icon for each mode, or text if the icon files are missing
	var loop_icon := ""
	match Music.loop_mode:
		Music.Loop.OFF: loop_icon = "loop_off"
		Music.Loop.ALL: loop_icon = "loop_all"
		Music.Loop.ONE: loop_icon = "loop_one"
	var path := ICON_DIR + loop_icon + ".png"
	if ResourceLoader.exists(path):
		_loop.icon = load(path)
		_loop.expand_icon = true
		_loop.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loop.text = ""
	else:
		_loop.icon = null
		match Music.loop_mode:
			Music.Loop.OFF: _loop.text = "Loop"
			Music.Loop.ALL: _loop.text = "Loop ALL"
			Music.Loop.ONE: _loop.text = "Loop 1"
	_loop.modulate = Color.WHITE if Music.loop_mode != Music.Loop.OFF else Color(1, 1, 1, 0.45)
 
func _set_play_visual(playing: bool) -> void:
	var icon_name := "pause" if playing else "play"
	var path := ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		_play.icon = load(path)
		_play.expand_icon = true
		_play.text = ""
	else:
		_play.icon = null
		_play.text = "||" if playing else ">"
 
# ----------------------------------------------------------------
# Input
 
func _on_list_selected(index: int) -> void:
	Music.play_index(index)
 
func _on_drag_started() -> void:
	_dragging = true
 
func _on_drag_ended(value_changed: bool) -> void:
	_dragging = false
	if value_changed:
		Music.seek(_progress.value)
 
func _on_slider_changed(value: float) -> void:
	if _dragging:
		_time_now.text = _fmt(value)
 
func _fmt(seconds: float) -> String:
	var total := maxi(int(seconds), 0)
	return "%d:%02d" % [floori(total / 60.0), total % 60]
