## Top-down inset of the order riding in the car (bento box or ramen bowl).
## The food slides with g-forces (hard left = everything slides right) and hard driving wrecks it:
## sustained big g, sudden snaps and off-road rumble all add damage. Four looks: PERFECT..RUINED.
## Everything is drawn with simple shapes so it stays crunchy at PS1 resolution.
class_name FoodBox
extends Control

const W := 76.0
const H := 66.0
const STAGES := ["PERFECT", "FINE", "MESSY", "RUINED"]
const STAGE_AT := [0.0, 0.2, 0.45, 0.75]
const STAGE_COL := [Color(0.5, 1.0, 0.6), Color(0.95, 0.9, 0.45), Color(1.0, 0.6, 0.25), Color(1.0, 0.3, 0.3)]

## Tuning. Accelerations are m/s^2 in the car's frame.
const G_SAFE := 13.0            # sustained g below this does nothing
const G_RATE := 0.0035          # damage per second per m/s^2 over G_SAFE
const JERK_SAFE := 90.0         # sudden snaps (m/s^3) above this hurt
const JERK_RATE := 0.00006
const PX_PER_G := 0.42          # how far food slides per m/s^2

signal stage_changed(stage: int)

var kind := "bento"
var rate := 1.0          # damage multiplier (demo captures use --food-fast)
var damage := 0.0
var stage := 0

var _slosh := Vector2.ZERO
var _slosh_v := Vector2.ZERO
var _acc := Vector2.ZERO
var _shake := 0.0
var _sh := Vector2.ZERO
var _items: Array = []
var _spill: Array = []
var _title: Label
var _cond: Label
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var panel := Panel.new()
	panel.size = Vector2(W, H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.07, 0.88)
	sb.border_color = Color(0.3, 0.9, 1.0)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	panel.show_behind_parent = true
	add_child(panel)
	_title = _label(Vector2(4, 0), Color(0.4, 0.95, 1.0))
	_cond = _label(Vector2(40, 0), STAGE_COL[0])
	_cond.size = Vector2(32, 10)
	_cond.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	new_order(kind)


