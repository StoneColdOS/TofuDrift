## The "oh no" moment: when the order is ruined, food bursts out of the little inset and flies
## across the whole screen toward the player, slaps against the "glass", sticks, slides and fades.
## Drawn in HUD space (480x270 virtual units, scaled with the rest of the HUD).
class_name Splat
extends Control

const GRAVITY := 520.0

## Palettes per order: [colour, shape] pairs. Shapes: noodle, grain, blob, chunk.
const BITS := {
	"ramen": [[Color(0.98, 0.86, 0.48), "noodle"], [Color(0.98, 0.86, 0.48), "noodle"], [Color(0.98, 0.86, 0.48), "noodle"],
		[Color(0.84, 0.7, 0.5), "blob"], [Color(0.84, 0.7, 0.5), "blob"], [Color(0.84, 0.7, 0.5), "blob"],
		[Color(0.93, 0.72, 0.66), "chunk"], [Color(1.0, 0.7, 0.2), "chunk"], [Color(0.96, 0.95, 0.9), "chunk"],
		[Color(0.1, 0.16, 0.1), "chunk"], [Color(0.45, 0.8, 0.3), "grain"], [Color(0.96, 0.5, 0.65), "chunk"]],
	"bento": [[Color(0.97, 0.96, 0.92), "grain"], [Color(0.97, 0.96, 0.92), "grain"], [Color(0.97, 0.96, 0.92), "grain"],
		[Color(0.97, 0.96, 0.92), "grain"], [Color(0.85, 0.6, 0.25), "chunk"], [Color(1.0, 0.85, 0.3), "chunk"],
		[Color(0.25, 0.55, 0.2), "chunk"], [Color(0.9, 0.25, 0.2), "chunk"], [Color(0.6, 0.2, 0.45), "chunk"],
		[Color(0.3, 0.16, 0.08), "blob"], [Color(0.97, 0.96, 0.92), "blob"]],
}

var _bits: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(480, 270)


## Throw a burst of food from `from` (HUD coords).
func launch(from: Vector2, kind: String, count := 26) -> void:
	var pal: Array = BITS.get(kind, BITS["ramen"])
	for i in count:
		var pick: Array = pal[_rng.randi() % pal.size()]
		var a := _rng.randf_range(PI * 0.9, PI * 1.6)    # up and to the left, across the screen
		var speed := _rng.randf_range(220.0, 620.0)
		_bits.append({
			"pos": from + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-10, 10)),
			"vel": Vector2(cos(a), sin(a)) * speed,
			"col": pick[0], "shape": pick[1],
			"rot": _rng.randf() * TAU, "spin": _rng.randf_range(-12, 12),
			"size": 1.0, "grow": _rng.randf_range(1.8, 4.2),   # flying "toward" the camera
			"t": 0.0, "hit": _rng.randf_range(0.3, 0.75),      # when it slaps the glass
			"stuck": false, "slide": _rng.randf_range(4.0, 18.0),
			"life": _rng.randf_range(2.0, 3.6),
			"seed": _rng.randi(),
			"sticks": _rng.randf() < 0.75,                      # some just fly past
		})


func _process(dt: float) -> void:
	if _bits.is_empty():
		return
	for b in _bits:
		b["t"] += dt
		if not b["stuck"]:
			b["vel"].y += GRAVITY * dt
			b["pos"] += b["vel"] * dt
			b["rot"] += b["spin"] * dt
			b["size"] = 1.0 + (b["grow"] - 1.0) * clampf(b["t"] / b["hit"], 0.0, 1.0)
			if b["t"] >= b["hit"] and b["sticks"]:
				b["stuck"] = true
				b["t"] = 0.0
				b["size"] *= 1.25   # splats flatter and wider on impact
		else:
			b["pos"].y += b["slide"] * dt   # slowly slides down the glass
	_bits = _bits.filter(func(b): return not (b["stuck"] and b["t"] > b["life"]) and b["pos"].y < 330 and b["pos"].x > -60)
	queue_redraw()


func _draw() -> void:
	for b in _bits:
		var fade := 1.0
		if b["stuck"]:
			fade = clampf((b["life"] - b["t"]) / 0.6, 0.0, 1.0)
		var c: Color = b["col"]
		c.a = fade
		var p: Vector2 = b["pos"].round()
		var s: float = b["size"]
		var r := RandomNumberGenerator.new()
		r.seed = b["seed"]
		match b["shape"]:
			"noodle":
				var pts := PackedVector2Array()
				var dir := Vector2.from_angle(b["rot"])
				var n := dir.orthogonal()
				for k in 7:
					var t := (k / 6.0 - 0.5) * 16.0 * s
					pts.append(p + dir * t + n * sin(k * 1.3 + b["seed"] % 7) * 2.0 * s)
				draw_polyline(pts, c.darkened(0.25), 2.2 * s)
				draw_polyline(pts, c, 1.3 * s)
			"grain":
				var d := Vector2.from_angle(b["rot"]) * 1.6 * s
				draw_line(p - d, p + d, c.darkened(0.3), 2.0 * s)
				draw_line(p - d * 0.8, p + d * 0.8, c, 1.4 * s)
			"blob":
				for k in 5:
					var o := Vector2(r.randf_range(-3, 3), r.randf_range(-2, 2)) * s
					draw_circle(p + o, r.randf_range(1.5, 3.2) * s, c)
				if b["stuck"]:   # drips running down
					for k in 2:
						var x := r.randf_range(-3, 3) * s
						draw_line(p + Vector2(x, 0), p + Vector2(x, 4.0 * s + b["t"] * 10.0), c, 1.2 * s)
			_:
				draw_circle(p, 3.0 * s, c.darkened(0.35))
				draw_circle(p + Vector2(-0.4, -0.4) * s, 2.4 * s, c)
