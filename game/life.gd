class_name Life extends Node3D
## What you find, what you carry, what your hands can do with it, and how thirsty you are.

signal changed

const START := Vector3(2, 9, 50)
const START_YAW := 40.0
const REACH := 3.0
const RIG := 0.30 ## how far from your eyes held things float: closer than any wall can come
const DRY := 100.0 / (13.0 * 60.0) ## thirst per second: a full drink lasts about thirteen minutes
## What lies where: thing, x, z, look for ground below this height, turn
const FINDS := [
	# driftwood on the last high-tide line, then a branch dropped by the dead tree
	["wood", -9.5, 42, 9, 0.4], ["wood", 1.8, 34, 9, 2.1], ["wood", 5.6, 30, 9, 1.2], ["wood", 11, 26, 9, 0.2], ["wood", 15.4, 18, 9, 2.6], ["wood", 38.4, 23, 9, 1.0],
	# tussocks where it is dry and sunny: the dune, the cliff foot, the upper valley, the meadow
	["drygrass", 24, 50, 9, 0.0], ["drygrass", 27, 47, 9, 1.0], ["drygrass", 21, 47.6, 9, 2.0], ["drygrass", 36, 13, 9, 3.0], ["drygrass", 150, 2, 60, 4.0], ["drygrass", 12, -134, 100, 5.0],
	# round stones where the stream has rolled them
	["stone", 21, -28.4, 9, 0.0], ["stone", 17.5, -30.6, 9, 1.0], ["stone", 13, -24.6, 9, 2.0], ["stone", 24, -34.2, 9, 3.0], ["stone", 9.5, -27.4, 9, 4.0], ["stone", 28, -31.8, 9, 5.0], ["stone", 6, -23.6, 9, 0.7],
	# last year's stalks among the reeds round the pool
	["fibre", 25, -37, 9, 0.0], ["fibre", 22.4, -35.2, 9, 1.0], ["fibre", 26.6, -39.6, 9, 2.0], ["fibre", 30.5, -31, 9, 3.0], ["fibre", 19, -34, 9, 4.0], ["fibre", 23.8, -38.4, 9, 5.5],
	# flint fallen from the white seam at the foot of the cave cliff
	["flint", 39, 17.6, 9, 0.0], ["flint", 42, 25.4, 9, 1.0], ["flint", 47, 27.5, 9, 2.0], ["flint", 42, 41.6, 9, 4.0], ["flint", 50, 41.4, 9, 3.0], ["flint", 40.8, 15.6, 9, 5.0],
	# heavy gold stones wash out of the same rock, and lie at the edge of the cave pool
	["pyrite", 45.6, 42.4, 9, 0.0], ["pyrite", 70, 28, 9, 2.0], ["pyrite", 73, 41.5, 9, 1.0],
	# a scrape in the open meadow, where a big bird can see all round
	["egg", 2.95, -132.15, 100, 0.0], ["egg", 3.21, -131.97, 100, 2.0], ["egg", 2.89, -131.85, 100, 4.0],
]
## Larger on the ground than in the hand, so a phone can show them.
const GROWN := {"stone": 1.6, "flint": 1.7, "pyrite": 1.6, "flake": 1.6, "wood": 1.35, "torch": 1.35, "string": 1.5, "fibre": 1.4}
const NEST := Vector3(3.0, 100, -132.0)

var coast: Coast
var walker: Walker
var hud: Hud
var words: Dictionary
var js: JavaScriptObject
var bag: Array[String] = []
var arms := "" ## one thing too many, carried in both arms
var water := 46.0
var left := -1 ## what each hand holds: a place in the bag, or bag.size() for the thing in your arms
var right := -1
var mode := "walk" ## walk, bag, work, moment, drink, fall
var target := {}
var line := "" ## what your hands or eyes just told you
var moment := {}
var clock := 0.0 ## since the mode began
var sparks: Array[Dictionary] = []
var found := {}
var active := false
var _lying: Array[Dictionary] = []
var _taken := {}
var _meshes := {}
var _shade: ArrayMesh
var _rig := Node3D.new()
var _shown := {}
var _veil: MeshInstance3D
var _veil_mat: ShaderMaterial
var _dark := 0.0
var _burst := 0.0
var _combo := {}
var _result := ""
var _drank := 0
var _empty_for := 0.0
var _quiet := 0.0
var _thought := {}
var _told := {}
var _sounds := {}
var _next_save := 0.0
var _drift: Array[Dictionary] = []
var _step := 0
var _wet := 0 ## 1 beside sweet water, 2 beside the sea
var _nest: MeshInstance3D


