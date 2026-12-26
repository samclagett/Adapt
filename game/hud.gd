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
var _sure := 0.0
var _began := Vector2.ZERO
var _began_at := 0
var life: Life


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
	var low := size.y - m - edge.w
	var b := {
		"jump": Rect2(x - 76, low - 76, 76, 76),
		"place": Rect2(x - 92, y, 92, 44),
		"beauty": Rect2(x - 92 - 12 - 150, y, 150, 44),
		"bag": Rect2(size.x * 0.5 - 46, size.y - edge.w - 62, 112, 46),
	}
	var acts := life.actions()
	for i in acts.size():
		# beside the jump button when the screen is wide, above it when it is tall
		b["act%d" % i] = Rect2(x - 76 - 14 - 116, low - 66 - i * 66, 116, 56) if size.x > size.y else Rect2(x - 116, low - 76 - 72 - i * 66, 116, 56)
	return b


## ---- looking at what you carry

## The middle of the open space above the bag.
func middle() -> Vector2:
	return Vector2(size.x * 0.5, edge.y + (_grid_top() - edge.y) * 0.47)


func _cell() -> float:
	return minf(minf((size.x - 36.0 - edge.x - edge.z) / 7.0, (size.y - edge.y - edge.w) * 0.19), 92.0)


func _grid_top() -> float:
	return size.y - edge.w - 14.0 - _cell() * 2.0


## Where a hand holds its thing: 0 is the left, 1 the right.
func hand(k: int) -> Rect2:
	var s := minf((_grid_top() - edge.y) * 0.56, size.x * 0.36)
	var apart := maxf(minf(size.x * 0.27, 230.0), s * 0.5 + 4.0)
	return Rect2(middle() + Vector2((k * 2 - 1) * apart - s * 0.5, -s * 0.5), Vector2(s, s))


## One box for each thing in the bag, as wide as the room it takes.
func cells() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var c := _cell()
	var x0 := size.x * 0.5 - c * 3.5
	var at := 0
	var worn := 0
	for w in life.bag:
		var n := life.size_of(w)
		if n == 0:  # worn things hang at the side
			out.append(Rect2(size.x - edge.z - 16.0 - c - worn * c, _grid_top() - c - 8.0, c, c))
			worn += 1
			continue
		var first := at % 7
		var row := at / 7
		if first + n > 7:  # too long for the end of the row: it lies across the fold
			out.append(Rect2(x0 + (7 - n) * c, _grid_top() + row * c + c * 0.5, n * c, c))
		else:
			out.append(Rect2(x0 + first * c, _grid_top() + row * c, n * c, c))
		at += n
	if life.arms != "":
		out.append(Rect2(edge.x + 16.0, _grid_top() - c - 8.0, c, c))
	return out


func _bag_buttons() -> Dictionary:
	var b := {}
	var m := middle()
	var low := _grid_top() - 52.0
	b["close"] = Rect2(size.x - edge.z - 20 - 92, edge.y + 16, 92, 44)
	b["over"] = Rect2(edge.x + 20, size.y - edge.w - 62 if size.x > size.y else edge.y + 16, 112, 44)
	if life.left >= 0 and life.right >= 0:
		b["together"] = Rect2(m.x - 84, low, 168, 48)
	elif life.left >= 0:
		var sip: bool = life.words.things[life.held(life.left)].has("empties")
		b["down"] = Rect2(m.x - (126 if sip else 58), low, 116, 48)
		if sip:
			b["sip"] = Rect2(m.x + 10, low, 116, 48)
	return b


func _press_bag(p: Vector2) -> void:
	var b := _bag_buttons()
	for k: String in b:
		if (b[k] as Rect2).grow(6).has_point(p):
			if k != "over":
				_sure = 0.0
			match k:
				"close": life.close_bag()
				"together": life.together()
				"down": life.lay_down()
				"sip": life.sip()
				"over":
					if _sure > 0.0:
						_sure = 0.0
						life.start_over()
					else:
						_sure = 3.0
			return
	for k in 2:
		var slot := life.left if k == 0 else life.right
		if slot >= 0 and hand(k).has_point(p):
			life.put_back(slot)
			return
	var c := cells()
	for i in c.size():
		if c[i].has_point(p):
			life.choose(i)
			return