func _label(pos: Vector2, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", 7)
	l.add_theme_color_override("font_color", col)
	add_child(l)
	return l


## Fresh order: resets damage and lays the food out neatly.
func new_order(what: String) -> void:
	kind = what
	damage = 0.0
	stage = 0
	_slosh = Vector2.ZERO
	_slosh_v = Vector2.ZERO
	_rng.seed = 77 if kind == "bento" else 91
	_items.clear()
	_spill.clear()
	if kind == "bento":
		_layout_bento()
	else:
		_layout_ramen()
	_title.text = "BENTO" if kind == "bento" else "RAMEN"
	_cond.text = STAGES[0]
	_cond.add_theme_color_override("font_color", STAGE_COL[0])
	queue_redraw()


## accel: car-frame acceleration (x = to the right, y = forward), m/s^2.
func feed(accel: Vector2, dt: float) -> void:
	if dt <= 0.0:
		return
	var jerk := (accel - _acc).length() / dt
	_acc = _acc.lerp(accel, 1.0 - exp(-12.0 * dt))
	var g := _acc.length()
	if g > G_SAFE:
		damage += (g - G_SAFE) * G_RATE * rate * dt
	if jerk > JERK_SAFE:
		damage += minf(jerk - JERK_SAFE, 400.0) * JERK_RATE * rate * dt
		_shake = maxf(_shake, 1.0)
	# Screen: car forward is up. Turning left pushes food right; braking pushes it up.
	var target := Vector2(-_acc.x, _acc.y) * PX_PER_G
	var stiff := 38.0 if kind == "bento" else 22.0
	var damp := 7.0 if kind == "bento" else 2.6
	_slosh_v += ((target - _slosh) * stiff - _slosh_v * damp) * dt
	_slosh += _slosh_v * dt
	_slosh = _slosh.limit_length(9.0)
	_shake = move_toward(_shake, 0.0, dt * 4.0)
	_update_stage()
	queue_redraw()


## Direct knock (off-road rumble, a bang): amount is damage added.
func bump(amount: float) -> void:
	damage += amount
	_shake = 1.0
	_slosh_v += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 40.0
	_update_stage()


func _update_stage() -> void:
	damage = clampf(damage, 0.0, 1.0)
	var s := 0
	for i in STAGE_AT.size():
		if damage >= STAGE_AT[i]:
			s = i
	if s != stage:
		stage = s
		_cond.text = STAGES[s]
		_cond.add_theme_color_override("font_color", STAGE_COL[s])
		_shake = 1.0
		stage_changed.emit(s)


# ---------------------------------------------------------------- layouts

## Item: {pos, area (Rect2 it normally stays in), mob (how much it slides), escape (damage
## at which it gets flung out of its spot), fling (where it lands), draw (Callable)}
func _item(pos: Vector2, area: Rect2, mob: float, escape: float, draw: Callable) -> void:
	var fling := Vector2(_rng.randf_range(10, 66), _rng.randf_range(16, 60))
	_items.append({"pos": pos, "area": area, "mob": mob, "escape": escape, "fling": fling, "draw": draw})


func _layout_bento() -> void:
	var rice := Rect2(8, 15, 27, 44)
	var top := Rect2(37, 15, 31, 20)
	var bl := Rect2(37, 37, 15, 22)
	var br := Rect2(53, 37, 15, 22)
	# rice is one slab that shifts as a lump, sesame + plum ride on it
	_item(rice.get_center(), rice.grow(-1), 0.25, 2.0, _draw_rice)
	_item(rice.get_center() + Vector2(0, -2), rice.grow(-4), 0.35, 0.82, _draw_plum)
	for k in 4:
		_item(top.position + Vector2(5 + (k % 2) * 7, 5 + (k / 2) * 7), top.grow(-3), 0.9, 0.4 + 0.12 * k, _draw_tofu)
	_item(top.position + Vector2(22, 6), top.grow(-3), 0.8, 0.55, _draw_egg_roll)
	_item(top.position + Vector2(22, 14), top.grow(-3), 0.8, 0.7, _draw_egg_roll)
	for k in 3:
		_item(bl.position + Vector2(4 + k * 4, 7), bl.grow(-2), 1.0, 0.5 + 0.1 * k, _draw_pickle)
	_item(bl.position + Vector2(8, 16), bl.grow(-2), 1.0, 0.62, _draw_takuan)
	_item(br.position + Vector2(5, 6), br.grow(-3), 0.9, 0.48, _draw_broccoli)
	_item(br.position + Vector2(10, 15), br.grow(-3), 1.0, 0.36, _draw_sausage)
	for k in 46:   # rice grains and soy drops that appear as it gets wrecked
		var p := Vector2(_rng.randf_range(8, 68), _rng.randf_range(15, 59))
		var soy := k % 4 == 0
		_spill.append({"pos": p, "at": _rng.randf_range(0.12, 1.0), "soy": soy})


func _layout_ramen() -> void:
	var c := Vector2(38, 37)
	var inner := Rect2(c - Vector2(15, 15), Vector2(30, 30))
	_item(c + Vector2(-7, -5), inner, 0.9, 0.55, _draw_chashu)
	_item(c + Vector2(-3, 6), inner, 0.9, 0.7, _draw_chashu)
	_item(c + Vector2(6, -6), inner, 1.1, 0.4, _draw_egg_half)
	_item(c + Vector2(9, 2), inner, 1.1, 0.5, _draw_egg_half)
	_item(c + Vector2(0, -14), inner, 0.5, 0.85, _draw_nori)
	_item(c + Vector2(5, 9), inner, 1.2, 0.32, _draw_naruto)
	for k in 7:
		_item(c + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-3, 3)), inner, 1.3, 0.45 + 0.06 * k, _draw_onion)
	for k in 14:   # broth splashes around (and over) the rim
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(20, 30)
		_spill.append({"pos": c + Vector2(cos(a), sin(a)) * Vector2(r * 1.25, r), "at": _rng.randf_range(0.18, 1.0), "soy": true})


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	_sh = (Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 1.5).round()
	draw_set_transform(_sh)
	if kind == "bento":
		_draw_bento_box()
	else:
		_draw_bowl()
	for it in _items:
		var p: Vector2 = _place(it)
		(it["draw"] as Callable).call(p.round())
	draw_set_transform(_sh)
	for s in _spill:
		if damage < s["at"]:
			continue
		var p: Vector2 = s["pos"]
		if kind == "ramen":
			draw_circle(p, 1.5 + (damage - s["at"]) * 3.0, Color(0.62, 0.38, 0.14, 0.85))
		elif s["soy"]:
			draw_rect(Rect2(p, Vector2(2, 2)), Color(0.25, 0.12, 0.05))
		else:
			draw_rect(Rect2(p, Vector2(2, 1)), Color(0.95, 0.95, 0.9))
	draw_set_transform(Vector2.ZERO)


func _place(it: Dictionary) -> Vector2:
	var area: Rect2 = it["area"]
	var home: Vector2 = it["pos"]
	if damage >= it["escape"]:
		# flung loose: drifts toward where it landed and roams the whole container
		var t := clampf((damage - it["escape"]) * 6.0, 0.0, 1.0)
		home = home.lerp(it["fling"], t)
		area = Rect2(8, 15, 60, 44) if kind == "bento" else Rect2(14, 13, 48, 48)
	var p: Vector2 = home + _slosh * it["mob"] * (1.0 + damage)
	return Vector2(clampf(p.x, area.position.x, area.end.x), clampf(p.y, area.position.y, area.end.y))


