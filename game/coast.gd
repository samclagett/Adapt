class_name Coast extends Node3D
## Builds the whole coast from the files the world generator baked.

const DIR := "res://world/"
const BIG := AABB(Vector3(-20000, -400, -20000), Vector3(40000, 9000, 40000))

## How far each shape of a plant is drawn: fine, coarse, then a few big leaves. A missing number means forever.
const REACH := {
	"giant_a": [32.0, 78.0], "giant_b": [30.0, 72.0], "milkwood": [27.0, 65.0], "tree_a": [50.0, 95.0], "tree_b": [50.0, 95.0], "tree_c": [50.0, 95.0],
	"treefern": [28.0, 85.0], "banana": [28.0, 80.0], "sapling": [28.0, 55.0, 90.0], "thicket_a": [26.0, 72.0], "thicket_b": [25.0, 52.0],
	"fern": [25.0, 42.0], "log": [32.0, 100.0], "bush": [32.0, 64.0, 190.0], "bush_bloom": [32.0, 64.0, 190.0], "aloe": [180.0],
	"reed": [30.0, 70.0], "cobbles": [30.0, 60.0], "scree": [30.0, 80.0], "wrack": [45.0], "driftlog": [35.0, 110.0],
	"flame": [55.0, 110.0], "bleached": [60.0], "mother": [60.0, 140.0], "bridge": [70.0], "lone": [90.0],
	"boulder": [45.0, 160.0], "whale": [70.0], "struck": [60.0],
	"grass": [26.0, 60.0], "grass_gold": [26.0, 70.0], "flower_pink": [26.0, 60.0], "flower_sun": [26.0, 60.0],
}

var meta: Dictionary
var _slim := {} ## where the simpler versions of each shape lie
var _slim_bytes: PackedByteArray
var _growth := PackedFloat32Array()
var materials: Array[ShaderMaterial] = []
var sky: MeshInstance3D
var sea := Node3D.new()
var seabed: Image
var textures := {}
var gates := {}
var _shared := {}
var detail_nodes: Array[GeometryInstance3D] = []


## Each step returns so the loading screen can breathe between them.
func steps() -> Array[Callable]:
	return [_read, _land, _far, _ground, _water, _plants, _trunks, _living, _gates]


func _read() -> void:
	meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "world.json"))
	_slim = JSON.parse_string(FileAccess.get_file_as_string(DIR + "slim.json"))
	_slim_bytes = _bytes(DIR + "slim.bin")
	for n: String in ["rock", "ground", "water", "strata", "clouds", "sunmap", "seabed", "farmap", "pebbles"]:
		var img := Image.new()
		img.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + n + ".img"))
		if n == "seabed":
			seabed = img
		if n in ["rock", "ground", "water", "farmap", "pebbles"]:
			img.generate_mipmaps()
		textures[n] = ImageTexture.create_from_image(img)


func material(shader: String, extra := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	m.set_shader_parameter("sun_dir", _v3(meta.sun))
	m.set_shader_parameter("sun_across", _v3(meta.across))
	m.set_shader_parameter("sun_rise", _v3(meta.rise))
	m.set_shader_parameter("sun_lo", _v3(meta.sunLo))
	m.set_shader_parameter("sun_span", _v3(meta.sunSpan))
	m.set_shader_parameter("sun_size", Vector2(meta.sunSize[0], meta.sunSize[1]))
	m.set_shader_parameter("sunmap", textures.sunmap)
	for pair: Array in [["rock_tex", "rock"], ["ground_tex", "ground"], ["water_tex", "water"], ["strata_tex", "strata"],
			["clouds", "clouds"], ["seabed", "seabed"], ["farmap", "farmap"], ["pebble_tex", "pebbles"]]:
		m.set_shader_parameter(pair[0], textures[pair[1]])
	for k: String in extra:
		m.set_shader_parameter(k, extra[k])
	materials.append(m)
	return m


## Numbers every surface shares are told to the graphics chip once, not once for each material.
func set_shared(param: String, value: float) -> void:
	if absf(value - float(_shared.get(param, -9.0))) > 0.002:
		_shared[param] = value
		RenderingServer.global_shader_parameter_set(param, value)


func set_all(param: String, value: Variant) -> void:
	for m in materials:
		m.set_shader_parameter(param, value)


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _arrays(bytes: PackedByteArray, at: int, verts: int, tris: int) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = bytes.slice(at, at + verts * 12).to_vector3_array()
	at += verts * 12
	a[Mesh.ARRAY_NORMAL] = bytes.slice(at, at + verts * 12).to_vector3_array()
	at += verts * 12
	a[Mesh.ARRAY_CUSTOM0] = bytes.slice(at, at + verts * 4)
	at += verts * 4
	a[Mesh.ARRAY_INDEX] = bytes.slice(at, at + tris * 12).to_int32_array()
	return a


## With a name, the mesh also learns its simpler versions. The engine picks one by how big the mistake would look on screen.
func _mesh(a: Array, mat: Material, key := "") -> ArrayMesh:
	var m := ArrayMesh.new()
	var simpler := {}
	for step: Array in _slim.get(key, []):
		simpler[float(step[0])] = _slim_bytes.slice(int(step[1]), int(step[1]) + int(step[2]) * 4).to_int32_array()
	var custom := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], simpler, custom if a[Mesh.ARRAY_CUSTOM0] != null else 0)
	m.surface_set_material(0, mat)
	return m


