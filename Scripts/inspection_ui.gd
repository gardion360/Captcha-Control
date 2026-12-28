# The inspection screen: the visitor at the booth, the passport, the database record, an interview,
# the captcha test and approve / deny. Also shows the day intro and day summary banners.
# Built entirely in code. Use it: add an empty Control inside your ComputerMenu, attach this script,
# set it to Full Rect.
class_name InspectionUI
extends Control

@export var ui_theme: Theme

var _booth_photo: TextureRect
var _doc_photo: TextureRect
var _doc_values := {}
var _rec_values := {}
var _rec_grid: GridContainer
var _rec_prompt: Label
var _rec_status: Label
var _log: RichTextLabel
var _stats: Label
var _hint: Label
var _feedback: Label
var _lookup_btn: Button
var _captcha_btn: Button
var _approve_btn: Button
var _deny_btn: Button
var _next_btn: Button
var _question_btns: Array[Button] = []
var _captcha_layer: Control
var _captcha_panel: CaptchaPanel
var _banner_layer: Control
var _banner_title: Label
var _banner_body: Label
var _banner_button: Button
var _banner_action := Callable()

func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if ui_theme:
        theme = ui_theme
    _build()
    Game.traveler_changed.connect(_on_traveler)
    Game.answer_given.connect(_on_answer)
    Game.decision_result.connect(_on_result)
    Game.stats_changed.connect(_update_stats)
    Game.day_ended.connect(_on_day_ended)
    Game.day_started.connect(func(_d, _n): _banner_layer.hide())
    _update_stats()
    if Game.current:
        _on_traveler(Game.current)
    elif not Game.day_active:
        _show_day_intro(Game.next_day())

# ---------------------------------------------------------------- building

func _build() -> void:
    var bg := ColorRect.new()
    bg.color = Color(0.07, 0.07, 0.10)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(bg)

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["left", "top", "right", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 18)
    add_child(margin)

    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 8)
    margin.add_child(column)

    var top := HBoxContainer.new()
    column.add_child(top)
    var title := Label.new()
    title.text = "BORDER TERMINAL"
    title.add_theme_font_size_override("font_size", 24)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(title)
    _stats = Label.new()
    top.add_child(_stats)

    var rules := Label.new()
    rules.text = Game.RULES_TEXT
    rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    rules.add_theme_font_size_override("font_size", 13)
    rules.modulate = Color(1, 1, 1, 0.55)
    column.add_child(rules)

    _hint = Label.new()
    _hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _hint.modulate = Color("f0c040")
    _hint.hide()
    column.add_child(_hint)

    var photo_h := clampf(get_viewport_rect().size.y - 500.0, 130.0, 300.0)
    var photo_size := Vector2(photo_h * 280.0 / 360.0, photo_h)
    var panels := HBoxContainer.new()
    panels.add_theme_constant_override("separation", 12)
    panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(panels)

    var booth := _panel("AT THE BOOTH", panels)
    _booth_photo = _photo_rect(photo_size)
    booth.add_child(_booth_photo)

    var card := _panel("PASSPORT", panels)
    var card_row := HBoxContainer.new()
    card_row.add_theme_constant_override("separation", 12)
    card.add_child(card_row)
    _doc_photo = _photo_rect(photo_size)
    card_row.add_child(_doc_photo)
    card_row.add_child(_fields(["ID NO.", "NAME", "ORIGIN", "EXPIRES"], _doc_values))
    (_doc_values["ID NO."] as Label).add_theme_font_size_override("font_size", 28)

    var record := _panel("DATABASE RECORD", panels)
    _rec_prompt = Label.new()
    _rec_prompt.text = "Press LOOK UP ID to search the database."
    _rec_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _rec_prompt.modulate = Color(1, 1, 1, 0.6)
    record.add_child(_rec_prompt)
    _rec_status = Label.new()
    _rec_status.hide()
    record.add_child(_rec_status)
    _rec_grid = _fields(["NAME", "ORIGIN", "EXPIRES"], _rec_values)
    _rec_grid.hide()
    record.add_child(_rec_grid)

    var interview := _panel("INTERVIEW", column)
    _log = RichTextLabel.new()
    _log.bbcode_enabled = true
    _log.scroll_following = true
    _log.custom_minimum_size = Vector2(0, 70)
    _log.size_flags_vertical = Control.SIZE_EXPAND_FILL
    interview.add_child(_log)
    var questions := HBoxContainer.new()
    questions.add_theme_constant_override("separation", 8)
    interview.add_child(questions)
    for q in Game.QUESTIONS:
        var b := Button.new()
        b.text = q["label"]
        b.pressed.connect(_on_question.bind(str(q["id"])))
        questions.add_child(b)
        _question_btns.append(b)

    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation", 10)
    column.add_child(actions)
    _lookup_btn = _button("LOOK UP ID", actions, _on_lookup)
    _captcha_btn = _button("CAPTCHA TEST", actions, _on_captcha)
    _feedback = Label.new()
    _feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    actions.add_child(_feedback)
    _next_btn = _button("NEXT VISITOR", actions, func(): Game.advance())
    _deny_btn = _button("DENY", actions, func(): Game.decide(false))
    _approve_btn = _button("APPROVE", actions, func(): Game.decide(true))
    for b in [_deny_btn, _approve_btn, _next_btn]:
        b.custom_minimum_size = Vector2(110, 40)
    _next_btn.hide()

    # captcha overlay
    _captcha_layer = _overlay()
    _captcha_panel = CaptchaPanel.new()
    _captcha_panel.closed.connect(func(): _captcha_layer.hide())
    (_captcha_layer.get_child(1) as CenterContainer).add_child(_captcha_panel)

    # banner overlay (day intro / day summary)
    _banner_layer = _overlay()
    var box := PanelContainer.new()
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.11, 0.11, 0.16)
    style.set_corner_radius_all(10)
    style.set_content_margin_all(28)
    box.add_theme_stylebox_override("panel", style)
    (_banner_layer.get_child(1) as CenterContainer).add_child(box)
    var inner := VBoxContainer.new()
    inner.custom_minimum_size = Vector2(440, 0)
    inner.add_theme_constant_override("separation", 16)
    box.add_child(inner)
    _banner_title = Label.new()
    _banner_title.add_theme_font_size_override("font_size", 30)
    inner.add_child(_banner_title)
    _banner_body = Label.new()
    _banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    inner.add_child(_banner_body)
    _banner_button = _button("OK", inner, _on_banner_pressed)