func _draw_bento_box() -> void:
	draw_rect(Rect2(5, 12, 66, 50), Color(0.45, 0.07, 0.07))      # lacquer
	draw_rect(Rect2(7, 14, 62, 46), Color(0.08, 0.05, 0.05))      # inside
	var wall := Color(0.38, 0.06, 0.06)
	draw_rect(Rect2(35, 14, 2, 46), wall)
	draw_rect(Rect2(37, 35, 32, 2), wall)
	draw_rect(Rect2(52, 37, 1, 23), wall)


func _draw_bowl() -> void:
	var c := Vector2(38, 37)
	draw_set_transform(c + _sh, 0.0, Vector2(1.18, 1.0))
	draw_circle(Vector2.ZERO, 23, Color(0.12, 0.16, 0.3))            # outer glaze
	draw_arc(Vector2.ZERO, 21.5, 0, TAU, 32, Color(0.85, 0.82, 0.72), 1.5)  # rim
	var level := 19.0 - damage * 5.0
	draw_circle(Vector2.ZERO, 20, Color(0.09, 0.06, 0.04))           # empty bowl wall
	var off := _slosh.limit_length(20.0 - level) * 0.9
	draw_circle(off * Vector2(1.0 / 1.18, 1.0), level, Color(0.78, 0.48, 0.18))   # broth
	var lead := _slosh.normalized() if _slosh.length() > 0.5 else Vector2.ZERO
	if lead != Vector2.ZERO:
		var a := lead.angle()
		draw_arc(off, level - 1.5, a - 0.9, a + 0.9, 8, Color(0.95, 0.75, 0.4), minf(_slosh.length() * 0.5, 2.5))
	draw_set_transform(_sh)
	# noodles: wavy strands riding the broth
	var nc := c + _slosh * 0.5
	for k in 4:
		var pts := PackedVector2Array()
		for j in 7:
			pts.append(nc + Vector2(-10 + j * 3.3, -6 + k * 4 + sin(j * 1.7 + k) * 1.5))
		draw_polyline(pts, Color(0.98, 0.88, 0.45), 1.0)


func _draw_rice(p: Vector2) -> void:
	var r := Rect2(p - Vector2(12, 21), Vector2(24, 42))
	draw_rect(r, Color(0.93, 0.93, 0.88))
	for k in 6:
		draw_rect(Rect2(r.position + Vector2(3 + (k * 7) % 19, 5 + k * 6), Vector2(1, 1)), Color(0.1, 0.1, 0.1))

func _draw_plum(p: Vector2) -> void:
	draw_circle(p, 2.5, Color(0.8, 0.12, 0.2))

func _draw_tofu(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.72, 0.55, 0.3))
	draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(0.95, 0.88, 0.7))

func _draw_egg_roll(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6)), Color(1.0, 0.82, 0.25))
	draw_line(p + Vector2(-2, -1), p + Vector2(2, -1), Color(1.0, 0.95, 0.6))

func _draw_pickle(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(1, 4), Vector2(2, 8)), Color(0.95, 0.45, 0.65))

func _draw_takuan(p: Vector2) -> void:
	draw_circle(p, 3, Color(1.0, 0.9, 0.3))
	draw_rect(Rect2(p - Vector2(3, 0), Vector2(6, 3)), Color(0.08, 0.05, 0.05))   # half moon

func _draw_broccoli(p: Vector2) -> void:
	draw_circle(p, 3.5, Color(0.2, 0.55, 0.2))
	draw_circle(p + Vector2(-1, -1), 1.5, Color(0.35, 0.75, 0.3))

func _draw_sausage(p: Vector2) -> void:
	draw_circle(p, 2.5, Color(0.9, 0.25, 0.2))
	for k in 3:
		draw_line(p + Vector2(-2 + k * 2, 2), p + Vector2(-2 + k * 2, 4), Color(0.9, 0.25, 0.2))

func _draw_chashu(p: Vector2) -> void:
	draw_circle(p, 4.5, Color(0.55, 0.3, 0.15))
	draw_circle(p, 3.0, Color(0.85, 0.65, 0.5))

func _draw_egg_half(p: Vector2) -> void:
	draw_set_transform(p + _sh, 0.0, Vector2(1.3, 1.0))
	draw_circle(Vector2.ZERO, 3.5, Color(0.97, 0.95, 0.9))
	draw_circle(Vector2.ZERO, 2.0, Color(1.0, 0.6, 0.1))
	draw_set_transform(_sh)

func _draw_nori(p: Vector2) -> void:
	var soggy := clampf(damage * 1.5, 0.0, 1.0)
	draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6 + soggy * 2)), Color(0.08, 0.18, 0.1).lerp(Color(0.15, 0.2, 0.12), soggy))

func _draw_naruto(p: Vector2) -> void:
	draw_circle(p, 3.0, Color(0.98, 0.96, 0.94))
	draw_arc(p, 1.5, 0, PI * 1.5, 6, Color(0.95, 0.35, 0.55), 1.0)

func _draw_onion(p: Vector2) -> void:
	draw_rect(Rect2(p, Vector2(2, 2)), Color(0.45, 0.85, 0.3))
