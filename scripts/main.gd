extends Node3D
## Sealand: main scene. Builds the world, UI and runs the game loop.

enum State { MENU, PLAYING, OVER }

const NO_CELL := Vector2i(9999, 9999)
const SAVE_PATH := "user://sealand_save.json"

var eco := Economy.new()
var state: State = State.MENU

# world
var world: Node3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var lamp: OmniLight3D
var water_mat: ShaderMaterial
var camera: Camera3D
var rain: GPUParticles3D
var ghost: MeshInstance3D
var slots: Node3D
var _slots_key := ""

# grid
var cells := {}   # Vector2i -> Dictionary {node, plat, type, fixed, ph, bld}
var ships: Array = []

# timing
var clock := 0.0          # always running, drives waves and the sky
var play_time := 0.0      # seconds spent playing
var tick_acc := 0.0
var save_acc := 0.0
const START_TOD := 0.32

# events
var next_ship := 10.0
var next_storm := 80.0
var next_coup := 420.0
var storm_left := 0
var storm_k := 0.0

# camera
var cam_yaw := 0.8
var cam_pitch := 0.6
var cam_dist := 62.0

# input
var sel_tool := "cabin"
var guide_off := false
var pier: Node3D = null   # player pressed "skip" on the guide
var _voiced_quest := -1
var _press_pos := Vector2.ZERO
var _dragged := false

# ui
var stat_labels := {}
var tool_buttons := {}
var hint_label: Label
var toasts: VBoxContainer
var start_screen: Control
var over_screen: Control
var over_label: Label
var hud: Control
var bar: Control

# guided quests
var quests := Quests.new()
var quest_panel: PanelContainer
var quest_title: Label
var quest_bar: ProgressBar
var quest_tip: Label
var pointer: HandPointer
var tutorial: Tutorial
var construction: Construction
var shop: Control
var rate_box: Control
var gem_label: Label
var popup: Control
var popup_label: Label


func _ready() -> void:
	Ads.setup()
	randomize()
	_build_world()
	_build_ui()
	_reset_city()
	_refresh_ui()


# ============================================================== world

func _build_world() -> void:
	world = Node3D.new()
	add_child(world)

	# environment + sky
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.3
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_density = 0.005
	we.environment = env
	add_child(we)

	# sun
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	sun.light_color = Color(1.0, 0.95, 0.85)
	add_child(sun)

	# moon
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.72, 1.0)
	moon.light_energy = 0.0
	add_child(moon)

	# night lamp over the platform
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, 7, 0)
	lamp.omni_range = 40.0
	lamp.light_color = Color(1.0, 0.8, 0.5)
	lamp.light_energy = 0.0
	add_child(lamp)

	# ocean
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 300
	plane.subdivide_depth = 300
	var water := MeshInstance3D.new()
	water.mesh = plane
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://scripts/water.gdshader")
	water_mat.set_shader_parameter("nmap_a", _noise_tex(0.012, 7, true, 6.0))
	water_mat.set_shader_parameter("nmap_b", _noise_tex(0.025, 13, true, 4.0))
	water_mat.set_shader_parameter("foam_noise", _noise_tex(0.02, 29, false, 0.0))
	water_mat.set_shader_parameter("legs", Vector4(-Factory.LEG_X, 0.0, Factory.LEG_X, 0.0))
	water_mat.set_shader_parameter("leg_r", Factory.LEG_R)
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 16384.0   # vertex shader moves the surface
	add_child(water)

	# the old gas platform
	world.add_child(Factory.make_platform())
	pier = Factory.make_pier()
	if pier:
		pier.position = Vector3(Data.CELL * 1.5 + 2.7, 0.0, 0.0)
		pier.rotation.y = PI / 2
		world.add_child(pier)

	# camera
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.5
	camera.far = 2000.0
	add_child(camera)

	# rain
	rain = _make_rain()
	add_child(rain)

	# placement ghost
	ghost = MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(Data.CELL - 0.3, 0.15, Data.CELL - 0.3)
	ghost.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(0.33, 1.0, 0.53, 0.5)
	ghost.material_override = gmat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	add_child(ghost)
	slots = Node3D.new()
	add_child(slots)


func _make_rain() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(35, 1, 35)
	pm.direction = Vector3(0.15, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 30.0
	pm.initial_velocity_max = 38.0
	pm.gravity = Vector3(0, -10, 0)
	p.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.015, 0.5, 0.015)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.8, 0.88, 0.95, 0.22)
	streak.material = sm
	p.draw_pass_1 = streak
	p.amount = 1500
	p.lifetime = 1.1
	p.position = Vector3(0, 28, 0)
	p.visibility_aabb = AABB(Vector3(-45, -40, -45), Vector3(90, 50, 90))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	return p


