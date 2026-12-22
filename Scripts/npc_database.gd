# Loads the NPC part sheets (HM.xlsx, HF.xlsx, ...). One file = one pool, named after the file.
#
# Each column is a "slot" (hair, arm r, torso ...) and each cell is the NAME of a Blender part,
# for example HM5 = hair, male, ID 5. Only the names matter, not which row they are in.
#
# Where the sheets are looked for (later folders win if the same pool is in both):
#   res://data/npc/        <- ship the sheets with the game (add *.xlsx/*.csv to the export filter!)
#   <next to the game>/npc_data/   <- players or you can edit/add pools without re-exporting
#
# Column headers are matched loosely: "arm r", "Arm R", "tourso" (typo) / "torso", "shirt" / "tops" ...
class_name NpcDatabase
extends RefCounted

const SLOTS := ["hair", "arm_r", "arm_l", "torso", "leg_r", "leg_l", "top", "jacket", "bottoms", "shoes", "face"]
const HEADERS := {
    "first name": "first", "firstname": "first", "first": "first",
    "last name": "last", "lastname": "last", "last": "last", "surname": "last",
    "hair": "hair",
    "arm r": "arm_r", "arm l": "arm_l", "arm right": "arm_r", "arm left": "arm_l",
    "tourso": "torso", "torso": "torso", "body": "torso",
    "leg r": "leg_r", "leg l": "leg_l", "leg right": "leg_r", "leg left": "leg_l",
    "shirt": "top", "tops": "top", "top": "top",
    "jacket": "jacket",
    "bottoms": "bottoms", "bottom": "bottoms", "pants": "bottoms",
    "shoes": "shoes", "shoe": "shoes",
    "face": "face",
}
const RES_FOLDER := "res://data/npc"
const USER_FOLDER := "npc_data"
const AUTO_FIX_PREFIX := true      # "SM1" in the "leg l" column becomes "LML1" (see the warnings)

static var _pools := {}
static var _loaded := false
static var warnings: Array[String] = []

# pool = { "name": "HM", "first": [...], "last": [...], "slots": { "hair": ["HM1", ...], ... }, "rows": 30 }
static func pool(pool_name: String) -> Dictionary:
    _ensure()
    return _pools.get(pool_name.to_upper(), {})

static func has_pool(pool_name: String) -> bool:
    _ensure()
    return _pools.has(pool_name.to_upper())

static func pool_names() -> Array:
    _ensure()
    return _pools.keys()

static func reload() -> void:
    _loaded = false
    _pools.clear()
    warnings.clear()
    _ensure()

static func _ensure() -> void:
    if _loaded:
        return
    _loaded = true
    var folders: Array[String] = [RES_FOLDER]
    if Engine.get_main_loop() != null and Engine.get_main_loop().root.has_node("Util"):
        folders.append(Engine.get_main_loop().root.get_node("Util").get_user_folder(USER_FOLDER))
    else:
        folders.append(_fallback_user_folder())
    for folder in folders:
        if not DirAccess.dir_exists_absolute(folder):
            continue
        for file: String in DirAccess.get_files_at(folder):
            var base := file.trim_suffix(".remap").trim_suffix(".import")
            var ext := base.get_extension().to_lower()
            if ext != "xlsx" and ext != "csv":
                continue
            var pool_name := base.get_basename().to_upper()
            var parsed := _parse(pool_name, XlsxReader.read(folder.path_join(base)), base)
            if not parsed.is_empty():
                _pools[pool_name] = parsed
    for w in warnings:
        push_warning("NpcDatabase: " + w)

static func _fallback_user_folder() -> String:
    var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
    var path := base.path_join(USER_FOLDER)
    DirAccess.make_dir_recursive_absolute(path)
    return path

static func _parse(pool_name: String, rows: Array, file_name: String) -> Dictionary:
    if rows.size() < 2:
        warnings.append("%s has no data rows" % file_name)
        return {}
    var columns := {}          # slot -> column index
    var header: Array = rows[0]
    for i in header.size():
        var key := str(header[i]).to_lower().strip_edges()
        if key == "":
            continue
        if HEADERS.has(key):
            columns[HEADERS[key]] = i
        else:
            warnings.append("%s: unknown column '%s' (ignored)" % [file_name, header[i]])

    var out := {"name": pool_name, "first": [], "last": [], "slots": {}, "rows": rows.size() - 1}
    for slot in SLOTS:
        if not columns.has(slot):
            warnings.append("%s: no column for '%s'" % [file_name, slot])
            continue
        var values := _column(rows, columns[slot])
        out["slots"][slot] = _clean_parts(values, slot, file_name)
    for key in ["first", "last"]:
        if columns.has(key):
            for v in _column(rows, columns[key]):
                if not (out[key] as Array).has(v):
                    (out[key] as Array).append(v)
    return out

static func _column(rows: Array, index: int) -> Array:
    var values: Array = []
    for r in range(1, rows.size()):
        var row: Array = rows[r]
        var cell := str(row[index]).strip_edges() if index < row.size() else ""
        if cell != "":
            values.append(cell)
    return values

# names in one column must share a prefix (HM, AMR, ...); odd ones are fixed or dropped with a warning
static func _clean_parts(values: Array, slot: String, file_name: String) -> Array:
    var counts := {}
    for v in values:
        var p := part_prefix(v)
        counts[p] = int(counts.get(p, 0)) + 1
    var best := ""
    var best_count := -1
    for p in counts:
        if int(counts[p]) > best_count:
            best = p
            best_count = int(counts[p])
    var out: Array = []
    for v in values:
        var name: String = v
        if part_prefix(name) != best:
            var number := part_number(name)
            if AUTO_FIX_PREFIX and number >= 0:
                var fixed := "%s%d" % [best, number]
                warnings.append("%s: '%s' in column '%s' does not start with '%s', changed to '%s'" % [file_name, name, slot, best, fixed])
                name = fixed
            else:
                warnings.append("%s: '%s' in column '%s' dropped (wrong prefix)" % [file_name, name, slot])
                continue
        if not out.has(name):
            out.append(name)
    return out

# "HM12" -> "HM"
static func part_prefix(part: String) -> String:
    var n := 0
    while n < part.length() and not part[n].is_valid_int():
        n += 1
    return part.substr(0, n)

# "HM12" -> 12   (-1 when there is no number)
static func part_number(part: String) -> int:
    var prefix := part_prefix(part)
    var rest := part.substr(prefix.length())
    return int(rest) if rest.is_valid_int() else -1
