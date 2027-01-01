class_name Construction
extends Control
## Buildings take real time to finish. While one is going up, a small card floats
## above its cell with the building's construction video (Flow clip, looping) from
## res://assets/build_videos/<type>.ogv, a progress bar, the time left and a
## "speed up" button that costs gems. When the timer ends the card goes away and
## the finished 3D building pops in. Timers use the wall clock, so they keep
## running while the game is closed.

const VIDEO_DIR := "res://assets/build_videos/"
const CARD := Vector2(210, 0)

var main
var cards := {}   # Vector2i -> {"root": Control, "bar": ProgressBar, "time": Label, "btn": Button}


func _init(m) -> void:
	main = m
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func now() -> float:
	return Time.get_unix_time_from_system()


static func duration(type: String) -> float:
	return float(Data.BUILD_TIME.get(type, 0))


static func gem_cost(left: float) -> int:
	return maxi(1, ceili(left / 60.0))


static func fmt(left: float) -> String:
	var s := maxi(0, ceili(left))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


## Starts the timer on a freshly placed building (hides the model until it is done).
func start(c: Vector2i, cell: Dictionary, done_at: float = -1.0) -> void:
	var dur := duration(str(cell["type"]))
	if dur <= 0.0:
		return
	cell["dur"] = dur
	cell["done_at"] = done_at if done_at > 0.0 else now() + dur
	if cell["bld"] != null:
		(cell["bld"] as Node3D).visible = false
	_make_site(cell)
	_make_card(c, str(cell["type"]))


func building(cell: Dictionary) -> bool:
	return cell.has("done_at")


## Visible work site while a building goes up: striped pad, corner posts, a crane arm.
func _make_site(cell: Dictionary) -> void:
	var g: Node3D = cell["node"]
	if g == null or cell.has("site"):
		return
	var site := Node3D.new()
	site.position.y = 0.85
	var yel := StandardMaterial3D.new()
	yel.albedo_color = Color(1.0, 0.75, 0.1)
	var blk := StandardMaterial3D.new()
	blk.albedo_color = Color(0.12, 0.12, 0.12)
	var half := Data.CELL * 0.5 - 1.0
	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(half * 2.0, 0.12, half * 2.0)
	pad.mesh = pm
	pad.material_override = yel
	pad.position.y = 0.06
	site.add_child(pad)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.22, 2.4, 0.22)
			post.mesh = bm
			post.material_override = blk if (sx * sz) > 0.0 else yel
			post.position = Vector3(sx * half, 1.2, sz * half)
			site.add_child(post)
	for sz in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(half * 2.0, 0.14, 0.14)
		rail.mesh = rm
		rail.material_override = yel
		rail.position = Vector3(0, 1.9, sz * half)
		site.add_child(rail)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.16, 0.16, half * 2.2)
	arm.mesh = am
	arm.material_override = blk
	arm.position = Vector3(0, 3.0, 0)
	site.add_child(arm)
	var mast := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.2, 3.0, 0.2)
	mast.mesh = mm
	mast.material_override = blk
	mast.position = Vector3(0, 1.5, half * 0.0)
	site.add_child(mast)
	g.add_child(site)
	cell["site"] = site
	var tw := site.create_tween().set_loops()
	tw.tween_property(arm, "rotation:y", 0.5, 2.0)
	tw.tween_property(arm, "rotation:y", -0.5, 2.0)


func cancel(c: Vector2i, cell: Dictionary) -> void:
	if cell.has("site"):
		(cell["site"] as Node3D).queue_free()
		cell.erase("site")
	cell.erase("done_at")
	cell.erase("dur")
	if cards.has(c):
		(cards[c]["root"] as Control).queue_free()
		cards.erase(c)


func clear_all() -> void:
	for c in cards:
		(cards[c]["root"] as Control).queue_free()
	cards.clear()


func _finish(c: Vector2i, cell: Dictionary) -> void:
	cancel(c, cell)
	var b: Node3D = cell["bld"]
	if b != null:
		b.visible = true
		var s := b.scale
		b.scale = s * 0.2
		var tw := b.create_tween()
		tw.tween_property(b, "scale", s * 1.08, 0.35).set_trans(Tween.TRANS_BACK)
		tw.tween_property(b, "scale", s, 0.15)
	main._toast(Loc.t("خلص بناء %s!") % Data.BUILDINGS[cell["type"]]["name"])
	main._refresh_ui()
	main._save()


