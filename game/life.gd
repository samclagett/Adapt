class_name Life extends Node3D
## What you find, what you carry, what your hands can do with it, and how thirsty you are.

signal changed

const START := Vector3(0, 9, 50)
const START_YAW := 40.0
const REACH := 3.0
const TRAY := 4 ## as many things as two hands and a lap can manage
const RIG := 0.30 ## how far from your eyes held things float: closer than any wall can come
const DRY := 100.0 / (13.0 * 60.0) ## thirst per second: a full drink lasts about thirteen minutes
## What lies where: thing, x, z, look for ground below this height, turn
const FINDS := [
	# driftwood on the last high-tide line, then a branch dropped by the dead tree
	["wood", -12.5, 41, 9, 0.4], ["wood", -3.8, 33, 9, 2.1], ["wood", -7.6, 24, 9, 1.2], ["wood", 1, 14, 9, 0.2], ["wood", 15.4, 18, 9, 2.6], ["wood", 38.4, 23, 9, 1.0],
	# tussocks where it is dry and sunny: the dune, the cliff foot, the upper valley, the meadow
	["drygrass", 24, 50, 9, 0.0], ["drygrass", 27, 47, 9, 1.0], ["drygrass", 21, 47.6, 9, 2.0], ["drygrass", 36, 13, 9, 3.0], ["drygrass", 150, 2, 60, 4.0], ["drygrass", 12, -134, 100, 5.0],
	# round stones where the stream has rolled them
	["stone", 21, -28.4, 9, 0.0], ["stone", 17.5, -30.6, 9, 1.0], ["stone", 13, -24.6, 9, 2.0], ["stone", 24, -34.2, 9, 3.0], ["stone", 9.5, -27.4, 9, 4.0], ["stone", 28, -31.8, 9, 5.0], ["stone", 6, -23.6, 9, 0.7],
	# last year's stalks among the reeds round the pool
	["fibre", 25.4, -39.0, 9, 0.0], ["fibre", 21.6, -33.0, 9, 1.0], ["fibre", 26.6, -39.6, 9, 2.0], ["fibre", 30.5, -31, 9, 3.0], ["fibre", 17.2, -35.0, 9, 4.0], ["fibre", 23.8, -38.4, 9, 5.5],
	# flint fallen from the white seam at the foot of the cave cliff
	["flint", 39, 17.6, 9, 0.0], ["flint", 42, 25.4, 9, 1.0], ["flint", 47, 27.5, 9, 2.0], ["flint", 42, 41.6, 9, 4.0], ["flint", 50, 41.4, 9, 3.0], ["flint", 40.8, 15.6, 9, 5.0],
	# heavy gold stones weather out of the black shale at the back of the bone cove
	["pyrite", 26.4, 80.6, 14, 0.0], ["pyrite", 23.6, 86.6, 14, 2.0], ["pyrite", 18.6, 90.6, 14, 1.0],
	# a scrape in the open meadow, where a big bird can see all round
	["egg", 2.95, -132.15, 100, 0.0], ["egg", 3.21, -131.97, 100, 2.0], ["egg", 2.89, -131.85, 100, 4.0],
	# added with the cove: drift on its own tide line, dune grass, and more stalks by the stream
	["wood", -13, 95, 9, 0.8], ["wood", 6.4, 74, 9, 2.0], ["drygrass", -8, 93, 9, 1.0], ["drygrass", 13, 87.6, 9, 2.0], ["fibre", 22.2, -39.0, 9, 2.5], ["fibre", 14.8, -34.4, 9, 0.6],
	# seashells: on the wet sand, at the foot of the standing towers, and in the cracks of the reef
	["shell", -21, 38, 9, 0.3], ["shell", -28.5, 18, 9, 1.4], ["shell", -17, 6, 9, 2.2], ["shell", -27, 72, 9, 0.9], ["shell", -12, 66, 9, 3.0], ["shell", -30, -8, 9, 1.0],
]
## Larger on the ground than in the hand, so a phone can show them.
const GROWN := {"stone": 1.6, "flint": 1.7, "pyrite": 1.6, "flake": 1.6, "wood": 1.35, "torch": 1.35, "string": 1.5, "fibre": 1.4, "shell": 2.0, "blade": 1.35}
const LONG := ["wood", "torch", "splint", "blade"]
const NEST := Vector3(3.0, 100, -132.0)