func _show(mesh: Mesh, parent: Node3D = self) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


func _pieces(set_name: String, mat: Material) -> void:
	var bytes := _bytes(DIR + set_name + ".bin")
	var i := 0
	for c: Dictionary in meta[set_name]:
		i += 1
		_show(_mesh(_arrays(bytes, c.off, c.verts, c.tris), mat, "%s:%d" % [set_name, i - 1])).set_meta("kind", set_name)


func _land() -> void:
	_pieces("coast", material("land"))


func _far() -> void:
	var box: Array = meta.farBox
	_pieces("mid", material("far", {"far_box": _v3(box), "detail": 0.0}))
	_pieces("far", material("far", {"far_box": _v3(box), "detail": 1.0}))
	var dome := SphereMesh.new()
	dome.radius = 14000
	dome.height = 28000
	dome.radial_segments = 48
	dome.rings = 24
	dome.material = material("sky")
	sky = _show(dome)
	sky.custom_aabb = BIG


func _ground() -> void:
	var bytes := _bytes(DIR + "ground.bin")
	var body := StaticBody3D.new()
	add_child(body)
	for c: Dictionary in meta.ground:
		var a := _arrays(bytes, c.off, c.verts, c.tris)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var faces := PackedVector3Array()
		faces.resize(idx.size())
		for i in idx.size():
			faces[i] = v[idx[i]]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var node := CollisionShape3D.new()
		node.shape = shape
		body.add_child(node)


## Height of the sea bed, for wading.
func bed_height(p: Vector3) -> float:
	var b: Array = meta.box
	var x := int((p.x - b[0]) * 2.0)
	var z := int((p.z - b[1]) * 2.0)
	if x < 0 or z < 0 or x >= seabed.get_width() or z >= seabed.get_height():
		return -14.0
	var s := seabed.get_pixel(x, z).r * 2.0 - 1.0
	return signf(s) * s * s * 14.0


