# Phone page that shows the QR code for the real-phone remote. Used by phone_ui.gd.
class_name ConnectApp
extends VBoxContainer

@export var qr_size := 240

var _qr: TextureRect
var _url_label: Label
var _status: Label
var _next_button: Button
var _shown_url := ""

func _ready() -> void:
	add_theme_constant_override("separation", 10)

	var header := Label.new()
	header.text = "Connect your phone"
	header.add_theme_font_size_override("font_size", 26)
	add_child(header)

	var hint := Label.new()
	hint.text = "Scan with your phone camera.\nYour phone must be on the same Wi-Fi as this PC."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(1, 1, 1, 0.7)
	add_child(hint)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color.WHITE
	frame_style.set_corner_radius_all(10)
	frame.add_theme_stylebox_override("panel", frame_style)
	add_child(frame)

	_qr = TextureRect.new()
	_qr.custom_minimum_size = Vector2(qr_size, qr_size)
	_qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # keeps the squares sharp
	frame.add_child(_qr)

	_url_label = Label.new()
	_url_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_url_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_url_label.add_theme_font_size_override("font_size", 13)
	_url_label.modulate = Color(1, 1, 1, 0.6)
	add_child(_url_label)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 20)
	add_child(_status)

	_next_button = Button.new()
	_next_button.text = "Try another network address"
	_next_button.pressed.connect(_on_next_pressed)
	add_child(_next_button)

	Remote.connection_changed.connect(_on_connection_changed)
	visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if not Remote.running:
		_qr.texture = null
		_shown_url = ""
		_url_label.text = ""
		_status.text = "Could not start the phone link (network port in use?)"
		_next_button.hide()
		return
	var url := Remote.get_url()
	if url == "":
		_qr.texture = null
		_shown_url = ""
		_url_label.text = ""
		_status.text = "No network connection found"
		_next_button.hide()
		return
	if url != _shown_url:
		_shown_url = url
		_qr.texture = QRCode.make_texture(url, 8, 2)
		_url_label.text = url
	_next_button.visible = Remote.get_addresses().size() > 1
	_on_connection_changed(Remote.phone_connected)

func _on_connection_changed(connected: bool) -> void:
	if _shown_url == "":
		return
	_status.text = "Phone connected" if connected else "Waiting for your phone..."
	_status.modulate = Color("55c27a") if connected else Color.WHITE

func _on_next_pressed() -> void:
	Remote.next_address()
	_refresh()