var coast: Coast
var walker: Walker
var hud: Hud
var words: Dictionary
var js: JavaScriptObject
var bag: Array[String] = []
var arms := "" ## one thing too many, carried in both arms
var water := 46.0
var health := 100.0
var wounds := {} ## limp and burn, each 1 when fresh and 0 when mended
var _aloes := PackedVector2Array()
var _soothing := false
var pick := -1 ## the thing you are looking at in your bag: its place, or bag.size() for the one in your arms
var tray: Array[int] = [] ## what you have laid out to make something from, by place in the bag
var fires: Array[Campfire] = []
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
var _quiet := 0.0
var _thought := {}
var _told := {}
var _sounds := {}
var _next_save := 0.0
var _drift: Array[Dictionary] = []
var _step := 0
var _wet := 0 ## 1 beside sweet water, 2 beside the sea
var _nest: MeshInstance3D
var _winks := [] ## worked out once for each picture


func _init() -> void:
	words = JSON.parse_string(FileAccess.get_file_as_string("res://words.json"))


func build() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Coast.DIR + "things.json"))
	var bytes := coast._bytes(Coast.DIR + "things.bin")
	for n: String in info:
		_meshes[n] = {"size": info[n].size}
		for k: String in ["held", "lying"]:
			_meshes[n][k] = coast._mesh(coast._arrays(bytes, info[n][k].off, info[n][k].verts, info[n][k].tris), null, "thing_" + n if k == "lying" else "")
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/shade.gdshader")
	_shade = coast._mesh(a, m)
	walker.eye.add_child(_rig)
	var leaves := coast._bytes(Coast.DIR + "set_aloe.bin").to_float32_array()
	for i in range(0, leaves.size(), 16):
		_aloes.append(Vector2(leaves[i + 3], leaves[i + 11]))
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
	for n: String in ["pick", "knock", "crack", "scrape", "twist", "drink", "splash", "find", "fire", "thud"]:
		var s := AudioStreamPlayer.new()
		s.stream = load("res://world/do_%s.ogg" % n)
		s.volume_db = -5.0
		add_child(s)
		_sounds[n] = s


## Lays everything out. Needs the ground, so it waits for the physics to be ready.
func scatter() -> void:
	for g: Gate in coast.gates.values():
		g.life = self
	if not walker.landed.is_connected(_landed):
		walker.landed.connect(_landed)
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
	n.visibility_range_end = 60.0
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
	var n := int(words.bag)
	for w in bag:
		n += int(words.things[w].get("adds", 0))
	return n


func has(what: String) -> bool:
	return bag.has(what) or arms == what


func _gate() -> Gate:
	for g: Gate in coast.gates.values():
		if g.near(walker.position, walker.yaw):
			return g
	return null


## The thorn has burnt through.
func through_fire() -> void:
	keep()
	_result = ""
	moment = words.moments.way
	if mode == "walk":
		_go("moment")
		play("find")


## An injury keeps the top of your health out of reach until it mends.
func ceiling() -> float:
	return 100.0 - 40.0 * wounds.get("limp", 0.0) - 35.0 * wounds.get("burn", 0.0)


func wound(what: String, how_bad: float) -> void:
	if how_bad > 0.3 and wounds.get(what, 0.0) < 0.3:
		hud.say(words.says[what], 5.0)
	wounds[what] = clampf(maxf(how_bad, wounds.get(what, 0.0)), 0.0, 1.0)


func _mend(amount: float) -> void:
	for k: String in wounds.keys():
		wounds[k] -= amount
		if wounds[k] <= 0.0:
			wounds.erase(k)
			if k == "limp":
				hud.say(words.says.healed)


func rest() -> void:
	_go("rest")
	hud.say(words.says.warm if _warm() else words.says.rest, 4.5)


func bind() -> void:
	_take_away("splint")
	wounds.limp = minf(wounds.limp, 0.12)
	play("twist")
	hud.say(words.says.bind, 4.5)
	keep()


func soothe() -> void:
	wounds.burn = minf(wounds.burn, 0.12)
	play("splash")
	hud.say(words.says.aloe, 4.5)
	keep()


func hurt(amount: float, why: String) -> void:
	health = maxf(health - amount, 0.0)
	hud.ouch()
	if not _told.has(why):
		_told[why] = true
		hud.say(words.says[why], 3.0)


