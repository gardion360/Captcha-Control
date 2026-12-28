# Reads the first sheet of an .xlsx file (or a .csv) into rows of text. Godot cannot open Excel files
# by itself, but an .xlsx is a zip of XML files, so ZIPReader + XMLParser can do it.
# Usage:  var rows: Array = XlsxReader.read("res://data/npc/HM.xlsx")     # rows[0] = the header row
class_name XlsxReader
extends RefCounted

static func read(path: String) -> Array:
	match path.get_extension().to_lower():
		"xlsx":
			return _read_xlsx(path)
		"csv":
			return _read_csv(path)
	push_warning("XlsxReader: unsupported file type: %s" % path)
	return []

static func _read_csv(path: String) -> Array:
	var rows: Array = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return rows
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() == 1 and line[0] == "":
			continue
		var row: Array = []
		for cell in line:
			row.append(cell.strip_edges())
		rows.append(row)
	return rows

static func _read_xlsx(path: String) -> Array:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		push_warning("XlsxReader: cannot open %s (is it open in Excel? close it and try again)" % path)
		return []
	var shared := _shared_strings(zip)
	var sheet_path := _first_sheet_path(zip)
	if not zip.file_exists(sheet_path):
		zip.close()
		push_warning("XlsxReader: no worksheet found in %s" % path)
		return []
	var xml := zip.read_file(sheet_path)
	zip.close()
	return _parse_sheet(xml, shared)

# the file holding the first worksheet (normally xl/worksheets/sheet1.xml)
static func _first_sheet_path(zip: ZIPReader) -> String:
	var fallback := "xl/worksheets/sheet1.xml"
	if not zip.file_exists("xl/workbook.xml") or not zip.file_exists("xl/_rels/workbook.xml.rels"):
		return fallback
	var rel_id := ""
	var p := XMLParser.new()
	p.open_buffer(zip.read_file("xl/workbook.xml"))
	while p.read() == OK:
		if p.get_node_type() == XMLParser.NODE_ELEMENT and p.get_node_name() == "sheet":
			rel_id = p.get_named_attribute_value_safe("r:id")
			break
	if rel_id == "":
		return fallback
	var rels := XMLParser.new()
	rels.open_buffer(zip.read_file("xl/_rels/workbook.xml.rels"))
	while rels.read() == OK:
		if rels.get_node_type() == XMLParser.NODE_ELEMENT and rels.get_node_name() == "Relationship":
			if rels.get_named_attribute_value_safe("Id") == rel_id:
				var target := rels.get_named_attribute_value_safe("Target")
				if target.begins_with("/"):
					return target.trim_prefix("/")
				return "xl/" + target
	return fallback

static func _shared_strings(zip: ZIPReader) -> Array[String]:
	var out: Array[String] = []
	if not zip.file_exists("xl/sharedStrings.xml"):
		return out
	var p := XMLParser.new()
	p.open_buffer(zip.read_file("xl/sharedStrings.xml"))
	var current := ""
	var in_t := false
	var in_phonetic := false
	while p.read() == OK:
		match p.get_node_type():
			XMLParser.NODE_ELEMENT:
				match p.get_node_name():
					"si":
						current = ""
					"t":
						in_t = true
					"rPh":
						in_phonetic = true
			XMLParser.NODE_TEXT:
				if in_t and not in_phonetic:
					current += p.get_node_data()
			XMLParser.NODE_ELEMENT_END:
				match p.get_node_name():
					"t":
						in_t = false
					"rPh":
						in_phonetic = false
					"si":
						out.append(current)
	return out

static func _parse_sheet(xml: PackedByteArray, shared: Array[String]) -> Array:
	var rows: Array = []
	var p := XMLParser.new()
	p.open_buffer(xml)
	var row: Array = []
	var col := 0
	var cell_type := ""
	var in_value := false
	var in_text := false
	var value := ""
	while p.read() == OK:
		match p.get_node_type():
			XMLParser.NODE_ELEMENT:
				match p.get_node_name():
					"row":
						row = []
					"c":
						cell_type = p.get_named_attribute_value_safe("t")
						col = _column_index(p.get_named_attribute_value_safe("r"), row.size())
						value = ""
					"v":
						in_value = true
					"t":
						in_text = true      # inline string
			XMLParser.NODE_TEXT:
				if in_value or in_text:
					value += p.get_node_data()
			XMLParser.NODE_ELEMENT_END:
				match p.get_node_name():
					"v":
						in_value = false
					"t":
						in_text = false
					"c":
						while row.size() < col:
							row.append("")
						var text := value
						if cell_type == "s":
							var idx := int(value)
							text = shared[idx] if idx >= 0 and idx < shared.size() else ""
						row.append(text.strip_edges())
					"row":
						rows.append(row)
	# drop completely empty rows at the end
	while not rows.is_empty() and _is_blank(rows[rows.size() - 1]):
		rows.pop_back()
	return rows

static func _is_blank(row: Array) -> bool:
	for cell in row:
		if str(cell) != "":
			return false
	return true

# "C5" -> 2   ("AB1" -> 27)
static func _column_index(reference: String, fallback: int) -> int:
	if reference == "":
		return fallback
	var n := 0
	for ch in reference:
		var code := ch.unicode_at(0)
		if code >= 65 and code <= 90:
			n = n * 26 + (code - 64)
		elif code >= 97 and code <= 122:
			n = n * 26 + (code - 96)
		else:
			break
	return maxi(n - 1, 0)
