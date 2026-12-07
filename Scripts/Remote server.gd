# AUTOLOAD: register as "Remote" in Project Settings > Globals, BELOW "Util" and "Music".
#
# A tiny web server so a real phone on the same Wi-Fi can open a page served by the game
# (via the QR code in the Connect app) and control the music player and read news.
# Every request must carry the random token from the QR code; the token changes each launch.
extends Node

signal connection_changed(connected: bool)

const START_PORT := 8765
const MAX_PORT_TRIES := 10
const MAX_REQUEST_BYTES := 8192
const CLIENT_TIMEOUT_MS := 4000
const CONNECTED_WINDOW_MS := 3500
const MAX_CLIENTS := 16
const PAGE_PATH := "res://web/remote.html"
const NEWS_EXTENSIONS := ["txt", "md"]
const NEWS_MAX_BYTES := 200000

var port := 0
var token := ""
var running := false
var phone_connected := false

var _server := TCPServer.new()
var _clients: Array[Dictionary] = []
var _last_seen_ms := -100000
var _address_index := 0
var _cover_cache := {}

func _ready() -> void:
	token = Crypto.new().generate_random_bytes(6).hex_encode()
	for i in MAX_PORT_TRIES:
		if _server.listen(START_PORT + i) == OK:    # listens on every network interface
			port = START_PORT + i
			running = true
			break
	if not running:
		push_warning("Remote: could not open a network port")
	Music.library_changed.connect(_on_library_changed)
	_ensure_sample_news()

func _on_library_changed() -> void:
	_cover_cache.clear()

# ---------------------------------------------------------------- addresses / url

func get_addresses() -> Array[String]:
	var preferred: Array[String] = []
	var others: Array[String] = []
	for address: String in IP.get_local_addresses():
		var parts := address.split(".")
		if parts.size() != 4 or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		if address.begins_with("192.168.56."):                 # VirtualBox host-only adapter
			others.append(address)
		elif address.begins_with("192.168.") or address.begins_with("10."):
			preferred.append(address)
		elif address.begins_with("172.") and int(parts[1]) >= 16 and int(parts[1]) <= 31:
			others.append(address)                              # often WSL / Docker, less likely correct
	preferred.append_array(others)
	return preferred

func get_url() -> String:
	var addresses := get_addresses()
	if not running or addresses.is_empty():
		return ""
	return "http://%s:%d/?t=%s" % [addresses[_address_index % addresses.size()], port, token]

func next_address() -> void:
	_address_index += 1

# ---------------------------------------------------------------- server loop

func _process(_delta: float) -> void:
	if not running:
		return
	while _clients.size() < MAX_CLIENTS and _server.is_connection_available():
		_clients.append({"peer": _server.take_connection(), "buf": PackedByteArray(), "t": Time.get_ticks_msec()})
	var now := Time.get_ticks_msec()
	for client in _clients.duplicate():
		_poll_client(client, now)
	var connected := (now - _last_seen_ms) < CONNECTED_WINDOW_MS
	if connected != phone_connected:
		phone_connected = connected
		connection_changed.emit(connected)

