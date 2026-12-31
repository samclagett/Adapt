class_name Gate extends Node3D
## Something in the way. The dead thorn burns; the living roots can be cut. Neither gives to bare hands.

const BURNS := 15.0 ## seconds from the first flame to a way through

var kind := "jam"
var coast: Coast
var life: Life
var at: Vector3
var open := false
var laid := false ## dry grass tucked in at the foot of the thorn
var cuts := 0
var burning := -1.0
var fails := 0
var _mat: ShaderMaterial
var _body := StaticBody3D.new()
var _fallen := Vector3.ZERO
var _along := Vector3.RIGHT
var _flames: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _grass: MeshInstance3D
var _pushes := 0
var _smoking := 0.0


func build(info: Dictionary, mesh: ArrayMesh) -> void:
	at = Vector3(info.at[0], info.at[1], info.at[2])
	_mat = mesh.surface_get_material(0)
	coast._show(mesh, self)
	if kind == "vines":
		_along = Vector3(info.along[0], 0, info.along[1])
	build_wall()


func build_wall() -> void:
	var box := BoxShape3D.new()
	var node := CollisionShape3D.new()
	node.shape = box
	if kind == "jam":
		box.size = Vector3(3.2, 13, 21)
		node.position = at + Vector3(0, 5, 0)
	else:
		box.size = Vector3(9, 8, 0.9)
		node.transform = Transform3D(Basis.looking_at(_along), at + Vector3(0, 3, 0))
	_body.add_child(node)
	add_child(_body)


## True when you stand before it and look at it.
func near(p: Vector3, yaw: float) -> bool:
	if open or burning >= 0.0:
		return false
	var look := Vector3(-sin(yaw), 0, -cos(yaw))
	if kind == "jam":
		return absf(p.x - at.x) < 4.4 and absf(p.z - at.z) < 9.0 and absf(p.y - at.y) < 5.0 and look.x * signf(at.x - p.x) > 0.25
	var d := at - p
	return absf(d.dot(_along)) < 3.0 and Vector2(d.x, d.z).length() < 5.0 and absf(d.y) < 3.0 and look.dot(_along) * signf(d.dot(_along)) > 0.25


func actions() -> Array:
	if kind == "vines":
		return [["Cut", _cut]] if life.has("flake") else [["Pull", _pull]]
	if laid:
		return [["Strike", _strike]] if life.has("flint") and life.has("pyrite") else [["Push", _push]]
	if life.has("drygrass") or life.has("torch"):
		return [["Lay grass", _lay], ["Push", _push]]
	return [["Push", _push]]


func _say(id: String, n := 0) -> void:
	var lines: Array = life.words.gates[id]
	life.hud.say(lines[mini(n, lines.size() - 1)], 5.0)


func _push() -> void:
	life.play("scrape")
	if laid:
		_say("laid")
		return
	_say("push" if not life.has("flake") or _pushes % 2 == 0 else "hack", _pushes / 2 if life.has("flake") else _pushes)
	_pushes += 1


func _pull() -> void:
	life.play("twist")
	_say("pull", _pushes)
	_pushes += 1


func _cut() -> void:
	life.play("scrape")
	cuts += 1
	_say("cut", cuts - 1)
	if cuts >= 3:
		_unbar()
	life.keep()


func _lay() -> void:
	if life.has("drygrass"):
		life._take_away("drygrass")
	else:
		life._take_away("torch")
		life._give("wood")
	life.play("twist")
	laid = true
	_show_grass()
	_say("lay")
	life.keep()


func _show_grass() -> void:
	var p := life._ground(Vector3(at.x - 2.6, at.y + 3.5, at.z))
	_grass = life._model("drygrass", "lying", 0.8)
	_grass.transform = Transform3D(Basis.from_scale(Vector3.ONE * 3.0), p.get("position", at) + Vector3.UP * 0.12)
	add_child(_grass)


func _strike() -> void:
	life.play("scrape")
	life._spark()
	life.found["spark"] = true
	fails += 1
	if fails < 3:
		_say("strike", fails - 1)
		return
	_say("strike", 2)
	life.found["fire"] = true
	_light()
	life.play("fire")


