## The gear stick on the HUD: an H-pattern gate (1 3 5 / 2 4 R), the knob in the slot you're in,
## a ghost of where the right stick is, and a little tach with the redline.
class_name ShifterHud
extends Control

const SZ := Vector2(74, 106)
var car: Car
var _knob := Vector2.ZERO
var _font: Font
const SLOT := {1: Vector2(-1, -1), 2: Vector2(-1, 1), 3: Vector2(0, -1), 4: Vector2(0, 1), 5: Vector2(1, -1), -1: Vector2(1, 1), 0: Vector2.ZERO}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	size = SZ


func _process(dt: float) -> void:
	if car == null:
		return
	visible = car.manual
	var vs := get_viewport_rect().size / InputSetup.ui_scale()
	position = Vector2(vs.x - SZ.x - 8.0, vs.y - SZ.y - 40.0)
	var tgt: Vector2 = SLOT[car.gear]
	if car.shift_stick != Vector2.ZERO:
		tgt = tgt.lerp(car.shift_stick, 0.35)               # the lever leans the way you push
	_knob = _knob.lerp(tgt, 1.0 - exp(-18.0 * dt))
	queue_redraw()


func _draw() -> void:
	var amber := Color(1.0, 0.66, 0.2)
	var dim := Color(0.55, 0.5, 0.42)
	# backing
	draw_rect(Rect2(Vector2.ZERO, SZ), Color(0.03, 0.03, 0.035, 0.62))
	draw_rect(Rect2(Vector2.ZERO, SZ), Color(0.3, 0.29, 0.27, 0.8), false, 1.0)
	# tach
	var t := clampf((car.rpm - Car.IDLE_RPM) / (Car.REDLINE - Car.IDLE_RPM), 0.0, 1.0)
	draw_rect(Rect2(6, 6, SZ.x - 12, 5), Color(0.12, 0.12, 0.12))
	draw_rect(Rect2(6 + (SZ.x - 12) * 0.85, 6, (SZ.x - 12) * 0.15, 5), Color(0.45, 0.08, 0.06))
	draw_rect(Rect2(6, 6, (SZ.x - 12) * t, 5), Color(1.0, 0.25, 0.15) if t > 0.85 else amber)
	# the gate
	var c := Vector2(SZ.x * 0.5, 47)
	var dx := 20.0
	var dy := 20.0
	var gate := Color(0.75, 0.72, 0.66, 0.9)
	draw_line(c + Vector2(-dx, 0), c + Vector2(dx, 0), gate, 3.0)
	for k in [-1, 0, 1]:
		draw_line(c + Vector2(k * dx, -dy), c + Vector2(k * dx, dy), gate, 3.0)
	for g in [1, 2, 3, 4, 5, -1]:
		var p: Vector2 = c + Vector2(SLOT[g].x * dx, SLOT[g].y * dy)
		var lab: String = "R" if g == -1 else str(g)
		var on: bool = g == car.gear
		var lp: Vector2 = p + Vector2(-3.0, (-5.0 if SLOT[g].y < 0 else 13.0))
		draw_string(_font, lp, lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, amber if on else dim)
	# the knob
	var kp := c + Vector2(_knob.x * dx, _knob.y * dy)
	draw_line(c, kp, Color(0.2, 0.2, 0.2), 2.0)
	draw_circle(kp, 5.5, Color(0.08, 0.08, 0.09))
	draw_circle(kp, 4.5, Color(0.22, 0.22, 0.24))
	draw_circle(kp + Vector2(-1.2, -1.2), 1.6, Color(0.5, 0.5, 0.52))
	var big := "N" if car.gear == 0 else ("R" if car.gear == -1 else str(car.gear))
	draw_line(Vector2(4, SZ.y - 17), Vector2(SZ.x - 4, SZ.y - 17), Color(0.3, 0.29, 0.27, 0.8), 1.0)
	draw_string(_font, Vector2(7, SZ.y - 4), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, amber)
	draw_string(_font, Vector2(24, SZ.y - 5), "%d rpm" % int(car.rpm), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)
