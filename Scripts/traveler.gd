# One visitor at the booth. Created by TravelerGenerator, owned by the Game autoload.
class_name Traveler
extends RefCounted

var kind := "human"       # human | android | fake_android  (a fake android is an android WITHOUT a conscience)
var doc := {}             # what the visitor hands over: id_number, name, origin, expiry
var record := {}          # what the database holds for that ID number ({} = no record)
var model := {}           # the visitor standing at the booth (see TravelerModels)
var doc_model := {}       # whose face is on the passport photo (differs when the photo is a mismatch)
var answers := {}         # question id -> spoken answer
var issues: Array[String] = []   # hidden truth: what is wrong with the paperwork
var captcha_profile := "human"   # human | nervous | conscious | android | disguised
var captcha := {}         # cached captcha test (challenge + the visitor's attempt)
var tutorial_hint := ""   # shown on screen for scripted tutorial visitors
var event_id := ""        # set when this visitor comes from a StoryEvent
var dialogue := {}        # event lines: greeting / approve / deny
var expected := ""        # "" = normal rules, "approve" / "deny" = scripted special case

func is_android() -> bool:
	return kind != "human"

func has_conscience() -> bool:
	return kind != "fake_android"

func is_clean() -> bool:
	return issues.is_empty()