func _init() -> void:
	words = JSON.parse_string(FileAccess.get_file_as_string("res://words.json"))


func build() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Coast.DIR + "things.json"))
	var bytes := coast._bytes(Coast.DIR + "things.bin")
	for n: String in info:
		_meshes[n] = {"size": info[n].size}
		for k: String in ["held", "lying"]:
			_meshes[n][k] = coast._mesh(coast._arrays(bytes, info[n][k].off, info[n][k].verts, info[n][k].tris), null)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/shade.gdshader")
	_shade = coast._mesh(a, m)
	walker.eye.add_child(_rig)
	_veil = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = load("res://shaders/veil.gdshader")
	_veil_mat.render_priority = 20
	q.material = _veil_mat
	_veil.mesh = q
	_veil.position.z = -0.52
	_veil.visible = false
	_rig.add_child(_veil)
	for n: String in ["pick", "knock", "crack", "scrape", "twist", "drink", "splash", "find"]:
		var s := AudioStreamPlayer.new()
		s.stream = load("res://world/do_%s.ogg" % n)
		s.volume_db = -5.0
		add_child(s)
		_sounds[n] = s


## Lays everything out. Needs the ground, so it waits for the physics to be ready.
func scatter() -> void:
	for d in _lying:
		_drop_model(d.node)
	_lying.clear()
	if _nest:
		_drop_model(_nest)
	var spot := _ground(NEST)
	_nest = _model("nest", "lying", 1.0)
	_nest.transform = Transform3D(_lean(spot.normal, 0.3), spot.position)
	add_child(_nest)
	for i in FINDS.size():
		if _taken.has(i):
			continue
		var f: Array = FINDS[i]
		var at := _ground(Vector3(f[1], f[3], f[2]))
		if at.is_empty():
			continue
		if f[0] == "egg":
			at.position = Vector3(f[1], spot.position.y + 0.045, f[2])
		_lay(f[0], at.position, at.normal, f[4], i)


