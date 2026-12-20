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
	mi.material_override = _mat(color, o)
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
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * k
	holder.add_child(inst)
	return holder


# ---------------------------------------------------------------- public

static func make(type: String) -> Node3D:
	var model := load_glb(type, float(FIT.get(type, 3.6)))
	if model != null:
		return model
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
	return g


static func make_platform() -> Node3D:
	# the Rodin platform has its deck about 0.25 of its height below the rail tops,
	# so put the rail top high enough that the deck lands at y = 1.0 where buildings stand
	var span := Data.CELL * 3.0
	var model := load_glb("platform", span, 1.0 + 0.129 * span)
	if model != null:
		return model
	var g := Node3D.new()
	var concrete := _hex("8a8d8c")
	box(g, Vector3(span, 1.2, span), Vector3(0, -0.2, 0), concrete, {"rough": 0.9})
	for s in [-1.0, 1.0]:
		box(g, Vector3(span, 0.5, 0.15), Vector3(0, 1.0, s * span * 0.5), _hex("c9a227"), {"metal": 0.5})
		box(g, Vector3(0.15, 0.5, span), Vector3(s * span * 0.5, 1.0, 0), _hex("c9a227"), {"metal": 0.5})
		cyl(g, 1.7, 11.0, Vector3(s * span * 0.32, -10.0, 0), _hex("7a5a48"), {"rough": 0.95})
		cyl(g, 1.78, 0.6, Vector3(s * span * 0.32, -0.4, 0), _hex("3d5a54"))
	return g


## Floating dock segment (the expandable cells).
static func make_dock_cell() -> Node3D:
	var model := load_glb("dock", Data.CELL - 0.2)
	if model != null:
		return model
	var g := Node3D.new()
	var s := Data.CELL - 0.2
	box(g, Vector3(s, 0.5, s), Vector3.ZERO, _hex("8b6b43"), {"rough": 0.9})
	var o := s * 0.5 - 0.5
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			cyl(g, 0.4, 0.7, Vector3(a * o, -0.2, b * o), _hex("2f6fb0"))
	return g


static func make_ship(merc: bool) -> Node3D:
	var model := load_glb("ship_merc" if merc else "ship", 7.0)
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
	cyl(g, 1.1, 2.4, Vector3(-0.7, 0, 0), _hex("e8ecee"))
	cyl(g, 1.13, 0.3, Vector3(-0.7, 1.1, 0), _hex("2f8fc0"))
	ball(g, 1.1, Vector3(-0.7, 2.4, 0), _hex("e8ecee"))
	box(g, Vector3(1.2, 1.2, 1.6), Vector3(1.2, 0, 0), _hex("6b7b86"))
	cyl(g, 0.15, 2.0, Vector3(0.3, 0, 0.9), _hex("4a8fb0"))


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
	cyl(g, 0.8, 1.8, Vector3(-0.9, 0, -0.7), _hex("d23b2f"))
	cyl(g, 0.8, 1.8, Vector3(0.9, 0, -0.7), _hex("d23b2f"))
	box(g, Vector3(3.4, 0.15, 1.6), Vector3(0, 2.0, 1.0), _hex("f2b84b"))
	for x in [-1.5, 1.5]:
		cyl(g, 0.06, 2.0, Vector3(x, 0, 1.6), _hex("888888"))
	box(g, Vector3(0.5, 1.0, 0.4), Vector3(0, 0, 1.0), _hex("dddddd"))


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
	cyl(g, 0.9, 3.0, Vector3.ZERO, _hex("77807a"), {"rough": 0.9}, 0.75)
	box(g, Vector3(2.0, 0.9, 2.0), Vector3(0, 3.0, 0), _hex("4a5560"))
	box(g, Vector3(2.2, 0.15, 2.2), Vector3(0, 3.9, 0), _hex("2c3338"))
	cyl(g, 0.05, 1.5, Vector3(0.8, 4.05, 0.8), _hex("aaaaaa"))
	box(g, Vector3(0.7, 0.4, 0.03), Vector3(1.15, 5.1, 0.8), _hex("b01010"))
	ball(g, 0.15, Vector3(0, 3.45, 1.02), _hex("fff2c0"), {"emit": 2.5})


static func _cabin(g: Node3D) -> void:
	box(g, Vector3(4.0, 2.4, 3.4), Vector3.ZERO, _hex("d8d2c4"))
	box(g, Vector3(4.3, 0.2, 3.7), Vector3(0, 2.4, 0), _hex("34495a"))
	box(g, Vector3(0.8, 0.6, 0.05), Vector3(-1.0, 1.1, 1.71), _hex("ffd27a"), {"emit": 1.3})
	cyl(g, 0.05, 3.4, Vector3(1.4, 2.6, -1.0), _hex("aaaaaa"))
	box(g, Vector3(1.1, 0.7, 0.05), Vector3(1.95, 5.2, -1.0), _hex("1b5fa8"))
	box(g, Vector3(1.1, 0.15, 0.06), Vector3(1.95, 5.4, -1.0), _hex("f2b84b"))