# full-screen dim + a CenterContainer (child 1) to put content into
func _overlay() -> Control:
    var layer := Control.new()
    layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.hide()
    add_child(layer)
    var dim := ColorRect.new()
    dim.color = Color(0, 0, 0, 0.7)
    dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(dim)
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(center)
    return layer

func _panel(title_text: String, parent: Control) -> VBoxContainer:
    var panel := PanelContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.11, 0.11, 0.16)
    style.set_corner_radius_all(8)
    style.set_content_margin_all(12)
    panel.add_theme_stylebox_override("panel", style)
    parent.add_child(panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 8)
    panel.add_child(box)
    var label := Label.new()
    label.text = title_text
    label.modulate = Color("e5486b")
    box.add_child(label)
    return box

func _photo_rect(size_px: Vector2) -> TextureRect:
    var rect := TextureRect.new()
    rect.custom_minimum_size = size_px
    rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
    rect.clip_contents = true
    rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    return rect

func _fields(keys: Array, store: Dictionary) -> GridContainer:
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 6)
    for key: String in keys:
        var k := Label.new()
        k.text = key
        k.modulate = Color(1, 1, 1, 0.5)
        grid.add_child(k)
        var v := Label.new()
        v.text = "-"
        grid.add_child(v)
        store[key] = v
    return grid

