# Builds visitors. Edit the tables and the chances below to tune the game.
class_name TravelerGenerator
extends RefCounted

const FIRST_NAMES := ["Aiko", "Marek", "Lena", "Tomas", "Ines", "Kofi", "Sasha", "Noor", "Dara", "Elias", "Mira", "Jonas", "Yuki", "Rafa", "Selma", "Oskar"]
const LAST_NAMES := ["Voss", "Tanaka", "Okafor", "Lindqvist", "Marlow", "Reyes", "Kessler", "Novak", "Ibarra", "Haddad", "Sorel", "Brandt", "Mori", "Duarte"]
const COUNTRIES := ["Veltria", "Okaro", "Novaterra", "Kessel Union", "Marenia", "Solvang", "Tavira", "Orlend"]
const PURPOSES := ["Work contract", "Visiting family", "Tourism", "Business meeting", "Medical appointment", "Study programme"]
const STAYS := ["Three days", "A week", "Just the weekend", "Two weeks", "Until the end of the month"]
const ISSUES := ["expired", "photo_mismatch", "origin_mismatch", "name_mismatch", "no_record", "spoken_origin"]

const ISSUE_CHANCE := 0.4          # chance the paperwork has a problem
const SECOND_ISSUE_CHANCE := 0.25
const HUMAN_CHANCE := 0.45
const ANDROID_CHANCE := 0.30       # androids WITH a conscience; the remainder are fake androids
const NERVOUS_CHANCE := 0.25       # of humans: how many are jumpy during the captcha test
const DISGUISE_PER_DAY := 0.2      # fake androids start imitating human timing after day 2

