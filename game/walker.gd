class_name Walker extends CharacterBody3D
## You: eyes at human height, on foot. Nothing here can kill you suddenly.

const WALK := 3.4
const RUN := 8.0
const JUMP := 5.4
const GRAVITY := 14.0
const EYE := 1.62

signal rescued(text: String)
signal landed(height: float)

var coast: Coast
var ashore := Vector3(6, 3.5, 51)
var eye: Camera3D
var push := Vector2.ZERO ## from the touch stick, length 0..1
var active := false
var still := false ## awake, but busy with your hands
var pace := 1.0 ## slower when loaded or parched
var limp := 0.0 ## 1 when an ankle will barely hold you
var dip := 0.0 ## 1 when you kneel to drink
var yaw := 0.0
var pitch := 0.0
var _want_jump := false
var _safe := Vector3.ZERO
var _safe_wait := 0.0
var _fall_from := 0.0
var _bob := 0.0
var _smooth_y := 0.0
var _from := Vector3.ZERO ## where the last physics step began, so the view can glide between steps
var _brush := 0.0 ## leaves pushing back


func _init() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.75
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position.y = 0.875
	add_child(node)
	eye = Camera3D.new()
	eye.near = 0.12
	eye.far = 16000
	eye.fov = 74
	eye.top_level = true
	add_child(eye)
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.7
	safe_margin = 0.03


func place(p: Vector3, yaw_deg: float, pitch_deg := 0.0) -> void:
	position = p
	velocity = Vector3.ZERO
	yaw = deg_to_rad(yaw_deg)
	pitch = deg_to_rad(pitch_deg)
	_safe = p
	_fall_from = p.y
	_smooth_y = p.y
	_from = p
	_look()


func turn(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.45, 1.45)


func jump() -> void:
	_want_jump = true


func _look() -> void:
	var at := _from.lerp(position, Engine.get_physics_interpolation_fraction())
	eye.position = Vector3(at.x, _smooth_y + EYE - dip * 0.95 + sin(_bob * 2.0) * 0.035 - limp * 0.11 * pow(maxf(sin(_bob), 0.0), 2.0), at.z)
	eye.rotation = Vector3(lerpf(pitch, -0.95, minf(dip, 1.0) * 0.8), yaw, sin(_bob) * (0.004 + 0.022 * limp))


func _physics_process(dt: float) -> void:
	_from = position
	if not active:
		return
	var keys := Vector2(Input.get_axis("left", "right"), Input.get_axis("up", "down"))
	var dir := push if push.length() > 0.05 else keys.limit_length(1.0) * (1.0 if Input.is_key_pressed(KEY_SHIFT) else 0.6)
	var speed := lerpf(WALK * 0.35, WALK, smoothstep(0.0, 0.6, dir.length())) if dir.length() < 0.6 else lerpf(WALK, RUN, (dir.length() - 0.6) / 0.4)
	_brush = lerpf(_brush, coast.growth(position), 1.0 - exp(-6.0 * dt))
	var depth := -coast.bed_height(position) if position.y < 1.0 else 0.0
	speed *= clampf(1.15 - depth * 0.6, 0.35, 1.0) * pace * (1.0 - 0.55 * _brush)
	var go := Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, yaw)
	go = go.normalized() * speed if dir.length() > 0.02 else Vector3.ZERO
	var grip := 11.0 if is_on_floor() else 2.5
	velocity.x = lerpf(velocity.x, go.x, 1.0 - exp(-grip * dt))
	velocity.z = lerpf(velocity.z, go.z, 1.0 - exp(-grip * dt))
	if is_on_floor():
		if _want_jump:
			velocity.y = JUMP * (1.0 - 0.45 * limp)
			_smooth_y = position.y
	else:
		velocity.y -= GRAVITY * dt
	_want_jump = false
	# the sea pushes back once it is past your waist
	if depth > 0.85 and position.y < 0.5:
		var home := Vector3(10, 0, -4) - position
		home.y = 0
		velocity += home.normalized() * (depth - 0.85) * 60.0 * dt
	move_and_slide()
	var edge := Vector3(clampf(position.x, -146, 212), position.y, clampf(position.z, -180, 180))
	if not edge.is_equal_approx(position):
		position = edge  # cliffs stand here now; this only catches a slip through a crack

	if is_on_floor():
		if _fall_from - position.y > 4.5 and depth < 0.6:
			landed.emit(_fall_from - position.y)
		_fall_from = position.y
		_safe_wait += dt
		if _safe_wait > 0.4 and get_floor_normal().y > 0.8 and depth < 0.6:
			_safe_wait = 0.0
			_safe = position
	else:
		_fall_from = maxf(_fall_from, position.y)
	if depth > 2.0 and position.y < -0.6 and _fall_from > 6.0:
		# a leap from the cliffs is the quick way home
		place(ashore, 40.0, 4.0)
		rescued.emit("The sea carries you back to the beach.")
	elif (_fall_from - position.y > 16.0 and coast.bed_height(position) > -2.0) or (depth > 2.2 and position.y < -1.0):
		if _fall_from - position.y > 16.0:
			landed.emit(_fall_from - position.y)
		position = _safe + Vector3.UP * 0.3
		velocity = Vector3.ZERO
		_fall_from = position.y
		_smooth_y = position.y
		_from = position
		rescued.emit("Back on firm ground.")


func _process(dt: float) -> void:
	if not active:
		if still:
			_look()
		return
	var y := lerpf(_from.y, position.y, Engine.get_physics_interpolation_fraction())
	var flat := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		_bob += flat * dt * 1.55
		_smooth_y = lerpf(_smooth_y, y, 1.0 - exp(-16.0 * dt))
	else:
		_smooth_y = y
	_look()