func _press(p: Vector2) -> bool:
	var b := _buttons()
	if b.jump.grow(12).has_point(p):
		walker.jump()
		return true
	var acts := life.actions()
	for i in acts.size():
		if b["act%d" % i].grow(5).has_point(p):
			acts[i][1].call()
			return true
	if b.bag.grow(8).has_point(p):
		life.open_bag()
		return true
	if b.place.grow(6).has_point(p):
		place_pressed.emit()
		return true
	if b.beauty.grow(6).has_point(p):
		beauty_pressed.emit()
		return true
	return false


## True when the press was meant for what you hold, not for walking.
func _busy(p: Vector2) -> bool:
	if life.mode == "walk":
		return false
	if life.mode == "bag":
		_press_bag(p)
	elif life.mode == "moment":
		life.end_moment()
	return true


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_touch_used = true
		var p: Vector2 = e.position
		if not playing:
			if e.pressed:
				skip_pressed.emit()
			return
		if e.pressed:
			if _busy(p) or _press(p):
				return
			if p.x < size.x * 0.45 and _stick_id == NONE:
				_stick_id = e.index
				_stick_at = p
				_stick_to = p
			elif _look_id == NONE:
				_look_id = e.index
				_look_at = p
				_began = p
				_began_at = Time.get_ticks_msec()
		elif e.index == _stick_id:
			_stick_id = NONE
			walker.push = Vector2.ZERO
		elif e.index == _look_id:
			_look_id = NONE
			if Time.get_ticks_msec() - _began_at < 350 and p.distance_to(_began) < 14.0:
				life.tap(p)
	elif e is InputEventScreenDrag and life.mode == "walk":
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
		_mouse = e.pressed and not (_busy(e.position) or _press(e.position))
		if e.pressed:
			_began = e.position
		elif e.position.distance_to(_began) < 5.0:
			life.tap(e.position)
	elif e is InputEventMouseMotion and _mouse:
		walker.turn(e.relative * 0.0036)
	elif e is InputEventKey and e.pressed and not e.echo:
		if not playing:
			skip_pressed.emit()
		elif life.mode == "moment":
			life.end_moment()
		elif e.keycode in [KEY_B, KEY_TAB, KEY_ESCAPE]:
			if life.mode == "bag":
				life.close_bag()
			elif e.keycode != KEY_ESCAPE:
				life.open_bag()
		elif e.keycode == KEY_E and not life.actions().is_empty():
			life.actions()[0][1].call()
		elif e.keycode == KEY_SPACE:
			walker.jump()


func _process(dt: float) -> void:
	_toast_left -= dt
	_title -= dt
	_hint -= dt
	_sure -= dt
	queue_redraw()


func _words(text: String, at: Vector2, px: int, alpha: float, centre := true) -> void:
	var f := get_theme_default_font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(w * 0.5 if centre else 0.0, 0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.04, 0.06, alpha * 0.45))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(INK, alpha))


## Words that wrap, centred on a place.
func _lines(text: String, at: Vector2, px: int, alpha: float, wide: float) -> float:
	var f := get_theme_default_font()
	var y := at.y
	var row := ""
	for w in text.split(" "):
		if row != "" and f.get_string_size(row + " " + w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > wide:
			_words(row, Vector2(at.x, y), px, alpha)
			y += px * 1.36
			row = w
		else:
			row = w if row == "" else row + " " + w
	_words(row, Vector2(at.x, y), px, alpha)
	return y + px * 1.36


func _count(text: String, px: int, wide: float) -> int:
	return ceili(get_theme_default_font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide * 0.97, px).y / get_theme_default_font().get_height(px))


func _pill(r: Rect2, text: String, warm := false) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.72, 0.40, 0.14, 0.62) if warm else Color(0.06, 0.07, 0.10, 0.38)
	s.set_corner_radius_all(22)
	draw_style_box(s, r)
	_words(text, r.get_center() + Vector2(0, 5.5), 16, 0.95)


