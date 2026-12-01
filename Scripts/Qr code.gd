# Small QR code generator for GDScript (byte mode, error correction L, versions 1-5).
# Fits a text of up to 106 bytes, plenty for "http://192.168.1.20:8765/?t=abc123...".
# Usage:  var texture := QRCode.make_texture("http://192.168.1.20:8765/?t=abc")
class_name QRCode
extends RefCounted

const DATA_CODEWORDS := [0, 19, 34, 55, 80, 108]   # index = version
const ECC_CODEWORDS := [0, 7, 10, 15, 20, 26]
const PATTERN_A := [1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]
const PATTERN_B := [0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1]

# Returns { "size": int, "modules": Array (size*size, 1 = dark) }, or {} if the text is too long.
static func encode(text: String) -> Dictionary:
	var data := text.to_utf8_buffer()
	var version := 0
	for v in range(1, 6):
		if data.size() <= DATA_CODEWORDS[v] - 2:
			version = v
			break
	if version == 0:
		return {}

	var data_cw: int = DATA_CODEWORDS[version]
	var ecc_cw: int = ECC_CODEWORDS[version]

	# --- bit stream: mode (byte) + length + data + terminator + padding
	var bits: Array = []
	_append_bits(bits, 0b0100, 4)
	_append_bits(bits, data.size(), 8)
	for b in data:
		_append_bits(bits, b, 8)
	var capacity := data_cw * 8
	_append_bits(bits, 0, mini(4, capacity - bits.size()))
	while bits.size() % 8 != 0:
		bits.append(0)
	var pad := 0xEC
	while bits.size() < capacity:
		_append_bits(bits, pad, 8)
		pad = 0x11 if pad == 0xEC else 0xEC

	var codewords: Array = []
	for i in range(0, bits.size(), 8):
		var byte := 0
		for j in 8:
			byte = (byte << 1) | int(bits[i + j])
		codewords.append(byte)
	codewords.append_array(_reed_solomon(codewords, ecc_cw))

	# --- matrix
	var size := 17 + 4 * version
	var m: Array = []
	var f: Array = []   # 1 = function module (not data)
	m.resize(size * size)
	f.resize(size * size)
	m.fill(0)
	f.fill(0)
	_draw_function_patterns(m, f, size, version)
	_draw_codewords(m, f, size, codewords)

	var best_mask := 0
	var best_penalty := 1 << 30
	for mask in 8:
		_apply_mask(m, f, size, mask)
		_draw_format_bits(m, f, size, mask)
		var p := _penalty(m, size)
		if p < best_penalty:
			best_penalty = p
			best_mask = mask
		_apply_mask(m, f, size, mask)   # undo
	_apply_mask(m, f, size, best_mask)
	_draw_format_bits(m, f, size, best_mask)
	return {"size": size, "modules": m}

static func make_image(text: String, module_px := 8, border := 4) -> Image:
	var qr := encode(text)
	if qr.is_empty():
		return null
	var size: int = qr["size"]
	var m: Array = qr["modules"]
	var px := (size + border * 2) * module_px
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in size:
		for x in size:
			if m[y * size + x] == 1:
				img.fill_rect(Rect2i((x + border) * module_px, (y + border) * module_px, module_px, module_px), Color.BLACK)
	return img

static func make_texture(text: String, module_px := 8, border := 4) -> ImageTexture:
	var img := make_image(text, module_px, border)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- helpers