func _landed(height: float) -> void:
	if mode == "walk" and active:
		play("thud")
		hurt(clampf((height - 4.0) * 5.5, 4.0, 65.0), "hurt")
		if height > 7.5:
			wound("limp", clampf((height - 4.5) / 7.0, 0.4, 1.0))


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
	var g := _gate()
	if arms != "":
		return ([] if not g else g.actions().slice(0, 1)) + [["Put down", put_down_arms]]
	if g and target.is_empty():
		return g.actions()
	var a := []
	if not target.is_empty():
		a.append(["Pick up", pick_up])
	elif _wet == 1:
		a.append(["Drink", drink])
		if _vessel() != "":
			a.append(["Fill", fill])
	elif _wet == 2:
		a.append(["Taste", taste])
	elif _soothing and wounds.get("burn", 0.0) > 0.15:
		a.append(["Aloe leaf", soothe])
	if wounds.get("limp", 0.0) > 0.15 and has("splint"):
		a.append(["Bind", bind])
	elif a.is_empty() and (not wounds.is_empty() or health < 90.0 and _warm()) and walker.velocity.length() < 0.3:
		a.append(["Rest", rest])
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
	_drank += 1
	_quiet = 0.0
	if _drank <= 3:
		hud.say(words.says.drink)


## ---- your hands

func open_bag() -> void:
	if mode != "walk" or not active:
		return
	walker.push = Vector2.ZERO
	pick = bag.size() if arms != "" else -1
	tray.clear()
	line = "" if bag.size() + int(arms != "") > 0 else "Your hands are empty."
	_go("bag")


func close_bag() -> void:
	tray.clear()
	pick = -1
	_go("walk")


## One tap and you see it, up close, with what you make of it.
func choose(slot: int) -> void:
	pick = slot
	line = ""
	play("pick")


## Lay the thing you are looking at out among the things to make something from.
func lay_out() -> void:
	if pick < 0 or tray.has(pick) or tray.size() >= TRAY:
		return
	tray.append(pick)
	line = ""
	play("pick")


func take_back(slot: int) -> void:
	tray.erase(slot)
	pick = slot
	line = ""
	play("pick")


## Everything after a thing that has left the bag moves up one place.
func _close_up(slot: int) -> void:
	tray.erase(slot)
	for i in tray.size():
		if tray[i] > slot:
			tray[i] -= 1
	pick = -1


func lay_down() -> void:
	var w := held(pick)
	if pick >= bag.size():
		arms = ""
	else:
		bag.remove_at(pick)
	_close_up(pick)
	line = ""
	_lay_here(w)
	play("pick")
	keep()


func sip() -> void:
	var w := held(pick)
	var e: String = words.things[w].empties
	if pick >= bag.size():
		arms = e
	else:
		bag[pick] = e
	play("drink")
	_drink_up(60.0)
	line = words.says.empty
	keep()


func _tally(list: Array) -> Dictionary:
	var n := {}
	for w: String in list:
		n[w] = int(n.get(w, 0)) + 1
	return n


func craft() -> void:
	if tray.size() < 2:
		return
	var mine := _tally(tray.map(held))
	_combo = {}
	for list: Array in [words.combos, words.nears]:
		for c: Dictionary in list:
			if _combo.is_empty() and _tally(c.of) == mine:
				_combo = c
	if _combo.is_empty():  # part of something bigger: say so, but not what
		for c: Dictionary in words.combos:
			var want := _tally(c.of)
			if c.of.size() > tray.size() and mine.keys().all(func(w: String) -> bool: return want.get(w, 0) >= mine[w]):
				_combo = {"line": words.says.almost}
	if _combo.get("makes", "") == "fire" and _fire_spot().is_empty():
		_combo = {"line": words.says.nofire}
	line = ""
	pick = -1
	_go("work")
	var hard: bool = mine.keys().any(func(w: String) -> bool: return w in ["stone", "flint", "pyrite", "egg", "wood", "shell"])
	play(_combo.get("sound", "knock" if hard else "twist"))


func _worked() -> void:
	line = _combo.get("line", words.says.nofit)
	if _combo.get("notice", "") == "spark":
		found["spark"] = true
	if not _combo.has("to") and not _combo.has("makes"):
		_go("bag")
		return
	for w: String in tray.map(held):
		if not _combo.get("keeps", []).has(w) and (_combo.get("both", false) or not words.things[w].get("keep", false)):
			_take_away(w)
	tray.clear()
	_result = _combo.get("to", "")
	if _result != "":
		_give(_result)
		_told[_result] = true
	else:
		_make_fire(_fire_spot())
	if _combo.has("drink"):
		_drink_up(_combo.drink)
	_quiet = 0.0
	var id: String = _combo.get("to", _combo.get("makes", ""))
	var first: bool = not found.has(id)
	found[id] = true
	if first and _combo.has("moment"):
		moment = words.moments[_combo.moment]
		_go("moment")
		play("find")
	elif _result == "":
		_go("walk")
	else:
		_look_at_result()
	keep()


