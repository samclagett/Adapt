extends Node3D
## Loads the coast, then hands you your feet.

## Walls of light: how much each step of beauty asks of the device.
const BEAUTY := [
	{"name": "Cool", "pixels": 0.60e6, "shafts": 0, "mirror": false, "reach": 0.55, "coarse": 4.0, "fps": 30},
	{"name": "Balanced", "pixels": 0.95e6, "shafts": 3, "mirror": true, "reach": 0.75, "coarse": 2.5, "fps": 60},
	{"name": "Beautiful", "pixels": 2.0e6, "shafts": 9, "mirror": true, "reach": 1.0, "coarse": 1.5, "fps": 60},
	{"name": "Full", "pixels": 6.0e6, "shafts": 16, "mirror": true, "reach": 1.35, "coarse": 1.0, "fps": 60},
]
## Name, where your feet are, which way you face, and how far you look up.
const PLACES := [
	["The beach", Life.START, Life.START_YAW, 4.0],
	["The sea cave", Vector3(60, 7, 38), -85.0, 8.0],
	["The green valley", Vector3(98, 45, -3.3), 100.0, 5.0],
	["Behind the waterfall", Vector3(55, 43, -40), 80.0, 0.0],
	["The lookout", Vector3(-124, 100, -121), 205.0, -12.0],
	["The high meadow", Vector3(4, 100, -127), -75.0, 6.0],
]
var coast := Coast.new()
var walker := Walker.new()
var hud := Hud.new()
var life := Life.new()
var cave_light := 1.0
var _haze := 1.0
var level := 1
var auto := true
var sounds := {}
var _place := 0
var _count := 0
var _since := 0.0
var _slow := 0
var _rested := false ## the picture slowed down somewhere in this stretch
var _pace := 0
var _worst := 0.0
var fps := 60.0
var _js: JavaScriptObject


func _ready() -> void:
	for pair: Array in [["left", KEY_A, KEY_LEFT], ["right", KEY_D, KEY_RIGHT], ["up", KEY_W, KEY_UP], ["down", KEY_S, KEY_DOWN]]:
		InputMap.add_action(pair[0])
		for key: Key in pair.slice(1):
			var e := InputEventKey.new()
			e.physical_keycode = key
			InputMap.action_add_event(pair[0], e)
	add_child(coast)
	add_child(walker)
	walker.coast = coast
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.walker = walker
	hud.life = life
	life.coast = coast
	life.walker = walker
	life.hud = hud
	add_child(life)
	hud.place_pressed.connect(_next_place)
	hud.beauty_pressed.connect(_next_beauty)
	hud.menu_changed.connect(_menu)
	walker.rescued.connect(func(t: String) -> void: hud.say(t))
	get_window().size_changed.connect(_fit)
	if OS.has_feature("web"):
		_js = JavaScriptBridge.get_interface("adapt")
	life.js = _js
	_fit()
	var todo := coast.steps()
	todo.append(life.build)
	for i in todo.size():
		todo[i].call()
		if _js:
			_js.building((i + 1.0) / todo.size())
		await get_tree().process_frame
	if _js:
		level = clampi(int(_js.startLevel), 0, 2)
		auto = not bool(_js.chosen)
	_set_level(level)
	walker.eye.make_current()
	await get_tree().physics_frame
	_go_to(0)
	var back := life.recall()
	if back:  # the land may have grown a tree where you last stood
		var chest := PhysicsPointQueryParameters3D.new()
		chest.position = walker.position + Vector3.UP
		chest.exclude = [walker.get_rid()]
		if not get_world_3d().direct_space_state.intersect_point(chest, 1).is_empty():
			_go_to(0)
	if not back:
		life.scatter()
	if OS.get_cmdline_user_args().has("hands"):
		_hands_test()
		return
	if OS.get_cmdline_user_args().has("cost"):
		_cost_test()
		return
	if OS.get_cmdline_user_args().has("tally"):
		_tally()
		return
	if OS.get_cmdline_user_args().has("walk"):
		_walk_test()
		return
	if OS.get_cmdline_user_args().size() > 0:
		_shots()
		return
	_sound()
	if _js:
		_js.ready()
		await hud.begin_pressed  # the first tap also lets the browser play sound
		_js.begin()
	_wake(not back)
	if not back:
		hud.hint()


