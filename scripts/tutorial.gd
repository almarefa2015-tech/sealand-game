class_name Tutorial
extends Control
## First-time guide, played once on a new game:
##   1. the intro story (full-screen pictures with subtitles, tap = next, hold = skip),
##      shown only if the pictures exist in res://assets/story/ (1.jpg, 2.jpg, ...)
##   2. the captain greets the player
##   3. "swipe to look around" and "pinch to zoom" with an animated hand
##   4. hands over to the quest chain (main.gd points at buttons and cells from there)
## While a dialog or the story is on screen the city clock is paused (main.tut_block).

signal finished

const STORY_DIR := "res://assets/story/"
static var STORY := [
	Loc.t("سنة 1967… في عرض البحر، بعيد عن أي دولة."),
	Loc.t("منصة حربية قديمة من أيام الحرب، متسابة للصدا والموج من سنين."),
	Loc.t("قررنا نطلعها ونعيش عليها… ونعلن إنها دولة مستقلة."),
	Loc.t("مفيش مية، ولا أكل، ولا كهربا. كل حاجة هتتبني من الصفر."),
	Loc.t("والدول الكبيرة مش هتسيبنا في حالنا. لازم نصمد."),
	Loc.t("أهلاً بيك في سيلاند."),
]
static var CAPTAIN := Loc.t("المهندس")
const VOICE_DIR := "res://assets/voice/"
var voice: AudioStreamPlayer

var main
var step := ""
var hand: HandPointer
var dim: ColorRect
var bubble: PanelContainer
var bubble_name: Label
var bubble_text: Label
var bubble_portrait: TextureRect
var bubble_hint: Label
var task_label: Label
var skip_btn: Button

# story
var story_layer: ColorRect
var story_pic: TextureRect
var story_sub: Label
var story_skip: Label
var story_bar: ProgressBar
var slides: Array = []
var slide := 0
var slide_t := 0.0
var hold_t := -1.0

var _yaw0 := 0.0
var _dist0 := 0.0
var _t := 0.0
var _queue: Array = []   # pending captain lines for the current step


func _init(m) -> void:
	main = m
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()


# ============================================================== public

func start() -> void:
	visible = true
	slides.clear()
	for i in range(1, STORY.size() + 1):
		for ext in ["jpg", "png", "webp"]:
			var p := "%s%d.%s" % [STORY_DIR, i, ext]
			if ResourceLoader.exists(p):
				slides.append({"tex": load(p), "text": STORY[i - 1]})
				break
	if not slides.is_empty():
		_go("story")
	else:
		_go("hello")


func active() -> bool:
	return visible and step != "" and step != "done"


## True while the city should stand still (story and captain dialogs).
func blocking() -> bool:
	return active() and (step == "story" or bubble.visible)


# ============================================================== steps

func _go(s: String) -> void:
	step = s
	_t = 0.0
	story_layer.visible = s == "story"
	bubble.visible = false
	task_label.visible = false
	hand.visible = false
	dim.visible = false
	skip_btn.visible = s in ["hello", "orbit", "zoom", "build"]
	match s:
		"story":
			slide = 0
			_show_slide()
		"hello":
			_say([
				["hello1", Loc.t("أهلاً بيك يا ريّس! أنا المهندس، وهكون معاك خطوة بخطوة.")],
				["hello2", Loc.t("المنصة دي فاضية دلوقتي. هنبنيها مع بعض لحد ما تبقى مدينة وسط البحر.")],
			], "orbit")
		"orbit":
			_yaw0 = main.cam_yaw
			_task(Loc.t("اسحب بصباعك على الشاشة عشان تلف حوالين المنصة"))
			play_voice("orbit", Loc.t("اسحب بصباعك على الشاشة عشان تلف حوالين المنصة"))
		"zoom":
			_dist0 = main.cam_dist
			_task(Loc.t("قرّب وبعّد بصباعين (أو بعجلة الماوس)"))
			play_voice("zoom", Loc.t("قرّب وبعّد بصباعين (أو بعجلة الماوس)"))
		"build":
			_say([
				["build1", Loc.t("ممتاز! أول حاجة محتاجينها مكان نقعد فيه.")],
				["build2", Loc.t("اختار العشة من تحت، ودوس على أي مكان فاضي في المنصة. وأنا هشاورلك على كل حاجة.")],
			], "done")
		"done":
			visible = false
			finished.emit()


func _say(lines: Array, then: String) -> void:
	_queue = lines.duplicate()
	_queue.append({"next": then})
	_next_line()


func _next_line() -> void:
	if _queue.is_empty():
		return
	var item = _queue.pop_front()
	if item is Dictionary:
		bubble.visible = false
		dim.visible = false
		_go(str(item["next"]))
		return
	dim.visible = true
	bubble.visible = true
	bubble_name.text = CAPTAIN
	if item is Array:
		play_voice(str(item[0]), str(item[1]))
		item = item[1]
	bubble_text.text = str(item)
	bubble_text.visible_ratio = 0.0
	_t = 0.0


