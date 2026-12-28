# AUTOLOAD: register as "Game" in Project Settings > Globals, BELOW "Util".
# Runs the days: scripted tutorial on day 1, then generated visitors (day + 2 per day).
# Rules: humans and androids WITH a conscience are allowed in. Deny anyone with improper papers,
# and deny "fake androids" (androids without a conscience).
extends Node

signal day_started(day: int, visitors: int)
signal traveler_changed(traveler: Traveler)      # null when the day is over
signal answer_given(question_id: String, text: String)
signal decision_made(approved: bool)
signal decision_result(correct: bool, message: String)
signal day_ended(summary: Dictionary)
signal stats_changed
signal event_started(event_id: String, traveler: Traveler)             # a scripted visitor has arrived
signal event_resolved(event_id: String, approved: bool, traveler: Traveler)   # you decided about them

const QUESTIONS := [
    {"id": "origin", "label": "Where are you from?"},
    {"id": "purpose", "label": "Purpose of your visit?"},
    {"id": "duration", "label": "How long will you stay?"},
]
const ISSUE_TEXT := {
    "expired": "the document had expired",
    "photo_mismatch": "the photo did not match the visitor",
    "origin_mismatch": "the origin on the document differs from the database",
    "name_mismatch": "the name on the document differs from the database",
    "no_record": "the ID number has no database record",
    "spoken_origin": "the visitor's answer contradicted the document",
}
const RULES_TEXT := "Humans: welcome with valid papers.   Androids: welcome only with a conscience and valid papers.   Deny: expired, mismatched or unrecorded ID."

# Day 1. Edit freely: kind = human | android | fake_android, issues = problems with the papers,
# profile = how they behave in the captcha test (see captcha_test.gd).
const TUTORIAL := [
    {"kind": "human", "issues": [], "profile": "human",
     "hint": "TUTORIAL: Humans are welcome. Compare the passport photo with the visitor, look the ID up in the database, ask a question if you like, then approve."},
    {"kind": "android", "issues": [], "profile": "conscious",
     "hint": "TUTORIAL: Androids with a conscience are welcome too. Run the CAPTCHA test to see how a conscious android solves it: a little careful, a little human."},
    {"kind": "fake_android", "issues": [], "profile": "android",
     "hint": "TUTORIAL: Some androids have no conscience. Run the CAPTCHA test. A machine without a conscience solves it instantly and flawlessly. Deny it."},
]

const POINTS_CORRECT := 10
const POINTS_WRONG := -15

var today := "2087-03-14"        # the in-game date (documents are checked against it)
var day := 0                     # 0 = the first day has not started yet
var day_total := 0
var day_done := 0
var day_correct := 0
var day_mistakes := 0
var day_active := false
var score := 0
var mistakes := 0
var processed := 0
var current: Traveler = null
var decided := false
var studio: PassportStudio
var rng := RandomNumberGenerator.new()

const DEFAULT_SLOT := "slot1"

var save: SaveData               # the current save (progress, used IDs and NPC looks, story flags)
var events: EventManager         # scripted events (res://events/*.json)

var _roster: Array = []          # scripted tutorial visitors for today (empty = all random)
var _queue: Array = []           # today's story events by position (StoryEvent or null)

func _ready() -> void:
    rng.randomize()
    studio = PassportStudio.new()
    add_child(studio)
    events = EventManager.load_all()
    if not continue_game(DEFAULT_SLOT):
        new_game(DEFAULT_SLOT)

# ---------------------------------------------------------------- saves

# starts a fresh save in this slot (an old save in the same slot is replaced)
func new_game(slot := DEFAULT_SLOT) -> void:
    save = SaveData.new_slot(slot)
    _apply_save()
    save.save()

# loads a slot; false if it does not exist
func continue_game(slot := DEFAULT_SLOT) -> bool:
    var loaded := SaveData.load_slot(slot)
    if loaded == null:
        return false
    save = loaded
    _apply_save()
    return true

func save_game() -> void:
    save.day = day + 1 if not day_active else day
    save.score = score
    save.mistakes = mistakes
    save.processed = processed
    save.save()

func _apply_save() -> void:
    day = maxi(save.day - 1, 0)       # the next day to play is save.day
    score = save.score
    mistakes = save.mistakes
    processed = save.processed
    day_active = false
    current = null
    stats_changed.emit()

