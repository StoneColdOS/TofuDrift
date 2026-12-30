## Arcade-style gauge, bottom right: a segmented tach arc, big speed digits, the gear, and a
## drift readout (angle + running score) that pops up while you're sideways.
class_name Speedo
extends Control

const W := 154.0
const H := 92.0
const GREEN := Color(0.42, 1.0, 0.5)          # old-school green backlight
const GREEN_DIM := Color(0.25, 0.62, 0.32)
const NEEDLE := Color(1.0, 0.5, 0.15)

var car: Car
var _rpm := 0.0
var _gear := 1
var _pop := ""
var _pop_t := 0.0
var _score_shown := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, H)
	car.drift_ended.connect(func(sc: float) -> void:
		_pop = "NICE  +%d" % int(sc) if sc < 400.0 else "GREAT  +%d" % int(sc)
		_pop_t = 1.8)


func _process(dt: float) -> void:
	var vp := get_viewport_rect().size / InputSetup.ui_scale()
	position = Vector2(vp.x - W - 6.0, vp.y - H - 30.0)
	# automatic box: work out the gear and revs from road speed
	var v := absf(car.speed)
	var lo := 0.0
	_gear = Car.GEAR_TOP.size()
	for i in Car.GEAR_TOP.size():
		if v < Car.GEAR_TOP[i] * 0.97:
			_gear = i + 1
			break
		lo = Car.GEAR_TOP[i] * 0.62
	var top: float = Car.GEAR_TOP[_gear - 1]
	var frac := clampf((v - lo) / maxf(top - lo, 0.1), 0.0, 1.0)
	var want := 0.12 + 0.86 * frac * (0.7 + 0.3 * car.throttle_in)
	if car.drift_amount > 0.3:
		want = maxf(want, 0.72 + 0.2 * car.throttle_in)   # a drift sits high in the revs
	_rpm = lerpf(_rpm, want * 0.95, 1.0 - exp(-10.0 * dt))
	_score_shown = lerpf(_score_shown, car.drift_score, 1.0 - exp(-12.0 * dt))
	_pop_t = maxf(_pop_t - dt, 0.0)
	queue_redraw()


func _dial(c: Vector2, r: float, frac: float, labels: Array, red_from: float, title: String) -> void:
	var font := ThemeDB.fallback_font
	# face: black with a faint green backlight bleeding through
	draw_circle(c, r + 3.0, Color(0.05, 0.06, 0.05, 0.92))
	draw_arc(c, r + 3.0, 0.0, TAU, 48, Color(0.22, 0.24, 0.22), 1.5, true)
	draw_circle(c, r, Color(0.02, 0.07, 0.03, 0.95))
	draw_circle(c, r * 0.8, Color(0.1, 0.5, 0.2, 0.06))
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	# red zone
	if red_from < 1.0:
		draw_arc(c, r - 3.0, a0 + sweep * red_from, a0 + sweep, 16, Color(0.9, 0.18, 0.12, 0.9), 2.5, true)
	# ticks: majors on the labels, minors between
	var majors := labels.size() - 1
	for k in majors * 2 + 1:
		var a := a0 + sweep * k / float(majors * 2)
		var d := Vector2(cos(a), sin(a))
		var long := k % 2 == 0
		draw_line(c + d * (r - (6.0 if long else 4.0)), c + d * (r - 1.5), GREEN if long else GREEN_DIM, 1.4 if long else 1.0, true)
	for k in labels.size():
		var a := a0 + sweep * k / float(majors)
		var p := c + Vector2(cos(a), sin(a)) * (r - 11.0)
		var t := str(labels[k])
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
		draw_string(font, p + Vector2(-tw * 0.5, 2.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, GREEN)
	var ttw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 5).x
	draw_string(font, c + Vector2(-ttw * 0.5, -r * 0.36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, GREEN_DIM)
	# needle: orange, with a faint glow and a black cap
	var na := a0 + sweep * clampf(frac, 0.0, 1.03)
	var nd := Vector2(cos(na), sin(na))
	draw_line(c - nd * 4.0, c + nd * (r - 3.0), Color(1.0, 0.45, 0.1, 0.25), 3.5, true)
	draw_line(c - nd * 4.0, c + nd * (r - 3.0), NEEDLE, 1.6, true)
	draw_circle(c, 3.2, Color(0.08, 0.08, 0.08))
	draw_arc(c, 3.2, 0.0, TAU, 12, Color(0.3, 0.3, 0.3), 1.0, true)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# hooded housing
	draw_rect(Rect2(0, 12, W, H - 12), Color(0.03, 0.035, 0.03, 0.78))
	draw_rect(Rect2(0, 12, W, H - 12), Color(0.2, 0.22, 0.2, 0.9), false, 1.0)
	_dial(Vector2(34, 52), 28.0, _rpm, [0, 1, 2, 3, 4, 5, 6, 7, 8], 0.8, "x1000 r/min")
	_dial(Vector2(W - 40, 50), 34.0, absf(car.speed) * 3.6 / 180.0, [0, 20, 40, 60, 80, 100, 120, 140, 160, 180], 1.0, "km/h")
	# gear in the tach face, digital speed in the speedo face (green LCD windows)
	var tc := Vector2(34, 52)
	var g := Rect2(tc + Vector2(-6, 9), Vector2(12, 12))
	draw_rect(g, Color(0.0, 0.08, 0.02, 0.95)); draw_rect(g, Color(0.2, 0.3, 0.2), false, 1.0)
	draw_string(font, g.position + Vector2(2.5, 10), str(_gear), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GREEN)
	var sc := Vector2(W - 40, 50)
	var d := Rect2(sc + Vector2(-11, 11), Vector2(22, 11))
	draw_rect(d, Color(0.0, 0.08, 0.02, 0.95)); draw_rect(d, Color(0.2, 0.3, 0.2), false, 1.0)
	draw_string(font, d.position + Vector2(2.5, 9), "%03d" % int(absf(car.speed) * 3.6), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GREEN)
	# drift readout above the cluster, same green glow
	if car.drift_score > 1.0 and car.drift_amount > 0.15:
		var ang := int(rad_to_deg(absf(car.slide_angle)))
		var t := "DRIFT %2d°   %d" % [ang, int(_score_shown)]
		draw_string(font, Vector2(1, 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(0, 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREEN)
	elif _pop_t > 0.0:
		var a := clampf(_pop_t / 0.5, 0.0, 1.0)
		draw_string(font, Vector2(1, 9), _pop, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.7 * a))
		draw_string(font, Vector2(0, 8), _pop, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 1.0, 0.7, a))
