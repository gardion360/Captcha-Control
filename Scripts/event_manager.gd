# Loads the scripted events and decides which ones happen on a given day.
#
# Event files (JSON, one object or a list of objects). Looked for in:
#   res://events/*.json              <- ships with the game (add *.json to the export filter)
#   <next to the game>/events/*.json <- extra / modded events; the same id replaces the built-in one
#
# Minimal example:
#   { "id": "old_inspector", "day": 3, "position": 1, "model": "res://travelers/events/inspector.glb",
#     "kind": "human", "issues": [], "greeting": "Routine check. Let me through.", "expected": "approve",
#     "sets_on_approve": ["inspector_trusts_you"] }
#
# Full list of fields: see the top of story_event.gd and events/example_events.json.
class_name EventManager
extends RefCounted

const RES_FOLDER := "res://events"
const USER_FOLDER := "events"

var events: Dictionary = {}      # id -> StoryEvent
var errors: Array[String] = []

static func load_all() -> EventManager:
    var m := EventManager.new()
    var folders: Array[String] = [RES_FOLDER]
    var loop := Engine.get_main_loop()
    if loop != null and (loop as SceneTree).root.has_node("Util"):
        folders.append((loop as SceneTree).root.get_node("Util").get_user_folder(USER_FOLDER))
    for folder in folders:
        m._load_folder(folder)
    for e in m.errors:
        push_warning("EventManager: " + e)
    return m

func _load_folder(folder: String) -> void:
    if not DirAccess.dir_exists_absolute(folder):
        return
    for file: String in DirAccess.get_files_at(folder):
        var base := file.trim_suffix(".remap").trim_suffix(".import")
        if base.get_extension().to_lower() != "json":
            continue
        var text := FileAccess.get_file_as_string(folder.path_join(base))
        var parsed = JSON.parse_string(text)
        if parsed == null:
            errors.append("%s is not valid JSON (a comma or quote is missing somewhere)" % base)
            continue
        var list: Array = parsed if parsed is Array else [parsed]
        for d in list:
            if d is Dictionary:
                add(StoryEvent.from_dict(d, base))

# events can also be created in code:  manager.add(StoryEvent.from_dict({...}))
func add(e: StoryEvent) -> void:
    if e != null:
        events[e.id] = e

# Works out the day's queue. `count` visitors, the first `reserved` of them already scripted elsewhere
# (the tutorial). Returns an Array with one entry per visitor: a StoryEvent or null (= random visitor).
# "extra" events make the queue longer than `count`.
func plan(day: int, count: int, reserved: int, save: SaveData, rng: RandomNumberGenerator) -> Array:
    var queue: Array = []
    queue.resize(count)
    var candidates: Array = []
    for e: StoryEvent in events.values():
        if e.is_available(day, save) and (e.chance >= 1.0 or rng.randf() < e.chance):
            candidates.append(e)
    candidates.sort_custom(func(a: StoryEvent, b: StoryEvent): return a.priority > b.priority or (a.priority == b.priority and a.id < b.id))

    var extras: Array = []
    for e: StoryEvent in candidates:
        var free := _free_slots(queue, reserved)
        if e.extra or free.is_empty():
            if e.extra or reserved >= count:
                extras.append(e)
            else:
                push_warning("EventManager: no free slot for event '%s' on day %d" % [e.id, day])
            continue
        queue[_pick_slot(e, free, count, rng)] = e
    for e: StoryEvent in extras:
        var at := _resolve(e.position, queue.size() + 1, reserved, rng)
        queue.insert(clampi(at, reserved, queue.size()), e)
    return queue

func _free_slots(queue: Array, reserved: int) -> Array:
    var free: Array = []
    for i in range(reserved, queue.size()):
        if queue[i] == null:
            free.append(i)
    return free

func _pick_slot(e: StoryEvent, free: Array, count: int, rng: RandomNumberGenerator) -> int:
    var wanted := _resolve(e.position, count, 0, rng)
    if str(e.position) == "random":
        return free[rng.randi() % free.size()]
    # the wanted slot, or the closest free one
    var best: int = free[0]
    for i: int in free:
        if absi(i - wanted) < absi(best - wanted):
            best = i
    return best

# turns a position into a slot number
func _resolve(position: Variant, count: int, reserved: int, rng: RandomNumberGenerator) -> int:
    if position is String or position is StringName:
        match str(position):
            "first":
                return reserved
            "last":
                return count - 1
            _:
                return rng.randi_range(reserved, maxi(count - 1, reserved))
    var p := int(position)
    return p if p >= 0 else count + p