# the day the UI should offer next
func next_day() -> int:
    return maxi(save.day, 1)

func visitors_for_day(d: int) -> int:
    return d + 2                 # day 1 = 3 (the tutorial), then one more each day

func start_day(d: int) -> void:
    day = d
    day_total = visitors_for_day(d)
    day_done = 0
    day_correct = 0
    day_mistakes = 0
    day_active = true
    _roster = TUTORIAL.duplicate(true) if d == 1 else []
    _queue = events.plan(d, day_total, _roster.size(), save, rng)
    day_total = _queue.size()        # "extra" events make the day longer
    day_started.emit(day, day_total)
    _spawn()

# call after a decision: brings in the next visitor, or ends the day
func advance() -> void:
    if not day_active or not decided:
        return
    if day_done >= day_total:
        day_active = false
        current = null
        save.day = day + 1
        save_game()
        traveler_changed.emit(null)
        day_ended.emit({
            "day": day, "visitors": day_total, "correct": day_correct,
            "mistakes": day_mistakes, "score": score, "next_visitors": visitors_for_day(day + 1),
        })
    else:
        _spawn()

func _spawn() -> void:
    var forced := {}
    if day_done < _roster.size():
        forced = _roster[day_done]
    elif day_done < _queue.size() and _queue[day_done] != null:
        forced = (_queue[day_done] as StoryEvent).to_forced(rng)
    current = TravelerGenerator.generate(rng, today, save.used_ids, day, forced, save)
    save.used_ids[current.doc["id_number"]] = true
    save.save()                       # the ID number and look are now used up, even if the game quits
    decided = false
    traveler_changed.emit(current)
    if current.event_id != "":
        event_started.emit(current.event_id, current)
    stats_changed.emit()

func photo(entry: Dictionary, style: String) -> Texture2D:
    return await studio.photo(entry, style)

func ask(question_id: String) -> String:
    var text: String = current.answers.get(question_id, "...")
    answer_given.emit(question_id, text)
    return text

# the computer's record for the ID number on the document ({} = nothing found)
func lookup() -> Dictionary:
    return current.record

# returns the cached captcha test for the current visitor (the first call creates it)
func run_captcha() -> Dictionary:
    if current.captcha.is_empty():
        var challenge := CaptchaTest.make(rng)
        current.captcha = {
            "challenge": challenge,
            "sim": CaptchaTest.simulate(current.captcha_profile, challenge, rng),
        }
    return current.captcha

func should_approve(t: Traveler) -> bool:
    if t.expected == "approve":
        return true
    if t.expected == "deny":
        return false
    return t.is_clean() and t.has_conscience()

func decide(approve: bool) -> void:
    if decided or current == null or not day_active:
        return
    decided = true
    processed += 1
    day_done += 1
    var correct := approve == should_approve(current)
    if correct:
        score += POINTS_CORRECT
        day_correct += 1
    else:
        score += POINTS_WRONG
        mistakes += 1
        day_mistakes += 1
    var message := _explain(approve, correct)
    if current.event_id != "":
        message = _finish_event(approve, message)
    decision_made.emit(approve)
    decision_result.emit(correct, message)
    stats_changed.emit()
    save_game()

# records the event, sets its story flags and adds its closing line to the result
func _finish_event(approve: bool, message: String) -> String:
    var e: StoryEvent = events.events.get(current.event_id)
    save.events_done[current.event_id] = {"day": day, "approved": approve}
    if e != null:
        for f in e.sets_always + (e.sets_on_approve if approve else e.sets_on_deny):
            save.set_flag(f)
    var line := str(current.dialogue.get("approve" if approve else "deny", ""))
    event_resolved.emit(current.event_id, approve, current)
    return (line + "\n" + message) if line != "" else message

func _explain(approve: bool, correct: bool) -> String:
    var reasons: Array[String] = []
    for issue in current.issues:
        reasons.append(ISSUE_TEXT.get(issue, issue))
    if not current.has_conscience():
        reasons.append("the visitor is an android without a conscience")
    if reasons.is_empty():
        return "Everything checked out." if correct else "That visitor was clean."
    var joined := ", ".join(reasons)
    if correct:
        return "Reason: " + joined + "."
    return ("You let through a problem: " + joined + ".") if approve else "That visitor was clean."