func _fit() -> void:
	var s := Vector2(get_window().size)
	get_window().content_scale_factor = maxf(1.0, minf(s.x, s.y) / 430.0) if minf(s.x, s.y) < 1300.0 else minf(s.x, s.y) / 700.0
	# held upright the view is tall and thin, so open it wider
	walker.eye.fov = 74.0 if s.x >= s.y else 92.0
	if _js:
		var k := float(_js.pixels()) / get_window().content_scale_factor
		hud.edge = Vector4(_js.edge("Left"), _js.edge("Top"), _js.edge("Right"), _js.edge("Bottom")) * k
	_set_level(level)


func _set_level(n: int) -> void:
	level = n
	var b: Dictionary = BEAUTY[n]
	var s := Vector2(get_window().size)
	get_viewport().scaling_3d_scale = clampf(sqrt(b.pixels / maxf(s.x * s.y, 1.0)), 0.3, 1.0)
	coast.set_all("shafts", b.shafts)
	coast.set_all("mirror", b.mirror)
	coast.set_reach(b.reach)
	get_viewport().mesh_lod_threshold = b.coarse
	_label()


func _label() -> void:
	hud.info = BEAUTY[level].name


func _next_beauty() -> void:
	auto = false  # your choice stands, on this device, until you change it
	_set_level((level + 1) % 3)
	if _js:
		_js.choose(level)


func _menu(on: bool) -> void:
	if _js:  # the browser's own Full screen button sits under the menu
		_js.menu(on, (hud._buttons().menu.position.y + 56.0 + (52.0 * 3 if on else 0.0)) * get_window().content_scale_factor / float(_js.pixels()))


## Sixty pictures a second only while something moves. A phone that stands still can rest, and cool.
func _breathe() -> void:
	var busy := Time.get_ticks_msec() - hud.last_touch < 1500 or walker.push != Vector2.ZERO or walker.velocity.length() > 0.4 or life.mode in ["work", "drink", "fall"]
	if life.mode in ["bag", "moment"] or hud.menu:
		busy = Time.get_ticks_msec() - hud.last_touch < 500
	var want: int = BEAUTY[level].fps if busy else 30
	_rested = _rested or want < 60
	if want != _pace:
		_pace = want
		Engine.max_fps = want


func _next_place() -> void:
	if life.mode != "walk":
		return
	_go_to((_place + 1) % PLACES.size())
	hud.say(PLACES[_place][0])


func _go_to(i: int) -> void:
	_place = i
	walker.place(_ground_under(PLACES[i][1]), PLACES[i][2], PLACES[i][3])