func _draw() -> void:
	if _title > 0.0:
		var a := smoothstep(0.0, 1.5, _title) * smoothstep(7.0, 5.5, _title)
		_words("Adapt", size * Vector2(0.5, 0.44), 64, a)
		_words("The first coast", size * Vector2(0.5, 0.44) + Vector2(0, 34), 20, a)
	if not playing:
		_draw_toast()
		return
	_draw_thirst()
	for s: Dictionary in life.sparks:
		var a: float = 1.0 - s.t / s.life
		draw_line(s.p, s.p - s.v * 0.035, Color(1.0, 0.62 + 0.3 * a, 0.25 + 0.5 * a, a), 2.2, true)
	if life.mode in ["bag", "work"]:
		_draw_bag()
		return
	if life.mode == "moment":
		_draw_moment()
		return
	if life.mode != "walk":
		_draw_toast()
		return
	for w: Array in life.winks():
		_draw_star(w[0], w[1], w[2])
	var b := _buttons()
	_pill(b.place, "Places")
	_pill(b.beauty, info)
	_pill(b.bag, "Bag  %d" % life.used() if life.used() > 0 else "Bag")
	_draw_drop(Vector2(b.bag.position.x - 30, b.bag.get_center().y))
	var acts := life.actions()
	for i in acts.size():
		_pill(b["act%d" % i], acts[i][0], i == 0)
	if not life.target.is_empty():
		var at := walker.eye.unproject_position(life.target.mid) - Vector2(0, 26)
		_words(life.words.things[life.target.what].name, at.clamp(Vector2(90, 90), size - Vector2(90, 90)), 17, 1.0)
	_draw_toast()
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


func _draw_toast() -> void:
	if _toast_left > 0.0:
		var wide := minf(size.x - 60.0, 560.0)
		var rows := _count(_toast, 19, wide)
		# above the thumbs when the screen is tall, above the bag when it is wide
		var y := size.y * (0.70 if size.y > size.x else 0.74)
		_lines(_toast, Vector2(size.x * 0.5, y - (rows - 1) * 25.0), 19, clampf(_toast_left, 0.0, 1.0), wide)


func _draw_star(p: Vector2, a: float, r: float) -> void:
	var c := Color(1.0, 0.93, 0.74, a * 0.95)
	for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]:
		var side := Vector2(d.y, d.x) * 1.1
		draw_colored_polygon(PackedVector2Array([p - d * r, p + side, p + d * r, p - side]), c)
	draw_circle(p, r * 0.34, Color(c, a * 0.28))


## A drop that empties as you dry out.
func _draw_drop(c: Vector2) -> void:
	var full := life.water / 100.0
	var shape := PackedVector2Array()
	for i in 33:
		var q := TAU * i / 32.0
		var up := maxf(-cos(q), 0.0)
		shape.append(c + Vector2(sin(q) * 12.0 * (1.0 if up == 0.0 else 1.0 - pow(up, 2.2)), cos(q) * 12.0 + 4.0 if up == 0.0 else 4.0 - up * 21.0))
	draw_colored_polygon(shape, Color(0.06, 0.07, 0.10, 0.45))
	var top := c.y + 16.0 - 33.0 * full
	var low := PackedVector2Array([Vector2(c.x - 20, top), Vector2(c.x + 20, top), Vector2(c.x + 20, c.y + 30), Vector2(c.x - 20, c.y + 30)])
	for part in Geometry2D.intersect_polygons(shape, low):
		draw_colored_polygon(part, Color(0.36, 0.76, 0.98, 0.92) if full > 0.2 else Color(1.0, 0.55, 0.25, 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)))
	shape.append(shape[0])
	draw_polyline(shape, Color(INK, 0.75), 1.6, true)