func _task(text: String) -> void:
	task_label.text = text
	task_label.visible = true
	hand.visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	match step:
		"story":
			_update_story(delta)
		"orbit":
			# hand swipes left and right across the middle of the screen
			var vs := get_viewport_rect().size
			var k := fmod(_t, 1.6) / 1.6
			hand.position = Vector2(vs.x * (0.62 - 0.24 * k), vs.y * 0.55)
			hand.modulate.a = clampf(minf(k * 5.0, (1.0 - k) * 5.0), 0.0, 1.0)
			if absf(main.cam_yaw - _yaw0) > 0.7:
				hand.modulate.a = 1.0
				_go("zoom")
		"zoom":
			var vs2 := get_viewport_rect().size
			var k2 := fmod(_t, 1.4) / 1.4
			hand.position = Vector2(vs2.x * 0.5 + 40.0 * sin(k2 * TAU), vs2.y * 0.55 + 30.0 * k2)
			hand.modulate.a = 1.0
			if absf(main.cam_dist - _dist0) > _dist0 * 0.18:
				_go("build")
	if bubble.visible:
		bubble_text.visible_ratio = minf(1.0, _t * 45.0 / maxf(1.0, bubble_text.text.length()))
		bubble_hint.modulate.a = 0.5 + 0.5 * sin(_t * 4.0) if bubble_text.visible_ratio >= 1.0 else 0.0


func _gui_input_bubble(event: InputEvent) -> void:
	if _pressed(event):
		if bubble_text.visible_ratio < 1.0:
			bubble_text.visible_ratio = 1.0
			_t = 999.0
		else:
			_next_line()
		accept_event()


func _pressed(event: InputEvent) -> bool:
	return (event is InputEventMouseButton and (event as InputEventMouseButton).pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)


# ============================================================== story

func _show_slide() -> void:
	var s: Dictionary = slides[slide]
	story_pic.texture = s["tex"]
	story_sub.text = s["text"]
	story_sub.visible_ratio = 0.0
	slide_t = 0.0
	story_pic.modulate.a = 0.0


func _update_story(delta: float) -> void:
	slide_t += delta
	story_pic.modulate.a = minf(1.0, slide_t * 1.5)
	# slow push-in on every picture
	var z := 1.0 + slide_t * 0.018
	story_pic.scale = Vector2(z, z)
	story_pic.pivot_offset = story_pic.size * 0.5
	story_sub.visible_ratio = minf(1.0, slide_t * 30.0 / maxf(1.0, story_sub.text.length()))
	if hold_t >= 0.0:
		hold_t += delta
		story_bar.value = hold_t
		if hold_t >= 1.0:
			hold_t = -1.0
			_go("hello")
			return
	if slide_t > 5.5:
		_next_slide()


func _next_slide() -> void:
	slide += 1
	if slide >= slides.size():
		_go("hello")
	else:
		_show_slide()


func _gui_input_story(event: InputEvent) -> void:
	var down := _pressed(event)
	var up := (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed) \
		or (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed)
	if down:
		hold_t = 0.0
		story_bar.value = 0.0
	elif up and hold_t >= 0.0:
		var was_tap := hold_t < 0.25
		hold_t = -1.0
		story_bar.value = 0.0
		if was_tap:
			if story_sub.visible_ratio < 1.0:
				story_sub.visible_ratio = 1.0
				slide_t = maxf(slide_t, 2.0)
			else:
				_next_slide()
	accept_event()


# ============================================================== layout