func _ground(p: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 160.0, 0xFFFFFFFF, [walker.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _lean(up: Vector3, turn: float) -> Basis:
	var side := up.cross(Vector3(0.3, 0, 1)).normalized()
	return Basis(side, up, side.cross(up)) * Basis(Vector3.UP, turn)


func _model(what: String, kind: String, sky: float) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = _meshes[what][kind]
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.material_override = coast.material("thing", {"open": sky, "held": 1.0 if kind == "held" else 0.0})
	return n


func _drop_model(n: MeshInstance3D) -> void:
	coast.materials.erase(n.material_override)
	n.queue_free()


func _lay(what: String, p: Vector3, up: Vector3, turn: float, source := -1) -> Dictionary:
	var def: Dictionary = words.things[what]
	var shape: String = def.stands if source >= 0 and def.has("stands") else what
	var inside := smoothstep(26.0, 12.0, Vector2(p.x - 66, p.z - 36).length()) if p.y < 18.0 else 0.0
	var n := _model(shape, "lying", 1.0 - 0.75 * inside)
	var standing := shape != what
	var low: float = 0.03 if standing else -(_meshes[shape].size[1] as float)
	var grown: float = 1.0 if standing else GROWN.get(what, 1.0)
	low *= grown
	var b := _lean(Vector3.UP if standing else up, turn)
	if what in ["egg", "flask", "fullflask", "netflask", "fullnetflask"]:
		b = b * Basis(Vector3.RIGHT, 1.25)
		low = 0.058
	n.transform = Transform3D(b.scaled(Vector3.ONE * grown), p + up * low * 0.8)
	n.visibility_range_end = 90.0
	add_child(n)
	var patch := MeshInstance3D.new()
	patch.mesh = _shade
	var s: Array = _meshes[shape].size
	var wide := Vector2(s[3] - s[0], s[5] - s[2]) * (0.42 if standing else 0.72 * grown)
	patch.transform = Transform3D(b.orthonormalized() * Basis.from_scale(Vector3(wide.x, 1, wide.y)), Vector3(0, 0, 0)) if not low == 0.058 else Transform3D(_lean(up, 0) * Basis.from_scale(Vector3.ONE * 0.11), Vector3.ZERO)
	patch.top_level = true
	patch.visibility_range_end = 40.0
	n.add_child(patch)
	patch.global_position = p + up * 0.025
	var d := {"what": what, "node": n, "pos": p, "mid": p + Vector3.UP * (0.6 if standing else 0.08), "source": source, "seen": false}
	_lying.append(d)
	return d


## ---- what you carry

func size_of(what: String) -> int:
	return int(words.things[what].size)


func used() -> int:
	var n := 0
	for w in bag:
		n += size_of(w)
	return n


func room() -> int:
	return int(words.bag)


func held(slot: int) -> String:
	return "" if slot < 0 else arms if slot >= bag.size() else bag[slot]


func _give(what: String) -> void:
	if used() + size_of(what) <= room():
		bag.append(what)
	elif arms == "":
		arms = what
	else:
		_lay_here(what)


func _take_away(what: String) -> void:
	if bag.has(what):
		bag.erase(what)
	elif arms == what:
		arms = ""


func _lay_here(what: String) -> void:
	var ahead := Vector3(-sin(walker.yaw), 0, -cos(walker.yaw))
	var from := walker.position + ahead * randf_range(0.8, 1.1) + ahead.cross(Vector3.UP) * randf_range(-0.35, 0.35)
	var at := _ground(from + Vector3.UP * 1.4)
	if at.is_empty() or absf(at.position.y - walker.position.y) > 3.0:
		at = {"position": walker.position, "normal": Vector3.UP}
	var wet: bool = at.position.y < -0.05
	var d := _lay(what, at.position, at.normal, randf() * TAU)
	if wet:
		play("splash")
		if words.things[what].get("floats", false):
			d.node.position.y = 0.02
			d.pos.y = 0.0
			_drift.append(d)


func _remove(d: Dictionary) -> void:
	_lying.erase(d)
	_drift.erase(d)
	_drop_model(d.node)
	if d.source >= 0:
		_taken[d.source] = true


## ---- what you can do right now

func fresh() -> bool:
	var p := walker.position
	if Vector2(p.x - 38, p.z + 38).length() < 11.5 and p.y < 5.0:
		return true
	if absf(p.z + 38) < 7.0 and p.x > 43 and p.x < 58 and p.y > 4.0 and p.y < 60.0:
		return true  # beside and behind the falling water
	for l: Array in [coast.meta.stream, coast.meta.river]:
		for q: Array in l:
			if q[1] > 0.25 and Vector2(p.x - q[0], p.z - q[2]).length() < 3.1 and absf(p.y - q[1]) < 3.0:
				return true
	return false


func salt() -> bool:
	return walker.position.y < 0.35 and coast.bed_height(walker.position) < 0.35 and not fresh()


func actions() -> Array:
	if mode != "walk" or not active:
		return []
	if arms != "":
		return [["Put down", put_down_arms]]
	var a := []
	if not target.is_empty():
		a.append(["Pick up", pick_up])
	elif _wet == 1:
		a.append(["Drink", drink])
		if _vessel() != "":
			a.append(["Fill", fill])
	elif _wet == 2:
		a.append(["Taste", taste])
	return a


func _vessel() -> String:
	for w in bag:
		if words.things[w].has("fills"):
			return w
	return ""


func pick_up(d := target) -> void:
	if d.is_empty() or arms != "":
		return
	var what: String = d.what
	_remove(d)
	target = {}
	play("pick")
	var fits := used() + size_of(what) <= room()
	_give(what)
	if not _told.has(what):
		_told[what] = true
		hud.say("%s. %s" % [words.things[what].name, words.things[what].look], 6.0)
	elif not fits:
		pass
	else:
		hud.say(words.things[what].name, 1.6)
	if not fits:
		hud.say(words.says.full, 4.0)
	keep()


func put_down_arms() -> void:
	var w := arms
	arms = ""
	_lay_here(w)
	play("pick")
	keep()


func drink() -> void:
	if water > 96.0:
		hud.say(words.says.enough)
		return
	_go("drink")
	play("drink")


func fill() -> void:
	var w := _vessel()
	bag[bag.find(w)] = words.things[w].fills
	play("splash")
	hud.say(words.says.fill)
	keep()


func taste() -> void:
	water = maxf(water - 5.0, 1.0)
	play("splash")
	hud.say(words.says.salt)


func _drink_up(amount: float) -> void:
	water = minf(water + amount, 100.0)
	_empty_for = 0.0
	_drank += 1
	_quiet = 0.0
	if _drank <= 3:
		hud.say(words.says.drink)


## ---- your hands

func open_bag() -> void:
	if mode != "walk" or not active:
		return
	walker.push = Vector2.ZERO
	left = -1
	right = -1
	line = "" if bag.size() + int(arms != "") > 0 else "Your hands are empty."
	if arms != "":
		left = bag.size()
		line = words.things[arms].look
	_go("bag")


func close_bag() -> void:
	_go("walk")


func choose(slot: int) -> void:
	if slot == left:
		left = right
		right = -1
	elif slot == right:
		right = -1
	elif left < 0:
		left = slot
	else:
		right = slot
	line = words.things[held(left)].look if left >= 0 and right < 0 else ""
	play("pick")


func put_back(slot: int) -> void:
	choose(slot)


func lay_down() -> void:
	var w := held(left)
	if left >= bag.size():
		arms = ""
	else:
		bag.remove_at(left)
	left = -1
	line = ""
	_lay_here(w)
	play("pick")
	keep()


func sip() -> void:
	var w := held(left)
	var e: String = words.things[w].empties
	if left >= bag.size():
		arms = e
	else:
		bag[left] = e
	play("drink")
	_drink_up(60.0)
	line = words.says.empty
	keep()


func together() -> void:
	var a := held(left)
	var b := held(right)
	_combo = {}
	for list: Array in [words.combos, words.nears]:
		for c: Dictionary in list:
			if (c.a == a and c.b == b) or (c.a == b and c.b == a):
				_combo = c
				break
		if not _combo.is_empty():
			break
	line = ""
	_go("work")
	play(_combo.get("sound", "knock" if a in ["stone", "flint", "pyrite", "egg", "wood"] or b in ["stone", "flint", "pyrite", "egg", "wood"] else "twist"))


func _worked() -> void:
	line = _combo.get("line", words.says.nofit)
	if _combo.get("notice", "") == "spark":
		found["spark"] = true
	if not _combo.has("to"):
		_go("bag")
		return
	for w: String in [held(left), held(right)]:
		if _combo.get("both", false) or not words.things[w].get("keep", false):
			_take_away(w)
	left = -1
	right = -1
	_result = _combo.to
	_give(_result)
	_told[_result] = true
	if _combo.has("drink"):
		_drink_up(_combo.drink)
	_quiet = 0.0
	var first: bool = not found.has(_result)
	found[_result] = true
	if first and _combo.has("moment"):
		moment = words.moments[_combo.moment]
		_go("moment")
		play("find")
	else:
		left = bag.rfind(_result) if bag.has(_result) else bag.size()
		_go("bag")
	keep()


func end_moment() -> void:
	if clock < 1.4:
		return
	left = bag.rfind(_result) if bag.has(_result) else bag.size()
	line = words.things[_result].look
	_go("bag")


func _go(m: String) -> void:
	mode = m
	clock = 0.0
	walker.active = active and m in ["walk"]
	if m != "walk":
		walker.push = Vector2.ZERO
	changed.emit()


func play(n: String) -> void:
	if _sounds.has(n) and OS.has_feature("web"):
		_sounds[n].pitch_scale = randf_range(0.95, 1.05) if n != "find" else 1.0
		_sounds[n].play()


## ---- time

func _process(dt: float) -> void:
	if _meshes.is_empty():
		return
	clock += dt
	if active:
		match mode:
			"walk": _living(dt)
			"work":
				if clock > 0.55 and _combo.get("notice", "") == "spark" and clock - dt <= 0.55:
					_spark()
				if clock > 1.05:
					_worked()
			"drink":
				walker.dip = smoothstep(0.0, 0.45, clock) * smoothstep(1.75, 1.3, clock)
				if clock > 1.75:
					walker.dip = 0.0
					_drink_up(36.0)
					_go("walk")
					keep()
			"fall":
				walker.dip = minf(clock / 1.6, 1.0) * 1.35
				if clock > 3.2:
					_wake_again()
	for d: Dictionary in _drift.duplicate():
		d.pos += Vector3(-0.55, 0, 0.12) * dt
		d.node.position += Vector3(-0.55, 0, 0.12) * dt
		d.node.position.y = 0.02 + 0.05 * sin(clock * 1.7 + d.pos.x)
		d.mid = d.pos
		if d.pos.distance_to(walker.position) > 28.0:
			_remove(d)
			hud.say(words.says.swept)
	for s: Dictionary in sparks.duplicate():
		s.t += dt
		s.v.y += 620.0 * dt
		s.p += s.v * dt
		if s.t > s.life:
			sparks.erase(s)
	_draw_hands(dt)


func _living(dt: float) -> void:
	var pace := Vector2(walker.velocity.x, walker.velocity.z).length()
	water = maxf(water - DRY * dt * (1.0 + 0.4 * smoothstep(4.0, 8.0, pace)), 0.0)
	for step: Array in [["thirst", 38.0], ["parched", 20.0], ["failing", 7.0]]:
		if water < step[1] and not _told.has(step[0]):
			_told[step[0]] = true
			hud.say(words.says[step[0]], 5.0)
		elif water > step[1] + 15.0:
			_told.erase(step[0])
	walker.pace = (1.0 if arms == "" else 0.6) * lerpf(0.55, 1.0, smoothstep(0.0, 12.0, water))
	if water <= 0.0:
		_empty_for += dt
		if _empty_for > 60.0:
			hud.say(words.says.collapse, 4.0)
			_go("fall")
			return
	_look_for()
	_think(dt)
	_next_save -= dt
	if _next_save < 0.0:
		_next_save = 8.0
		keep()


func _look_for() -> void:
	var eye := walker.eye.global_position
	var ahead := -walker.eye.global_basis.z
	var best := 0.62
	target = {}
	for d in _lying:
		var v: Vector3 = d.mid - eye
		var far := v.length()
		if far > REACH + 0.6 or Vector2(v.x, v.z).length() > REACH or arms != "":
			continue
		var score := v.normalized().dot(ahead) - far * 0.03
		if score > best:
			best = score
			target = d
	_step = (_step + 1) % 6
	if _step == 0:
		_wet = 1 if fresh() else 2 if salt() else 0


## Something half-remembered, only when you have been stuck for a while.
func _think(dt: float) -> void:
	_quiet += dt
	if _quiet < 150.0:
		return
	_quiet = 75.0
	var id := "water" if _drank == 0 else "edge" if not found.has("flake") else "carry" if not found.has("flask") else ""
	for t: Dictionary in words.thoughts:
		var n := int(_thought.get(t.id, 0))
		if t.id == id and n < t.lines.size():
			_thought[t.id] = n + 1
			hud.say(t.lines[n], 5.0)


func _wake_again() -> void:
	for w in bag:
		_lay_here(w)
	if arms != "":
		_lay_here(arms)
	bag.clear()
	arms = ""
	water = 45.0
	_empty_for = 0.0
	walker.dip = 0.0
	walker.place(_ground(START).position + Vector3.UP * 0.05, START_YAW, 4.0)
	_go("walk")
	hud.say(words.says.woke, 6.0)
	keep()


func _spark() -> void:
	for i in 42:
		var q := randf_range(-PI, 0.35)
		sparks.append({"p": hud.middle(), "v": Vector2(cos(q), sin(q)) * randf_range(90, 520), "t": 0.0, "life": randf_range(0.25, 0.9)})


## ---- things floating before your eyes

func _draw_hands(dt: float) -> void:
	var want := {}
	var t := Time.get_ticks_msec() * 0.001
	if mode in ["bag", "work"]:
		var cells := hud.cells()
		for i in cells.size():
			if i != left and i != right:
				want["b%d" % i] = [held(i), cells[i].get_center(), (cells[i].size.x if held(i) in ["wood", "torch"] else minf(cells[i].size.x, cells[i].size.y)) * 0.72, 0.55 + 0.12 * sin(t * 0.7 + i), "lying"]
		var knock := 0.0
		if mode == "work":
			knock = pow(maxf(sin(clock * 11.5 - 0.6), 0.0), 3.0) * smoothstep(0.0, 0.1, clock) * 0.35 + smoothstep(0.0, 0.25, clock) * 0.55
		for pair: Array in [[left, 0], [right, 1]]:
			if pair[0] >= 0:
				var r: Rect2 = hud.hand(pair[1])
				want["h%d" % pair[1]] = [held(pair[0]), r.get_center().lerp(hud.middle(), knock * 0.86), r.size.x * 0.86, t * 0.45 + pair[1] * 1.7, "held"]
	elif mode == "moment":
		want["m"] = [_result, hud.middle(), hud.hand(0).size.x * 1.35 * smoothstep(0.0, 0.7, clock), t * 0.5, "held"]
	elif arms != "" and mode == "walk" and active:
		want["a"] = [arms, Vector2(hud.size.x * 0.5, hud.size.y * 0.66 + 5.0 * sin(walker._bob)), minf(hud.size.y * 0.32, 190.0), 0.5, "held"]
	for k: String in _shown.keys():
		if not want.has(k) or _shown[k].what + _shown[k].kind != want[k][0] + want[k][4]:
			_drop_model(_shown[k].node)
			_shown.erase(k)
	var tall := 2.0 * RIG * tan(deg_to_rad(walker.eye.fov) * 0.5) / maxf(hud.size.y, 1.0)
	for k: String in want:
		var w: Array = want[k]
		if not _shown.has(k):
			var n := _model(w[0], w[4], 0.8)
			n.material_override.set_shader_parameter("held", 1.0)
			_rig.add_child(n)
			_shown[k] = {"node": n, "what": w[0], "kind": w[4], "at": w[1], "size": 1.0}
		var s: Dictionary = _shown[k]
		var ease := 1.0 - exp(-14.0 * dt)
		s.at = (s.at as Vector2).lerp(w[1], ease if mode != "work" else 1.0)
		s.size = lerpf(s.size, w[2], ease)
		var ray := walker.eye.project_local_ray_normal(s.at)
		var box: Array = _meshes[w[0]].size
		var long := Vector3(box[3] - box[0], box[4] - box[1], box[5] - box[2])
		var mid := Vector3(box[3] + box[0], box[4] + box[1], box[5] + box[2]) * 0.5
		var scale_by: float = s.size * tall / maxf(long.x, maxf(long.y, long.z))
		var b := Basis(Vector3.RIGHT, words.things[w[0]].tilt) * Basis(Vector3.UP, w[3])
		if w[0] in ["wood", "torch"]:
			b = Basis(Vector3.BACK, 0.45) * Basis(Vector3.RIGHT, w[3])
		elif w[0] == "fibre":
			b = Basis(Vector3.BACK, 0.4) * b
		s.node.transform = Transform3D(b.scaled(Vector3.ONE * scale_by), ray * (RIG / -ray.z) - b * mid * scale_by)
	var calm := mode in ["bag", "work", "moment"]
	_dark = move_toward(_dark, 1.0 if calm or (mode == "fall" and clock > 1.0) else 0.0, dt * 4.0)
	_burst = move_toward(_burst, 1.0 if mode == "moment" else 0.0, dt * 1.6)
	_veil.visible = _dark > 0.01 or _burst > 0.01
	if _veil.visible:
		var high := 2.0 * 0.52 * tan(deg_to_rad(walker.eye.fov) * 0.5) * 1.02
		(_veil.mesh as QuadMesh).size = Vector2(high * hud.size.x / hud.size.y, high)
		_veil_mat.set_shader_parameter("dark", _dark)
		_veil_mat.set_shader_parameter("burst", _burst)
		_veil_mat.set_shader_parameter("middle", Vector2((hud.middle().x / hud.size.x - 0.5) * 2.0 * hud.size.x / hud.size.y, (hud.middle().y / hud.size.y - 0.5) * 2.0))


## Things worth a glance: where they are on screen and how brightly they wink.
func winks() -> Array:
	var out := []
	if mode != "walk" or not active:
		return out
	var eye := walker.eye.global_position
	var t := Time.get_ticks_msec() * 0.001
	var i := 0
	for d in _lying:
		i += 1
		var far: float = eye.distance_to(d.mid)
		if far > 11.0 or walker.eye.is_position_behind(d.mid):
			continue
		if (i + _step) % 6 == 0:
			var ray := PhysicsRayQueryParameters3D.create(eye, d.mid + Vector3.UP * 0.1, 0xFFFFFFFF, [walker.get_rid()])
			d.seen = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		var beat := pow(maxf(sin(t * 1.15 + i * 2.4), 0.0), 26.0)
		if d.seen and beat > 0.02:
			out.append([walker.eye.unproject_position(d.mid), beat * smoothstep(11.0, 6.0, far), clampf(60.0 / far, 4.0, 15.0)])
	return out


## A tap on the thing itself works too.
func tap(p: Vector2) -> bool:
	if mode != "walk" or arms != "":
		return false
	for d in _lying:
		if d.mid.distance_to(walker.eye.global_position) < REACH + 0.9 and not walker.eye.is_position_behind(d.mid) and walker.eye.unproject_position(d.mid).distance_to(p) < 58.0:
			pick_up(d)
			return true
	return false


## ---- remembering

func keep() -> void:
	if not js or not active:
		return
	var dropped := []
	for d in _lying:
		if d.source < 0 and not _drift.has(d):
			dropped.append([d.what, d.pos.x, d.pos.y, d.pos.z])
	var p := walker.position
	js.keep(JSON.stringify({"v": 1, "at": [p.x, p.y, p.z, rad_to_deg(walker.yaw), rad_to_deg(walker.pitch)], "bag": bag, "arms": arms, "water": water,
		"taken": _taken.keys(), "dropped": dropped, "found": found.keys(), "told": _told.keys(), "thought": _thought, "drank": _drank}))


## Puts back what was kept. Returns false when there is nothing to go back to.
func recall() -> bool:
	var text := str(js.kept()) if js else ""
	var s: Variant = JSON.parse_string(text) if text.begins_with("{") else null
	if not s is Dictionary or s.get("v", 0) != 1:
		return false
	for w: String in s.bag:
		if words.things.has(w):
			bag.append(w)
	arms = s.arms if words.things.has(s.arms) else ""
	water = clampf(s.water, 5.0, 100.0)
	for i: float in s.taken:
		_taken[int(i)] = true
	for k: String in s.found:
		found[k] = true
	for k: String in s.told:
		_told[k] = true
	_thought = s.thought
	_drank = int(s.drank)
	scatter()
	for d: Array in s.dropped:
		if words.things.has(d[0]):
			var at := _ground(Vector3(d[1], d[2] + 0.5, d[3]))
			_lay(d[0], Vector3(d[1], d[2], d[3]), at.get("normal", Vector3.UP), d[1] * 7.0)
	walker.place(Vector3(s.at[0], s.at[1] + 0.05, s.at[2]), s.at[3], s.at[4])
	return true


func begin(fresh_start: bool) -> void:
	active = true
	walker.still = true
	_go("walk")
	if fresh_start:
		hud.say(words.says.wake, 6.0)
	keep()


func start_over() -> void:
	if js:
		js.forget()
	bag.clear()
	arms = ""
	water = 46.0
	found.clear()
	_told.clear()
	_thought.clear()
	_taken.clear()
	_drift.clear()
	_drank = 0
	_quiet = 0.0
	scatter()
	walker.place(_ground(START).position + Vector3.UP * 0.05, START_YAW, 4.0)
	begin(true)
