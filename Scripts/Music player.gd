# AUTOLOAD: register as "Music" in Project Settings > Globals, BELOW "Util".
# Owns the music library and playback, so songs keep playing when the phone is closed.
extends Node

signal library_changed
signal track_changed(index: int)
signal state_changed

enum Loop { OFF, ALL, ONE }

const AUDIO_EXTENSIONS := ["mp3", "ogg"]
const COVER_EXTENSIONS := ["png", "jpg", "jpeg", "webp"]
const COVER_MAX_SIZE := 512

var songs: Array[Dictionary] = []   # each: { "title", "path", "cover_path" }
var current := -1
var shuffle := false
var loop_mode := Loop.OFF

var _player: AudioStreamPlayer
var _history: Array[int] = []
var _cover_cache := {}

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(_on_finished)
	reload_library()

# ---------------------------------------------------------------- library

func reload_library() -> void:
	songs.clear()
	var folder := Util.get_user_folder("music")
	var files := DirAccess.get_files_at(folder)
	files.sort()
	for file: String in files:
		if file.get_extension().to_lower() in AUDIO_EXTENSIONS:
			songs.append({
				"title": file.get_basename().replace("_", " "),
				"path": folder.path_join(file),
				"cover_path": "",
			})
	library_changed.emit()

# cover = image with the same name as the song (song.mp3 + song.png), or cover.png in the folder
func _find_cover(folder: String, base_name: String) -> String:
	for ext in COVER_EXTENSIONS:
		var path := folder.path_join(base_name + "." + ext)
		if FileAccess.file_exists(path):
			return path
	for ext in COVER_EXTENSIONS:
		var path := folder.path_join("cover." + ext)
		if FileAccess.file_exists(path):
			return path
	return ""

func get_cover(index: int) -> Texture2D:
	if index < 0 or index >= songs.size():
		return null

	var path: String = songs[index]["path"]

	if _cover_cache.has(path):
		return _cover_cache[path]

	var tex := _extract_mp3_cover(path)

	if tex == null:
		var cover_path := "res://music/covers/" + path.get_file().get_basename() + ".png"
		if ResourceLoader.exists(cover_path):
			tex = load(cover_path) as Texture2D

	if tex == null:
		push_warning("Music: no embedded cover found for " + songs[index]["title"])
		return null

	_cover_cache[path] = tex
	return tex