func _build() -> void:
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_gui_input_bubble)
	dim.visible = false
	add_child(dim)

	# captain's speech bubble (bottom, above the tool bar)
	bubble = PanelContainer.new()
	bubble.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bubble.offset_top = -330.0
	bubble.offset_bottom = -170.0
	bubble.offset_left = -330.0
	bubble.offset_right = 330.0
	var bs: StyleBoxFlat = main._neon_style(false, false, 18)
	bs.bg_color = Color(0.96, 0.93, 0.86, 0.97)
	bs.set_content_margin_all(14)
	bubble.add_theme_stylebox_override("panel", bs)
	bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	bubble.gui_input.connect(_gui_input_bubble)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(hb)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	bubble_portrait = TextureRect.new()
	bubble_portrait.custom_minimum_size = Vector2(120, 120)
	bubble_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bubble_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bubble_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap := STORY_DIR + "engineer.png"
	if ResourceLoader.exists(cap):
		bubble_portrait.texture = load(cap)
		hb.add_child(bubble_portrait)
	bubble_name = Label.new()
	bubble_name.add_theme_font_size_override("font_size", 20)
	bubble_name.add_theme_color_override("font_color", Color(0.08, 0.33, 0.95))
	bubble_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bubble_name)
	bubble_text = Label.new()
	bubble_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble_text.add_theme_font_size_override("font_size", 22)
	bubble_text.add_theme_color_override("font_color", Color(0.12, 0.1, 0.08))
	bubble_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bubble_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bubble_text)
	bubble_hint = Label.new()
	bubble_hint.text = Loc.t("دوس للمتابعة")
	bubble_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	bubble_hint.add_theme_font_size_override("font_size", 15)
	bubble_hint.add_theme_color_override("font_color", Color(0.35, 0.3, 0.25))
	bubble_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bubble_hint)
	bubble.visible = false
	add_child(bubble)

	# big task caption in the middle of the screen
	task_label = Label.new()
	task_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	task_label.offset_top = 40.0
	task_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	task_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	task_label.add_theme_font_size_override("font_size", 32)
	task_label.add_theme_color_override("font_color", main.C_IVORY)
	task_label.add_theme_color_override("font_outline_color", Color(main.C_SAPPHIRE, 0.9))
	task_label.add_theme_constant_override("outline_size", 6)
	task_label.add_theme_color_override("font_shadow_color", Color(main.C_CYAN, 0.55))
	task_label.add_theme_constant_override("shadow_outline_size", 14)
	var ts: StyleBoxFlat = main._neon_style(false, false, 22)
	ts.content_margin_left = 28
	ts.content_margin_right = 28
	ts.content_margin_top = 14
	ts.content_margin_bottom = 14
	task_label.add_theme_stylebox_override("normal", ts)
	task_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	task_label.visible = false
	add_child(task_label)

	skip_btn = Button.new()
	skip_btn.text = Loc.t("تخطّي")
	skip_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip_btn.offset_left = -130.0
	skip_btn.offset_top = 90.0
	skip_btn.offset_right = -20.0
	skip_btn.offset_bottom = 136.0
	skip_btn.add_theme_stylebox_override("normal", main._neon_style())
	skip_btn.add_theme_stylebox_override("hover", main._neon_style(false, true))
	skip_btn.add_theme_stylebox_override("pressed", main._neon_style(true))
	skip_btn.pressed.connect(func():
		main.guide_off = true
		if voice:
			voice.stop()
		_go("done"))
	skip_btn.visible = false
	add_child(skip_btn)

	hand = HandPointer.new()
	hand.visible = false
	add_child(hand)

	# intro story layer
	story_layer = ColorRect.new()
	story_layer.color = Color.BLACK
	story_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	story_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	story_layer.gui_input.connect(_gui_input_story)
	story_layer.clip_contents = true
	story_layer.visible = false
	add_child(story_layer)
	story_pic = TextureRect.new()
	story_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	story_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	story_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	story_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_layer.add_child(story_pic)
	story_sub = Label.new()
	story_sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	story_sub.offset_top = -170.0
	story_sub.offset_bottom = -80.0
	story_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_sub.add_theme_font_size_override("font_size", 32)
	story_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	story_sub.add_theme_constant_override("outline_size", 12)
	story_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_layer.add_child(story_sub)
	story_skip = Label.new()
	story_skip.text = Loc.t("دوس مطوّل للتخطي")
	story_skip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	story_skip.offset_top = -56.0
	story_skip.offset_bottom = -28.0
	story_skip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	story_skip.add_theme_font_size_override("font_size", 18)
	story_skip.modulate = Color(1, 1, 1, 0.8)
	story_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_layer.add_child(story_skip)
	story_bar = ProgressBar.new()
	story_bar.max_value = 1.0
	story_bar.show_percentage = false
	story_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	story_bar.offset_left = -90.0
	story_bar.offset_right = 90.0
	story_bar.offset_top = -24.0
	story_bar.offset_bottom = -18.0
	story_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_layer.add_child(story_bar)


## Plays the engineer's line in the phone's language:
## res://assets/voice/<lang>/<id>.(ogg|mp3|wav) (recorded voices: ar, en),
## otherwise the phone's own text-to-speech reads `text` in that language.
func play_voice(id: String, text: String = "") -> void:
	if main.guide_off:
		return
	if voice == null:
		voice = AudioStreamPlayer.new()
		add_child(voice)
	voice.stop()
	DisplayServer.tts_stop()
	var lang := Loc.lang()
	for dir in ["%s%s/" % [VOICE_DIR, lang], VOICE_DIR if lang == "ar" else ""]:
		if dir == "":
			continue
		for ext in ["ogg", "mp3", "wav"]:
			var p := "%s%s.%s" % [dir, id, ext]
			if ResourceLoader.exists(p):
				voice.stream = load(p)
				voice.play()
				return
	if text != "":
		_tts(text, lang)


func _tts(text: String, lang: String) -> void:
	var voices := DisplayServer.tts_get_voices_for_language(lang)
	if voices.is_empty():
		return
	DisplayServer.tts_speak(text, voices[0])