func _water() -> void:
	# rings that grow with distance: fine waves at your feet, the horizon for free. Cut like a cake, so what is behind you is not drawn.
	var box: Array = meta.box
	var mat := material("sea", {"box": Vector4(box[0], box[1], box[2], box[3])})
	mat.render_priority = -2
	const SLICES := 8
	const STEPS := 14
	for slice in SLICES:
		var v := PackedVector3Array()
		var idx := PackedInt32Array()
		var r := 0.6
		var rings := 0
		while r < 13500.0:
			for s in STEPS + 1:
				var q := TAU * (slice + s / float(STEPS)) / SLICES
				v.append(Vector3(cos(q) * r, 0, sin(q) * r))
			r = r * 1.07 + 0.14
			rings += 1
		for k in rings - 1:
			for s in STEPS:
				var a := k * (STEPS + 1) + s
				idx.append_array([a, a + 1, a + STEPS + 1, a + 1, a + STEPS + 2, a + STEPS + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_INDEX] = idx
		var part := _show(_mesh(arr, mat), sea)
		part.set_meta("kind", "sea")
		part.custom_aabb = part.mesh.get_aabb().grow(3.0)
	add_child(sea)

	var bytes := _bytes(DIR + "water.bin")
	var n: int = meta.water.verts
	var run := []
	run.resize(Mesh.ARRAY_MAX)
	run[Mesh.ARRAY_VERTEX] = bytes.slice(0, n * 12).to_vector3_array()
	run[Mesh.ARRAY_TEX_UV] = bytes.slice(n * 12, n * 20).to_vector2_array()
	run[Mesh.ARRAY_CUSTOM0] = bytes.slice(n * 20, n * 24)
	run[Mesh.ARRAY_INDEX] = bytes.slice(n * 24).to_int32_array()
	var hit := Vector2(meta.fall.hit[0], meta.fall.hit[1])
	_show(_mesh(run, material("run", {"plunge": hit})))
	# free fall: outward at the pace the river left the edge, downward by gravity alone
	var top := _v3(meta.fall.lip)
	var pool_y: float = meta.fall.pool
	for layer in 3:
		var sv := PackedVector3Array()
		var su := PackedVector2Array()
		var si := PackedInt32Array()
		var total := sqrt(2.0 * (top.y - pool_y) / 9.8)
		for i in 41:
			var t := total * i / 40.0
			var wide := 3.0 - 0.7 * smoothstep(0.0, 1.0, t) + maxf(t - 0.7, 0.0) * (0.55 + 0.35 * layer)
			var x := top.x + 0.3 - (float(meta.fall.pace) + 0.3 * (layer - 1)) * t
			for k in 9:
				var u := k / 8.0
				var bulge := (1.0 - pow(u * 2.0 - 1.0, 2.0)) * minf(t, 1.0) * (0.5 + t * 0.3)
				sv.append(Vector3(x - bulge, top.y - 4.9 * t * t, top.z + (u - 0.5) * 2.0 * wide + 0.12 * t))
				su.append(Vector2(u, t))
				if i < 40 and k < 8:
					var a := i * 9 + k
					si.append_array([a, a + 1, a + 9, a + 1, a + 10, a + 9])
		var fa := []
		fa.resize(Mesh.ARRAY_MAX)
		fa[Mesh.ARRAY_VERTEX] = sv
		fa[Mesh.ARRAY_TEX_UV] = su
		fa[Mesh.ARRAY_INDEX] = si
		_show(_mesh(fa, material("fall", {"layer": float(layer)})))


func _many(mesh: Mesh, data: PackedFloat32Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = data.size() / 16
	mm.buffer = data
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


func _plants() -> void:
	var mat := material("plant")
	var info: Dictionary = meta.plants
	for kind: String in info:
		if kind.ends_with("_far") or kind.ends_with("_dot"):
			continue
		var p: Dictionary = info[kind]
		var shapes: Array[ArrayMesh] = []
		for form: String in ["", "_far", "_dot"]:
			if info.has(kind + form):
				var q: Dictionary = info[kind + form]
				shapes.append(_mesh(_arrays(_bytes(DIR + "plant_%s.bin" % (kind + form)), 0, q.verts, q.tris), mat, "plant_" + kind + form))
		var ends: Array = REACH[kind]
		var data := _bytes(DIR + "set_%s.bin" % kind).to_float32_array()
		var at := 0
		for count: float in p.cells:
			var part := data.slice(at, at + int(count) * 16)
			at += int(count) * 16
			for i in shapes.size():
				var n := _many(shapes[i], part)
				n.set_meta("begin", ends[i - 1] if i > 0 else 0.0)
				n.set_meta("reach", ends[i] if i < ends.size() else 0.0)
				n.set_meta("kind", kind + ["", "_far", "_dot"][i])
				detail_nodes.append(n)
	set_reach(1.0)


## Trunks, logs and the hearts of thickets stand in your way.
func _trunks() -> void:
	var a := _bytes(DIR + "solids.bin").to_float32_array()
	var body := StaticBody3D.new()
	add_child(body)
	for i in range(0, a.size(), 5):
		var shape := CylinderShape3D.new()
		shape.radius = a[i + 3]
		shape.height = a[i + 4] + 0.6
		var owner_id := body.create_shape_owner(body)
		body.shape_owner_set_transform(owner_id, Transform3D(Basis(), Vector3(a[i], a[i + 1] + a[i + 4] * 0.5 - 0.3, a[i + 2])))
		body.shape_owner_add_shape(owner_id, shape)
	_growth = _bytes(DIR + "growth.bin").to_float32_array()


## 0 on a trail, 1 where you have to push through leaves.
func growth(p: Vector3) -> float:
	var at := _cell(p)
	return _growth[at] if at >= 0 and absf(_growth[at + 1] - p.y) < 4.0 else 0.0


## 0 under open sky, 1 under a closed canopy.
func canopy(p: Vector3) -> float:
	var at := _cell(p)
	return _growth[at + 2] * smoothstep(12.0, 7.0, absf(_growth[at + 1] - p.y)) if at >= 0 else 0.0


func _cell(p: Vector3) -> int:
	var b: Array = meta.box
	var i := int(roundf(p.x - b[0]))
	var k := int(roundf(p.z - b[1]))
	return (i * int(b[3]) + k) * 3 if i >= 0 and k >= 0 and i < int(b[2]) and k < int(b[3]) and not _growth.is_empty() else -1


## How far fine plants are drawn, as a share of the full distance.
func set_reach(k: float) -> void:
	for n in detail_nodes:
		# the cell you stand in always shows its finest shapes
		var begin: float = n.get_meta("begin")
		var reach: float = n.get_meta("reach")
		n.visibility_range_begin = maxf(begin * k, 24.0) if begin > 0.0 else 0.0
		n.visibility_range_end = maxf(reach * k, 24.0) if reach > 0.0 else 0.0


func _living() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# gulls
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0, 0, .16), Vector3(0, 0, -.10), Vector3(.48, 0, .14), Vector3(.48, 0, -.03), Vector3(1.0, 0, -.12),
		Vector3(-.48, 0, .14), Vector3(-.48, 0, -.03), Vector3(-1.0, 0, -.12),
		Vector3(0, .05, .42), Vector3(.07, 0, 0), Vector3(-.07, 0, 0), Vector3(0, 0, -.42), Vector3(0, -.08, .1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 2, 3, 1, 2, 4, 3, 0, 1, 5, 5, 1, 6, 5, 6, 7, 8, 9, 10, 9, 11, 10, 8, 12, 9, 8, 10, 12, 12, 11, 9, 12, 10, 11])
	var gull := _mesh(a, material("bird"))
	for spot: Vector3 in [Vector3(-70, 42, 10), Vector3(-105, 78, -40), Vector3(10, 62, -30), Vector3(-130, 92, -130)]:
		var d := PackedFloat32Array()
		for i in 13:
			d.append_array([1, 0, 0, spot.x, 0, 1, 0, spot.y, 0, 0, 1, spot.z, rng.randf(), rng.randf(), rng.randf(), rng.randf()])
		_many(gull, d).custom_aabb = AABB(Vector3(-220, 0, -220), Vector3(440, 200, 440))
	# spray at the foot of the fall
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = material("mist")
	var m := PackedFloat32Array()
	for i in 30:
		m.append_array([1, 0, 0, meta.fall.hit[0] + 2.0 + rng.randf_range(-3, 2), 0, 1, 0, 2.0, 0, 0, 1, meta.fall.hit[1] + rng.randf_range(-3, 3), rng.randf(), rng.randf(), rng.randf(), 1])
	var spray := _many(card, m)
	spray.custom_aabb = AABB(Vector3(10, -5, -70), Vector3(60, 60, 64))
	(card.material as ShaderMaterial).render_priority = 2
	var bow := QuadMesh.new()
	bow.size = Vector2.ONE
	bow.material = material("rainbow")
	(bow.material as ShaderMaterial).render_priority = 3
	_show(bow).custom_aabb = AABB(Vector3(-60, -30, -110), Vector3(200, 140, 150))