static func _append_bits(bits: Array, value: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		bits.append((value >> i) & 1)

static func _gf_mul(a: int, b: int) -> int:
	var z := 0
	for i in range(7, -1, -1):
		z = (z << 1) ^ ((z >> 7) * 0x11D)
		z ^= ((b >> i) & 1) * a
	return z

static func _reed_solomon(data: Array, degree: int) -> Array:
	var divisor: Array = []
	divisor.resize(degree)
	divisor.fill(0)
	divisor[degree - 1] = 1
	var root := 1
	for i in degree:
		for j in degree:
			divisor[j] = _gf_mul(divisor[j], root)
			if j + 1 < degree:
				divisor[j] ^= divisor[j + 1]
		root = _gf_mul(root, 0x02)
	var result: Array = []
	result.resize(degree)
	result.fill(0)
	for b in data:
		var factor: int = int(b) ^ int(result.pop_front())
		result.append(0)
		for i in degree:
			result[i] ^= _gf_mul(divisor[i], factor)
	return result

static func _set_function(m: Array, f: Array, size: int, x: int, y: int, dark: bool) -> void:
	if x < 0 or y < 0 or x >= size or y >= size:
		return
	m[y * size + x] = 1 if dark else 0
	f[y * size + x] = 1

static func _draw_function_patterns(m: Array, f: Array, size: int, version: int) -> void:
	for i in size:
		_set_function(m, f, size, 6, i, i % 2 == 0)
		_set_function(m, f, size, i, 6, i % 2 == 0)
	_draw_finder(m, f, size, 3, 3)
	_draw_finder(m, f, size, size - 4, 3)
	_draw_finder(m, f, size, 3, size - 4)
	if version >= 2:
		var c := 4 * version + 10
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				_set_function(m, f, size, c + dx, c + dy, maxi(absi(dx), absi(dy)) != 1)
	_draw_format_bits(m, f, size, 0)   # reserves the area; real mask is drawn later

static func _draw_finder(m: Array, f: Array, size: int, cx: int, cy: int) -> void:
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var dist := maxi(absi(dx), absi(dy))
			_set_function(m, f, size, cx + dx, cy + dy, dist != 2 and dist != 4)

static func _draw_format_bits(m: Array, f: Array, size: int, mask: int) -> void:
	var data := (1 << 3) | mask      # error correction level L
	var rem := data
	for i in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	var bits := ((data << 10) | rem) ^ 0x5412
	for i in range(0, 6):
		_set_function(m, f, size, 8, i, ((bits >> i) & 1) == 1)
	_set_function(m, f, size, 8, 7, ((bits >> 6) & 1) == 1)
	_set_function(m, f, size, 8, 8, ((bits >> 7) & 1) == 1)
	_set_function(m, f, size, 7, 8, ((bits >> 8) & 1) == 1)
	for i in range(9, 15):
		_set_function(m, f, size, 14 - i, 8, ((bits >> i) & 1) == 1)
	for i in range(0, 8):
		_set_function(m, f, size, size - 1 - i, 8, ((bits >> i) & 1) == 1)
	for i in range(8, 15):
		_set_function(m, f, size, 8, size - 15 + i, ((bits >> i) & 1) == 1)
	_set_function(m, f, size, 8, size - 8, true)   # always-dark module

static func _draw_codewords(m: Array, f: Array, size: int, codewords: Array) -> void:
	var i := 0
	var total_bits := codewords.size() * 8
	var right := size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x := right - j
				var upward := ((right + 1) & 2) == 0
				var y := (size - 1 - vert) if upward else vert
				if f[y * size + x] == 0 and i < total_bits:
					m[y * size + x] = (int(codewords[i >> 3]) >> (7 - (i & 7))) & 1
					i += 1
		right -= 2

static func _apply_mask(m: Array, f: Array, size: int, mask: int) -> void:
	for y in size:
		for x in size:
			if f[y * size + x] == 1:
				continue
			var invert := false
			match mask:
				0: invert = (x + y) % 2 == 0
				1: invert = y % 2 == 0
				2: invert = x % 3 == 0
				3: invert = (x + y) % 3 == 0
				4: invert = (floori(x / 3.0) + floori(y / 2.0)) % 2 == 0
				5: invert = (x * y) % 2 + (x * y) % 3 == 0
				6: invert = ((x * y) % 2 + (x * y) % 3) % 2 == 0
				7: invert = ((x + y) % 2 + (x * y) % 3) % 2 == 0
			if invert:
				m[y * size + x] ^= 1

static func _penalty(m: Array, size: int) -> int:
	var result := 0
	for vertical in 2:
		for a in size:
			var line: Array = []
			for b in size:
				line.append(m[(b * size + a) if vertical == 1 else (a * size + b)])
			var run := 1
			for b in range(1, size):
				if line[b] == line[b - 1]:
					run += 1
				else:
					if run >= 5:
						result += 3 + run - 5
					run = 1
			if run >= 5:
				result += 3 + run - 5
			for b in range(0, size - 10):
				if _matches(line, b, PATTERN_A) or _matches(line, b, PATTERN_B):
					result += 40
	for y in size - 1:
		for x in size - 1:
			var c = m[y * size + x]
			if c == m[y * size + x + 1] and c == m[(y + 1) * size + x] and c == m[(y + 1) * size + x + 1]:
				result += 3
	var dark := 0
	for v in m:
		dark += int(v)
	var total := size * size
	var k := ceili(absf(dark * 20.0 - total * 10.0) / total) - 1
	result += maxi(k, 0) * 10
	return result

static func _matches(line: Array, start: int, pattern: Array) -> bool:
	for i in pattern.size():
		if line[start + i] != pattern[i]:
			return false
	return true
