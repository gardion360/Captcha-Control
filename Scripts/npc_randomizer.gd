# Builds a random NPC out of the part names in the sheets and NEVER builds the same one twice in a save.
#
#   var npc := NpcRandomizer.roll("HM", rng, save)    # {} if the pool does not exist or is used up
#   npc = { "pool": "HM", "parts": { "hair": "HM5", "arm_r": "AMR12", ... }, "key": "...",
#           "choice": {...}, "first": "James", "last": "Carter" }
#
# A "look" is one part per slot. It is recorded in the save (SaveData.used_looks) the moment it is rolled.
class_name NpcRandomizer
extends RefCounted

# Which sheets feed which kind of visitor. Add "AM"/"AF" sheets later for android bodies.
const POOLS := {"human": ["HM", "HF"], "android": ["AM", "AF"]}

# Slots that must come from the SAME ID, so the body matches itself (left/right arm, matching skin tone ...).
# Remove a slot (or a whole group) to let it vary on its own, for example take "face" out for more variety.
const LINKED := [["arm_r", "arm_l", "torso", "leg_r", "leg_l", "face"]]

const RECENT := 8                  # a new visitor must not look like the last N visitors ...
const MIN_DIFFERENT_GROUPS := 3    # ... they must differ in at least this many independent choices
const TRIES := 300

# the pools for a kind that actually have a sheet loaded
static func available_pools(kind_pool: String) -> Array:
    var out: Array = []
    for p in POOLS.get(kind_pool, []):
        if NpcDatabase.has_pool(p):
            out.append(p)
    return out

# ---------------------------------------------------------------- rolling

static func roll(pool_name: String, rng: RandomNumberGenerator, save: SaveData) -> Dictionary:
    var db := NpcDatabase.pool(pool_name)
    if db.is_empty():
        return {}
    var groups := _groups(db)
    if groups.is_empty():
        return {}
    var total := capacity(pool_name)
    if save != null and save.look_count(pool_name) >= total:
        push_warning("NpcRandomizer: every %s combination has been used in this save" % pool_name)
        return {}

    var recent: Array = [] if save == null else save.recent_looks.get(pool_name, [])
    var picked: Dictionary = {}
    for attempt in TRIES * 4:
        var choice := _random_choice(groups, rng)
        var key := _key(db, groups, choice)
        if save != null and save.look_used(pool_name, key):
            continue
        # insist on variety first, relax it if the pool is nearly used up
        if attempt < TRIES and _too_similar(choice, recent):
            continue
        picked = {"choice": choice, "key": key}
        break
    if picked.is_empty():
        return {}

    var parts := _parts(db, groups, picked["choice"])
    if save != null:
        save.mark_look(pool_name, picked["key"])
        recent.append(picked["choice"])
        while recent.size() > RECENT:
            recent.pop_front()
        save.recent_looks[pool_name] = recent
    var firsts: Array = db["first"]
    var lasts: Array = db["last"]
    return {
        "pool": pool_name, "parts": parts, "key": picked["key"], "choice": picked["choice"],
        "first": firsts[rng.randi() % firsts.size()] if not firsts.is_empty() else "",
        "last": lasts[rng.randi() % lasts.size()] if not lasts.is_empty() else "",
    }

# how many different looks the sheet allows
static func capacity(pool_name: String) -> float:
    var db := NpcDatabase.pool(pool_name)
    var total := 1.0
    for g in _groups(db):
        total *= float((g["options"] as Array).size())
    return total if not _groups(db).is_empty() else 0.0

# a clearly different look of the same pool, NOT recorded (for a passport photo that does not match)
static func other_look(entry: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
    var db := NpcDatabase.pool(str(entry.get("npc_pool", "")))
    var out := entry.duplicate(true)
    out["seed"] = rng.randi()
    if db.is_empty():
        return out
    var groups := _groups(db)
    var original: Dictionary = entry.get("choice", {})
    for attempt in TRIES:
        var choice := _random_choice(groups, rng)
        if original.is_empty() or _differences(choice, original) >= MIN_DIFFERENT_GROUPS:
            out["choice"] = choice
            out["parts"] = _parts(db, groups, choice)
            out["key"] = "other:" + _key(db, groups, choice)
            return out
    return out

# ---------------------------------------------------------------- internals

# groups = [ { "slots": [...], "options": [numeric ids or part names] } ]
static var _group_cache := {}

static func _groups(db: Dictionary) -> Array:
    var name: String = db.get("name", "")
    if _group_cache.has(name):
        return _group_cache[name]
    var slots: Dictionary = db["slots"]
    var used := {}
    var groups: Array = []
    for linked: Array in LINKED:
        var present: Array = []
        for s in linked:
            if slots.has(s) and not (slots[s] as Array).is_empty():
                present.append(s)
        if present.is_empty():
            continue
        # the IDs that exist in every slot of the group
        var ids: Array = []
        for part in slots[present[0]]:
            var n := NpcDatabase.part_number(part)
            var everywhere := n >= 0
            for s in present:
                if everywhere and _find_by_number(slots[s], n) == "":
                    everywhere = false
            if everywhere and not ids.has(n):
                ids.append(n)
        if ids.is_empty():
            continue
        groups.append({"slots": present, "options": ids, "by_id": true})
        for s in present:
            used[s] = true
    for s in NpcDatabase.SLOTS:
        if not used.has(s) and slots.has(s) and not (slots[s] as Array).is_empty():
            groups.append({"slots": [s], "options": (slots[s] as Array).duplicate(), "by_id": false})
    _group_cache[name] = groups
    return groups

static func clear_cache() -> void:
    _group_cache.clear()

static func _find_by_number(parts: Array, n: int) -> String:
    for p in parts:
        if NpcDatabase.part_number(p) == n:
            return p
    return ""

static func _random_choice(groups: Array, rng: RandomNumberGenerator) -> Dictionary:
    var choice := {}
    for i in groups.size():
        var options: Array = groups[i]["options"]
        choice[i] = options[rng.randi() % options.size()]
    return choice

static func _parts(db: Dictionary, groups: Array, choice: Dictionary) -> Dictionary:
    var parts := {}
    for i in groups.size():
        var g: Dictionary = groups[i]
        for s in g["slots"]:
            if g["by_id"]:
                parts[s] = _find_by_number(db["slots"][s], int(choice[i]))
            else:
                parts[s] = choice[i]
    return parts

static func _key(db: Dictionary, groups: Array, choice: Dictionary) -> String:
    var parts := _parts(db, groups, choice)
    var bits: Array[String] = []
    for s in NpcDatabase.SLOTS:
        if parts.has(s):
            bits.append(parts[s])
    return ",".join(bits)

static func _differences(a: Dictionary, b: Dictionary) -> int:
    var n := 0
    for k in a:
        if not b.has(k) or str(b[k]) != str(a[k]):
            n += 1
    return n

static func _too_similar(choice: Dictionary, recent: Array) -> bool:
    for r: Dictionary in recent:
        if _differences(choice, r) < MIN_DIFFERENT_GROUPS:
            return true
    return false
