class_name Dials extends Control
## The round glasses for health and water, and the buttons that never move. They are kept apart from the rest of the screen
## because drawing smooth round shapes anew is costly: ten times a second is plenty for these.

var hud: Hud
var _wait := 0.0


func _process(dt: float) -> void:
	visible = hud.playing and hud.life.mode == "walk"
	_wait -= dt
	if visible and (_wait <= 0.0 or hud._pain > 0.0):
		_wait = 0.1
		queue_redraw()


func _draw() -> void:
	var b := hud._buttons()
	_draw_vitals(b)
	_draw_bag_button(b.bag)
	_round(b.menu)
	for i in 3:
		var c: Vector2 = b.menu.get_center() + Vector2(0, (i - 1) * 6.5)
		draw_line(c - Vector2(8.5, 0), c + Vector2(8.5, 0), Color(Hud.INK, 0.9), 2.0, true)
	_round(Rect2(b.jump.get_center() - Vector2(36, 36), Vector2(72, 72)))
	var j: Vector2 = b.jump.get_center()
	draw_polyline(PackedVector2Array([j + Vector2(-13, 5), j + Vector2(0, -9), j + Vector2(13, 5)]), Color(Hud.INK, 0.92), 3.0, true)


func _name(text: String, at: Vector2, px: int, alpha: float) -> void:
	var f := get_theme_default_font()
	var p := at - Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.04, 0.06, alpha * 0.45))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Hud.INK, alpha))


## Dark glass with a fine bright rim, shared by every round control.
func _round(r: Rect2) -> void:
	var c := r.get_center()
	var q := r.size.x * 0.5
	draw_circle(c, q, Color(0.05, 0.06, 0.09, 0.40), true, -1.0, true)
	draw_arc(c, q, 0, TAU, 56, Color(Hud.INK, 0.38), 1.4, true)


## Your bag: one small bead for every place in it, bright where something is.
func _draw_bag_button(r: Rect2) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.06, 0.09, 0.40)
	s.set_corner_radius_all(23)
	s.set_border_width_all(1)
	s.border_color = Color(Hud.INK, 0.34)
	draw_style_box(s, r)
	_name("Bag", Vector2(r.position.x + 32, r.get_center().y + 5.5), 16, 0.95)
	var n := hud.life.room()
	var rows := ceili(n / 8.0)
	for i in n:
		var c := Vector2(r.position.x + 60 + (i % 8) * 10.4, r.get_center().y + (i / 8 - (rows - 1) * 0.5) * 11.0)
		if i < hud.life.used():
			draw_circle(c, 3.7, Color(1.0, 0.86, 0.62, 0.98), true, -1.0, true)
		else:
			draw_arc(c, 3.2, 0, TAU, 16, Color(Hud.INK, 0.45), 1.1, true)


func _draw_vitals(b: Dictionary) -> void:
	_vessel(b.health, hud._health / 100.0, Hud.BLOOD, false, maxf(hud._pain, smoothstep(30.0, 10.0, hud.life.health)), hud.life.ceiling() / 100.0)
	_vessel(b.water, hud._water / 100.0, Hud.WATER, true, smoothstep(30.0, 10.0, hud.life.water), 1.0)
	var a := clampf(hud._named, 0.0, 1.0)
	if a > 0.0:
		_name("Health", b.health.get_center() + Vector2(0, 45), 13, a * 0.9)
		_name("Water", b.water.get_center() + Vector2(0, 45), 13, a * 0.9)


## A small round glass with living liquid in it. The level is the whole message; the sign inside says what it holds.
func _vessel(r: Rect2, level: float, tones: Array, wet: bool, alarm: float, top_at: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var beat := alarm * (0.5 + 0.5 * sin(t * 6.0))
	var c := r.get_center()
	var q := r.size.x * 0.5 * (1.0 + 0.07 * beat)
	draw_circle(c, q + 3.0, Color(0.03, 0.035, 0.05, 0.30), true, -1.0, true)
	draw_circle(c, q, Color(0.05, 0.06, 0.09, 0.50), true, -1.0, true)
	var inner := q - 3.2
	var sway := clampf(Vector2(hud.walker.velocity.x, hud.walker.velocity.z).length() / 8.0, 0.0, 1.0)
	for layer in 2:  # a paler wave behind, the body of it in front
		var top := PackedVector2Array()
		var low := PackedVector2Array()
		for i in 29:
			var x := lerpf(-inner, inner, i / 28.0) * 0.999
			var h := sqrt(inner * inner - x * x)
			var y := inner * (1.0 - 2.0 * clampf(level, 0.0, 1.0)) + (1.0 + 1.5 * sway) * sin(x * 0.17 + t * (2.1 - layer * 3.7) + layer * 2.0) - (1.6 if layer == 0 else 0.0)
			y = maxf(y, -h)
			if y < h - 0.05:
				top.append(c + Vector2(x, y))
				low.append(c + Vector2(x, h))
		if top.size() > 1:
			var up: Color = Color(tones[1], 0.45 if layer == 0 else 0.95)
			var under: Color = Color(tones[1], 0.45) if layer == 0 else Color(tones[0], 0.95)
			var ink := PackedColorArray()
			for i in top.size() * 2:
				ink.append(up if i < top.size() else under)
			low.reverse()
			draw_polygon(top + low, ink)
	if top_at < 0.95:  # an injury: this much stays out of reach until it mends
		var h := inner * (1.0 - 2.0 * top_at)
		for i in 5:
			var y := h - 3.0 - i * 4.4
			if y > -inner:
				var w := sqrt(inner * inner - y * y) * 0.86
				draw_line(c + Vector2(-w, y + 1.6), c + Vector2(w, y - 1.6), Color(0.93, 0.80, 0.62, 0.62), 2.0, true)
	# glass: a bright rim, a soft window of light, and a warning colour when it runs low
	draw_arc(c, q - 1.0, 0, TAU, 64, Color(Hud.INK, 0.60).lerp(Color(1.0, 0.55, 0.25, 1.0), beat), 1.8 + 1.4 * beat, true)
	draw_arc(c, inner - 3.0, PI * 1.12, PI * 1.45, 12, Color(1, 1, 1, 0.55), 2.2, true)
	var sign := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		if wet:
			var up := maxf(-cos(a), 0.0)
			sign.append(c + Vector2(sin(a) * 6.6 * (1.0 if up == 0.0 else 1.0 - pow(up, 2.2)), cos(a) * 6.6 + 2.6 if up == 0.0 else 2.6 - up * 12.5))
		else:
			sign.append(c + Vector2(pow(sin(a), 3.0) * 8.6, 0.2 - (13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a)) * 0.54))
	draw_colored_polygon(sign.slice(0, 40), Color(Hud.INK, 0.94))