func _light() -> void:
	burning = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = coast.material("flame")
	(card.material as ShaderMaterial).render_priority = 4
	var d := PackedFloat32Array()
	for i in 110:
		var p := Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-6.5, 7.0))
		p.y = 0.2 + p.x * 0.55 + 4.2 * pow(rng.randf(), 1.4)
		var when := clampf(Vector2((p.x + 1.7) * 0.7, (p.y - 0.4) * 0.8).length() / 7.0 + absf(p.z) / 14.0, 0, 1)
		d.append_array([1, 0, 0, at.x + p.x, 0, 1, 0, at.y + p.y, 0, 0, 1, at.z + p.z, rng.randf(), rng.randf(), rng.randf(), when])
	_flames = coast._many(card, d)
	_flames.custom_aabb = AABB(at - Vector3(8, 3, 12), Vector3(18, 16, 24))
	card = QuadMesh.new()
	card.size = Vector2.ONE
	card.material = coast.material("smoke")
	(card.material as ShaderMaterial).render_priority = 3
	d = PackedFloat32Array()
	for i in 26:
		d.append_array([1, 0, 0, at.x + rng.randf_range(-1, 1.5), 0, 1, 0, at.y + 2.0, 0, 0, 1, at.z + rng.randf_range(-4, 4), rng.randf(), rng.randf(), rng.randf(), 1])
	_smoke = coast._many(card, d)
	_smoke.custom_aabb = AABB(at - Vector3(10, 3, 14), Vector3(40, 34, 30))


## How hard the heat hurts where you stand.
func scorch(p: Vector3) -> float:
	if burning < 0.0 or burning > BURNS * 0.95:
		return 0.0
	return smoothstep(3.4, 2.0, absf(p.x - at.x)) * smoothstep(9.0, 7.0, absf(p.z - at.z)) * smoothstep(9.0, 6.0, absf(p.y - at.y))


func _unbar() -> void:
	open = true
	_body.queue_free()


func _process(dt: float) -> void:
	if kind == "vines":
		var want := Vector3(float(cuts > 0), float(cuts > 1), float(cuts > 2))
		if not _fallen.is_equal_approx(want):
			_fallen = _fallen.move_toward(want, dt * 1.7)
			_mat.set_shader_parameter("fallen", _fallen)
		return
	if burning >= 0.0:
		burning += dt
		var b := clampf(burning / BURNS, 0, 1)
		_mat.set_shader_parameter("burn", b)
		(_flames.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("burn", b)
		if _grass and burning > 1.2:
			life._drop_model(_grass)
			_grass = null
		if b >= 1.0:
			burning = -1.0
			_smoking = 1.0
			coast.materials.erase(_flames.multimesh.mesh.surface_get_material(0))
			_flames.queue_free()
			_unbar()
			life.through_fire()
		_glow(smoothstep(0.0, 0.2, b) * smoothstep(1.0, 0.75, b))
	elif _smoking > 0.0:
		_smoking -= dt * 0.05
		_glow(0.0)
		if _smoking <= 0.0:
			coast.materials.erase(_smoke.multimesh.mesh.surface_get_material(0))
			_smoke.queue_free()


func _glow(k: float) -> void:
	var m: ShaderMaterial = _smoke.multimesh.mesh.surface_get_material(0)
	m.set_shader_parameter("amount", maxf(smoothstep(0.0, 0.25, burning / BURNS), _smoking))
	m.set_shader_parameter("glow", k)
	RenderingServer.global_shader_parameter_set("fire", Vector4(at.x, at.y + 2.0, at.z, k * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.017) * sin(Time.get_ticks_msec() * 0.0071))))


## ---- remembering

func kept() -> Dictionary:
	return {"open": open or burning >= 0.0, "laid": laid, "cuts": cuts}


func recall(d: Dictionary) -> void:
	laid = d.get("laid", false)
	cuts = int(d.get("cuts", 0))
	if d.get("open", false):
		cuts = 3 if kind == "vines" else 0
		_mat.set_shader_parameter("burn", 1.0)
		_unbar()
	elif laid:
		_show_grass()


## Back as it was, for a new beginning.
func reset() -> void:
	if burning >= 0.0:
		burning = -1.0
		_flames.queue_free()
		_smoke.queue_free()
		RenderingServer.global_shader_parameter_set("fire", Vector4.ZERO)
	if open:
		open = false
		_body = StaticBody3D.new()
		build_wall()
	laid = false
	cuts = 0
	fails = 0
	_pushes = 0
	_mat.set_shader_parameter("burn", 0.0)
	if _grass:
		life._drop_model(_grass)
		_grass = null
