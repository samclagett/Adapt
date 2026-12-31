class_name Hud extends Control
## Touch controls and the few words on screen. Left thumb walks, right thumb looks.

signal place_pressed
signal beauty_pressed
signal menu_changed(open: bool)
signal begin_pressed

const STICK := 62.0
const INK := Color(1, 0.97, 0.9)

var walker: Walker
var playing := false:
	set(v):
		playing = v
		queue_redraw()
var info := "" ## the picture setting, by name
var menu := false
var last_touch := 0 ## when a finger last did something, so the picture can rest in between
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
var _hint := 0.0
var _sure := 0.0
var _began := Vector2.ZERO
var _began_at := 0
var life: Life
var _water := 50.0 ## what the vessels show, easing after the truth
var _health := 100.0
var _named := 14.0 ## seconds the vessels still carry their names
var _pain := 0.0
var _dials := Dials.new()
var _drawn := false ## something was on the moving layer last time, so it must be wiped

const WATER := [Color(0.10, 0.42, 0.72), Color(0.45, 0.84, 1.0)]
const BLOOD := [Color(0.62, 0.13, 0.13), Color(1.0, 0.47, 0.36)]


func _ready() -> void:
	_fill()
	_dials.hud = self
	_dials.mouse_filter = MOUSE_FILTER_IGNORE
	_dials.set_anchors_preset(PRESET_FULL_RECT)
	_dials.show_behind_parent = true
	add_child(_dials)
	get_viewport().size_changed.connect(_fill)
	mouse_filter = MOUSE_FILTER_IGNORE


func _fill() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func say(text: String, secs := 3.5) -> void:
	_toast = text
	_toast_left = secs


func hint() -> void:
	_hint = 9.0


func _buttons() -> Dictionary:
	var m := maxf(24.0, size.x * 0.035)
	var x := size.x - m - edge.z
	var y := 20.0 + edge.y
	var low := size.y - m - edge.w
	var b := {
		"jump": Rect2(x - 76, low - 76, 76, 76),
		"water": Rect2(x - 52, y, 52, 52),
		"health": Rect2(x - 52 - 64, y, 52, 52),
		"menu": Rect2(m + edge.x, y, 46, 46),
		"bag": Rect2(size.x * 0.5 - 75, size.y - edge.w - 62, 150, 46),
	}
	if menu:
		var at := y + 56
		for k: String in ["beauty", "place", "over"]:
			b[k] = Rect2(m + edge.x, at, 212, 44)
			at += 52
	var acts := life.actions()
	for i in acts.size():
		# beside the jump button when the screen is wide, above it when it is tall
		b["act%d" % i] = Rect2(x - 76 - 14 - 116, low - 66 - i * 66, 116, 56) if size.x > size.y else Rect2(x - 116, low - 76 - 72 - i * 66, 116, 56)
	return b


## ---- looking at what you carry

## The middle of the open space above the bag.
func middle() -> Vector2:
	return Vector2(size.x * 0.5, edge.y + (_grid_top() - edge.y) * 0.47)


const COLS := 8


func _rows() -> int:
	return ceili(maxf(life.room(), life.used()) / float(COLS))


func _cell() -> float:
	return minf(minf((size.x - 24.0 - edge.x - edge.z) / COLS, (size.y - edge.y - edge.w) * (0.19 if _rows() < 2 else 0.15)), 84.0)


func _grid_top() -> float:
	return size.y - edge.w - 14.0 - _cell() * _rows()


func _wide() -> bool:
	return size.x > size.y


## Where the thing you are looking at floats.
func view() -> Rect2:
	var top := edge.y + 14.0
	var tall := _grid_top() - top
	if _wide():
		var s := minf(tall * 0.62, size.x * 0.21)
		return Rect2(edge.x + maxf(size.x * 0.145, s * 0.68) - s * 0.5, top + (tall - s) * 0.42, s, s)
	var s := size.x * 0.40
	return Rect2(edge.x + 16.0, top + 60.0 + maxf(tall - 560.0, 0.0) * 0.3, s, s)