func _ground_under(p: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 160.0, 0xFFFFFFFF, [walker.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position + Vector3.UP * 0.05 if hit else p


func _wake(anew: bool) -> void:
	walker.active = true
	hud.playing = true
	life.begin(anew)


func _process(dt: float) -> void:
	if not coast.sky:
		return
	var at := walker.eye.position
	coast.follow(at)
	if _js:
		_js.at(at.x, at.y, at.z, walker.yaw)
	# eyes adjust to the dark of the cave
	var inside := _inside(at)
	cave_light = lerpf(cave_light, 1.0 + maxf(1.5 * inside, 0.95 * coast.canopy(at)), 1.0 - exp(-1.6 * dt))
	coast.set_shared("exposure", cave_light)
	_haze = lerpf(_haze, 1.0 + 1.6 * coast.canopy(at), 1.0 - exp(-1.2 * dt))
	coast.set_shared("haze", _haze)
	_mix(at, inside)
	if OS.has_feature("web"):
		_breathe()
	_measure(dt)


func _inside(at: Vector3) -> float:
	return maxf(smoothstep(1.35, 0.75, Vector3((at.x - 82) / 30.0, (at.y - 14) / 22.0, (at.z - 34) / 26.0).length()), coast.gloom(at))


func _measure(dt: float) -> void:
	_count += 1
	_since += dt
	_worst = maxf(_worst, dt)
	if _since < 1.5:
		return
	fps = _count / _since
	if _js:
		_js.beat(fps, _worst * 1000.0, level, auto, get_viewport().scaling_3d_scale)
	_count = 0
	_since = 0.0
	_worst = 0.0
	# It only ever steps down by itself. Climbing whenever there was room to spare is what kept phones flat out, and hot.
	if auto and OS.has_feature("web") and not _rested:
		_slow = _slow + 1 if fps < 44.0 else 0
		if _slow >= 2 and level > 0:
			_slow = 0
			_set_level(level - 1)
	_rested = false


func _sound() -> void:
	for n: String in ["surf", "wind", "fall", "gulls"]:
		var s := AudioStreamPlayer.new()
		var ogg := load("res://world/%s.ogg" % n) as AudioStreamOggVorbis
		ogg.loop = true
		s.stream = ogg
		s.volume_db = -60
		add_child(s)
		s.play()
		sounds[n] = s


func _mix(at: Vector3, inside: float) -> void:
	if sounds.is_empty():
		return
	var to_fall := Vector2(at.x - 48, at.z + 38).length() + absf(at.y - 30) * 0.3
	var level_of := {
		"surf": 0.75 * exp(-maxf(at.y - 3, 0) / 60.0) * (1.0 - 0.55 * inside) * exp(-maxf(at.x + 20, 0) / 130.0),
		"wind": (0.16 + 0.5 * smoothstep(20, 110, at.y)) * (1.0 - 0.8 * inside),
		"fall": 0.9 / (1.0 + pow(to_fall / 16.0, 2.0)),
		"gulls": 0.20 * (1.0 - 0.7 * inside),
	}
	for n: String in sounds:
		sounds[n].volume_db = linear_to_db(maxf(level_of[n], 0.0005))


## Developer view: godot --path game -- out.png x,y,z tx,ty,tz [more]
func _shots() -> void:
	var a := OS.get_cmdline_user_args()
	_set_level(0 if a.has("low") else 1 if a.has("rich") else 3)
	auto = false
	for i in range(0, a.size() - 2, 3):
		var p := a[i + 1].split_floats(",")
		var q := a[i + 2].split_floats(",")
		if a[i + 1] == "place":
			_go_to(int(a[i + 2]))
			print(PLACES[_place][0], " ", walker.position)
		elif a[i + 1] == "life":  # bag|left|right, moment:thing, arms:thing, or stand:x,y,z,yaw,pitch
			hud.playing = true
			life.begin(false)
			var w := a[i + 2].split(":")
			life._go("walk")
			life.arms = w[1] if w[0] == "arms" else ""
			if w[0] == "bag":
				life.bag.assign(w[1].split(","))
				life.open_bag()
				for n in w.slice(3):  # bag:things:the one you look at:laid out:laid out
					life.choose(int(n))
					life.lay_out()
				life.pick = int(w[2]) if w.size() > 2 else -1
			elif w[0] == "moment":
				life._result = w[1]
				life.moment = life.words.moments[w[1]]
				life._go("moment")
			elif w[0] == "stand":
				var v := w[1].split_floats(",")
				walker.place(_ground_under(Vector3(v[0], v[1], v[2])), v[3], v[4])
				life.water = v[5] if v.size() > 5 else 60.0
				if v.size() > 7:  # how far a gate has gone: the thorn below 1, the roots from 1
					if v[7] < 1.0:
						coast.gates.jam._light()
						coast.gates.jam.burning = v[7] * Gate.BURNS
					else:
						coast.gates.vines.cuts = int(v[7])
				life.health = v[6] if v.size() > 6 else 80.0
			for k in 45:
				life._process(0.08)
				for g: Gate in coast.gates.values():
					if g.burning < 0.0:
						g._process(0.08)
				hud._toast_left = 2.0
			set_process(false)
		else:
			walker.eye.look_at_from_position(Vector3(p[0], p[1], p[2]), Vector3(q[0], q[1], q[2]))
		cave_light = 2.5 if a[i].contains("cave") or a[i + 2] == "1" else 1.0 + maxf(1.5 * _inside(walker.eye.position), 0.95 * coast.canopy(walker.eye.position))
		coast.follow(walker.eye.position)
		coast.set_shared("exposure", cave_light)
		coast.set_shared("haze", 1.0 + 1.6 * coast.canopy(walker.eye.position))
		set_process(false)
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(a[i])
		print(a[i], " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " triangles ",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")
	get_tree().quit()


## Developer check: godot --path game --resolution 2532x1170 -- cost
## How long one picture takes at each setting, in a few places. Only the proportions mean anything.
func _cost_test() -> void:
	life.begin(false)
	auto = false
	for spot in [0, 2, 5]:
		_go_to(spot)
		for n in 3:
			_set_level(n)
			for i in 3:
				await RenderingServer.frame_post_draw
			var t := Time.get_ticks_usec()
			for i in 8:
				await RenderingServer.frame_post_draw
			print("%-18s %-10s %6.0f ms" % [PLACES[spot][0], BEAUTY[n].name, (Time.get_ticks_usec() - t) / 8000.0])
	get_tree().quit()


## Developer check: godot --path game --resolution 480x222 -- tally
## How many triangles each kind of thing asks for, looking round from a few places. Triangles are what heat a phone.
func _tally() -> void:
	life.begin(false)
	auto = false
	for g: Gate in coast.gates.values():
		g.open = true
	var kinds := {}
	for n in coast.find_children("*", "GeometryInstance3D", true, false):
		var k: String = n.get_meta("kind", "other")
		if not kinds.has(k):
			kinds[k] = []
		kinds[k].append(n)
	var level_at := int(OS.get_environment("LEVEL")) if OS.has_environment("LEVEL") else 1
	_set_level(level_at)
	set_process(false)
	life.set_process(false)
	for spot in PLACES.size():
		_go_to(spot)
		var most := 0
		var worst := 0.0
		for q in 8:
			walker.yaw = q * PI / 4.0
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var t := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			if t > most:
				most = t
				worst = walker.yaw
		walker.yaw = worst
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var parts := []
		for k: String in kinds:
			for n: GeometryInstance3D in kinds[k]:
				n.layers = 0
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			parts.append([most - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), k])
			for n: GeometryInstance3D in kinds[k]:
				n.layers = 1
		parts.sort()
		parts.reverse()
		var text := ""
		for i in 9:
			text += "  %s %dk" % [parts[i][1], parts[i][0] / 1000]
		print("%-20s %5dk triangles %4d draws %s" % [PLACES[spot][0], most / 1000, draws, text])
	get_tree().quit()


## Developer check: godot --headless --path game -- walk [valley] [down] [leap]
## A stand-in for the player walks from the beach to the lookout and reports where it gets stuck.
func _walk_test() -> void:
	var goals: Array[Vector3] = []
	if OS.get_cmdline_user_args().has("valley"):
		for p: Array in coast.meta.valley + coast.meta.upland:
			goals.append(Vector3(p[0], 0, p[-1]))
	else:
		for p: Array in coast.meta.shore:
			goals.append(Vector3(p[0], 0, p[1]))
		for p: Array in coast.meta.route:
			goals.append(Vector3(p[0], p[1], p[2]))
	for p: Array in coast.meta.trail:
		goals.append(Vector3(p[0], 0, p[1]))
	goals.pop_back()
	if OS.get_cmdline_user_args().has("down"):
		goals.reverse()
		goals.append(Vector3(17, 0, -9))
		walker.place(_ground_under(Vector3(goals[0].x, 140, goals[0].z)), 0)
	for g: Gate in coast.gates.values():
		g._unbar()
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	walker.active = true
	var clock := 0.0
	if OS.get_cmdline_user_args().has("leap"):
		walker.place(Vector3(-143, 80, -100), 0)
		for i in 1500:
			await get_tree().physics_frame
		print("after leaping into the sea: ", walker.position)
		goals.clear()
	for g in goals:
		var left := 40.0
		while left > 0.0:
			await get_tree().physics_frame
			left -= 1.0 / 60.0
			clock += 1.0 / 60.0
			var d := g - walker.position
			d.y = 0
			if d.length() < 0.7:
				break
			walker.yaw = atan2(-d.x, -d.z)
			walker.push = Vector2(0, -1)
			if fmod(left, 3.0) < 0.02 and Vector2(walker.velocity.x, walker.velocity.z).length() < 1.0:
				walker.jump()
		print("%s goal %s at %s  %.0fs" % ["ok   " if left > 0.0 else "STUCK", g, walker.position.snapped(Vector3.ONE * 0.1), clock])
		if left <= 0.0:
			break
	get_tree().quit()


## Developer check: godot --headless --path game -- hands
## Finds one of everything, tries every pair, dries out, drinks, collapses and reports what went wrong.
func _hands_test() -> void:
	var bad := 0
	var check := func(name_of: String, ok: bool) -> int:
		print("ok    " if ok else "WRONG ", name_of)
		return 0 if ok else 1
	hud.playing = true
	life.begin(true)
	Engine.time_scale = 4.0
	print(life._lying.size(), " of ", Life.FINDS.size(), " things lie on the coast")
	bad += check.call("everything found ground", life._lying.size() == Life.FINDS.size())
	for d: Dictionary in life._lying.duplicate():
		print("  %-9s %s" % [d.what, d.pos.snapped(Vector3.ONE * 0.1)])
	walker.position = Vector3(20.5, 2, -32.5)
	await get_tree().create_timer(1.0).timeout
	bad += check.call("sweet water at the stream", life.fresh())
	walker.position = Vector3(-44, 0.2, 24)
	bad += check.call("salt at the sea", life.salt())
	var make := func(things: Array) -> void:
		life.bag.assign(things)
		life.open_bag()
		for i in things.size():
			life.choose(i)
			life.lay_out()
		life.craft()
		await get_tree().create_timer(1.6).timeout
		if life.mode == "moment":
			await get_tree().create_timer(1.6).timeout
			life.end_moment()
		life.close_bag()
	for t: Array in [["stone", "flint", ["stone", "flake"]], ["fibre", "fibre", ["string"]], ["egg", "stone", ["stone", "flask"]], ["egg", "flake", ["flake", "flask"]],
			["flask", "string", ["netflask"]], ["wood", "drygrass", ["torch"]], ["flint", "pyrite", ["flint", "pyrite"]], ["flint", "wood", ["flint", "wood"]],
			["string", "wood", "flake", ["blade"]], ["shell", "string", "shell", ["beads"]], ["drygrass", "flint", "pyrite", ["drygrass", "flint", "pyrite"]]]:
		await make.call(t.slice(0, -1))
		bad += check.call("%s = %s" % [" + ".join(t.slice(0, -1)), life.bag], life.bag == Array(t[-1], TYPE_STRING, "", null))
	await make.call(["string", "string"])
	bad += check.call("two strings make a bag with twice the room", life.bag == Array(["netbag"], TYPE_STRING, "", null) and life.room() == 16)
	life.bag.assign(["egg", "egg", "wood"])
	life._lay_here("stone")
	life.pick_up(life._lying[-1])
	bad += check.call("a full bag puts the next thing in your arms", life.arms == "stone" and life.used() == 8)
	life.put_down_arms()
	bad += check.call("and you can put it down", life.arms == "" and life._lying[-1].what == "stone")
	life.bag.assign(["flask"])
	life.fill()
	life.open_bag()
	life.choose(0)
	life.water = 30.0
	life.sip()
	bad += check.call("a flask carries water", life.water > 85.0 and life.bag[0] == "flask")
	life.close_bag()
	life.water = 0.0
	walker.place(_ground_under(Vector3(30, 9, 5)), 0)
	await get_tree().create_timer(70.0).timeout
	bad += check.call("collapse wakes you on the beach, things left behind (%s %s %s)" % [walker.position, life.bag, life.mode], Vector2(walker.position.x - Life.START.x, walker.position.z - Life.START.z).length() < 2.0 and life.bag.is_empty() and life._lying[-1].what == "flask" and life.mode == "walk")
	# the two closed ways
	var jam: Gate = coast.gates.jam
	var vines: Gate = coast.gates.vines
	life.bag.clear()
	walker.place(_ground_under(jam.at + Vector3(-3.0, 3, 1)), -90)
	bad += check.call("the thorn only gives a push to empty hands", life.actions().size() == 1 and life.actions()[0][0] == "Push")
	for i in 240:
		walker.push = Vector2(0, -1)
		await get_tree().physics_frame
	bad += check.call("and will not let you through (%s)" % walker.position.snapped(Vector3.ONE * 0.1), walker.position.x < jam.at.x)
	walker.push = Vector2.ZERO
	walker.place(_ground_under(jam.at + Vector3(-4.6, 3, 1)), -90)
	await make.call(["pyrite", "wood", "drygrass", "flint"])
	bad += check.call("grass, wood, flint and gold stone make a fire (%s)" % [life.bag], life.fires.size() == 1 and life.bag == Array(["pyrite", "flint"], TYPE_STRING, "", null))
	walker.place(_ground_under(jam.at + Vector3(-9, 3, 0)), -90)
	await get_tree().create_timer(4.0).timeout
	bad += check.call("and the thorn beside it catches", jam.burning >= 0.0)
	walker.place(_ground_under(jam.at + Vector3(-9, 3, 0)), -90)
	await get_tree().create_timer(18.0).timeout
	bad += check.call("it burns through and you see what you did", jam.open and life.mode == "moment")
	life.end_moment()
	walker.place(_ground_under(vines.at + vines._along * -1.6 + Vector3.UP * 1.5), rad_to_deg(atan2(-vines._along.x, -vines._along.z)))
	bad += check.call("roots cannot be pulled away", life.actions()[0][0] == "Pull")
	life.bag.assign(["flake"])
	for i in 3:
		life.actions()[0][1].call()
	bad += check.call("three cuts open the back of the cave", vines.open and life.has("flake"))
	life.health = 100.0
	life._landed(9.0)
	bad += check.call("a hard landing hurts", life.health < 80.0 and life.health > 50.0 and life.wounds.has("limp"))
	life.bag.assign(["splint"])
	life.bind()
	bad += check.call("bound sticks hold the ankle", life.wounds.limp < 0.2 and life.bag.is_empty())
	life.wounds = {"limp": 0.5}
	walker.place(_ground_under(Vector3(0, 9, 50)), 0)
	await get_tree().create_timer(1.0).timeout
	bad += check.call("rest is offered", life.actions().size() > 0 and life.actions()[-1][0] == "Rest")
	for i in 2:
		life.rest()
		await get_tree().create_timer(6.5).timeout
	bad += check.call("two rests and you walk again", life.wounds.is_empty())
	life.wounds = {"burn": 0.8}
	var leaf: Vector2 = life._aloes[0]
	walker.position = Vector3(leaf.x, 200, leaf.y)
	life._step = 5
	life._look_for()
	bad += check.call("an aloe soothes a burn", life._soothing)
	print("all good" if bad == 0 else "%d wrong" % bad)
	get_tree().quit()
