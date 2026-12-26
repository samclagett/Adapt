class_name Hud extends Control
## Touch controls and the few words on screen. Left thumb walks, right thumb looks.

signal place_pressed
signal beauty_pressed
signal skip_pressed

const STICK := 62.0
const INK := Color(1, 0.97, 0.9)

var walker: Walker
var playing := false:
	set(v):
		playing = v
		queue_redraw()
var info := ""
var edge := Vector4.ZERO ## room to leave for the notch and home bar: left, top, right, bottom
const NONE := -9223372036854775807 # Safari's own touch numbers can be negative
var _stick_id := NONE
var _stick_at := Vector2.ZERO
var _stick_to := Vector2.ZERO
var _look_id := NONE
var _look_at := Vector2.ZERO
var _mouse := false
var _touch_used := false
var _toast := ""
var _toast_left := 0.0
var _title := 0.0
var _hint := 0.0


func _ready() -> void:
	_fill()
	get_viewport().size_changed.connect(_fill)
	mouse_filter = MOUSE_FILTER_IGNORE


func _fill() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func say(text: String, secs := 3.5) -> void:
	_toast = text
	_toast_left = secs


func title() -> void:
	_title = 7.0


func hint() -> void:
	_hint = 9.0


func _buttons() -> Dictionary:
	var m := maxf(24.0, size.x * 0.035)
	var x := size.x - m - edge.z
	var y := 20.0 + edge.y
	return {
		"jump": Rect2(x - 76, size.y - m - edge.w - 76, 76, 76),
		"place": Rect2(x - 92, y, 92, 44),
		"beauty": Rect2(x - 92 - 12 - 150, y, 150, 44),
	}


func _press(p: Vector2) -> bool:
	var b := _buttons()
	if b.jump.grow(12).has_point(p):
		walker.jump()
		return true
	if b.place.grow(6).has_point(p):
		place_pressed.emit()
		return true
	if b.beauty.grow(6).has_point(p):
		beauty_pressed.emit()
		return true
	return false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_touch_used = true
		var p: Vector2 = e.position
		if not playing:
			if e.pressed:
				skip_pressed.emit()
			return
		if e.pressed:
			if _press(p):
				return
			if p.x < size.x * 0.45 and _stick_id == NONE:
				_stick_id = e.index
				_stick_at = p
				_stick_to = p
			elif _look_id == NONE:
				_look_id = e.index
				_look_at = p
		elif e.index == _stick_id:
			_stick_id = NONE
			walker.push = Vector2.ZERO
		elif e.index == _look_id:
			_look_id = NONE
	elif e is InputEventScreenDrag:
		if e.index == _stick_id:
			_stick_to = e.position
			var d := _stick_to - _stick_at
			if d.length() > STICK * 1.35:  # the ring follows a wandering thumb
				_stick_at = _stick_to - d.normalized() * STICK * 1.35
			walker.push = (d / STICK).limit_length(1.0)
		elif e.index == _look_id:
			# not e.relative: on the web Godot measures it from whichever finger moved last
			walker.turn((e.position - _look_at) * 0.0052)
			_look_at = e.position
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not _touch_used:
		if not playing:
			if e.pressed:
				skip_pressed.emit()
			return
		_mouse = e.pressed and not _press(e.position)
	elif e is InputEventMouseMotion and _mouse:
		walker.turn(e.relative * 0.0036)
	elif e is InputEventKey and e.pressed and not e.echo:
		if not playing:
			skip_pressed.emit()
		elif e.keycode == KEY_SPACE:
			walker.jump()


func _process(dt: float) -> void:
	_toast_left -= dt
	_title -= dt
	_hint -= dt
	queue_redraw()


func _words(text: String, at: Vector2, px: int, alpha: float, centre := true) -> void:
	var f := get_theme_default_font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(w * 0.5 if centre else 0.0, 0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.04, 0.06, alpha * 0.45))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(INK, alpha))


func _pill(r: Rect2, text: String) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.07, 0.10, 0.38)
	s.set_corner_radius_all(22)
	draw_style_box(s, r)
	_words(text, r.get_center() + Vector2(0, 5.5), 16, 0.95)


func _draw() -> void:
	if _title > 0.0:
		var a := smoothstep(0.0, 1.5, _title) * smoothstep(7.0, 5.5, _title)
		_words("Adapt", size * Vector2(0.5, 0.44), 64, a)
		_words("The first coast", size * Vector2(0.5, 0.44) + Vector2(0, 34), 20, a)
	if _toast_left > 0.0:
		_words(_toast, size * Vector2(0.5, 0.80), 20, clampf(_toast_left, 0.0, 1.0))
	if not playing:
		return
	var b := _buttons()
	_pill(b.place, "Places")
	_pill(b.beauty, info)
	draw_circle(b.jump.get_center(), 36, Color(0.06, 0.07, 0.10, 0.30))
	draw_arc(b.jump.get_center(), 36, 0, TAU, 48, Color(INK, 0.55), 1.5, true)
	_words("Jump", b.jump.get_center() + Vector2(0, 5.5), 15, 0.9)
	if _stick_id != NONE:
		draw_arc(_stick_at, STICK, 0, TAU, 56, Color(INK, 0.4), 1.5, true)
		draw_circle(_stick_at + (_stick_to - _stick_at).limit_length(STICK), 24, Color(INK, 0.45))
	if _hint > 0.0:
		var h := clampf(_hint, 0.0, 1.0)
		var tall := size.y > size.x
		var touch := DisplayServer.is_touchscreen_available()
		_words("Walk: slide your left thumb" if touch else "Walk: W A S D, Shift to run", Vector2(size.x * 0.5, size.y * 0.60) if tall else Vector2(size.x * 0.24, size.y * 0.66), 18, h)
		_words("Look: slide your right thumb" if touch else "Look: drag with the mouse", Vector2(size.x * 0.5, size.y * 0.60 + 30) if tall else Vector2(size.x * 0.72, size.y * 0.66), 18, h)