## Seamless noise used by the sea: as a normal map for the small chop, or plain for foam.
func _noise_tex(freq: float, seed_: int, normal: bool, bump: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.seed = seed_
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	t.generate_mipmaps = true
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	return t


func wave_h(x: float, z: float, t: float, a: float) -> float:
	return (sin(x * 0.11 + t * 1.1) * 0.2
		+ sin(z * 0.15 + t * 1.4) * 0.16
		+ sin((x + z) * 0.07 + t * 0.7) * 0.2) * a


# ============================================================== grid

func _reset_city() -> void:
	if construction:
		construction.clear_all()
	for c in cells:
		(cells[c]["node"] as Node3D).queue_free()
	cells.clear()
	for s in ships:
		(s["node"] as Node3D).queue_free()
	ships.clear()
	eco = Economy.new()
	quests = Quests.new()
	play_time = 0.0
	tick_acc = 0.0
	storm_left = 0
	next_ship = 10.0
	next_storm = 80.0
	next_coup = 420.0 + randf() * 180.0
	if pier:
		pier.visible = true
	for x in range(-1, 2):
		for z in range(-1, 2):
			_add_cell(Vector2i(x, z), true)
	sel_tool = "cabin"


func _add_cell(c: Vector2i, is_plat: bool) -> Dictionary:
	var g := Node3D.new()
	g.position = Vector3(c.x * Data.CELL, 0.0, c.y * Data.CELL)
	if not is_plat:
		g.add_child(Factory.make_dock_cell())
		if pier and c == Vector2i(2, 0):
			pier.visible = false
	world.add_child(g)
	var cell := {
		"node": g, "plat": is_plat, "type": "", "fixed": false,
		"ph": randf() * TAU, "bld": null,
	}
	cells[c] = cell
	return cell


func _build(c: Vector2i, type: String) -> void:
	var cell: Dictionary = cells[c]
	var b := Factory.make(type)
	b.position.y = 1.0 if cell["plat"] else 0.5
	(cell["node"] as Node3D).add_child(b)
	cell["bld"] = b
	cell["type"] = type


func _has_cabin() -> bool:
	for c in cells:
		if cells[c]["type"] == "cabin":
			return true
	return false


func _counts() -> Dictionary:
	var d := {}
	for c in cells:
		var t: String = cells[c]["type"]
		if t != "" and not cells[c].has("done_at"):
			d[t] = int(d.get(t, 0)) + 1
	return d


func _has_neighbor(c: Vector2i) -> bool:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if cells.has(c + off):
			return true
	return false


func _valid(c: Vector2i) -> bool:
	if c == NO_CELL:
		return false
	match sel_tool:
		"dock":
			return (not cells.has(c)) and _has_neighbor(c) \
				and absi(c.x) <= Data.GRID_LIMIT and absi(c.y) <= Data.GRID_LIMIT
		"bulldoze":
			if not cells.has(c):
				return false
			var cell: Dictionary = cells[c]
			return cell["type"] != "" and not cell["fixed"]
		_:
			return cells.has(c) and cells[c]["type"] == ""


func _act(c: Vector2i) -> void:
	if state != State.PLAYING:
		return
	var def: Dictionary = Data.BUILDINGS[sel_tool]
	if not quests.is_unlocked(sel_tool):
		_toast(Loc.t("المبنى ده لسه مقفول، كمّل المهام"))
		return
	if sel_tool == "cabin" and _has_cabin():
		return
	if not _valid(c):
		if sel_tool == "dock":
			_toast(Loc.t("مينفعش توسع هنا"))
		elif sel_tool == "bulldoze":
			_toast(Loc.t("مفيش حاجة تتهدم هنا"))
		elif cells.has(c):
			_toast(Loc.t("المكان مشغول"))
		else:
			_toast(Loc.t("لازم توسع الأول"))
		return
	if eco.coins < float(def["cost"]):
		_toast(Loc.t("الفلوس مش كفاية"))
		return
	if sel_tool == "dock":
		_add_cell(c, false)
	elif sel_tool == "bulldoze":
		var cell: Dictionary = cells[c]
		construction.cancel(c, cell)
		eco.coins += float(Data.BUILDINGS[cell["type"]]["cost"]) * 0.5
		(cell["bld"] as Node3D).queue_free()
		cell["bld"] = null
		cell["type"] = ""
	else:
		_build(c, sel_tool)
		construction.start(c, cells[c])
		if sel_tool == "cabin":
			cells[c]["fixed"] = true
		if cells[c].has("done_at") and not FileAccess.file_exists("user://speed_tip"):
			var tf := FileAccess.open("user://speed_tip", FileAccess.WRITE)
			if tf:
				tf.store_string("1")
			_toast(Loc.t("البناء بياخد وقت. تقدر تسرّعه بالجواهر"))
	eco.coins -= float(def["cost"])
	_refresh_ui()


# ============================================================== game loop

func _process(delta: float) -> void:
	clock += delta
	if state == State.PLAYING and tutorial and tutorial.blocking():
		pass
	elif state == State.PLAYING:
		play_time += delta
		tick_acc += delta
		while tick_acc >= 1.0 and state == State.PLAYING:
			tick_acc -= 1.0
			_tick()
		save_acc += delta
		if save_acc >= 20.0:
			save_acc = 0.0
			_save()
	elif state == State.MENU:
		cam_yaw += delta * 0.08

	var target := 1.0 if storm_left > 0 else 0.0
	storm_k += (target - storm_k) * minf(1.0, delta * 0.8)

	_update_sky()
	_update_water()
	_update_cells()
	_update_ships(delta)
	_update_camera()
	rain.emitting = storm_k > 0.3
	_update_pointer()


func _tick() -> void:
	var counts := _counts()
	for m in eco.tick(counts):
		_toast(m)
	if eco.pop <= 0:
		_game_over()
		return

	next_ship -= 1.0
	if next_ship <= 0.0:
		next_ship = 18.0 + randf() * 10.0
		_spawn_ship("trade")

	next_coup -= 1.0
	if next_coup <= 0.0:
		next_coup = 360.0 + randf() * 180.0
		_spawn_ship("merc")

	if storm_left > 0:
		storm_left -= 1
		if storm_left == 0:
			_storm_end()
	else:
		next_storm -= 1.0
		if next_storm <= 0.0:
			storm_left = 14
			next_storm = 70.0 + randf() * 30.0
			_toast(Loc.t("عاصفة جاية! امسك نفسك"))
	_refresh_ui()


func _storm_end() -> void:
	_toast(Loc.t("العاصفة عدّت"))
	var docks: Array = []
	for c in cells:
		if not cells[c]["plat"]:
			docks.append(c)
	if docks.size() > 0 and randf() < 0.4:
		var c: Vector2i = docks[randi() % docks.size()]
		(cells[c]["node"] as Node3D).queue_free()
		cells.erase(c)
		_toast(Loc.t("العاصفة شالت رصيف!"))


func _game_over() -> void:
	state = State.OVER
	DirAccess.remove_absolute(SAVE_PATH)
	var days := 1 + int(play_time / Data.DAY_LENGTH)
	over_label.text = Loc.t("عشت %d يوم") % days
	over_screen.visible = true
	hud.visible = false
	bar.visible = false
	quest_panel.visible = false


func _tod() -> float:
	return fposmod(START_TOD + clock / Data.DAY_LENGTH, 1.0)


func _update_sky() -> void:
	var e := (_tod() - 0.25) * TAU          # sun elevation angle
	var s := sin(e)
	var daylight := smoothstep(-0.12, 0.25, s)
	sun.rotation = Vector3(-e, deg_to_rad(35.0), 0.0)
	sun.light_energy = clampf(s, 0.0, 1.0) * 1.35 * (1.0 - 0.65 * storm_k)
	# the moon sits opposite the sun
	moon.rotation = Vector3(e, deg_to_rad(35.0), 0.0)
	moon.light_energy = clampf(-s, 0.0, 1.0) * 0.35

	var day_top := Color(0.17, 0.41, 0.74)
	var day_hor := Color(0.66, 0.83, 0.91)
	var night_top := Color(0.015, 0.03, 0.09)
	var night_hor := Color(0.05, 0.09, 0.18)
	var dusk_hor := Color(0.95, 0.48, 0.28)
	var storm_top := Color(0.26, 0.29, 0.32)
	var storm_hor := Color(0.42, 0.47, 0.5)

	var top := night_top.lerp(day_top, daylight)
	var hor := night_hor.lerp(day_hor, daylight)
	var dim := 0.25 + 0.75 * daylight
	top = top.lerp(storm_top * dim, storm_k)
	hor = hor.lerp(storm_hor * dim, storm_k)
	var dusk := clampf(1.0 - absf(s) * 4.0, 0.0, 1.0) * (1.0 - storm_k)
	hor = hor.lerp(dusk_hor, dusk * 0.65)

	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = night_hor.lerp(hor, 0.5)
	env.fog_light_color = hor
	env.fog_density = 0.003 + 0.013 * storm_k
	env.ambient_light_color = top.lerp(hor, 0.5)
	env.ambient_light_energy = lerpf(0.6, 0.75, daylight) * (1.0 - 0.3 * storm_k)
	lamp.light_energy = (1.0 - daylight) * 2.5

	water_mat.set_shader_parameter("sky_tint", hor)
	water_mat.set_shader_parameter("sky_top", top)
	water_mat.set_shader_parameter("sun_dir", sun.global_transform.basis.z if s > 0.0 else moon.global_transform.basis.z)
	water_mat.set_shader_parameter("sun_color", sun.light_color.lerp(dusk_hor, dusk * 0.6) if s > 0.0 else Color(0.5, 0.6, 0.9))
	water_mat.set_shader_parameter("daylight", daylight)


func _update_water() -> void:
	water_mat.set_shader_parameter("game_time", clock)
	water_mat.set_shader_parameter("storm", storm_k)


func _update_cells() -> void:
	var a := 1.0 + 1.6 * storm_k
	for c in cells:
		var cell: Dictionary = cells[c]
		if not cell["plat"]:
			var n: Node3D = cell["node"]
			n.position.y = wave_h(c.x * Data.CELL, c.y * Data.CELL, clock, a) * 0.7 \
				+ sin(clock * 1.3 + float(cell["ph"])) * 0.03


func _update_camera() -> void:
	var cp := cos(cam_pitch) * cam_dist
	var pos := Vector3(sin(cam_yaw) * cp, sin(cam_pitch) * cam_dist + 1.0, cos(cam_yaw) * cp)
	if storm_k > 0.5:
		pos += Vector3(sin(clock * 9.0), sin(clock * 11.0), 0.0) * 0.04 * storm_k
	camera.position = pos
	camera.look_at(Vector3(0, 1, 0), Vector3.UP)


# ============================================================== ships

func _spawn_ship(kind: String) -> void:
	var a := randf() * TAU
	var n := Factory.make_ship(kind == "merc")
	n.position = Vector3(cos(a) * 130.0, 0.0, sin(a) * 130.0)
	world.add_child(n)
	ships.append({
		"node": n, "kind": kind, "state": "in", "t": 0.0, "a": a,
		"target": Vector3(cos(a) * 34.0, 0.0, sin(a) * 34.0),
	})
	if kind == "merc":
		_toast(Loc.t("مراكب غريبة بتقرّب... جهّز حرس"))
	else:
		_toast(Loc.t("سفينة جاية ناحيتك"))


func _update_ships(delta: float) -> void:
	var a := 1.0 + 1.6 * storm_k
	for i in range(ships.size() - 1, -1, -1):
		var s: Dictionary = ships[i]
		var n: Node3D = s["node"]
		var st: String = s["state"]
		var tgt: Vector3 = s["target"]
		if st == "out":
			var ang: float = s["a"]
			tgt = Vector3(cos(ang) * 130.0, 0.0, sin(ang) * 130.0)
		var d := Vector3(tgt.x - n.position.x, 0.0, tgt.z - n.position.z)
		var dist := d.length()

		if st != "dock" and dist > 0.01:
			var speed := 8.0 if st == "in" else 6.0
			var step := minf(dist, delta * speed)
			n.position += d / dist * step
			n.rotation.y = atan2(-d.z, d.x)

		if st == "in" and dist < 0.6:
			s["state"] = "dock"
			s["t"] = 6.0
		elif st == "dock":
			s["t"] = float(s["t"]) - delta
			if float(s["t"]) <= 0.0:
				_ship_arrived(s)
				s["state"] = "out"
		elif st == "out" and dist < 1.0:
			n.queue_free()
			ships.remove_at(i)
			continue

		n.position.y = wave_h(n.position.x, n.position.z, clock, a) * 0.8 - 0.1
		n.rotation.z = sin(clock * 1.2 + float(i)) * 0.03


func _ship_arrived(s: Dictionary) -> void:
	var counts := _counts()
	if s["kind"] == "merc":
		_resolve_coup(counts)
		return
	var r := eco.ship_pay(counts)
	_toast(Loc.t("السفينة رست: +%d") % int(r["earned"]))
	if int(r["fine"]) > 0:
		_toast(Loc.t("البحرية فرضت غرامة %d") % int(r["fine"]))
	_refresh_ui()


## Inspired by the 1978 attempted coup against the real Sealand.
func _resolve_coup(counts: Dictionary) -> void:
	if int(counts.get("guard", 0)) >= 2:
		eco.coins += 60.0
		_toast(Loc.t("الحرس صدّ المرتزقة وخدت غنيمة 60"))
	else:
		var loss := roundi(eco.coins * 0.6)
		eco.coins -= loss
		var leave := maxi(0, mini(2, eco.pop - 1))
		eco.pop -= leave
		_toast(Loc.t("المرتزقة هجموا! خسرت %d وسكان مشيوا") % loss)
	_refresh_ui()


# ============================================================== input

func _cell_at(pos: Vector2) -> Vector2i:
	var from := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var hit: Variant = Plane(Vector3.UP, 0.5).intersects_ray(from, dir)
	if hit == null:
		return NO_CELL
	var p: Vector3 = hit
	return Vector2i(roundi(p.x / Data.CELL), roundi(p.z / Data.CELL))


func _update_ghost(pos: Vector2) -> void:
	if state != State.PLAYING:
		ghost.visible = false
		return
	var c := _cell_at(pos)
	if c == NO_CELL:
		ghost.visible = false
		return
	ghost.visible = true
	ghost.position = Vector3(c.x * Data.CELL, 0.8, c.y * Data.CELL)
	var mat := ghost.material_override as StandardMaterial3D
	mat.albedo_color = Color(0.33, 1.0, 0.53, 0.5) if _valid(c) else Color(1.0, 0.33, 0.27, 0.5)


var _touches := {}
var _pinch_d := 0.0
var _pinching := false


## Two-finger pinch zoom on phones (Android sends raw touches, not magnify gestures).
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() >= 2:
			_pinching = true
			_dragged = true
			_pinch_d = _pinch_distance()
		elif _touches.is_empty():
			_pinching = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2 and state == State.PLAYING:
			var d := _pinch_distance()
			if _pinch_d > 10.0 and d > 10.0:
				cam_dist = clampf(cam_dist * _pinch_d / d, 20.0, 140.0)
			_pinch_d = d


func _pinch_distance() -> float:
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press_pos = mb.position
					_dragged = false
				elif not _dragged and not _pinching:
					_act(_cell_at(mb.position))
			MOUSE_BUTTON_WHEEL_UP:
				cam_dist = clampf(cam_dist * 0.92, 20.0, 140.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				cam_dist = clampf(cam_dist * 1.08, 20.0, 140.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var orbit_btn: bool = (mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)) != 0
		var left: bool = (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if left and mm.position.distance_to(_press_pos) > 6.0:
			_dragged = true
		if _pinching:
			pass
		elif orbit_btn or (left and _dragged):
			cam_yaw -= mm.relative.x * 0.006
			cam_pitch = clampf(cam_pitch + mm.relative.y * 0.005, 0.15, 1.35)
		else:
			_update_ghost(mm.position)
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		cam_dist = clampf(cam_dist / maxf(mg.factor, 0.1), 20.0, 140.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state == State.PLAYING:
		_save()


# ============================================================== save / load

func _save() -> void:
	var arr: Array = []
	for c in cells:
		var cell: Dictionary = cells[c]
		var item := {"x": c.x, "z": c.y, "plat": cell["plat"], "type": cell["type"]}
		if cell.has("done_at"):
			item["done_at"] = cell["done_at"]
		arr.append(item)
	var d := {
		"eco": eco.to_dict(), "cells": arr, "clock": clock, "play": play_time,
		"next_ship": next_ship, "next_storm": next_storm, "next_coup": next_coup,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


func _load() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed

	_reset_city()
	# drop the default cells and rebuild exactly what was saved
	for c in cells:
		(cells[c]["node"] as Node3D).queue_free()
	cells.clear()
	eco.from_dict(d.get("eco", {}))
	for item in d.get("cells", []):
		var c := Vector2i(int(item["x"]), int(item["z"]))
		_add_cell(c, bool(item["plat"]))
		var t := str(item["type"])
		if t != "":
			_build(c, t)
			if item.has("done_at"):
				construction.start(c, cells[c], float(item["done_at"]))
			if t == "cabin":
				cells[c]["fixed"] = true
	clock = float(d.get("clock", clock))
	play_time = float(d.get("play", 0.0))
	next_ship = float(d.get("next_ship", 10.0))
	next_storm = float(d.get("next_storm", 80.0))
	next_coup = float(d.get("next_coup", 420.0))
	quests.from_dict(d.get("quests", {}))
	return true


# ============================================================== ui

# Blue Morpho palette: electric sapphire, morpho cyan, charcoal black, pearl ivory
const C_SAPPHIRE := Color(0.08, 0.33, 0.95)
const C_CYAN := Color(0.22, 0.82, 1.0)
const C_CHARCOAL := Color(0.055, 0.06, 0.075)
const C_IVORY := Color(0.96, 0.93, 0.86)

func _panel_style(color: Color = Color(0.055, 0.06, 0.075, 0.82), radius: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = Color(0.22, 0.82, 1.0, 0.35)
	s.set_border_width_all(1)
	s.set_content_margin_all(8)
	return s


## Glossy neon tile: dark glass body, bright cyan outline and a soft purple glow.
func _neon_style(selected: bool = false, hover: bool = false, radius: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.16, 0.45, 0.94) if selected else Color(C_CHARCOAL, 0.88)
	if hover:
		s.bg_color = s.bg_color.lightened(0.12)
	s.set_corner_radius_all(radius)
	s.border_color = C_IVORY if selected else Color(C_CYAN, 0.95)
	s.set_border_width_all(2)
	s.shadow_color = Color(C_SAPPHIRE, 0.8 if selected else 0.5)
	s.shadow_size = 9 if selected else 6
	s.set_content_margin_all(6)
	s.content_margin_top = 5
	s.anti_aliasing = true
	return s


## Selected building: soft ivory ring with a sapphire glow behind the tile art.
func _sel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(C_SAPPHIRE, 0.25)
	s.set_corner_radius_all(18)
	s.border_color = C_IVORY
	s.set_border_width_all(2)
	s.shadow_color = Color(C_CYAN, 0.7)
	s.shadow_size = 10
	s.set_content_margin_all(2)
	s.anti_aliasing = true
	return s


func _icon(name: String) -> Texture2D:
	var p := "res://assets/icons/%s.png" % name
	return load(p) if ResourceLoader.exists(p) else null


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	# --- top bar: resources
	hud = HBoxContainer.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hud.offset_top = 8.0
	hud.offset_bottom = 70.0
	(hud as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_theme_constant_override("separation", 6)
	root.add_child(hud)
	for key in ["coins", "gems", "food", "water", "energy", "pop", "att", "day"]:
		var pc := PanelContainer.new()
		var ps := _neon_style(false, false, 12)
		ps.shadow_size = 4
		pc.add_theme_stylebox_override("panel", ps)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = _icon(key)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(44, 44)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", C_IVORY)
		l.add_theme_color_override("font_outline_color", C_CHARCOAL)
		l.add_theme_constant_override("outline_size", 4)
		hb.add_child(ic)
		hb.add_child(l)
		l.add_theme_font_size_override("font_size", 17)
		pc.add_child(hb)
		hud.add_child(pc)
		stat_labels[key] = l
		if key == "gems":
			pc.mouse_filter = Control.MOUSE_FILTER_STOP
			pc.gui_input.connect(func(e: InputEvent):
				if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
					_open_shop())

	# --- toasts
	toasts = VBoxContainer.new()
	toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toasts.offset_top = 182.0
	toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 6)
	root.add_child(toasts)

	# --- bottom bar: tools
	bar = VBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -150.0
	bar.offset_bottom = -8.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)

	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hint_label.add_theme_constant_override("outline_size", 6)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(hint_label)

	# the bar scrolls sideways so the locked "coming soon" buildings fit after the real ones
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size = Vector2(0, 104)
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(scroll)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(row)

	var group := ButtonGroup.new()
	for id in Data.ORDER:
		var def: Dictionary = Data.BUILDINGS[id]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var cost := int(def["cost"])
		b.text = "" if cost == 0 else str(cost)
		b.tooltip_text = str(def["name"])
		b.custom_minimum_size = Vector2(84, 100)
		b.icon = _icon(id)
		b.expand_icon = false
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 78)
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", C_IVORY)
		b.add_theme_color_override("font_pressed_color", C_CYAN)
		b.add_theme_color_override("font_hover_pressed_color", C_CYAN)
		b.add_theme_color_override("font_outline_color", C_CHARCOAL)
		b.add_theme_constant_override("outline_size", 4)
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", _sel_style())
		b.add_theme_stylebox_override("hover_pressed", _sel_style())
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_select_tool.bind(id))
		if id == sel_tool:
			b.button_pressed = true
		row.add_child(b)
		tool_buttons[id] = b

	for id in Data.SOON_ORDER:
		var lb := Button.new()
		lb.focus_mode = Control.FOCUS_NONE
		lb.text = Loc.t("قريباً")
		lb.tooltip_text = str(Data.COMING_SOON[id])
		lb.custom_minimum_size = Vector2(84, 100)
		lb.icon = _icon(id)
		lb.expand_icon = false
		lb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		lb.add_theme_constant_override("icon_max_width", 78)
		lb.add_theme_font_size_override("font_size", 13)
		lb.add_theme_color_override("font_color", C_CYAN)
		lb.add_theme_color_override("font_outline_color", C_CHARCOAL)
		lb.add_theme_constant_override("outline_size", 4)
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			lb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		lb.modulate = Color(0.55, 0.6, 0.7, 0.85)
		lb.pressed.connect(_soon_tapped.bind(id))
		row.add_child(lb)

	# --- quest panel (top centre, under the resources)
	quest_panel = PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", _panel_style(Color(C_CHARCOAL, 0.88), 14))
	quest_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	quest_panel.offset_top = 76.0
	quest_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	quest_panel.custom_minimum_size = Vector2(380, 0)
	quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 4)
	qv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_panel.add_child(qv)
	quest_title = Label.new()
	quest_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_title.add_theme_font_size_override("font_size", 20)
	quest_title.add_theme_color_override("font_color", C_CYAN)
	qv.add_child(quest_title)
	quest_bar = ProgressBar.new()
	quest_bar.custom_minimum_size = Vector2(0, 22)
	quest_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_SAPPHIRE
	fill.border_color = C_CYAN
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(8)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(8)
	quest_bar.add_theme_stylebox_override("fill", fill)
	quest_bar.add_theme_stylebox_override("background", back)
	qv.add_child(quest_bar)
	quest_tip = Label.new()
	quest_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_tip.add_theme_font_size_override("font_size", 15)
	quest_tip.modulate = Color(1, 1, 1, 0.85)
	qv.add_child(quest_tip)
	root.add_child(quest_panel)

	# --- pointing hand
	pointer = HandPointer.new()
	pointer.visible = false
	root.add_child(pointer)

	# --- "new feature unlocked" popup
	popup = _make_overlay(Color(0.0, 0.03, 0.06, 0.6))
	var pvb := popup.get_child(0).get_child(0) as VBoxContainer
	_overlay_label(pvb, Loc.t("ميزة جديدة اتفتحت!"), 44, C_CYAN)
	popup_label = _overlay_label(pvb, "", 30)
	var pok := _overlay_button(pvb, Loc.t("تمام"))
	pok.pressed.connect(func(): popup.visible = false)
	popup.visible = false
	root.add_child(popup)

	# --- first-time guide (story, captain, camera lessons)
	tutorial = Tutorial.new(self)
	tutorial.finished.connect(func():
		_mark_tutorial_seen()
		_refresh_ui())
	root.add_child(tutorial)
	construction = Construction.new(self)
	root.add_child(construction)
	root.move_child(construction, 0)
	_build_shop(root)
	_build_rate(root)

	# --- start screen
	start_screen = _make_overlay(Color(0.03, 0.04, 0.08, 0.62))
	var vb := start_screen.get_child(0).get_child(0) as VBoxContainer
	_overlay_label(vb, Loc.t("سيلاند"), 110, C_IVORY)
	_overlay_label(vb, Loc.t("مدينة وسط البحر"), 28, C_CYAN)
	var story := _overlay_label(vb, Loc.t("1967. منصة حربية قديمة مهجورة في المياه الدولية، ومفيش دولة بتملكها. خدها، صلّحها، ووسّعها بأرصفة عائمة. ازرع، ربّي دواجن وسمك، واخدم السفن العابرة. وخد بالك من العواصف ومن عيون الدول ومن المرتزقة."), 18)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(560, 0)
	var play := _overlay_button(vb, Loc.t("أعلن استقلالك"))
	play.pressed.connect(_on_new_game)
	if FileAccess.file_exists(SAVE_PATH):
		var cont := _overlay_button(vb, Loc.t("كمّل اللعبة المحفوظة"))
		cont.pressed.connect(_on_continue)
	root.add_child(start_screen)

	# --- game over screen
	over_screen = _make_overlay(Color(0.02, 0.05, 0.08, 0.8))
	var vb2 := over_screen.get_child(0).get_child(0) as VBoxContainer
	_overlay_label(vb2, Loc.t("انتهت المدينة"), 72)
	over_label = _overlay_label(vb2, "", 28, C_CYAN)
	_overlay_label(vb2, Loc.t("السكان مشيوا بعد ما الأكل أو المية خلصت."), 18)
	var again := _overlay_button(vb2, Loc.t("ابدأ من جديد"))
	again.pressed.connect(_on_new_game)
	over_screen.visible = false
	root.add_child(over_screen)

	hud.visible = false
	bar.visible = false


func _make_overlay(color: Color) -> Control:
	var ov := ColorRect.new()
	ov.color = color
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.add_child(cc)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	return ov


func _overlay_label(parent: Control, text: String, size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	parent.add_child(l)
	return l


func _overlay_button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", C_IVORY)
	b.add_theme_stylebox_override("normal", _neon_style(false, false, 16))
	b.add_theme_stylebox_override("hover", _neon_style(false, true, 16))
	b.add_theme_stylebox_override("pressed", _neon_style(true, false, 16))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	parent.add_child(b)
	return b


func _on_new_game() -> void:
	_reset_city()
	_start_playing()
	if _tutorial_seen():
		_toast(Loc.t("اتبع المهام اللي فوق"))
	else:
		tutorial.start()
		_refresh_ui()


const TUT_PATH := "user://tutorial_seen"


func _tutorial_seen() -> bool:
	return FileAccess.file_exists(TUT_PATH)


func _mark_tutorial_seen() -> void:
	var f := FileAccess.open(TUT_PATH, FileAccess.WRITE)
	if f:
		f.store_string("1")


func _on_continue() -> void:
	if _load():
		_start_playing()
		_toast(Loc.t("رجعت لمدينتك"))
	else:
		_on_new_game()


func _start_playing() -> void:
	state = State.PLAYING
	start_screen.visible = false
	over_screen.visible = false
	hud.visible = true
	bar.visible = true
	popup.visible = false
	cam_dist = 62.0
	_refresh_ui()


func _soon_tapped(id: String) -> void:
	_toast(Loc.t("%s مقفول 🔒 هيتفتح في التحديث الجاي") % str(Data.COMING_SOON[id]))


func _select_tool(id: String) -> void:
	sel_tool = id
	_refresh_ui()


## Shows a pad on every spot where the selected building can go, so the player never
## has to guess. For "expand" the pads sit on the free water cells next to the city.
func _refresh_slots() -> void:
	if slots == null:
		return
	var list: Array = []
	if state == State.PLAYING and sel_tool != "bulldoze" and quests.is_unlocked(sel_tool):
		if sel_tool == "dock":
			for x in range(-Data.GRID_LIMIT, Data.GRID_LIMIT + 1):
				for z in range(-Data.GRID_LIMIT, Data.GRID_LIMIT + 1):
					if _valid(Vector2i(x, z)):
						list.append(Vector2i(x, z))
		else:
			for c in cells:
				if _valid(c):
					list.append(c)
	var key := sel_tool + str(list)
	if key == _slots_key:
		return
	_slots_key = key
	for n in slots.get_children():
		n.queue_free()
	var col := Color(0.3, 0.75, 1.0) if sel_tool == "dock" else Color(0.33, 1.0, 0.5)
	for c in list:
		var pad := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(Data.CELL - 1.2, 0.06, Data.CELL - 1.2)
		pad.mesh = bm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(col.r, col.g, col.b, 0.28)
		pad.material_override = m
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pad.position = Vector3(c.x * Data.CELL, 0.85 if sel_tool != "dock" else 0.3, c.y * Data.CELL)
		slots.add_child(pad)
		# bright frame so the spot reads clearly from above
		for sgn in [-1.0, 1.0]:
			for horiz in [true, false]:
				var edge := MeshInstance3D.new()
				var em := BoxMesh.new()
				var len := Data.CELL - 1.2
				em.size = Vector3(len, 0.08, 0.14) if horiz else Vector3(0.14, 0.08, len)
				edge.mesh = em
				var emat := StandardMaterial3D.new()
				emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				emat.albedo_color = col
				edge.material_override = emat
				edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var off: float = sgn * (len * 0.5)
				edge.position = Vector3(0, 0.03, off) if horiz else Vector3(off, 0.03, 0)
				pad.add_child(edge)


func _quest_stats() -> Dictionary:
	var d := _counts()
	var docks := 0
	for c in cells:
		if not cells[c]["plat"]:
			docks += 1
	d["dock"] = docks
	d["pop"] = eco.pop
	d["day"] = 1 + int(play_time / Data.DAY_LENGTH)
	return d


func _check_quests() -> void:
	if state != State.PLAYING:
		return
	var q := quests.try_complete(_quest_stats())
	if q.is_empty():
		return
	eco.coins += float(q["reward"])
	_toast(Loc.t("خلصت المهمة! +%d فلوس") % int(q["reward"]))
	var names: Array = []
	for id in q["unlock"]:
		names.append(str(Data.BUILDINGS[id]["name"]))
	if not names.is_empty():
		popup_label.text = Loc.t("اتفتح: ") + Loc.t("، ").join(names)
		popup.visible = true
	_save()
	if quests.index >= 3:
		_maybe_ask_rating()


const RATE_FLAG := "user://rated.flag"


func _maybe_ask_rating() -> void:
	if FileAccess.file_exists(RATE_FLAG) or rate_box == null:
		return
	var f := FileAccess.open(RATE_FLAG, FileAccess.WRITE)
	if f != null:
		f.store_string("1")
	rate_box.visible = true


func _build_rate(root: Control) -> void:
	rate_box = _make_overlay(Color(0.0, 0.03, 0.08, 0.75))
	var vb := rate_box.get_child(0).get_child(0) as VBoxContainer
	_overlay_label(vb, Loc.t("عجبتك اللعبة؟"), 44, C_CYAN)
	_overlay_label(vb, Loc.t("تقييمك بيساعدنا نكمل ونضيف مباني جديدة"), 20)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for n in range(1, 6):
		var b := Button.new()
		b.text = "%d ★" % n
		b.custom_minimum_size = Vector2(90, 80)
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_stylebox_override("normal", _neon_style())
		b.add_theme_stylebox_override("hover", _neon_style(false, true))
		b.add_theme_stylebox_override("pressed", _neon_style(true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(func():
			rate_box.visible = false
			if n >= 4:
				OS.shell_open("https://play.google.com/store/apps/details?id=com.nilesafe.sealand")
			else:
				_toast(Loc.t("شكرًا! هنحسّن اللعبة")))
		row.add_child(b)
	var later := _overlay_button(vb, Loc.t("بعدين"))
	later.pressed.connect(func(): rate_box.visible = false)
	rate_box.visible = false
	root.add_child(rate_box)


func _update_quest_ui(stats: Dictionary) -> void:
	quest_panel.visible = state == State.PLAYING and not quests.done() and not tutorial.active()
	if quests.done():
		return
	var q := quests.current()
	var cur := quests.value(q, stats)
	quest_title.text = Loc.t("المهمة %d: %s  (%d/%d)   مكافأة %d") % [
		quests.index + 1, q["text"], cur, int(q["n"]), int(q["reward"])]
	quest_bar.max_value = float(q["n"])
	quest_bar.value = float(cur)
	var tool_id := str(q["tool"])
	if tool_id != "" and sel_tool != tool_id:
		quest_tip.text = Loc.t("اختار «%s» من الشريط اللي تحت") % Data.BUILDINGS[tool_id]["name"]
	else:
		quest_tip.text = str(q["tip"])


func _update_pointer() -> void:
	var want := false
	if state == State.PLAYING and not quests.done() and not tutorial.active() and not guide_off \
			and _voiced_quest != quests.index:
		_voiced_quest = quests.index
		var qd := quests.current()
		tutorial.play_voice("q%d" % (quests.index + 1), "%s. %s" % [qd.get("text", ""), qd.get("tip", "")])
	if state == State.PLAYING and not quests.done() and not popup.visible and not tutorial.active() and not guide_off:
		var tool_id := str(quests.current()["tool"])
		if tool_id != "" and sel_tool != tool_id and tool_buttons.has(tool_id):
			var b: Button = tool_buttons[tool_id]
			if b.is_visible_in_tree():
				var bob := absf(sin(clock * 4.0)) * 14.0
				pointer.position = b.global_position + Vector2(b.size.x * 0.5, -6.0 - bob)
				want = true
	pointer.visible = want


func _refresh_ui() -> void:
	_refresh_slots()
	_check_quests()
	var counts := _counts()
	var cap := eco.capacity(counts)
	stat_labels["coins"].text = "%d" % int(eco.coins)
	stat_labels["gems"].text = "%d  +" % eco.gems
	stat_labels["food"].text = "%d\n%+.1f" % [int(eco.food), eco.rate_food]
	stat_labels["water"].text = "%d\n%+.1f" % [int(eco.water), eco.rate_water]
	stat_labels["energy"].text = "%d\n%+.1f" % [int(eco.energy), eco.rate_energy]
	stat_labels["pop"].text = "%d/%d" % [eco.pop, cap]
	stat_labels["att"].text = "%d%%" % int(eco.attention)
	stat_labels["day"].text = "%d" % (1 + int(play_time / Data.DAY_LENGTH))
	for id in tool_buttons:
		var b: Button = tool_buttons[id]
		b.visible = quests.is_unlocked(id) and not (id == "cabin" and _has_cabin())
		b.modulate.a = 0.5 if float(Data.BUILDINGS[id]["cost"]) > eco.coins else 1.0
	_update_quest_ui(_quest_stats())
	var def: Dictionary = Data.BUILDINGS[sel_tool]
	hint_label.text = "%s: %s" % [def["name"], def["desc"]]


func _toast(msg: String) -> void:
	var l := Label.new()
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_stylebox_override("normal", _panel_style(Color(0, 0, 0, 0.72)))
	toasts.add_child(l)
	if toasts.get_child_count() > 3:
		toasts.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


# ============================================================== gem shop

func _build_shop(root: Control) -> void:
	shop = _make_overlay(Color(0.0, 0.03, 0.08, 0.75))
	var vb := shop.get_child(0).get_child(0) as VBoxContainer
	_overlay_label(vb, Loc.t("متجر الجواهر"), 44, C_CYAN)
	_overlay_label(vb, Loc.t("الجواهر بتخلّص البناء على طول"), 20)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	for pack in Data.GEM_PACKS:
		var b := Button.new()
		b.text = Loc.t("%s\n%d جوهرة") % [pack["label"], pack["gems"]]
		b.icon = _icon("gems")
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 56)
		b.custom_minimum_size = Vector2(170, 150)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_stylebox_override("normal", _neon_style())
		b.add_theme_stylebox_override("hover", _neon_style(false, true))
		b.add_theme_stylebox_override("pressed", _neon_style(true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_buy_gems.bind(pack))
		row.add_child(b)
	var close := _overlay_button(vb, Loc.t("رجوع"))
	close.pressed.connect(func(): shop.visible = false)
	shop.visible = false
	root.add_child(shop)


func _open_shop() -> void:
	shop.visible = true


func _buy_gems(pack: Dictionary) -> void:
	# Google Play Billing is not connected yet: purchases go live once the
	# in-app products exist in Play Console and the billing plugin is added.
	if Engine.has_singleton("GodotGooglePlayBilling"):
		pass
	_toast(Loc.t("الشراء هيشتغل بعد ما نربطه بجوجل بلاي"))
