class_name Campfire extends Node3D
## A small fire on the ground: grass, wood and a spark, made by hand. It warms whoever rests beside it, then sinks to ash.

const LASTS := 300.0

var life: Life
var left := LASTS
var _flames: MultiMeshInstance3D
var _wood: Array[MeshInstance3D] = []
var _mat: ShaderMaterial
var _waiting := 2.5 ## seconds before anything beside it can catch


func light(owner_of: Life, p: Vector3, up: Vector3, secs := LASTS) -> void:
	life = owner_of
	left = secs
	position = p
	for i in 3:
		var n := life._model("wood", "lying", 0.4)
		var b := Basis(Vector3.UP, i * TAU / 3.0 + 0.3) * Basis(Vector3.BACK, 0.42)
		n.transform = Transform3D(b.scaled(Vector3.ONE * 0.85), Vector3(cos(-i * TAU / 3.0 - 0.3), 0.0, sin(-i * TAU / 3.0 - 0.3)) * -0.10 + up * 0.10)
		add_child(n)
		_wood.append(n)
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	_mat = life.coast.material("flame", {"small": 0.21, "burn": 0.0})
	_mat.render_priority = 4
	card.material = _mat
	var d := PackedFloat32Array()
	for i in 16:
		var q := i * 2.4
		var r := 0.17 * sqrt(i / 16.0)
		d.append_array([1, 0, 0, p.x + cos(q) * r, 0, 1, 0, p.y + 0.10, 0, 0, 1, p.z + sin(q) * r, randf(), randf(), randf(), 0])
	_flames = life.coast._many(card, d)
	_flames.custom_aabb = AABB(p - Vector3(1, 0.2, 1), Vector3(2, 3, 2))


func burning() -> bool:
	return left > 0.0


func near(p: Vector3) -> bool:
	return burning() and p.distance_to(position) < 3.6


func _process(dt: float) -> void:
	if not _mat or left <= 0.0:
		return
	left -= dt
	_mat.set_shader_parameter("burn", 0.13 * smoothstep(LASTS, LASTS - 1.5, left) + 0.24 * smoothstep(14.0, 0.0, left))
	var glow := smoothstep(LASTS, LASTS - 2.0, left) * smoothstep(0.0, 14.0, left)
	var t := Time.get_ticks_msec()
	if life.coast.gates.jam.burning < 0.0 and life.nearest_fire() == self:
		RenderingServer.global_shader_parameter_set("fire", Vector4(position.x, position.y + 0.7, position.z, glow * 0.42 * (0.85 + 0.15 * sin(t * 0.017) * sin(t * 0.0071))))
	if _waiting > 0.0:
		_waiting -= dt
		if _waiting <= 0.0:
			for g: Gate in life.coast.gates.values():
				if g.catch_from(position):
					life.hud.say(life.words.says.catch, 4.0)
	if left <= 0.0:
		_ash()
		if near_enough(life.walker.position):
			life.hud.say(life.words.says.out)


func near_enough(p: Vector3) -> bool:
	return p.distance_to(position) < 12.0


## The flames go; the charred sticks stay.
func _ash() -> void:
	RenderingServer.global_shader_parameter_set("fire", Vector4.ZERO)
	life.coast.materials.erase(_mat)
	_flames.queue_free()
	for n in _wood:
		n.material_override.set_shader_parameter("open", 0.05)


func clear() -> void:
	if left > 0.0:
		_ash()
	left = 0.0
	for n in _wood:
		life._drop_model(n)
	queue_free()