func _look_at_result() -> void:
	pick = bag.rfind(_result) if bag.has(_result) else bag.size()
	_go("bag")


## ---- fire

## Dry, fairly level ground an arm's length ahead.
func _fire_spot() -> Dictionary:
	var ahead := Vector3(-sin(walker.yaw), 0, -cos(walker.yaw))
	for reach: float in [1.5, 1.0]:
		var at := _ground(walker.position + ahead * reach + Vector3.UP * 1.2)
		if not at.is_empty() and absf(at.position.y - walker.position.y) < 0.9 and at.normal.y > 0.75 and at.position.y > 0.6 and not fresh():
			return at
	return {}


func _make_fire(at: Dictionary, secs := Campfire.LASTS) -> void:
	if at.is_empty():
		return
	var f := Campfire.new()
	add_child(f)
	f.light(self, at.position, at.normal, secs)
	fires.append(f)
	play("fire")
	if fires.size() > 3:
		fires[0].clear()
		fires.remove_at(0)


func nearest_fire() -> Campfire:
	var best: Campfire = null
	for f in fires:
		if f.burning() and (best == null or f.position.distance_squared_to(walker.position) < best.position.distance_squared_to(walker.position)):
			best = f
	return best


func _warm() -> bool:
	var f := nearest_fire()
	return f != null and f.near(walker.position)


func end_moment() -> void:
	if clock < 1.4:
		return
	if _result == "":
		_go("walk")
		return
	line = ""
	_look_at_result()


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
			"rest":
				walker.dip = smoothstep(0.0, 0.9, clock) * smoothstep(6.0, 5.0, clock) * 0.72
				if clock > 6.0:
					walker.dip = 0.0
					var warm := _warm()
					_mend(0.7 if warm else 0.34)
					health = minf(health + (36.0 if warm else 18.0), ceiling())
					water = maxf(water - 7.0, 1.0)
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
	_winks = _look_round()


func _living(dt: float) -> void:
	var pace := Vector2(walker.velocity.x, walker.velocity.z).length()
	water = maxf(water - DRY * dt * (1.0 + 0.4 * smoothstep(4.0, 8.0, pace)), 0.0)
	for step: Array in [["thirst", 38.0], ["parched", 20.0], ["failing", 7.0]]:
		if water < step[1] and not _told.has(step[0]):
			_told[step[0]] = true
			hud.say(words.says[step[0]], 5.0)
		elif water > step[1] + 15.0:
			_told.erase(step[0])
	walker.pace = (1.0 if arms == "" else 0.6) * lerpf(0.55, 1.0, smoothstep(0.0, 12.0, water)) * (1.0 - 0.42 * wounds.get("limp", 0.0))
	walker.limp = wounds.get("limp", 0.0)
	_mend(dt / 600.0)
	for g: Gate in coast.gates.values():
		var heat := g.scorch(walker.position)
		if heat > 0.0:
			hurt(heat * 14.0 * dt, "scorch")
			wound("burn", minf(wounds.get("burn", 0.0) + heat * dt * 0.35, 1.0))
	# dry, you fail in a minute; watered, you mend in a few
	health = clampf(health + dt * (-100.0 / 60.0 if water <= 0.0 else 0.45 * smoothstep(15.0, 45.0, water)), 0.0, maxf(ceiling(), minf(health, 100.0)))
	if health <= 0.0:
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
		_soothing = false
		if wounds.has("burn"):
			for q in _aloes:
				if q.distance_squared_to(Vector2(walker.position.x, walker.position.z)) < 4.0:
					_soothing = true
					break