func _extract_mp3_cover(path: String) -> Texture2D:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null

	var data: PackedByteArray = file.get_buffer(file.get_length())
	file.close()

	# Check for ID3v2 tag
	if data.size() < 10:
		return null

	if data.slice(0, 3).get_string_from_ascii() != "ID3":
		return null

	# ID3 tag size is synchsafe (4 bytes)
	var tag_size := _read_synchsafe(data, 6)
	var tag_end := mini(10 + tag_size, data.size())
	var offset := 10

	# ID3v2.2 uses PIC rather than APIC, which this implementation
	# intentionally does not handle.
	var version := data[3]
	if version < 3:
		push_warning("Music: ID3v2.2 cover extraction is not supported.")
		return null

	while offset + 10 <= tag_end:
		var frame_id := data.slice(offset, offset + 4).get_string_from_ascii()

		# Padding means no more frames
		if frame_id == "\u0000\u0000\u0000\u0000":
			break

		var frame_size: int

		if version == 4:
			frame_size = _read_synchsafe(data, offset + 4)
		else:
			frame_size = (
				(data[offset + 4] << 24)
				| (data[offset + 5] << 16)
				| (data[offset + 6] << 8)
				| data[offset + 7]
			)

		if frame_size <= 0 or offset + 10 + frame_size > tag_end:
			break

		if frame_id == "APIC":
			var frame := data.slice(offset + 10, offset + 10 + frame_size)
			var image_bytes := _parse_apic_frame(frame)

			if image_bytes.is_empty():
				return null

			var img := Image.new()
			var error: Error

			if image_bytes.size() >= 8 and image_bytes.slice(0, 8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
				error = img.load_png_from_buffer(image_bytes)

			elif image_bytes.size() >= 3 and image_bytes[0] == 255 and image_bytes[1] == 216 and image_bytes[2] == 255:
				error = img.load_jpg_from_buffer(image_bytes)

			elif image_bytes.size() >= 12 and image_bytes.slice(0, 4).get_string_from_ascii() == "RIFF":
				error = img.load_webp_from_buffer(image_bytes)

			else:
				push_warning("Music: unsupported embedded artwork format.")
				return null

			if error != OK:
				push_warning("Music: embedded artwork could not be decoded.")
				return null

			var longest := maxi(img.get_width(), img.get_height())

			if longest > COVER_MAX_SIZE:
				var scale_factor := float(COVER_MAX_SIZE) / float(longest)
				img.resize(
					int(img.get_width() * scale_factor),
					int(img.get_height() * scale_factor)
				)

			return ImageTexture.create_from_image(img)

		offset += 10 + frame_size

	return null


func _read_synchsafe(data: PackedByteArray, offset: int) -> int:
	return (
		(data[offset] & 0x7F) << 21
		| (data[offset + 1] & 0x7F) << 14
		| (data[offset + 2] & 0x7F) << 7
		| (data[offset + 3] & 0x7F)
	)


func _parse_apic_frame(frame: PackedByteArray) -> PackedByteArray:
	if frame.size() < 5:
		return PackedByteArray()

	var encoding := frame[0]
	var offset := 1

	# Skip MIME type (null-terminated)
	while offset < frame.size() and frame[offset] != 0:
		offset += 1

	offset += 1 # MIME terminator

	if offset >= frame.size():
		return PackedByteArray()

	offset += 1 # Picture type

	# Skip description (null-terminated)
	if encoding == 1 or encoding == 2:
		# UTF-16 description: 2-byte terminator
		while offset + 1 < frame.size():
			if frame[offset] == 0 and frame[offset + 1] == 0:
				offset += 2
				break
			offset += 2
	else:
		# Latin-1 or UTF-8 description: 1-byte terminator
		while offset < frame.size() and frame[offset] != 0:
			offset += 1
		offset += 1

	if offset >= frame.size():
		return PackedByteArray()

	return frame.slice(offset)

func _load_stream(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"mp3":
			var data := FileAccess.get_file_as_bytes(path)
			if data.is_empty():
				return null
			var mp3 := AudioStreamMP3.new()
			mp3.data = data
			return mp3
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
	return null

# ---------------------------------------------------------------- playback

func play_index(index: int, record_history := true) -> void:
	if songs.is_empty():
		return
	index = wrapi(index, 0, songs.size())
	var stream := _load_stream(songs[index]["path"])
	if stream == null:
		push_warning("Music: could not load " + str(songs[index]["path"]))
		return
	if record_history and current >= 0:
		_history.append(current)
		if _history.size() > 50:
			_history.pop_front()
	current = index
	_player.stream_paused = false
	_player.stream = stream
	_player.play()
	track_changed.emit(current)
	state_changed.emit()

func toggle_play() -> void:
	if songs.is_empty():
		return
	if _player.stream == null:
		play_index(randi() % songs.size() if shuffle else 0)
		return
	if _player.stream_paused:
		_player.stream_paused = false
	elif _player.playing:
		_player.stream_paused = true
	else:
		_player.play()   # finished earlier: start again
	state_changed.emit()

func next() -> void:
	if songs.is_empty():
		return
	if shuffle and songs.size() > 1:
		var n := current
		while n == current:
			n = randi() % songs.size()
		play_index(n)
	else:
		play_index(current + 1)

func previous() -> void:
	if songs.is_empty():
		return
	if get_time() > 3.0:        # like most players: first press restarts the song
		seek(0.0)
	elif shuffle and not _history.is_empty():
		var back: int = _history.pop_back()
		play_index(back, false)
	else:
		play_index(current - 1, false)

func seek(seconds: float) -> void:
	if _player.stream == null:
		return
	seconds = clampf(seconds, 0.0, maxf(get_length() - 0.05, 0.0))
	if _player.playing or _player.stream_paused:
		_player.seek(seconds)
	else:
		_player.play(seconds)
	state_changed.emit()

func toggle_shuffle() -> void:
	shuffle = not shuffle
	state_changed.emit()

func cycle_loop() -> void:
	loop_mode = ((int(loop_mode) + 1) % 3) as Loop
	state_changed.emit()

func set_volume(linear: float) -> void:
	linear = clampf(linear, 0.0, 1.0)
	_player.volume_db = -80.0 if linear < 0.001 else linear_to_db(linear)
	state_changed.emit()

func get_volume() -> float:
	return db_to_linear(_player.volume_db)

func is_playing() -> bool:
	return _player.playing and not _player.stream_paused

func get_length() -> float:
	return _player.stream.get_length() if _player.stream else 0.0

func get_time() -> float:
	if _player.stream == null:
		return 0.0
	var pos := _player.get_playback_position()
	if is_playing():
		pos += AudioServer.get_time_since_last_mix()
	return clampf(pos, 0.0, get_length())

func _on_finished() -> void:
	match loop_mode:
		Loop.ONE:
			play_index(current, false)
		Loop.ALL:
			next()
		Loop.OFF:
			if shuffle or current < songs.size() - 1:
				next()
			else:
				state_changed.emit()   # end of the list: stop