## What closes the ways up, until you find out how to open them.
func _gates() -> void:
	for n: String in ["jam", "vines"]:
		var info: Dictionary = meta.gates[n]
		var g := Gate.new()
		g.kind = n
		g.coast = self
		add_child(g)
		g.build(info, _mesh(_arrays(_bytes(DIR + "gate_%s.bin" % n), 0, info.verts, info.tris), material("gate", {"sky": info.sky, "warm": info.warm, "at": _v3(info.at), "vines": n == "vines"}), "gate_" + n))
		gates[n] = g


func follow(eye: Vector3) -> void:
	sky.position = Vector3(eye.x, 0, eye.z)
	sea.position = sky.position  # the shader does this too; here it only tells the engine what is in view


## 0 in the open, towards 1 in the dark parts of the path.
func gloom(p: Vector3) -> float:
	var best := 1e9
	var g := 0.0
	for i in meta.route.size() - 1:
		var a := _v3(meta.route[i])
		var b := _v3(meta.route[i + 1])
		var q := Geometry3D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < best:
			best = d
			var open := lerpf(meta.routeOpen[i], meta.routeOpen[i + 1], a.distance_to(q) / a.distance_to(b))
			g = smoothstep(0.42, 0.10, open) * smoothstep(7.0, 3.5, d)
	return g