## The words beside it: left edge, top, width.
func _said() -> Rect2:
	var v := view()
	if _wide():
		var x := v.end.x + 14.0
		return Rect2(x, v.position.y, bench().position.x - 22.0 - x, v.size.y)
	return Rect2(v.end.x + 12.0, v.position.y, size.x - edge.z - 16.0 - v.end.x - 12.0, v.size.y)


## The place where things are laid out to make something from them.
func bench() -> Rect2:
	if _wide():
		var w := minf(size.x * 0.36, 340.0)
		var top := edge.y + 68.0
		return Rect2(size.x - edge.z - 16.0 - w, top, w, minf(_grid_top() - 12.0 - top, 210.0))
	var h := minf(206.0, _grid_top() - view().end.y - 72.0)
	return Rect2(edge.x + 14.0, _grid_top() - h - 14.0, size.x - edge.x - edge.z - 28.0, h)


func slot(k: int) -> Rect2:
	var b := bench()
	var c := minf((b.size.x - 24.0) / Life.TRAY, b.size.y - 100.0)
	return Rect2(b.get_center().x + (k - Life.TRAY * 0.5) * c, b.position.y + 34.0, c, c)


func moment_size() -> float:
	return minf((_grid_top() - edge.y) * 0.56, size.x * 0.36)


## One box for each thing in the bag, as wide as the room it takes.
func cells() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var c := _cell()
	var x0 := size.x * 0.5 - c * COLS * 0.5
	var at := 0
	var worn := 0
	for w in life.bag:
		var n := life.size_of(w)
		if n == 0:  # worn things hang at the side
			out.append(Rect2(size.x - edge.z - 16.0 - c - worn * c, _grid_top() - c - 8.0, c, c))
			worn += 1
			continue
		var first := at % COLS
		var row := at / COLS
		if first + n > COLS and row + 1 < _rows():  # too long for the end of the row: it lies across the fold
			out.append(Rect2(x0 + (COLS - n) * c, _grid_top() + row * c + c * 0.5, n * c, c))
		else:
			out.append(Rect2(x0 + first * c, _grid_top() + row * c, n * c, c))
		at += n
	if life.arms != "":
		out.append(Rect2(edge.x + 16.0, _grid_top() - c - 8.0, c, c))
	return out


func _bag_buttons() -> Dictionary:
	var b := {}
	b["close"] = Rect2(size.x - edge.z - 16 - 92, edge.y + 14, 92, 44)
	var n := bench()
	if life.tray.size() > 1:
		b["craft"] = Rect2(n.get_center().x - 74, n.end.y - 58, 148, 46)
	if life.pick < 0:
		return b
	var acts := []
	if life.tray.has(life.pick):
		acts.append("back")
	elif life.tray.size() < Life.TRAY:
		acts.append("lay")
	if life.words.things[life.held(life.pick)].has("empties"):
		acts.append("sip")
	acts.append("down")
	var v := view()
	var x := v.position.x if not _wide() else edge.x + 16.0
	var y := v.end.y + 12.0 if not _wide() else _grid_top() - 54.0
	for k: String in acts:
		var w := 132.0 if k == "lay" else 104.0
		b[k] = Rect2(x, y, w, 44)
		x += w + 8.0
	return b


func _press_bag(p: Vector2) -> void:
	var b := _bag_buttons()
	for k: String in b:
		if (b[k] as Rect2).grow(5).has_point(p):
			match k:
				"close": life.close_bag()
				"craft": life.craft()
				"lay": life.lay_out()
				"back": life.take_back(life.pick)
				"down": life.lay_down()
				"sip": life.sip()
			return
	for k in Life.TRAY:
		if slot(k).has_point(p):
			if k < life.tray.size():
				life.take_back(life.tray[k])
			else:
				life.lay_out()
			return
	var c := cells()
	for i in c.size():
		if c[i].has_point(p):
			life.choose(i)
			return


