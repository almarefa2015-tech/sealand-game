class_name Factory
extends RefCounted
## Builds the 3D models in code. If a GLB file named after the building exists in
## res://assets/models/ (for example solar.glb), it is used instead of the code model.

const MODEL_DIR := "res://assets/models/"


# ---------------------------------------------------------------- helpers

static func _mat(color: Color, o: Dictionary = {}) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = float(o.get("rough", 0.7))
	m.metallic = float(o.get("metal", 0.0))
	if o.has("emit"):
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = float(o["emit"])
	if o.has("alpha"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = float(o["alpha"])
	if o.get("double", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _finish(mi: MeshInstance3D, color: Color, o: Dictionary) -> void:
	mi.material_override = o["mat"] if o.has("mat") else _mat(color, o)
	if o.has("alpha"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Box whose bottom-centre sits at pos.
static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, o: Dictionary = {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos + Vector3(0.0, size.y * 0.5, 0.0)
	_finish(mi, color, o)
	parent.add_child(mi)
	return mi


## Cylinder (or cone when r_top is 0) whose bottom-centre sits at pos.
static func cyl(parent: Node3D, r: float, h: float, pos: Vector3, color: Color, o: Dictionary = {}, r_top: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if r_top < 0.0 else r_top
	m.height = h
	m.radial_segments = int(o.get("seg", 24))
	if o.has("open"):
		m.cap_top = false
		m.cap_bottom = false
	mi.mesh = m
	mi.position = pos + Vector3(0.0, h * 0.5, 0.0)
	_finish(mi, color, o)
	parent.add_child(mi)
	return mi


## Sphere centred at pos.
static func ball(parent: Node3D, r: float, pos: Vector3, color: Color, o: Dictionary = {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	mi.mesh = m
	mi.position = pos
	_finish(mi, color, o)
	parent.add_child(mi)
	return mi


static func _hex(s: String) -> Color:
	return Color.html(s)


# ---------------------------------------------------------------- real materials

const TEX_DIR := "res://assets/textures/"
static var _tex_cache := {}

## Textured PBR material from the CC0 Poly Haven set in assets/textures (colour, normal,
## roughness). Triplanar mapping, so any box or cylinder gets an even texel size of
## `tile` world units per texture repeat without UVs.
static func tex(id: String, tint: Color = Color.WHITE, tile: float = 2.0, metal: float = 0.0, o: Dictionary = {}) -> StandardMaterial3D:
	var key := "%s|%s|%.2f|%.2f|%s" % [id, tint.to_html(), tile, metal, str(o)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var m := StandardMaterial3D.new()
	var diff := TEX_DIR + id + "_diff.jpg"
	if ResourceLoader.exists(diff):
		m.albedo_texture = load(diff)
		var nor := TEX_DIR + id + "_nor.jpg"
		if ResourceLoader.exists(nor):
			m.normal_enabled = true
			m.normal_texture = load(nor)
			m.normal_scale = float(o.get("bump", 1.0))
		var rough := TEX_DIR + id + "_rough.jpg"
		if ResourceLoader.exists(rough):
			m.roughness_texture = load(rough)
	m.albedo_color = tint
	m.metallic = metal
	m.roughness = float(o.get("rough", 1.0))
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 6.0
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if o.has("emit"):
		m.emission_enabled = true
		m.emission = o["emit"]
		m.emission_energy_multiplier = float(o.get("emit_k", 1.0))
	_tex_cache[key] = m
	return m


## Commonly used finishes.
static func steel() -> StandardMaterial3D:
	return tex("painted_metal_shutter", Color(0.75, 0.77, 0.78), 1.5, 0.6, {"rough": 0.8})
static func yellow_paint() -> StandardMaterial3D:
	return tex("rusty_metal_02", Color(1.0, 0.78, 0.18), 1.2, 0.3)
static func red_paint() -> StandardMaterial3D:
	return tex("rusty_painted_metal", Color(1.0, 1.0, 1.0), 2.5, 0.3)
static func white_tank() -> StandardMaterial3D:
	return tex("rusty_metal_02", Color(0.96, 0.97, 0.98), 2.5, 0.25)
static func concrete() -> StandardMaterial3D:
	return tex("dirty_concrete", Color(0.92, 0.92, 0.9), 4.0)
static func rubber() -> StandardMaterial3D:
	return _mat(_hex("18191b"), {"rough": 0.95})
static func glass() -> StandardMaterial3D:
	return _mat(_hex("1f3440"), {"rough": 0.08, "metal": 0.6})


## Cylinder from point a to point b (pipes, braces, rails, ladder rungs).
static func rod(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, seg: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	var d := b - a
	m.top_radius = r
	m.bottom_radius = r
	m.height = d.length()
	m.radial_segments = seg
	m.rings = 1
	mi.mesh = m
	var y := d.normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Ring (stiffener, flange, life ring, tyre) centred at pos, lying flat unless rotated.
static func ring(parent: Node3D, r_in: float, r_out: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 32
	t.ring_segments = 8
	mi.mesh = t
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Vertical ladder: two stiles and rungs every 0.3, standing out from a wall along `out`.
static func ladder(parent: Node3D, base: Vector3, h: float, side: Vector3, mat: Material) -> void:
	var w := side.normalized() * 0.22
	rod(parent, base - w, base - w + Vector3(0, h, 0), 0.025, mat, 6)
	rod(parent, base + w, base + w + Vector3(0, h, 0), 0.025, mat, 6)
	var y := 0.25
	while y < h:
		rod(parent, base - w + Vector3(0, y, 0), base + w + Vector3(0, y, 0), 0.018, mat, 5)
		y += 0.3


## Hand rail from a to b at deck height y0: posts every ~1.3 m, top and knee rails, toe plate.
static func railing(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var d := b - a
	var n := maxi(1, int(ceil(d.length() / 1.3)))
	for i in n + 1:
		var p := a + d * (float(i) / n)
		rod(parent, p, p + Vector3(0, 1.1, 0), 0.035, mat, 8)
	rod(parent, a + Vector3(0, 1.1, 0), b + Vector3(0, 1.1, 0), 0.04, mat, 8)
	rod(parent, a + Vector3(0, 0.6, 0), b + Vector3(0, 0.6, 0), 0.03, mat, 8)
	var toe := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var flat := Vector3(d.x, 0.0, d.z)
	bm.size = Vector3(flat.length(), 0.12, 0.03)
	toe.mesh = bm
	toe.position = (a + b) * 0.5 + Vector3(0, 0.06, 0)
	toe.rotation.y = -atan2(flat.z, flat.x)
	toe.material_override = mat
	parent.add_child(toe)


# ---------------------------------------------------------------- GLB models

## Target footprint (longest side, world units) per model name.
const FIT := {
	"cabin": 4.0, "solar": 3.6, "desal": 3.6, "farm": 3.8, "coop": 3.4, "fish": 3.4,
	"house": 3.4, "fuel": 3.6, "rest": 3.6, "hotel": 3.4, "guard": 3.0,
}


static func _merge_aabb(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var a: AABB = t * (n as MeshInstance3D).get_aabb()
		out[0] = a if out[0] == null else (out[0] as AABB).merge(a)
	for c in n.get_children():
		_merge_aabb(c, t, out)


## Loads res://assets/models/<name>.glb and scales/centres it automatically, so a model
## exported from Rodin at any size or origin fits the game. Returns null if there is no file.
## align_top puts the model's top at that height instead of putting its bottom on y = 0.
static func load_glb(model: String, fit: float, align_top: float = NAN) -> Node3D:
	var path := MODEL_DIR + model + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	var out: Array = [null]
	_merge_aabb(inst, Transform3D.IDENTITY, out)
	if out[0] == null:
		return inst
	var bb: AABB = out[0]
	var footprint := maxf(bb.size.x, bb.size.z)
	if footprint < 0.0001:
		return inst
	var k := fit / footprint
	var y_off := -bb.position.y
	if not is_nan(align_top):
		y_off = align_top / k - (bb.position.y + bb.size.y)
	inst.position += Vector3(-(bb.position.x + bb.size.x * 0.5), y_off, -(bb.position.z + bb.size.z * 0.5))
	if model != "solar":
		_tone_materials(inst, TINTS.get(model, Color.WHITE))
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * k
	holder.add_child(inst)
	return holder


## Rodin exports have a baked (emissive) look that reads frosty/washed out next to the
## lit scene. Tone the emission down, drop the chrome sheen and let scene light shape them.
const TINTS := {
	"hotel": Color(1.0, 0.82, 0.62), "house": Color(1.0, 0.68, 0.55),
	"coop": Color(1.0, 0.85, 0.5), "farm": Color(0.7, 1.0, 0.7),
	"cabin": Color(0.75, 0.9, 1.0), "fuel": Color(1.0, 0.75, 0.6),
}


static func _tone_materials(n: Node, tone: Color = Color.WHITE) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var sh := load("res://scripts/model_toon.gdshader") as Shader
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D and sh != null:
				var sm := src as StandardMaterial3D
				var m := ShaderMaterial.new()
				m.shader = sh
				if sm.albedo_texture != null:
					m.set_shader_parameter("albedo_tex", sm.albedo_texture)
				else:
					m.set_shader_parameter("albedo_tex", _white_tex())
				m.set_shader_parameter("tint", sm.albedo_color * tone)
				mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_tone_materials(c, tone)


static var _wt: ImageTexture
static func _white_tex() -> ImageTexture:
	if _wt == null:
		_wt = ImageTexture.create_from_image(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color.WHITE)
		_wt = ImageTexture.create_from_image(im)
	return _wt


# ---------------------------------------------------------------- public

## Places a small CC0 prop from res://assets/models/props/<name>.glb (fit = longest side).
## Does nothing if the prop file is missing, so the game still runs without it.
static func prop(parent: Node3D, name: String, fit: float, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var m := load_glb("props/" + name, fit)
	if m == null:
		return null
	m.position = pos
	m.rotation.y = rot_y
	parent.add_child(m)
	return m


## Little props next to some buildings so they look lived in.
## Wooden pier on the platform edge where trade boats tie up (Rodin model).
static func make_pier() -> Node3D:
	return load_glb("pier", 5.6, 0.85)


static func _extras(type: String, g: Node3D) -> void:
	match type:
		"guard":
			var tank := load_glb("tank", 1.9)
			if tank != null:
				tank.position = Vector3(2.35, 0, 1.2)
				tank.rotation.y = -PI / 2
				g.add_child(tank)
		"rest":
			prop(g, "cafe_set", 1.5, Vector3(2.45, 0, 1.2), 0.4)
			prop(g, "cafe_set", 1.5, Vector3(2.45, 0, -1.2), -0.3)
		"house":
			prop(g, "aircon", 0.8, Vector3(2.05, 0, 0.9), -PI / 2)
			prop(g, "planter", 0.9, Vector3(-2.2, 0, 1.6))
		"hotel":
			prop(g, "aircon", 0.8, Vector3(2.0, 0, -1.0), -PI / 2)
			prop(g, "picnic", 1.7, Vector3(-2.35, 0, 1.4), PI / 2)
		"farm":
			prop(g, "planter", 0.9, Vector3(2.35, 0, 1.6))
			prop(g, "planter", 0.9, Vector3(2.35, 0, 0.5))
		"fuel":
			prop(g, "jerrycan", 0.4, Vector3(2.3, 0, 1.2), 0.3)
			prop(g, "jerrycan", 0.4, Vector3(2.5, 0, 0.7), -0.4)
			prop(g, "barrel", 0.62, Vector3(2.35, 0, -1.3))
		"fish":
			prop(g, "plastic_crate", 0.5, Vector3(2.3, 0, 1.3))
			prop(g, "plastic_crate", 0.5, Vector3(2.3, 0.36, 1.3), 0.2)
		"solar":
			prop(g, "generator", 0.7, Vector3(2.3, 0, -1.4), PI / 2)


static func make(type: String) -> Node3D:
	var model := load_glb(type, float(FIT.get(type, 3.6)))
	if model != null:
		var holder := Node3D.new()
		holder.add_child(model)
		_extras(type, holder)
		return holder
	var g := Node3D.new()
	match type:
		"solar": _solar(g)
		"desal": _desal(g)
		"farm": _farm(g)
		"coop": _coop(g)
		"fish": _fish(g)
		"house": _house(g)
		"fuel": _fuel(g)
		"rest": _rest(g)
		"hotel": _hotel(g)
		"guard": _guard(g)
		"cabin": _cabin(g)
	_extras(type, g)
	return g


const LEG_X := 5.2   # the two concrete towers under the deck (also used by the sea foam)
const LEG_R := 2.6


## The old sea fort: two hollow concrete towers carrying a steel deck, like Roughs Tower.
## The deck top is at y = 1.0, where buildings stand.
static func make_platform() -> Node3D:
	var g := Node3D.new()
	var span := Data.CELL * 3.0
	var half := span * 0.5
	var deck_mat := tex("metal_plate", Color(0.82, 0.84, 0.8), 1.6, 0.5)
	var beam_mat := tex("green_metal_rust", Color(0.75, 0.8, 0.78), 2.0, 0.4)
	var tread := tex("metal_grate_rusty", Color(0.95, 0.9, 0.85), 1.0, 0.4)
	var moss := tex("concrete_moss", Color(0.7, 0.72, 0.6), 3.0)
	var yel := yellow_paint()
	var stl := steel()

	# deck plate and its painted edge skirt
	box(g, Vector3(span, 0.3, span), Vector3(0, 0.7, 0), Color.WHITE, {"mat": deck_mat})
	for sgn in [-1.0, 1.0]:
		box(g, Vector3(span + 0.1, 0.55, 0.12), Vector3(0, 0.35, sgn * (half + 0.02)), Color.WHITE, {"mat": beam_mat})
		box(g, Vector3(0.12, 0.55, span + 0.1), Vector3(sgn * (half + 0.02), 0.35, 0), Color.WHITE, {"mat": beam_mat})
	# girder grid under the deck
	for i in 7:
		var k := -half + 0.6 + i * (span - 1.2) / 6.0
		box(g, Vector3(span - 0.4, 0.45, 0.22), Vector3(0, 0.25, k), Color.WHITE, {"mat": beam_mat})
		box(g, Vector3(0.22, 0.45, span - 0.4), Vector3(k, 0.25, 0), Color.WHITE, {"mat": beam_mat})

	# the two concrete towers, green and stained near the water line
	for sx in [-1.0, 1.0]:
		var x: float = sx * LEG_X
		cyl(g, LEG_R, 16.0, Vector3(x, -16.0, 0), Color.WHITE, {"mat": concrete(), "seg": 40})
		cyl(g, LEG_R + 0.03, 1.8, Vector3(x, -1.2, 0), Color.WHITE, {"mat": moss, "seg": 40})
		cyl(g, LEG_R + 0.25, 0.35, Vector3(x, -0.1, 0), Color.WHITE, {"mat": beam_mat, "seg": 40})
		# diagonal struts from tower to the deck edges
		for sz in [-1.0, 1.0]:
			rod(g, Vector3(x, -0.6, sz * (LEG_R - 0.2)), Vector3(x + sx * 1.8, 0.1, sz * (half - 0.8)), 0.14, beam_mat)
			rod(g, Vector3(x, -0.6, sz * (LEG_R - 0.2)), Vector3(x - sx * 2.5, 0.1, sz * (half - 0.8)), 0.14, beam_mat)

	# hand rails on the deck edge, with gangway openings at each cell where docks attach
	var y0 := 1.0
	for side in 4:
		var dir := Vector3.RIGHT if side < 2 else Vector3.BACK
		var nrm := (Vector3.BACK if side == 0 else Vector3.FORWARD) if side < 2 else (Vector3.RIGHT if side == 2 else Vector3.LEFT)
		var edge := nrm * (half - 0.12)
		var marks := [-half + 0.2, -Data.CELL - 1.3, -Data.CELL + 1.3, -1.3, 1.3, Data.CELL - 1.3, Data.CELL + 1.3, half - 0.2]
		for j in 4:
			var a: float = marks[j * 2]
			var b: float = marks[j * 2 + 1]
			railing(g, edge + dir * a + Vector3(0, y0, 0), edge + dir * b + Vector3(0, y0, 0), yel)
		# rubber tyres hung on the deck edge as fenders
		for f in [-Data.CELL, 0.0, Data.CELL]:
			ring(g, 0.22, 0.42, edge + nrm * 0.25 + dir * (f + 2.0) + Vector3(0, 0.2, 0), rubber(), Vector3(PI / 2, atan2(nrm.x, nrm.z), 0))

	# bollards, a life ring and flood lights on the corners
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var c := Vector3(cx * (half - 0.7), y0, cz * (half - 0.7))
			cyl(g, 0.22, 0.55, c, Color.WHITE, {"mat": tex("rusty_metal_02", Color(0.25, 0.27, 0.3), 1.0, 0.6)})
			cyl(g, 0.3, 0.08, c + Vector3(0, 0.55, 0), Color.WHITE, {"mat": tex("rusty_metal_02", Color(0.25, 0.27, 0.3), 1.0, 0.6)})
			if cx * cz > 0.0:
				var pole := c + Vector3(-cx * 0.6, 0, 0)
				rod(g, pole, pole + Vector3(0, 4.2, 0), 0.07, stl)
				rod(g, pole + Vector3(0, 4.2, 0), pole + Vector3(-cx * 0.7, 4.2, -cz * 0.7), 0.05, stl)
				box(g, Vector3(0.45, 0.25, 0.3), pole + Vector3(-cx * 0.7, 4.0, -cz * 0.7), _hex("fff2c8"), {"emit": 1.6})
			else:
				if prop(g, "lifebuoy", 0.75, c + Vector3(cx * 0.45, 0.55, 0), PI / 2) == null:
					ring(g, 0.2, 0.36, c + Vector3(cx * 0.45, 0.9, 0), _mat(_hex("e8542b"), {"rough": 0.6}), Vector3(0, 0, PI / 2))

	# steel stair down one tower to a boat landing just above the sea
	var land := Vector3(-4.3, -0.9, half + 1.0)
	box(g, Vector3(2.6, 0.15, 1.6), land, Color.WHITE, {"mat": tread})
	railing(g, land + Vector3(-1.25, 0.15, 0.75), land + Vector3(1.25, 0.15, 0.75), yel)
	for i in 8:
		var st := land + Vector3(1.6 + i * 0.32, 0.15 + i * 0.24, -0.4)
		box(g, Vector3(0.32, 0.05, 0.8), st, Color.WHITE, {"mat": tread})
	rod(g, land + Vector3(1.4, 0.15, -0.8), land + Vector3(4.2, 2.1, -0.8), 0.05, beam_mat)
	rod(g, land + Vector3(1.4, 0.15, 0.0), land + Vector3(4.2, 2.1, 0.0), 0.05, beam_mat)
	rod(g, land + Vector3(1.4, 1.1, 0.0), land + Vector3(4.2, 3.0, 0.0), 0.035, yel)
	for px in [-1.0, 1.0]:
		for pz in [-0.6, 0.6]:
			rod(g, land + Vector3(px * 1.1, 0.0, pz), land + Vector3(px * 1.1, -4.0, pz), 0.08, beam_mat)
	rod(g, land + Vector3(3.9, 1.9, -0.4), Vector3(land.x + 3.9, 0.45, half), 0.07, beam_mat)

	# a small davit crane for hauling supplies up from boats
	var cr := Vector3(half - 1.4, y0, -half + 1.4)
	cyl(g, 0.3, 0.4, cr, Color.WHITE, {"mat": beam_mat})
	cyl(g, 0.16, 3.2, cr + Vector3(0, 0.4, 0), Color.WHITE, {"mat": yel})
	rod(g, cr + Vector3(0, 3.4, 0), cr + Vector3(1.9, 3.9, -1.9), 0.11, yel)
	rod(g, cr + Vector3(0, 1.6, 0), cr + Vector3(1.0, 3.6, -1.0), 0.06, yel)
	rod(g, cr + Vector3(1.85, 3.85, -1.85), cr + Vector3(1.85, 1.6, -1.85), 0.012, _mat(_hex("222222")))
	box(g, Vector3(0.18, 0.25, 0.12), cr + Vector3(1.85, 1.35, -1.85), _hex("333333"), {"metal": 0.7})
	# deck clutter between the building plots (CC0 props, skipped if missing)
	var e := half - 0.75
	for i in 3:
		prop(g, "barrel", 0.62, Vector3(3.0 + i * 0.68, y0, -e + (0.25 if i == 1 else 0.0)), i * 0.7)
	prop(g, "barrel", 0.62, Vector3(3.35, y0 + 0.9, -e + 0.05), 1.1)
	prop(g, "propane", 0.36, Vector3(-3.0, y0, -e), 0.0)
	prop(g, "propane", 0.36, Vector3(-3.45, y0, -e + 0.1), 0.8)
	prop(g, "generator", 0.75, Vector3(e - 0.1, y0, 3.15), PI / 2)
	prop(g, "crate", 0.8, Vector3(-e + 0.1, y0, -3.15), 0.1)
	prop(g, "crate", 0.8, Vector3(-e + 0.15, y0 + 0.62, -3.1), -0.25)
	prop(g, "plastic_crate", 0.5, Vector3(-e + 0.1, y0, 3.0), 0.0)
	prop(g, "plastic_crate", 0.5, Vector3(-e + 0.1, y0, 3.6), 0.3)
	prop(g, "jerrycan", 0.4, Vector3(3.3, y0, e - 0.2), 0.5)
	prop(g, "lamp", 0.55, Vector3(-3.15, y0, e), 0.0)
	prop(g, "lamp", 0.55, Vector3(3.15, y0, -e + 1.6), 0.0)
	# navigation buoys floating around the fort
	prop(g, "buoy", 1.5, Vector3(15.0, -0.55, 9.0), 0.3)
	prop(g, "buoy", 1.5, Vector3(-14.0, -0.55, -12.0), 1.7)
	# pipe runs along two edges
	for k in [0.0, 0.25]:
		rod(g, Vector3(-half + 1.0, y0 + 0.18 + k, half - 0.55), Vector3(half - 1.0, y0 + 0.18 + k, half - 0.55), 0.09, stl)
	return g


## Floating dock segment (the expandable cells).
static func make_dock_cell() -> Node3D:
	var model := load_glb("dock", Data.CELL - 0.2)
	if model != null:
		return model
	# steel pontoon: plated deck like the fort, rusty skirt, floats and fenders
	var g := Node3D.new()
	var s := Data.CELL - 0.2
	box(g, Vector3(s, 0.3, s), Vector3(0, 0.1, 0), Color.WHITE, {"mat": tex("metal_plate", Color(0.8, 0.82, 0.78), 1.6, 0.5)})
	var skirt := tex("green_metal_rust", Color(0.75, 0.8, 0.78), 2.0, 0.4)
	for sgn in [-1.0, 1.0]:
		box(g, Vector3(s + 0.08, 0.5, 0.1), Vector3(0, -0.15, sgn * (s * 0.5 + 0.02)), Color.WHITE, {"mat": skirt})
		box(g, Vector3(0.1, 0.5, s + 0.08), Vector3(sgn * (s * 0.5 + 0.02), -0.15, 0), Color.WHITE, {"mat": skirt})
	var o := s * 0.5 - 0.6
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			cyl(g, 0.45, 0.8, Vector3(a * o, -0.85, b * o), Color.WHITE, {"mat": tex("rusty_metal_02", Color(0.3, 0.33, 0.36), 1.0, 0.6)})
	for a in [-1.0, 1.0]:
		ring(g, 0.18, 0.34, Vector3(a * (s * 0.5 + 0.22), -0.05, 0), rubber(), Vector3(PI / 2, PI / 2, 0))
	return g


static func make_ship(merc: bool) -> Node3D:
	var name := "ship_merc" if merc else "ship"
	if not merc and randf() < 0.5 and ResourceLoader.exists(MODEL_DIR + "boat_trade.glb"):
		name = "boat_trade"
	var model := load_glb(name, 6.0 if name == "boat_trade" else 7.0)
	if model != null:
		return model
	var g := Node3D.new()
	var hulls := [_hex("9b2d2d"), _hex("23405e"), _hex("2d5a45")]
	var hull: Color = _hex("2a2a2e") if merc else hulls[randi() % hulls.size()]
	box(g, Vector3(7.0, 1.4, 2.3), Vector3(0, -0.4, 0), hull, {"rough": 0.6})
	box(g, Vector3(2.0, 0.15, 2.1), Vector3(-1.4, 1.0, 0), _hex("e9e2d0"))
	box(g, Vector3(2.2, 1.5, 1.8), Vector3(-1.5, 1.1, 0), _hex("5a1f1f") if merc else _hex("f1ece2"))
	cyl(g, 0.3, 1.3, Vector3(-1.9, 2.6, 0), _hex("d2603a"))
	box(g, Vector3(3.0, 0.5, 1.4), Vector3(1.5, 1.0, 0), _hex("7a5a3a"))
	if merc:
		box(g, Vector3(0.9, 0.5, 0.05), Vector3(-1.5, 3.5, 0), _hex("b01010"), {"emit": 0.8})
	return g


# ---------------------------------------------------------------- buildings

static func _solar(g: Node3D) -> void:
	for i in [-1.0, 1.0]:
		var p := box(g, Vector3(3.0, 0.1, 1.5), Vector3(0, 0.9, i * 1.1), _hex("1d3f7a"), {"metal": 0.8, "rough": 0.2})
		p.rotation.x = -0.5
		cyl(g, 0.08, 0.9, Vector3(-1.0, 0, i * 1.1), _hex("999999"))
		cyl(g, 0.08, 0.9, Vector3(1.0, 0, i * 1.1), _hex("999999"))


static func _desal(g: Node3D) -> void:
	# desalination: a weathered white storage tank on a concrete pad, a reverse-osmosis
	# skid in a blue enclosure, and the pipework between them
	var wt := white_tank()
	var stl := steel()
	var yel := yellow_paint()
	box(g, Vector3(4.2, 0.18, 3.4), Vector3(0, 0, 0), Color.WHITE, {"mat": concrete()})
	var c := Vector3(-0.85, 0.18, 0)
	cyl(g, 1.05, 2.7, c, Color.WHITE, {"mat": wt, "seg": 40})
	var dome := ball(g, 1.05, c + Vector3(0, 2.7, 0), Color.WHITE, {"mat": wt})
	dome.scale = Vector3(1, 0.32, 1)
	for y in [0.05, 0.75, 1.45, 2.15]:
		ring(g, 1.04, 1.1, c + Vector3(0, y, 0), stl)
	ring(g, 0.98, 1.06, c + Vector3(0, 3.05, 0), yel)
	for i in 10:
		var a := i * TAU / 10.0
		rod(g, c + Vector3(cos(a) * 1.02, 2.72, sin(a) * 1.02), c + Vector3(cos(a) * 1.02, 3.05, sin(a) * 1.02), 0.02, yel, 6)
	ladder(g, c + Vector3(0, 0, 1.12), 3.0, Vector3.RIGHT, yel)
	box(g, Vector3(0.5, 0.12, 0.3), c + Vector3(-0.2, 3.25, 0.2), _hex("1d6fa5"), {"emit": 0.0})
	# RO skid
	var sk := Vector3(1.25, 0.18, -0.2)
	box(g, Vector3(1.5, 1.3, 2.2), sk, Color.WHITE, {"mat": tex("blue_metal_plate", Color.WHITE, 1.5, 0.4)})
	box(g, Vector3(1.6, 0.08, 2.3), sk + Vector3(0, 1.3, 0), Color.WHITE, {"mat": tex("corrugated_iron", Color(0.85, 0.87, 0.9), 1.0, 0.5)})
	for z in [-0.5, 0.0, 0.5]:
		rod(g, sk + Vector3(-0.2, 1.55, z), sk + Vector3(0.6, 1.55, z), 0.12, wt)
		ring(g, 0.1, 0.15, sk + Vector3(-0.2, 1.55, z), stl, Vector3(0, 0, PI / 2))
	box(g, Vector3(0.02, 0.5, 0.7), sk + Vector3(0.76, 0.45, 0.4), _hex("0e1a22"), {"metal": 0.6, "rough": 0.1})
	# pipes: tank to skid, and the sea intake going over the edge
	var pm := tex("rusty_metal_02", Color(0.55, 0.6, 0.65), 1.0, 0.6)
	rod(g, c + Vector3(0.9, 0.5, 0.4), sk + Vector3(-0.75, 0.5, 0.4), 0.09, pm)
	rod(g, c + Vector3(0.9, 1.6, -0.3), sk + Vector3(-0.75, 1.0, -0.3), 0.07, pm)
	ring(g, 0.07, 0.17, sk + Vector3(-0.95, 0.5, 0.4), _mat(_hex("c0262b")), Vector3(0, 0, PI / 2))
	rod(g, sk + Vector3(0.5, 0.3, 1.1), sk + Vector3(0.5, 0.3, 1.6), 0.1, pm)
	rod(g, sk + Vector3(0.5, 0.3, 1.6), sk + Vector3(0.5, -1.2, 1.6), 0.1, pm)

static func _farm(g: Node3D) -> void:
	box(g, Vector3(3.8, 0.2, 3.8), Vector3.ZERO, _hex("555d57"))
	for z in [-1.0, 0.0, 1.0]:
		box(g, Vector3(3.0, 0.5, 0.5), Vector3(0, 0.2, z), _hex("3f9d4a"))
	box(g, Vector3(3.4, 1.8, 3.4), Vector3(0, 0.2, 0), _hex("bfe8e0"), {"alpha": 0.3, "rough": 0.1})


static func _coop(g: Node3D) -> void:
	box(g, Vector3(2.2, 1.2, 1.6), Vector3(0, 0, -0.8), _hex("b5733c"))
	box(g, Vector3(2.5, 0.2, 1.9), Vector3(0, 1.2, -0.8), _hex("a63a2b"))
	for p in [Vector2(-0.8, 0.8), Vector2(0, 1.2), Vector2(0.8, 0.7), Vector2(0.3, 0.4)]:
		ball(g, 0.22, Vector3(p.x, 0.25, p.y), _hex("ffffff"))
	box(g, Vector3(3.4, 0.4, 0.06), Vector3(0, 0, 1.7), _hex("8a5a2b"))


static func _fish(g: Node3D) -> void:
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.28
	t.outer_radius = 1.52
	ring.mesh = t
	ring.position = Vector3(0, 0.2, 0)
	ring.material_override = _mat(_hex("f07a1e"))
	g.add_child(ring)
	cyl(g, 1.0, 1.4, Vector3(0, -0.5, 0), _hex("9be3ee"), {"alpha": 0.35, "double": true, "open": true}, 1.35)
	ball(g, 0.2, Vector3(1.0, 0.3, 1.0), _hex("ffffff"))
	ball(g, 0.2, Vector3(-1.0, 0.3, -1.0), _hex("ffffff"))


static func _house(g: Node3D) -> void:
	box(g, Vector3(2.6, 1.8, 2.4), Vector3.ZERO, _hex("e9dcc3"))
	var roof := cyl(g, 2.3, 1.2, Vector3(0, 1.8, 0), _hex("b5482f"), {"seg": 4}, 0.0)
	roof.rotation.y = PI / 4.0
	box(g, Vector3(0.5, 0.9, 0.1), Vector3(0, 0, 1.2), _hex("5a3a22"))
	box(g, Vector3(0.6, 0.5, 0.05), Vector3(0.8, 1.0, 1.21), _hex("ffd27a"), {"emit": 1.3})


static func _fuel(g: Node3D) -> void:
	# fuel station: two horizontal tanks on concrete saddles with a catwalk, and a
	# canopy with a pump at the front for the passing boats
	var rp := red_paint()
	var stl := steel()
	var yel := yellow_paint()
	var tread := tex("metal_grate_rusty", Color(0.95, 0.9, 0.85), 1.0, 0.4)
	box(g, Vector3(4.2, 0.15, 4.0), Vector3(0, 0, 0), Color.WHITE, {"mat": concrete()})
	for x in [-0.95, 0.95]:
		var base := Vector3(x, 0.15, -0.9)
		for z in [-0.9, 0.9]:
			box(g, Vector3(1.2, 0.45, 0.35), base + Vector3(0, 0, z), Color.WHITE, {"mat": concrete()})
		var t := cyl(g, 0.72, 2.6, base + Vector3(0, 1.17, -1.3), Color.WHITE, {"mat": rp, "seg": 32})
		t.rotation.x = PI / 2
		t.position = base + Vector3(0, 1.17, 0)
		for z in [-1.3, 1.3]:
			var cap := ball(g, 0.72, base + Vector3(0, 1.17, z), Color.WHITE, {"mat": rp})
			cap.scale = Vector3(1, 1, 0.35)
		for z in [-0.7, 0.0, 0.7]:
			ring(g, 0.71, 0.76, base + Vector3(0, 1.17, z), stl, Vector3(PI / 2, 0, 0))
		cyl(g, 0.16, 0.2, base + Vector3(0, 1.85, 0.4), Color.WHITE, {"mat": stl})
		rod(g, base + Vector3(0, 1.9, -0.5), base + Vector3(0, 2.3, -0.5), 0.05, stl)
	# catwalk between the tanks
	box(g, Vector3(0.6, 0.06, 2.6), Vector3(0, 1.95, -0.9), Color.WHITE, {"mat": tread})
	railing(g, Vector3(-0.3, 2.0, -2.2), Vector3(-0.3, 2.0, 0.4), yel)
	ladder(g, Vector3(0, 0.15, 0.45), 1.85, Vector3.RIGHT, yel)
	# canopy over the pump
	for x in [-1.6, 1.6]:
		rod(g, Vector3(x, 0.15, 1.6), Vector3(x, 2.4, 1.6), 0.08, stl)
	box(g, Vector3(3.6, 0.12, 1.6), Vector3(0, 2.4, 1.3), Color.WHITE, {"mat": tex("corrugated_iron", Color(0.9, 0.9, 0.9), 1.0, 0.5)})
	box(g, Vector3(3.7, 0.25, 0.05), Vector3(0, 2.3, 2.12), _hex("f2b84b"), {"emit": 0.4})
	# pump with a hose
	box(g, Vector3(0.6, 1.1, 0.4), Vector3(0, 0.15, 1.5), Color.WHITE, {"mat": tex("rusty_metal_02", Color(0.92, 0.92, 0.9), 0.8, 0.3)})
	box(g, Vector3(0.45, 0.3, 0.02), Vector3(0, 0.85, 1.71), _hex("142430"), {"emit": 0.0})
	rod(g, Vector3(0.3, 0.9, 1.55), Vector3(0.45, 0.4, 1.9), 0.03, rubber())
	rod(g, Vector3(-0.95, 0.4, 0.4), Vector3(-0.2, 0.4, 1.5), 0.06, stl)

static func _rest(g: Node3D) -> void:
	box(g, Vector3(3.0, 1.8, 2.4), Vector3(0, 0, -0.3), _hex("d9a066"))
	var a := box(g, Vector3(3.2, 0.12, 1.2), Vector3(0, 1.5, 1.1), _hex("c23b3b"))
	a.rotation.x = 0.3
	box(g, Vector3(2.0, 0.6, 0.05), Vector3(0, 0.7, 0.92), _hex("ffd27a"), {"emit": 1.3})
	cyl(g, 0.2, 1.0, Vector3(1.0, 1.8, -1.0), _hex("6b4a3a"))


static func _hotel(g: Node3D) -> void:
	box(g, Vector3(3.2, 4.2, 3.0), Vector3.ZERO, _hex("f1ece2"))
	for i in 3:
		box(g, Vector3(2.6, 0.5, 0.05), Vector3(0, 0.7 + i * 1.2, 1.52), _hex("ffd27a"), {"emit": 1.3})
	box(g, Vector3(3.4, 0.2, 3.2), Vector3(0, 4.2, 0), _hex("2c4a5e"))
	box(g, Vector3(1.2, 0.4, 0.06), Vector3(0, 3.4, 1.53), _hex("d2603a"))


static func _guard(g: Node3D) -> void:
	# guard tower: braced steel legs, a corrugated cabin with windows, a search light
	var stl := tex("rusty_metal_02", Color(0.45, 0.5, 0.48), 1.0, 0.6)
	var yel := yellow_paint()
	var h := 3.4
	box(g, Vector3(2.4, 0.15, 2.4), Vector3.ZERO, Color.WHITE, {"mat": concrete()})
	var lo := 1.05
	var hi := 0.8
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		rod(g, Vector3(a.x * lo, 0.15, a.y * lo), Vector3(a.x * hi, h, a.y * hi), 0.07, stl)
		for k in 3:
			var y1 := 0.15 + k * (h - 0.15) / 3.0
			var y2 := 0.15 + (k + 1) * (h - 0.15) / 3.0
			var s1 := lerpf(lo, hi, float(k) / 3.0)
			var s2 := lerpf(lo, hi, float(k + 1) / 3.0)
			rod(g, Vector3(a.x * s1, y1, a.y * s1), Vector3(b.x * s2, y2, b.y * s2), 0.03, stl, 6)
			rod(g, Vector3(b.x * s1, y1, b.y * s1), Vector3(a.x * s2, y2, a.y * s2), 0.03, stl, 6)
			rod(g, Vector3(a.x * s2, y2, a.y * s2), Vector3(b.x * s2, y2, b.y * s2), 0.03, stl, 6)
	ladder(g, Vector3(0, 0.15, 0.95), h, Vector3.RIGHT, yel)
	# cabin
	box(g, Vector3(2.3, 0.12, 2.3), Vector3(0, h, 0), Color.WHITE, {"mat": tex("metal_grate_rusty", Color.WHITE, 1.0, 0.4)})
	var wall := tex("container_side", Color(0.62, 0.68, 0.62), 1.6, 0.4)
	box(g, Vector3(1.9, 0.7, 1.9), Vector3(0, h + 0.12, 0), Color.WHITE, {"mat": wall})
	box(g, Vector3(1.92, 0.55, 1.92), Vector3(0, h + 0.82, 0), Color.WHITE, {"mat": glass()})
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			rod(g, Vector3(cx * 0.94, h + 0.8, cz * 0.94), Vector3(cx * 0.94, h + 1.4, cz * 0.94), 0.04, wall)
	var roof := box(g, Vector3(2.5, 0.1, 2.5), Vector3(0, h + 1.37, 0), Color.WHITE, {"mat": tex("rusty_corrugated_iron", Color.WHITE, 1.2, 0.4)})
	roof.rotation.x = 0.06
	box(g, Vector3(0.35, 0.3, 0.5), Vector3(0.3, h + 1.05, 0.5), _hex("ffd890"), {"emit": 1.2})
	railing(g, Vector3(-1.1, h + 0.12, 1.1), Vector3(1.1, h + 0.12, 1.1), yel)
	# search light on the roof
	var sl := Vector3(0.6, h + 1.47, 0.6)
	cyl(g, 0.12, 0.15, sl, Color.WHITE, {"mat": stl})
	var lamp := cyl(g, 0.17, 0.32, sl + Vector3(0, 0.3, 0), Color.WHITE, {"mat": stl})
	lamp.rotation.x = PI / 2.4
	ball(g, 0.14, sl + Vector3(0, 0.33, 0.16), _hex("fff6d8"), {"emit": 3.0})
	# island flag
	var fp := Vector3(-0.85, h + 1.42, -0.85)
	rod(g, fp, fp + Vector3(0, 1.8, 0), 0.03, steel())
	var flag := Node3D.new()
	flag.position = fp + Vector3(0.48, 1.5, 0)
	g.add_child(flag)
	# island flag: blue with the fish emblem (assets/flag.png when provided)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = _hex("1f5fbf")
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	if ResourceLoader.exists("res://assets/flag.png"):
		fm.albedo_texture = load("res://assets/flag.png")
		fm.albedo_color = Color.WHITE
	box(flag, Vector3(0.9, 0.55, 0.02), Vector3(0, -0.27, 0), Color.WHITE, {"mat": fm})

static func _cabin(g: Node3D) -> void:
	box(g, Vector3(4.0, 2.4, 3.4), Vector3.ZERO, _hex("d8d2c4"))
	box(g, Vector3(4.3, 0.2, 3.7), Vector3(0, 2.4, 0), _hex("34495a"))
	box(g, Vector3(0.8, 0.6, 0.05), Vector3(-1.0, 1.1, 1.71), _hex("ffd27a"), {"emit": 1.3})
	cyl(g, 0.05, 3.4, Vector3(1.4, 2.6, -1.0), _hex("aaaaaa"))
	box(g, Vector3(1.1, 0.7, 0.05), Vector3(1.95, 5.2, -1.0), _hex("1b5fa8"))
	box(g, Vector3(1.1, 0.15, 0.06), Vector3(1.95, 5.4, -1.0), _hex("f2b84b"))
