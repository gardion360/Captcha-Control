extends Node


const OUTER := Color("0f0f0f")
const PANEL := Color("151515")
const ITEM := Color("1d1d1d")
const BORDER := Color("2c2c30")
const GRID := Color("2a2a2a")
const TEXT := Color("d8d8d8")
const DIM := Color("8c8c8c")

const CELL := 49.0        
const FRAME_SIZE := 210.0 

var _scan_area: Control


func _ready() -> void:
	_build.call_deferred()


func _build() -> void:
	var menu := get_parent()
	var background: ColorRect = menu.get_node("Background")
	var panel: PanelContainer = menu.get_node("Panel")
	var vbox: VBoxContainer = panel.get_node("VBoxContainer")
	var title: Label = vbox.get_node("title")
	var info: Label = vbox.get_node("infolabel")
	var row: HBoxContainer = vbox.get_node("HBoxContainer")
	var approve: Button = row.get_node("ApproveButton")
	var deny: Button = row.get_node("DenyButton")
	var quit: Button = vbox.get_node("LogOffButton")

	background.color = OUTER
	var panel_box := _box(PANEL, PANEL, 34)
	panel_box.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_box)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	vbox.add_theme_constant_override("separation", 12)
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	
	var screen: Control = menu
	var crosshair: CanvasItem = screen.get_parent().get_node("Crosshair")
	screen.visibility_changed.connect(func(): crosshair.visible = not screen.visible)
	crosshair.visible = not screen.visible

	
	var grid := Control.new()
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.draw.connect(_draw_grid.bind(grid))
	panel.add_child(grid)
	panel.move_child(grid, 0)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	
	_style_label(title, 23, 10, 36, 43)
	title.draw.connect(_draw_brackets.bind(title))
	_style_label(info, 23, 25, 18, 50)
	info.custom_minimum_size.x = 424

	

	
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)
	vbox.move_child(spacer, row.get_index())
	row.size_flags_vertical = Control.SIZE_FILL
	row.add_theme_constant_override("separation", 18)
	_style_button(approve, TEXT, 80)
	_style_button(deny, TEXT, 80)
	_style_button(quit, DIM, 68)


func _style_label(label: Label, font_size: int, radius: int, side_margin: int, height: int) -> void:
	var box := _box(ITEM, ITEM, radius)
	box.content_margin_left = side_margin
	box.content_margin_right = side_margin
	label.label_settings = null
	label.add_theme_stylebox_override("normal", box)
	label.add_theme_font_override("font", _font(500, 0))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	label.size_flags_vertical = Control.SIZE_FILL
	label.custom_minimum_size = Vector2(0, height)


func _style_button(button: Button, color: Color, height: int) -> void:
	button.text = button.text.to_upper()
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_FILL

	button.add_theme_stylebox_override("normal", _box(ITEM, BORDER, 34))
	button.add_theme_stylebox_override("hover", _box(Color("272727"), DIM, 34))
	button.add_theme_stylebox_override("pressed", _box(Color("383838"), TEXT, 34))
	button.add_theme_stylebox_override("hover_pressed", _box(Color("383838"), TEXT, 34))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	button.add_theme_font_override("font", _font(700, 1))
	button.add_theme_font_size_override("font_size", 21)
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_focus_color", color)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


func _font(weight: int, spacing: int) -> FontVariation:
	var base := SystemFont.new()
	base.font_names = PackedStringArray(["Roboto Mono", "Consolas", "monospace"])
	base.font_weight = weight
	var font := FontVariation.new()
	font.base_font = base
	font.spacing_glyph = spacing
	return font


func _box(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box



func _draw_grid(grid: Control) -> void:
	var center := grid.size / 2.0
	var clear := Color(GRID, 0.0)

	var x := fmod(center.x, CELL)
	while x < grid.size.x:
		var middle := Color(GRID, 1.0 - absf(x - center.x) / center.x)
		grid.draw_polyline_colors(
			PackedVector2Array([Vector2(x, 0), Vector2(x, center.y), Vector2(x, grid.size.y)]),
			PackedColorArray([clear, middle, clear]))
		x += CELL

	var y := fmod(center.y, CELL)
	while y < grid.size.y:
		var middle := Color(GRID, 1.0 - absf(y - center.y) / center.y)
		grid.draw_polyline_colors(
			PackedVector2Array([Vector2(0, y), Vector2(center.x, y), Vector2(grid.size.x, y)]),
			PackedColorArray([clear, middle, clear]))
		y += CELL


func _draw_brackets(title: Label) -> void:
	var font := title.get_theme_font("font")
	var font_size := title.get_theme_font_size("font_size")
	var y := (title.size.y - font.get_height(font_size)) / 2.0 + font.get_ascent(font_size)
	var width := font.get_string_size("]", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	title.draw_string(font, Vector2(14, y), "[", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, DIM)
	title.draw_string(font, Vector2(title.size.x - 14 - width, y), "]", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, DIM)
	