func _press(p: Vector2) -> bool:
	var b := _buttons()
	if b.menu.grow(8).has_point(p):
		_open_menu(not menu)
		return true
	if menu:
		if b.beauty.grow(3).has_point(p):
			beauty_pressed.emit()
		elif b.place.grow(3).has_point(p):
			place_pressed.emit()
		elif b.over.grow(3).has_point(p):
			if _sure > 0.0:
				_sure = 0.0
				_open_menu(false)
				life.start_over()
			else:
				_sure = 3.0
		else:
			_open_menu(false)
		return true
	for k: String in ["water", "health"]:
		if b[k].grow(5).has_point(p):
			_named = 4.0
			say(_how(k), 3.0)
			return true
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


func _open_menu(on: bool) -> void:
	menu = on
	_sure = 0.0
	walker.push = Vector2.ZERO
	menu_changed.emit(on)


func ouch() -> void:
	_pain = 1.0


## In words, for anyone who taps to ask.
func _how(what: String) -> String:
	if what == "health" and life.wounds.get("limp", 0.0) > 0.15:
		return "Your ankle is swollen. It wants rest, or something stiff to hold it."
	if what == "health" and life.wounds.get("burn", 0.0) > 0.15:
		return "Your arm is burnt. Something cold and wet would help it."
	var v := life.water if what == "water" else life.health
	var lines := ["You are drying out. Find sweet water now.", "You are thirsty.", "You could drink.", "You have drunk well."] if what == "water" else ["You can barely stand.", "You are hurt. Drink, and it mends.", "A few bruises.", "You feel strong."]
	return lines[0 if v < 15 else 1 if v < 45 else 2 if v < 80 else 3]


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventMouseMotion and not _mouse):
		last_touch = Time.get_ticks_msec()
	if e is InputEventScreenTouch:
		_touch_used = true
		var p: Vector2 = e.position
		if not playing:
			if e.pressed:
				begin_pressed.emit()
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
				begin_pressed.emit()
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
			begin_pressed.emit()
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
	_hint -= dt
	_sure -= dt
	_pain = move_toward(_pain, 0.0, dt * 1.6)
	if playing:
		_named -= dt
		_water = lerpf(_water, life.water, 1.0 - exp(-3.0 * dt))
		_health = lerpf(_health, life.health, 1.0 - exp(-5.0 * dt))
	# the moving layer is only drawn while there is something on it
	var busy: bool = not playing or life.mode != "walk" or menu or _toast_left > -0.1 or _hint > -0.1 or _pain > 0.0 or _stick_id != NONE or life.water < 25.0 \
		or not life.sparks.is_empty() or not life.actions().is_empty() or not life.winks().is_empty()
	if busy or _drawn:
		queue_redraw()
	_drawn = busy


func _words(text: String, at: Vector2, px: int, alpha: float, centre := true) -> void:
	var f := get_theme_default_font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(w * 0.5 if centre else 0.0, 0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.04, 0.06, alpha * 0.45))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(INK, alpha))


