# One scripted event: a specific visitor (usually with a premade model) who turns up on a chosen day.
# Events are written as JSON in res://events/ (or an events/ folder next to the game). See EventManager.
class_name StoryEvent
extends RefCounted

var id := ""
var days: Array[int] = []        # exact days; empty = any day between min_day and max_day
var min_day := 1
var max_day := 9999
var position: Variant = "random" # 0-based place in the day's queue, negative = from the end, or "first"|"last"|"random"
var extra := false               # true: an additional visitor instead of replacing a random one
var chance := 1.0                # 0..1, rolled once per day
var repeat := false              # can it happen again after it has happened?
var priority := 0                # higher goes first when events compete for a slot
var requires: Array[String] = [] # story flags that must be set
var excludes: Array[String] = [] # story flags that must NOT be set
var requires_events: Array[String] = []   # events that must have happened already

# the visitor
var kind := "human"              # human | android | fake_android
var issues: Variant = null       # null = random paperwork problems, [] = clean, ["expired", ...] = exactly these
var profile := ""                # captcha behaviour; "" = by kind
var expected := ""               # "" = normal rules, "approve" or "deny" = this visitor is a special case
var doc := {}                    # overrides: id_number, name, origin, expiry
var answers := {}                # overrides: origin, purpose, duration
var model := ""                  # premade model: res://travelers/events/old_inspector.glb
var npc := {}                    # OR a fixed look from the sheets: { "pool": "HF", "parts": { "hair": "HF3", ... } }
var greeting := ""               # shown when they arrive
var on_approve := ""             # shown after you let them in
var on_deny := ""                # shown after you turn them away
var sets_on_approve: Array[String] = []   # flags set after approving / denying / either
var sets_on_deny: Array[String] = []
var sets_always: Array[String] = []
var source := ""

static func from_dict(d: Dictionary, source_name := "") -> StoryEvent:
	var e := StoryEvent.new()
	e.source = source_name
	e.id = str(d.get("id", ""))
	if e.id == "":
		push_warning("StoryEvent: an event in %s has no id (skipped)" % source_name)
		return null
	if d.has("day"):
		e.days.append(int(d["day"]))
	for x in d.get("days", []):
		e.days.append(int(x))
	e.min_day = int(d.get("min_day", 1))
	e.max_day = int(d.get("max_day", 9999))
	e.position = d.get("position", "random")
	e.extra = bool(d.get("extra", false))
	e.chance = clampf(float(d.get("chance", 1.0)), 0.0, 1.0)
	e.repeat = bool(d.get("repeat", false))
	e.priority = int(d.get("priority", 0))
	e.requires = _strings(d.get("requires", []))
	e.excludes = _strings(d.get("excludes", []))
	e.requires_events = _strings(d.get("requires_events", []))
	e.kind = str(d.get("kind", "human"))
	if d.has("issues"):
		e.issues = _strings(d["issues"])
	e.profile = str(d.get("profile", ""))
	e.expected = str(d.get("expected", ""))
	e.doc = d.get("doc", {})
	e.answers = d.get("answers", {})
	e.model = str(d.get("model", ""))
	e.npc = d.get("npc", {})
	e.greeting = str(d.get("greeting", ""))
	e.on_approve = str(d.get("on_approve", ""))
	e.on_deny = str(d.get("on_deny", ""))
	e.sets_on_approve = _strings(d.get("sets_on_approve", []))
	e.sets_on_deny = _strings(d.get("sets_on_deny", []))
	e.sets_always = _strings(d.get("sets_always", []))
	return e

static func _strings(list: Variant) -> Array[String]:
	var out: Array[String] = []
	if list is Array:
		for x in list:
			out.append(str(x))
	return out

# can this event happen on this day, given the save?
func is_available(day: int, save: SaveData) -> bool:
	if not days.is_empty():
		if not days.has(day):
			return false
	elif day < min_day or day > max_day:
		return false
	if save != null:
		if not repeat and save.events_done.has(id):
			return false
		for f in requires:
			if not save.has_flag(f):
				return false
		for f in excludes:
			if save.has_flag(f):
				return false
		for e in requires_events:
			if not save.events_done.has(e):
				return false
	return true

# the dictionary TravelerGenerator.generate() takes as "forced"
func to_forced(rng: RandomNumberGenerator) -> Dictionary:
	var forced := {"kind": kind, "event_id": id, "expected": expected,
		"dialogue": {"greeting": greeting, "approve": on_approve, "deny": on_deny}}
	if issues != null:
		forced["issues"] = issues
	if profile != "":
		forced["profile"] = profile
	if not doc.is_empty():
		forced["doc"] = doc
	if not answers.is_empty():
		forced["answers"] = answers
	var pool := "human" if kind == "human" else "android"
	if not npc.is_empty():
		forced["model"] = {"pool": pool, "npc_pool": str(npc.get("pool", "")), "parts": npc.get("parts", {}),
			"key": "event:" + id, "seed": rng.randi()}
	elif model != "":
		forced["model"] = {"pool": pool, "path": model, "key": "event:" + id, "seed": rng.randi()}
	return forced