func _button(text: String, parent: Control, callback: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(0, 40)
    b.pressed.connect(callback)
    parent.add_child(b)
    return b

# ---------------------------------------------------------------- banners

func _show_banner(title_text: String, body: String, button_text: String, action: Callable) -> void:
    _banner_title.text = title_text
    _banner_body.text = body
    _banner_button.text = button_text
    _banner_action = action
    _banner_layer.show()

func _on_banner_pressed() -> void:
    _banner_layer.hide()
    if _banner_action.is_valid():
        _banner_action.call()

func _show_day_intro(d: int) -> void:
    _show_banner(
        "DAY %d%s" % [d, " - TUTORIAL" if d == 1 else ""],
        "%d visitors today.\n\n%s" % [Game.visitors_for_day(d), Game.RULES_TEXT],
        "BEGIN", func(): Game.start_day(d))

func _on_day_ended(summary: Dictionary) -> void:
    var next_day: int = int(summary["day"]) + 1
    _show_banner(
        "DAY %d COMPLETE" % summary["day"],
        "Correct: %d / %d\nMistakes: %d\nTotal score: %d\n\nTomorrow: %d visitors." % [
            summary["correct"], summary["visitors"], summary["mistakes"], summary["score"], summary["next_visitors"]],
        "START DAY %d" % next_day, func(): Game.start_day(next_day))

# ---------------------------------------------------------------- game events

func _on_traveler(t: Traveler) -> void:
    if t == null:
        return
    var line: String = t.tutorial_hint if t.tutorial_hint != "" else str(t.dialogue.get("greeting", ""))
    _hint.text = line
    _hint.visible = line != ""
    _booth_photo.texture = null
    _doc_photo.texture = null
    _load_photo(_booth_photo, t.model, "booth", t)
    _load_photo(_doc_photo, t.doc_model, "passport", t)
    (_doc_values["ID NO."] as Label).text = t.doc["id_number"]
    (_doc_values["NAME"] as Label).text = t.doc["name"]
    (_doc_values["ORIGIN"] as Label).text = t.doc["origin"]
    (_doc_values["EXPIRES"] as Label).text = t.doc["expiry"]
    _rec_prompt.show()
    _rec_status.hide()
    _rec_grid.hide()
    _log.clear()
    _log.append_text("[color=#8c8ca1]A visitor steps up to the booth.[/color]\n")
    _feedback.text = ""
    _next_btn.hide()
    _set_actions_enabled(true)

func _load_photo(rect: TextureRect, entry: Dictionary, style: String, t: Traveler) -> void:
    var tex: Texture2D = await Game.photo(entry, style)
    if Game.current == t and is_instance_valid(rect):
        rect.texture = tex

func _on_question(question_id: String) -> void:
    Game.ask(question_id)

func _on_answer(question_id: String, text: String) -> void:
    var label := ""
    for q in Game.QUESTIONS:
        if q["id"] == question_id:
            label = q["label"]
    _log.append_text("[color=#8c8ca1]You: %s[/color]\n" % label)
    _log.append_text("Visitor: %s\n" % text.replace("[", "[lb]"))

func _on_lookup() -> void:
    var rec := Game.lookup()
    _rec_prompt.hide()
    if rec.is_empty():
        _rec_status.text = "NO RECORD FOUND"
        _rec_status.modulate = Color("e5486b")
        _rec_status.show()
        _rec_grid.hide()
        return
    _rec_status.hide()
    (_rec_values["NAME"] as Label).text = rec["name"]
    (_rec_values["ORIGIN"] as Label).text = rec["origin"]
    (_rec_values["EXPIRES"] as Label).text = rec["expiry"]
    _rec_grid.show()

func _on_captcha() -> void:
    _captcha_panel.show_test(Game.run_captcha())
    _captcha_layer.show()

func _on_result(correct: bool, message: String) -> void:
    _feedback.text = ("Correct. " if correct else "Wrong. ") + message
    _feedback.modulate = Color("55c27a") if correct else Color("e5486b")
    _set_actions_enabled(false)
    _next_btn.text = "END DAY" if Game.day_done >= Game.day_total else "NEXT VISITOR"
    _next_btn.show()

func _set_actions_enabled(enabled: bool) -> void:
    for b in [_lookup_btn, _captcha_btn, _approve_btn, _deny_btn] + _question_btns:
        b.disabled = not enabled

func _update_stats() -> void:
    var number := mini(Game.day_done + (0 if Game.decided else 1), maxi(Game.day_total, 1))
    _stats.text = "Day %d    Visitor %d/%d    Score %d    Mistakes %d" % [maxi(Game.day, 1), number, Game.day_total, Game.score, Game.mistakes]