## Words that wrap, centred on a place.
func _lines(text: String, at: Vector2, px: int, alpha: float, wide: float, centre := true) -> float:
	var f := get_theme_default_font()
	var y := at.y
	var row := ""
	for w in text.split(" "):
		if row != "" and f.get_string_size(row + " " + w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > wide:
			_words(row, Vector2(at.x, y), px, alpha, centre)
			y += px * 1.36
			row = w
		else:
			row = w if row == "" else row + " " + w
	_words(row, Vector2(at.x, y), px, alpha, centre)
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
	if not playing:
		_draw_toast()
		return
	_draw_thirst()
	if _pain > 0.0 and life.mode == "walk":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.05, 0.02, 0.22 * _pain * _pain))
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
	if menu:
		_pill(b.beauty, "Picture: " + info)
		_pill(b.place, "Next place")
		_pill(b.over, "Start over" if _sure <= 0.0 else "Sure? Tap again", _sure > 0.0)
	var acts := life.actions()
	for i in acts.size():
		_pill(b["act%d" % i], acts[i][0], i == 0)
	_draw_toast()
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
	var x0 := size.x * 0.5 - u * COLS * 0.5
	for i in c.size():
		_box(c[i], i == life.pick)
		if life.tray.has(i):  # its place is kept while it lies on the bench
			draw_arc(c[i].get_center(), 5.0, 0, TAU, 20, Color(1.0, 0.86, 0.62, 0.6), 1.5, true)
	for i in range(life.used(), life.room()):
		_box(Rect2(x0 + (i % COLS) * u, _grid_top() + (i / COLS) * u, u, u), false)
	if life.arms != "":
		_words("In your arms", c[-1].get_center() - Vector2(0, u * 0.5 + 6), 13, 0.8)
	if life.mode == "work":
		return
	var n := bench()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1.0, 0.80, 0.52, 0.07)
	s.set_corner_radius_all(18)
	s.set_border_width_all(1)
	s.border_color = Color(1.0, 0.84, 0.62, 0.28)
	draw_style_box(s, n)
	_words("Handcraft", Vector2(n.get_center().x, n.position.y + 23), 16, 0.95)
	for k in Life.TRAY:
		_box(slot(k), k < life.tray.size())
		if k == life.tray.size():
			var m := slot(k).get_center()
			var a := 0.75 if life.pick >= 0 and not life.tray.has(life.pick) else 0.35
			draw_line(m - Vector2(8, 0), m + Vector2(8, 0), Color(INK, a), 2.0, true)
			draw_line(m - Vector2(0, 8), m + Vector2(0, 8), Color(INK, a), 2.0, true)
	var b := _bag_buttons()
	_pill(b.close, "Close")
	if b.has("craft"):
		_pill(b.craft, "Make", true)
	else:
		_words("Add two things or more", Vector2(n.get_center().x, n.end.y - 28), 14, 0.7)
	for pair: Array in [["lay", "Add to craft"], ["back", "Take out"], ["sip", "Drink"], ["down", "Put down"]]:
		if b.has(pair[0]):
			_pill(b[pair[0]], pair[1], pair[0] == "lay")
	var r := _said()
	if life.pick >= 0:
		var thing: Dictionary = life.words.things[life.held(life.pick)]
		var y := r.position.y + (18.0 if _wide() else 26.0)
		y = _lines(thing.name, Vector2(r.position.x, y), 20, 1.0, r.size.x, false)
		_lines(life.line if life.line != "" else thing.look, Vector2(r.position.x, y + 4.0), 16, 0.92, r.size.x, false)
	else:
		var text: String = life.line if life.line != "" else "Touch a thing to look at it."
		var wide := bench().position.x - edge.x - 60.0 if _wide() else size.x - 50.0
		_lines(text, Vector2(edge.x + 30.0 + wide * 0.5 if _wide() else size.x * 0.5, view().get_center().y), 18, 1.0, wide)


func _draw_moment() -> void:
	var a := smoothstep(0.35, 1.2, life.clock)
	var wide := minf(size.x - 50.0 - edge.x - edge.z, 620.0)
	var y := middle().y + moment_size() * 0.62 + 34.0 if life._result != "" else size.y * 0.40
	_words(life.moment.title, Vector2(size.x * 0.5, y), 34, a)
	y = _lines(life.moment.line, Vector2(size.x * 0.5, y + 32), 19, a, wide)
	_lines(life.moment.fact, Vector2(size.x * 0.5, y + 6), 14, a * 0.78 * smoothstep(1.0, 2.2, life.clock), wide)