# forced (optional, for scripted visitors): "kind", "issues" (exact list, may be empty), "hint",
# "profile" (captcha behaviour: human | nervous | conscious | android | disguised),
# plus, for story events: "model" (a model entry), "doc" / "answers" (overrides), "event_id", "dialogue", "expected"
# save (optional): the current SaveData. With it, NPC looks from the sheets are never repeated.
static func generate(rng: RandomNumberGenerator, today: String, used_ids: Dictionary, day := 2, forced := {}, save: SaveData = null) -> Traveler:
	var t := Traveler.new()
	var first_names: Array = FIRST_NAMES
	var last_names: Array = LAST_NAMES

	# ID number: 4 to 6 digits, never repeated
	var digits := rng.randi_range(4, 6)
	var id := str(forced.get("doc", {}).get("id_number", ""))
	while id == "" or (used_ids.has(id) and not forced.get("doc", {}).has("id_number")):
		id = str(rng.randi_range(int(pow(10, digits - 1)), int(pow(10, digits)) - 1))
	used_ids[id] = true

	# what kind of visitor?
	var roll := rng.randf()
	var kind: String = forced.get("kind", "human" if roll < HUMAN_CHANCE else ("android" if roll < HUMAN_CHANCE + ANDROID_CHANCE else "fake_android"))
	t.kind = kind
	var pool := "human" if kind == "human" else "android"

	# the look: a fixed model (story event), a fresh never-used combination from the sheets, or a plain model
	var npc := {}
	if forced.has("model"):
		t.model = forced["model"]
	else:
		var pools := NpcRandomizer.available_pools(pool)
		if not pools.is_empty():
			npc = NpcRandomizer.roll(pools[rng.randi() % pools.size()], rng, save)
		if not npc.is_empty():
			t.model = {"pool": pool, "npc_pool": npc["pool"], "parts": npc["parts"], "choice": npc["choice"],
				"key": npc["key"], "seed": rng.randi()}
			var db := NpcDatabase.pool(npc["pool"])
			if not (db["first"] as Array).is_empty():
				first_names = db["first"]
			if not (db["last"] as Array).is_empty():
				last_names = db["last"]
		else:
			t.model = TravelerModels.pick(pool, rng)
	t.doc_model = t.model

	var first: String = npc.get("first", "") if not npc.is_empty() else first_names[rng.randi() % first_names.size()]
	var last: String = npc.get("last", "") if not npc.is_empty() else last_names[rng.randi() % last_names.size()]
	if first == "" or last == "":
		first = first_names[rng.randi() % first_names.size()]
		last = last_names[rng.randi() % last_names.size()]
	var origin: String = COUNTRIES[rng.randi() % COUNTRIES.size()]
	var expiry := _date(rng, int(today.substr(0, 4)) + rng.randi_range(1, 5))
	t.doc = {"id_number": id, "name": "%s %s" % [first, last], "origin": origin, "expiry": expiry}
	for key in forced.get("doc", {}):
		t.doc[key] = str(forced["doc"][key])
	if forced.get("doc", {}).has("name"):
		var split: PackedStringArray = str(t.doc["name"]).split(" ", false, 1)
		first = split[0] if split.size() > 0 else first
		last = split[1] if split.size() > 1 else last
	origin = t.doc["origin"]
	t.record = t.doc.duplicate()
	var spoken_origin := origin

	# what is wrong with the paperwork?
	var picked: Array[String] = []
	if forced.has("issues"):
		for issue in forced["issues"]:
			picked.append(issue)
	elif rng.randf() < ISSUE_CHANCE:
		var options := ISSUES.duplicate()
		for n in (2 if rng.randf() < SECOND_ISSUE_CHANCE else 1):
			picked.append(options.pop_at(rng.randi() % options.size()))
	if "no_record" in picked:     # these two can't be seen without a record
		picked.erase("origin_mismatch")
		picked.erase("name_mismatch")
	t.issues = picked
	for issue in picked:
		match issue:
			"expired":
				t.doc["expiry"] = _date(rng, int(today.substr(0, 4)) - rng.randi_range(1, 3))
				t.record["expiry"] = t.doc["expiry"]
			"photo_mismatch":
				t.doc_model = TravelerModels.pick_other(t.model, rng)
			"origin_mismatch":
				t.doc["origin"] = _other(COUNTRIES, origin, rng)
			"name_mismatch":
				t.doc["name"] = "%s %s" % [_other(first_names, first, rng), last]
			"spoken_origin":
				spoken_origin = _other(COUNTRIES, t.doc["origin"], rng)
	if "no_record" in picked:
		t.record = {}

	# how the visitor behaves in the captcha test
	match kind:
		"human":
			t.captcha_profile = "nervous" if rng.randf() < NERVOUS_CHANCE else "human"
		"android":
			t.captcha_profile = "conscious"
		"fake_android":
			var disguise := clampf((day - 2) * DISGUISE_PER_DAY, 0.0, 0.8)
			t.captcha_profile = "disguised" if rng.randf() < disguise else "android"

	if forced.has("profile"):
		t.captcha_profile = forced["profile"]

	# spoken answers (a fake android that isn't disguised talks a little stiffly)
	var stiff := t.captcha_profile == "android"
	var purpose: String = PURPOSES[rng.randi() % PURPOSES.size()]
	var stay: String = STAYS[rng.randi() % STAYS.size()]
	if stiff:
		t.answers = {
			"origin": "I originate from %s." % spoken_origin,
			"purpose": "My purpose: %s." % purpose.to_lower(),
			"duration": "Duration of stay: %s." % stay.to_lower(),
		}
	else:
		var casual := ["I'm from %s.", "%s, born and raised.", "Uh... %s.", "%s."]
		t.answers = {
			"origin": str(casual[rng.randi() % casual.size()]) % spoken_origin,
			"purpose": purpose + ".",
			"duration": stay + ".",
		}
	for key in forced.get("answers", {}):
		t.answers[key] = str(forced["answers"][key])
	t.tutorial_hint = str(forced.get("hint", ""))
	t.event_id = str(forced.get("event_id", ""))
	t.dialogue = forced.get("dialogue", {})
	t.expected = str(forced.get("expected", ""))
	return t

static func _other(list: Array, current: String, rng: RandomNumberGenerator) -> String:
	var choice := current
	while choice == current:
		choice = list[rng.randi() % list.size()]
	return choice

static func _date(rng: RandomNumberGenerator, year: int) -> String:
	return "%04d-%02d-%02d" % [year, rng.randi_range(1, 12), rng.randi_range(1, 28)]
