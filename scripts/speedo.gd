## Arcade-style gauge, bottom right: a segmented tach arc, big speed digits, the gear, and a
## drift readout (angle + running score) that pops up while you're sideways.
class_name Speedo
extends Control

const W := 128.0
const H := 96.0
const AMBER := Color(1.0, 0.72, 0.28)
const DIM := Color(0.28, 0.3, 0.27, 0.85)
const RED := Color(1.0, 0.25, 0.2)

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
	_rpm = lerpf(_rpm, want, 1.0 - exp(-10.0 * dt))
	_score_shown = lerpf(_score_shown, car.drift_score, 1.0 - exp(-12.0 * dt))
	_pop_t = maxf(_pop_t - dt, 0.0)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var c := Vector2(44, 52)
	var r := 36.0
	# tach: 26 segments over 240 degrees
	var n := 26
	var lit := int(round(_rpm * n))
	for i in n:
		var a0 := deg_to_rad(150.0 + 240.0 * i / n)
		var a1 := deg_to_rad(150.0 + 240.0 * (i + 0.72) / n)
		var col := DIM
		if i < lit:
			col = RED if i >= n - 5 else AMBER
		var pts := PackedVector2Array()
		for k in 4:
			var a := lerpf(a0, a1, k / 3.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		for k in range(3, -1, -1):
			var a := lerpf(a0, a1, k / 3.0)
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 7.0))
		draw_colored_polygon(pts, col)
	# rpm scale x1000
	for k in 9:
		var a := deg_to_rad(150.0 + 240.0 * k / 8.0)
		draw_string(font, c + Vector2(cos(a), sin(a)) * (r - 14.0) + Vector2(-3, 3), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.7, 0.7, 0.64))
	# gear in the hub
	draw_circle(c, 9.0, Color(0, 0, 0, 0.55))
	draw_string(font, c + Vector2(-4.5, 5.5), str(_gear), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, AMBER)
	# speed digits
	var spd := "%03d" % int(absf(car.speed) * 3.6)
	draw_string(font, Vector2(64, 82), spd, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.0, 0.0, 0.0, 0.7))
	draw_string(font, Vector2(63, 81), spd, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.96, 0.94, 0.86))
	draw_string(font, Vector2(98, 92), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.7, 0.7, 0.64))
	# drift readout above the gauge
	if car.drift_score > 1.0 and car.drift_amount > 0.15:
		var ang := int(rad_to_deg(absf(car.slide_angle)))
		var t := "DRIFT %2d°   %d" % [ang, int(_score_shown)]
		draw_string(font, Vector2(1, 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(0, 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	elif _pop_t > 0.0:
		var a := clampf(_pop_t / 0.5, 0.0, 1.0)
		draw_string(font, Vector2(1, 5), _pop, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.7 * a))
		draw_string(font, Vector2(0, 4), _pop, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.9, 0.5, a))
