## The job board: a cork board with jobs pinned to it on scraps of paper, each posted until a
## time. Food orders are white receipts, grocery lists yellow notepaper, parcels brown tags.
## D-pad left opens it, up/down picks a note, right takes the job (or drops the one you're on).
class_name JobBoard
extends Control

const W := 196.0
const NOTE_H := 31.0
const PAPER := {"food": Color(0.95, 0.94, 0.9), "grocery": Color(0.98, 0.9, 0.55), "parcel": Color(0.78, 0.62, 0.42)}
const PIN := {"food": Color(0.85, 0.12, 0.1), "grocery": Color(0.15, 0.35, 0.85), "parcel": Color(0.15, 0.6, 0.25)}
const INK := Color(0.14, 0.12, 0.16)

var delivery: Delivery
var _cork: Texture2D
var _font: Font
var _lift := {}                   # note index -> animated lift (selected note pops out)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_cork = _make_cork()


func _process(dt: float) -> void:
	if not visible:
		return
	for k in 8:
		var want := 1.0 if k == delivery.sel and delivery.job.is_empty() else 0.0
		_lift[k] = lerpf(_lift.get(k, 0.0), want, 1.0 - exp(-14.0 * dt))
	var rows := 1 if not delivery.job.is_empty() else maxi(delivery.offers.size(), 1)
	size = Vector2(W, 34.0 + rows * (NOTE_H + 3.0) + 14.0)
	position = Vector2(get_viewport_rect().size.x / InputSetup.ui_scale() - W - 8.0, 26.0)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# frame and cork
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.5))
	draw_rect(r, Color(0.36, 0.22, 0.12))
	draw_texture_rect(_cork, r.grow(-4.0), true)
	draw_rect(r.grow(-4.0), Color(0.2, 0.12, 0.06), false, 1.0)
	# header card
	var head := "JOBS  ·  posted tonight" if delivery.job.is_empty() else "ON A JOB"
	_note(Rect2(8, 7, W - 16, 18), Color(0.92, 0.9, 0.84), -0.01, Color(0.5, 0.5, 0.52))
	draw_string(_font, Vector2(14, 20), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
	draw_string(_font, Vector2(W - 58, 20), delivery.clock_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.5, 0.2, 0.15))
	var y := 32.0
	if not delivery.job.is_empty():
		var j: Dictionary = delivery.job
		_job_note(Rect2(10, y, W - 20, NOTE_H), j, 0.012, 0.0)
		y += NOTE_H + 3.0
		draw_string(_font, Vector2(12, y + 9), "▶ drop this job      ◀ close", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.95, 0.9, 0.8))
		return
	if delivery.offers.is_empty():
		draw_string(_font, Vector2(14, y + 20), "Nothing posted. Check back soon.", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.95, 0.9, 0.8))
		return
	for k in delivery.offers.size():
		var o: Dictionary = delivery.offers[k]
		var tilt: float = [-0.025, 0.018, -0.012, 0.028, -0.02, 0.01][k % 6]
		_job_note(Rect2(10, y, W - 20, NOTE_H), o, tilt, _lift.get(k, 0.0))
		y += NOTE_H + 3.0
	draw_string(_font, Vector2(12, y + 9), "▲▼ choose    ▶ take it    ◀ close", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.95, 0.9, 0.8))


func _job_note(rr: Rect2, o: Dictionary, tilt: float, lift: float) -> void:
	var t: String = o["type"]
	var c: Vector2 = rr.get_center()
	var s := 1.0 + 0.06 * lift + 0.022 * lift * sin(Time.get_ticks_msec() * 0.004)   # the note you're on breathes
	draw_set_transform(c + Vector2(-2.0 * lift, -2.0 * lift), tilt * (1.0 - lift), Vector2(s, s))
	var local := Rect2(-rr.size * 0.5, rr.size)
	if lift > 0.05:
		draw_rect(Rect2(local.position + Vector2(3, 4), local.size), Color(0, 0, 0, 0.35 * lift))
	_note(local, PAPER[t], 0.0, PIN[t])
	if t == "grocery":   # ruled lines on the shopping list
		for k in 3:
			draw_line(Vector2(local.position.x + 4, local.position.y + 13 + k * 9), Vector2(local.end.x - 4, local.position.y + 13 + k * 9), Color(0.4, 0.55, 0.8, 0.35), 0.6)
	var x := local.position.x + 6.0
	var y := local.position.y
	var lbl: String = Delivery.KIND_LABEL[t]
	draw_string(_font, Vector2(x, y + 10), "%s  %s" % [lbl, o["title"]], HORIZONTAL_ALIGNMENT_LEFT, local.size.x - 48, 8, Color(0.55, 0.1, 0.08) if t == "food" else INK)
	draw_string(_font, Vector2(local.end.x - 38, y + 10), "¥%d" % o["pay"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
	var to := "→ %s, %s  ·  %.1f km" % [delivery.where(o["drop"]), delivery.house_town(o["drop"]), o["dist"] / 1000.0]
	draw_string(_font, Vector2(x, y + 20), to, HORIZONTAL_ALIGNMENT_LEFT, local.size.x - 12, 7, Color(0.3, 0.28, 0.3))
	if o.has("until") and delivery.job.is_empty():
		var left: float = o["until"] - delivery.clock()
		var col := Color(0.6, 0.15, 0.1) if left < 10.0 else Color(0.45, 0.42, 0.45)
		draw_string(_font, Vector2(x, y + 28), "posted until %s" % delivery.clock_text(o["until"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, col)
	if lift > 0.5:
		draw_rect(local.grow(1.0), Color(1.0, 0.85, 0.4, 0.8 * lift), false, 1.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A scrap of paper with a pushpin at the top.
func _note(r: Rect2, paper: Color, _tilt: float, pin: Color) -> void:
	draw_rect(Rect2(r.position + Vector2(1, 1.5), r.size), Color(0, 0, 0, 0.3))
	draw_rect(r, paper)
	draw_line(r.position + Vector2(0, r.size.y), r.end, paper.darkened(0.15), 1.0)
	var p := Vector2(r.get_center().x, r.position.y + 2.0)
	draw_circle(p + Vector2(0.6, 0.8), 2.6, Color(0, 0, 0, 0.35))
	draw_circle(p, 2.5, pin)
	draw_circle(p - Vector2(0.8, 0.8), 0.9, pin.lightened(0.5))


func _make_cork() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in 64:
		for x in 64:
			var v := rng.randf()
			var c := Color(0.62, 0.43, 0.25).lerp(Color(0.48, 0.31, 0.17), v)
			if rng.randf() < 0.06:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)