## The edges close in when you are parched.
func _draw_thirst() -> void:
	var dry := smoothstep(24.0, 3.0, life.water)
	var a := dry * (0.86 + 0.10 * sin(Time.get_ticks_msec() * 0.0045))
	if life.mode == "fall":
		a = 1.0
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.015, 0.02, smoothstep(0.6, 2.4, life.clock)))
	if a < 0.01:
		return
	var c := size * 0.5
	var steps := 48
	for ring in 6:
		var r0 := 0.42 + ring * 0.12
		var v := PackedVector2Array()
		var col := PackedColorArray()
		for i in steps + 1:
			var d := Vector2(cos(TAU * i / steps), sin(TAU * i / steps)) * size * 0.72
			v.append(c + d * r0)
			col.append(Color(0.10, 0.045, 0.02, a * smoothstep(0.42, 1.0, r0)))
		for i in range(steps, -1, -1):
			var d := Vector2(cos(TAU * i / steps), sin(TAU * i / steps)) * size * 0.72
			v.append(c + d * (r0 + 0.12))
			col.append(Color(0.10, 0.045, 0.02, a * smoothstep(0.42, 1.0, r0 + 0.12)))
		for i in steps:
			draw_primitive(PackedVector2Array([v[i], v[i + 1], v[2 * steps - i], v[2 * steps + 1 - i]]), PackedColorArray([col[i], col[i + 1], col[2 * steps - i], col[2 * steps + 1 - i]]), PackedVector2Array())


func _box(r: Rect2, lit: bool) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 0.95, 0.85, 0.12 if lit else 0.045)
	s.set_corner_radius_all(12)
	s.set_border_width_all(1)
	s.border_color = Color(INK, 0.55 if lit else 0.16)
	draw_style_box(s, r.grow(-3))


func _draw_bag() -> void:
	var c := cells()
	var u := _cell()
	var x0 := size.x * 0.5 - u * 3.5
	for i in c.size():
		_box(c[i], i == life.left or i == life.right)
	for i in range(life.used(), life.room()):
		_box(Rect2(x0 + (i % 7) * u, _grid_top() + (i / 7) * u, u, u), false)
	if life.arms != "":
		_words("In your arms", c[-1].get_center() - Vector2(0, u * 0.5 + 6), 13, 0.8)
	if life.mode == "work":
		return
	for k in 2:
		var slot := life.left if k == 0 else life.right
		if slot >= 0:
			var r := hand(k)
			_words(life.words.things[life.held(slot)].name, Vector2(r.get_center().x, r.position.y - 4), 17, 1.0)
	var b := _bag_buttons()
	_pill(b.close, "Close")
	_pill(b.over, "Start over" if _sure <= 0.0 else "Sure?", _sure > 0.0)
	if b.has("together"):
		_pill(b.together, "Put together", true)
	if b.has("down"):
		_pill(b.down, "Put down")
	if b.has("sip"):
		_pill(b.sip, "Drink", true)
	var text := life.line
	if text == "" and life.left < 0:
		text = "Touch something to hold it."
	if text != "" and life.right < 0:
		if life.left >= 0:
			# beside the thing in your left hand, where the right hand is empty
			var r := hand(1)
			var wide := minf(size.x * 0.5 - edge.z - 24.0, 330.0)
			_lines(text, Vector2(minf(r.get_center().x, size.x - edge.z - 16.0 - wide * 0.5), r.get_center().y - (_count(text, 18, wide) - 1) * 12.0), 18, 1.0, wide)
		else:
			_lines(text, middle(), 19, 1.0, minf(size.x - 60.0, 460.0))
	elif text != "":
		_lines(text, Vector2(size.x * 0.5, edge.y + 40.0), 18, 1.0, minf(size.x - 270.0 if size.x > size.y else size.x - 50.0, 520.0))


func _draw_moment() -> void:
	var a := smoothstep(0.35, 1.2, life.clock)
	var wide := minf(size.x - 50.0 - edge.x - edge.z, 620.0)
	var y := middle().y + hand(0).size.x * 0.62 + 34.0
	_words(life.moment.title, Vector2(size.x * 0.5, y), 34, a)
	y = _lines(life.moment.line, Vector2(size.x * 0.5, y + 32), 19, a, wide)
	_lines(life.moment.fact, Vector2(size.x * 0.5, y + 6), 14, a * 0.78 * smoothstep(1.0, 2.2, life.clock), wide)