func _watch_ad(c: Vector2i) -> void:
	Ads.show_rewarded(main, func():
		if not main.cells.has(c):
			return
		var cell: Dictionary = main.cells[c]
		if not building(cell):
			return
		cell["done_at"] = float(cell["done_at"]) - Ads.REWARD_SECONDS
		if float(cell["done_at"]) <= now():
			_finish(c, cell)
		main._save())


func _speed_up(c: Vector2i) -> void:
	if not main.cells.has(c):
		return
	var cell: Dictionary = main.cells[c]
	if not building(cell):
		return
	var cost := gem_cost(float(cell["done_at"]) - now())
	if main.eco.gems < cost:
		main._toast(Loc.t("الجواهر مش كفاية"))
		main._open_shop()
		return
	main.eco.gems -= cost
	_finish(c, cell)


func _process(_delta: float) -> void:
	if cards.is_empty():
		return
	var t := now()
	var cam: Camera3D = main.camera
	for c in cards.keys():
		if not main.cells.has(c):
			cancel(c, {})
			continue
		var cell: Dictionary = main.cells[c]
		var left := float(cell["done_at"]) - t
		if left <= 0.0:
			_finish(c, cell)
			continue
		var k: Dictionary = cards[c]
		var root: Control = k["root"]
		var wp: Vector3 = (cell["node"] as Node3D).global_position + Vector3(0, 4.2, 0)
		var visible_now: bool = main.state == main.State.PLAYING and not cam.is_position_behind(wp)
		root.visible = visible_now
		if not visible_now:
			continue
		var sp := cam.unproject_position(wp)
		root.position = sp - Vector2(root.size.x * 0.5, root.size.y)
		(k["bar"] as ProgressBar).value = 1.0 - left / maxf(1.0, float(cell["dur"]))
		(k["time"] as Label).text = fmt(left)
		(k["btn"] as Button).text = Loc.t("سرّع  %d") % gem_cost(left)


func _make_card(c: Vector2i, type: String) -> void:
	if cards.has(c):
		(cards[c]["root"] as Control).queue_free()
	var root := PanelContainer.new()
	root.custom_minimum_size = CARD
	var st: StyleBoxFlat = main._neon_style(false, false, 12)
	st.set_content_margin_all(6)
	st.shadow_size = 5
	root.add_theme_stylebox_override("panel", st)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vb)

	var title := Label.new()
	title.text = Loc.t("جاري بناء %s") % Data.BUILDINGS[type]["name"]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.22, 0.82, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title)

	for ext in ["ogv"]:
		var p := "%s%s.%s" % [VIDEO_DIR, type, ext]
		if ResourceLoader.exists(p):
			var vp := VideoStreamPlayer.new()
			vp.stream = load(p)
			vp.loop = true
			vp.autoplay = true
			vp.expand = true
			vp.volume_db = -80.0
			vp.custom_minimum_size = Vector2(198, 112)
			vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(vp)
			break

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(row)
	var ic := TextureRect.new()
	ic.texture = main._icon("time")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(22, 22)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.08, 0.33, 0.95)
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	back.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var time := Label.new()
	time.add_theme_font_size_override("font_size", 15)
	time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(time)

	var btn := Button.new()
	btn.icon = main._icon("gems")
	btn.expand_icon = false
	btn.add_theme_constant_override("icon_max_width", 22)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_stylebox_override("normal", main._neon_style(true, false, 10))
	btn.add_theme_stylebox_override("hover", main._neon_style(true, true, 10))
	btn.add_theme_stylebox_override("pressed", main._neon_style(true, true, 10))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.pressed.connect(_speed_up.bind(c))
	vb.add_child(btn)

	var ad_btn := Button.new()
	ad_btn.text = Loc.t("شاهد إعلان  -30 د")
	ad_btn.add_theme_font_size_override("font_size", 15)
	ad_btn.add_theme_stylebox_override("normal", main._neon_style(true, false, 10))
	ad_btn.add_theme_stylebox_override("hover", main._neon_style(true, true, 10))
	ad_btn.add_theme_stylebox_override("pressed", main._neon_style(true, true, 10))
	ad_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	ad_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	ad_btn.pressed.connect(_watch_ad.bind(c))
	vb.add_child(ad_btn)

	add_child(root)
	cards[c] = {"root": root, "bar": bar, "time": time, "btn": btn}