## Something half-remembered, only when you have been stuck for a while.
func _think(dt: float) -> void:
	_quiet += dt
	if _quiet < 150.0:
		return
	_quiet = 75.0
	var shut: bool = not coast.gates.jam.open and not coast.gates.vines.open
	var id := "water" if _drank == 0 else "edge" if not found.has("flake") else "way" if shut else "carry" if not found.has("flask") else ""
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
	health = 45.0
	wounds.limp = 0.8  # a mistake leaves its mark, until you rest or bind it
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
		var long := func(w: String, r: Rect2) -> float: return (r.size.x if w in LONG else minf(r.size.x, r.size.y)) * 0.72
		for i in cells.size():
			if not tray.has(i):
				want["b%d" % i] = [held(i), cells[i].get_center(), long.call(held(i), cells[i]), 0.55, "lying"]
		var knock := 0.0
		if mode == "work":
			knock = pow(maxf(sin(clock * 11.5 - 0.6), 0.0), 3.0) * smoothstep(0.0, 0.1, clock) * 0.30 + smoothstep(0.0, 0.25, clock) * 0.55
		for k in tray.size():
			var r: Rect2 = hud.slot(k)
			var ring := Vector2.from_angle(TAU * k / tray.size() + 0.4) * hud.view().size.x * 0.42
			want["t%d" % k] = [held(tray[k]), r.get_center().lerp(hud.middle() + ring * (1.0 - knock), smoothstep(0.0, 0.25, clock) if mode == "work" else 0.0), long.call(held(tray[k]), r) if mode != "work" else hud.view().size.x * 0.55, 0.55 + k + (t if mode == "work" else 0.0), "lying"]
		if mode == "bag" and pick >= 0:
			want["v"] = [held(pick), hud.view().get_center(), hud.view().size.x * 0.74, t * 0.45, "held"]
	elif mode == "moment" and _result != "":
		want["m"] = [_result, hud.middle(), hud.moment_size() * 1.35 * smoothstep(0.0, 0.7, clock), t * 0.5, "held"]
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
		if w[0] in LONG:
			b = Basis(Vector3.BACK, 0.45) * Basis(Vector3.RIGHT, w[3])
		elif w[0] == "fibre":
			b = Basis(Vector3.BACK, 0.4) * b
		s.node.transform = Transform3D(b.scaled(Vector3.ONE * scale_by), ray * (RIG / -ray.z) - b * mid * scale_by)
	var calm := mode in ["bag", "work", "moment"]
	_dark = move_toward(_dark, 1.0 if calm or (mode == "fall" and clock > 1.0) or (mode == "rest" and clock > 0.6 and clock < 5.0) else 0.0, dt * 4.0)
	_burst = move_toward(_burst, 1.0 if mode == "moment" else 0.0, dt * 1.6)
	_veil.visible = _dark > 0.01 or _burst > 0.01
	if _veil.visible:
		var high := 2.0 * 0.52 * tan(deg_to_rad(walker.eye.fov) * 0.5) * 1.02
		(_veil.mesh as QuadMesh).size = Vector2(high * hud.size.x / hud.size.y, high)
		_veil_mat.set_shader_parameter("dark", _dark)
		_veil_mat.set_shader_parameter("burst", _burst)
		_veil_mat.set_shader_parameter("middle", Vector2((hud.middle().x / hud.size.x - 0.5) * 2.0 * hud.size.x / hud.size.y, (hud.middle().y / hud.size.y - 0.5) * 2.0))


func winks() -> Array:
	return _winks


## Things worth a glance: where they are on screen and how brightly they wink.
func _look_round() -> Array:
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
	js.keep(JSON.stringify({"v": 1, "at": [p.x, p.y, p.z, rad_to_deg(walker.yaw), rad_to_deg(walker.pitch)], "bag": bag, "arms": arms, "water": water, "health": health, "wounds": wounds, "gates": {"jam": coast.gates.jam.kept(), "vines": coast.gates.vines.kept()},
		"fires": fires.filter(func(f: Campfire) -> bool: return f.burning()).map(func(f: Campfire) -> Array: return [f.position.x, f.position.y, f.position.z, f.left]),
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
	health = clampf(s.get("health", 100.0), 10.0, 100.0)
	wounds = s.get("wounds", {})
	for g: Gate in coast.gates.values():
		g.life = self
	for k: String in s.get("gates", {}):
		coast.gates[k].recall(s.gates[k])
	for f: Array in s.get("fires", []):
		_make_fire({"position": Vector3(f[0], f[1], f[2]), "normal": Vector3.UP}, f[3])
	_thought = s.thought
	_drank = int(s.drank)
	scatter()
	for d: Array in s.dropped:
		if words.things.has(d[0]):
			var at := _ground(Vector3(d[1], d[2] + 0.5, d[3]))
			_lay(d[0], Vector3(d[1], d[2], d[3]), at.get("normal", Vector3.UP), d[1] * 7.0)
	walker.place(Vector3(s.at[0], s.at[1] + 0.05, s.at[2]), s.at[3], s.at[4])
	if not s.has("gates") and s.at[1] > 12.0:  # kept before the ways up were closed
		walker.place(_ground(START).position + Vector3.UP * 0.05, START_YAW, 4.0)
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
	health = 100.0
	wounds.clear()
	for g: Gate in coast.gates.values():
		g.reset()
	for f in fires:
		f.clear()
	fires.clear()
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