func _poll_client(client: Dictionary, now: int) -> void:
	var peer: StreamPeerTCP = client["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or now - int(client["t"]) > CLIENT_TIMEOUT_MS:
		_drop(client)
		return
	var available := peer.get_available_bytes()
	if available <= 0:
		return
	var result := peer.get_data(available)
	if result[0] != OK:
		_drop(client)
		return
	var buffer: PackedByteArray = client["buf"]
	buffer.append_array(result[1])
	client["buf"] = buffer
	if buffer.size() > MAX_REQUEST_BYTES:
		_respond_text(peer, "431 Request Header Fields Too Large", "Request too large")
		_drop(client)
		return
	var text := buffer.get_string_from_utf8()
	var end := text.find("\r\n\r\n")
	if end != -1:
		_handle_request(peer, text.substr(0, end))
		_drop(client)

func _drop(client: Dictionary) -> void:
	var peer: StreamPeerTCP = client["peer"]
	peer.disconnect_from_host()
	_clients.erase(client)

# ---------------------------------------------------------------- requests

func _handle_request(peer: StreamPeerTCP, head: String) -> void:
	var parts := head.split("\r\n")[0].split(" ")
	if parts.size() < 3 or parts[0] != "GET":
		_respond_text(peer, "405 Method Not Allowed", "Only GET is supported")
		return
	var target: String = parts[1]
	var path := target
	var query := {}
	var question := target.find("?")
	if question != -1:
		path = target.substr(0, question)
		query = _parse_query(target.substr(question + 1))
	if path == "/favicon.ico":
		_respond(peer, "204 No Content", "text/plain", PackedByteArray())
		return
	if str(query.get("t", "")) != token:
		_respond_text(peer, "403 Forbidden", "Scan the QR code in the game to connect.")
		return

	_last_seen_ms = Time.get_ticks_msec()
	match path:
		"/", "/index.html":
			_serve_page(peer)
		"/api/state":
			_respond_json(peer, _state())
		"/api/songs":
			var titles: Array = []
			for song in Music.songs:
				titles.append(song["title"])
			_respond_json(peer, titles)
		"/api/cover":
			_serve_cover(peer, str(query.get("i", "-1")))
		"/api/cmd":
			_run_command(str(query.get("c", "")), str(query.get("v", "")))
			_respond_json(peer, _state())
		"/api/news":
			_respond_json(peer, _news_list())
		"/api/article":
			var article := _read_article(str(query.get("id", "-1")))
			if article.is_empty():
				_respond_text(peer, "404 Not Found", "No such article")
			else:
				_respond_json(peer, article)
		_:
			_respond_text(peer, "404 Not Found", "Not found")

func _parse_query(query_string: String) -> Dictionary:
	var out := {}
	for pair in query_string.split("&"):
		var kv := pair.split("=", true, 1)
		if kv.size() == 2:
			out[kv[0].uri_decode()] = kv[1].uri_decode()
	return out

func _serve_page(peer: StreamPeerTCP) -> void:
	var html := FileAccess.get_file_as_bytes(PAGE_PATH)
	if html.is_empty():
		_respond_text(peer, "500 Internal Server Error", "web/remote.html is missing from the game files")
		return
	_respond(peer, "200 OK", "text/html; charset=utf-8", html)

func _serve_cover(peer: StreamPeerTCP, index_text: String) -> void:
	if not index_text.is_valid_int():
		_respond_text(peer, "404 Not Found", "No cover")
		return
	var index := int(index_text)
	if not _cover_cache.has(index):
		var bytes := PackedByteArray()
		var texture := Music.get_cover(index)
		if texture:
			var img := texture.get_image()
			img.clear_mipmaps()
			img.convert(Image.FORMAT_RGB8)
			bytes = img.save_jpg_to_buffer(0.85)
		_cover_cache[index] = bytes
	var data: PackedByteArray = _cover_cache[index]
	if data.is_empty():
		_respond_text(peer, "404 Not Found", "No cover")
	else:
		_respond(peer, "200 OK", "image/jpeg", data)

# ---------------------------------------------------------------- music remote

func _state() -> Dictionary:
	var has_track := Music.current >= 0 and Music.current < Music.songs.size()
	return {
		"playing": Music.is_playing(),
		"index": Music.current,
		"count": Music.songs.size(),
		"title": Music.songs[Music.current]["title"] if has_track else "",
		"time": Music.get_time(),
		"length": Music.get_length(),
		"shuffle": Music.shuffle,
		"loop": int(Music.loop_mode),
		"volume": Music.get_volume(),
	}

func _run_command(cmd: String, value: String) -> void:
	match cmd:
		"toggle": Music.toggle_play()
		"next": Music.next()
		"prev": Music.previous()
		"shuffle": Music.toggle_shuffle()
		"loop": Music.cycle_loop()
		"play":
			if value.is_valid_int():
				Music.play_index(int(value))
		"seek":
			if value.is_valid_float():
				Music.seek(float(value))
		"volume":
			if value.is_valid_float():
				Music.set_volume(float(value))

# ---------------------------------------------------------------- news (text files in the "news" folder)
# Each .txt or .md file is one article: the first line is the title, the rest is the body.

func _news_paths() -> Array[String]:
	var folder := Util.get_user_folder("news")
	var found: Array[Dictionary] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension().to_lower() in NEWS_EXTENSIONS:
			var path := folder.path_join(file)
			found.append({"path": path, "time": FileAccess.get_modified_time(path)})
	found.sort_custom(func(a, b): return a["time"] > b["time"])   # newest first
	var paths: Array[String] = []
	for item in found:
		paths.append(item["path"])
	return paths

func _news_list() -> Array:
	var list: Array = []
	var paths := _news_paths()
	for i in paths.size():
		var article := _read_article(str(i))
		if not article.is_empty():
			var summary: String = str(article["body"]).replace("\n", " ").strip_edges().left(140)
			list.append({"id": i, "title": article["title"], "date": article["date"], "summary": summary})
	return list

func _read_article(id_text: String) -> Dictionary:
	if not id_text.is_valid_int():
		return {}
	var paths := _news_paths()
	var id := int(id_text)
	if id < 0 or id >= paths.size():
		return {}
	var file := FileAccess.open(paths[id], FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_buffer(mini(file.get_length(), NEWS_MAX_BYTES)).get_string_from_utf8().replace("\r\n", "\n")
	var lines := text.split("\n")
	var title := paths[id].get_file().get_basename()
	var body_start := 0
	for i in lines.size():
		if lines[i].strip_edges() != "":
			title = lines[i].lstrip("# ").strip_edges()
			body_start = i + 1
			break
	var body := "\n".join(lines.slice(body_start)).strip_edges()
	var date := Time.get_date_string_from_unix_time(FileAccess.get_modified_time(paths[id]))
	return {"title": title, "date": date, "body": body}

func _ensure_sample_news() -> void:
	if not _news_paths().is_empty():
		return
	var folder := Util.get_user_folder("news")
	_write_text(folder.path_join("welcome.txt"), "Welcome to your phone\n\nThis is the news app. Every .txt or .md file in the news folder next to the game becomes an article here.\n\nThe first line of a file is its title, and everything after it is the text. Separate paragraphs with a blank line.")
	_write_text(folder.path_join("checkpoint_notice.txt"), "Checkpoint notice\n\nProcessing times are expected to be longer than usual this week. Travelers are reminded to keep their documents ready.\n\nThank you for your patience.")

func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(text)

# ---------------------------------------------------------------- responses

func _respond_json(peer: StreamPeerTCP, data: Variant) -> void:
	_respond(peer, "200 OK", "application/json; charset=utf-8", JSON.stringify(data).to_utf8_buffer())

func _respond_text(peer: StreamPeerTCP, status: String, text: String) -> void:
	_respond(peer, status, "text/plain; charset=utf-8", text.to_utf8_buffer())

func _respond(peer: StreamPeerTCP, status: String, content_type: String, body: PackedByteArray) -> void:
	var header := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n" % [status, content_type, body.size()]
	peer.put_data(header.to_utf8_buffer())
	if body.size() > 0:
		peer.put_data(body)
	peer.disconnect_from_host()
