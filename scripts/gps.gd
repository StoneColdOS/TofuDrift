## A primitive "GPS": an old hand-painted map in the corner, turning with the car.
## The whole valley is painted once at start into a texture (parchment, watercolour hills,
## ink roads, the river, little houses), then this control shows a window of it around the car,
## heading-up, with the route inked in red dashes and an X on wherever you're headed.
class_name GpsMap
extends Control

const X0 := -600.0                 # world bounds the painting covers (metres)
const Z0 := -1080.0
const W_M := 1200.0
const H_M := 1500.0
const PX := 0.8                    # painting pixels per metre
const SIZE := 104.0                # on-screen size (HUD pixels)

var world: Node                    # night_road (roads, shop_xf, Terrain)
var car: Car
var delivery: Delivery

var _tex: Texture2D
var _vp: SubViewport
var _zoom := 0.42
var _path := PackedVector3Array()
var _path_t := 0.0
var _ink := Color(0.24, 0.15, 0.08)
var _red := Color(0.62, 0.12, 0.07)
var _paper := Color(0.83, 0.75, 0.56)


func build() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	clip_contents = true
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(W_M * PX), int(H_M * PX))
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var paper := ColorRect.new()
	paper.size = Vector2(_vp.size)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/parchment.gdshader")
	paper.material = sm
	_vp.add_child(paper)
	var painter := MapPainter.new()
	painter.gps = self
	_vp.add_child(painter)
	_tex = _vp.get_texture()


func to_map(p: Vector3) -> Vector2:
	return Vector2((p.x - X0) * PX, (p.z - Z0) * PX)


func _process(dt: float) -> void:
	if car == null:
		return
	# top-right corner of the (scaled) HUD
	position = Vector2(get_viewport_rect().size.x / InputSetup.ui_scale() - SIZE - 6.0, 6.0)
	_path_t -= dt
	if _path_t <= 0.0 and delivery:
		_path_t = 0.4
		_path = delivery.route_path(700.0)
	_zoom = lerpf(_zoom, lerpf(0.5, 0.3, clampf(absf(car.speed) / 28.0, 0.0, 1.0)), 1.0 - exp(-1.5 * dt))
	queue_redraw()


func _draw() -> void:
	if car == null or _tex == null:
		return
	var c := size * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), _paper)
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var rot := fwd.angle_to(Vector2(0, -1))          # heading-up
	var me := to_map(car.position)
	draw_set_transform(c, rot, Vector2(_zoom, _zoom))
	draw_texture(_tex, -me)
	# the route, inked in red dashes, and an X on the spot
	var lw := 2.2 / _zoom
	for k in range(1, _path.size()):
		var a := to_map(_path[k - 1]) - me
		var b := to_map(_path[k]) - me
		draw_dashed_line(a, b, _red, lw, 7.0 / _zoom)
	if delivery:
		var t := to_map(delivery.target) - me
		var r := 6.0 / _zoom
		var far := t.length() * _zoom > SIZE * 0.5 - 8.0
		if far:   # off the edge: pin it to the rim
			t = t.normalized() * (SIZE * 0.5 - 8.0) / _zoom
		var col := Color(0.62, 0.12, 0.07) if delivery.state == Delivery.State.DELIVER else Color(0.7, 0.36, 0.06)
		draw_line(t + Vector2(-r, -r), t + Vector2(r, r), col, 2.6 / _zoom)
		draw_line(t + Vector2(-r, r), t + Vector2(r, -r), col, 2.6 / _zoom)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# you: a little inked arrowhead
	var tri := PackedVector2Array([c + Vector2(0, -6), c + Vector2(4.5, 5), c + Vector2(0, 2.5), c + Vector2(-4.5, 5)])
	draw_colored_polygon(tri, _red)
	draw_polyline(tri + PackedVector2Array([tri[0]]), _ink, 1.0)
	# north, on the rim
	var n := c + Vector2(0, -1).rotated(rot) * (SIZE * 0.5 - 7.0)
	draw_circle(n, 5.0, Color(_paper, 0.9))
	draw_string(ThemeDB.fallback_font, n + Vector2(-3.2, 3.6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, _ink)
	# the frame: a ragged inked edge and a dark burnt rim
	var edge := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var steps := 40
	for k in steps + 1:
		var u := float(k % steps) / steps * 4.0
		var p: Vector2
		if u < 1.0:
			p = Vector2(u, 0)
		elif u < 2.0:
			p = Vector2(1, u - 1.0)
		elif u < 3.0:
			p = Vector2(3.0 - u, 1)
		else:
			p = Vector2(0, 4.0 - u)
		edge.append(p * (size - Vector2(2, 2)) + Vector2(1, 1) + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8)))
	for w in [6.0, 3.5]:
		draw_polyline(edge, Color(0.16, 0.09, 0.04, 0.35 if w > 4.0 else 0.6), w)
	draw_polyline(edge, _ink, 1.2)


## Paints the valley once into the SubViewport.
class MapPainter extends Node2D:
	var gps: GpsMap

	func _draw() -> void:
		var w: Node = gps.world
		var rng := RandomNumberGenerator.new()
		rng.seed = 1931
		# watercolour hills: lots of faint overlapping blots tinted by height
		var hs: Array = []
		var lo := INF
		var hi := -INF
		var step := 18.0
		var z := GpsMap.Z0
		while z < GpsMap.Z0 + GpsMap.H_M:
			var x := GpsMap.X0
			while x < GpsMap.X0 + GpsMap.W_M:
				var h := Terrain.height(x, z)
				hs.append(Vector3(x, h, z))
				lo = minf(lo, h)
				hi = maxf(hi, h)
				x += step
			z += step
		for s: Vector3 in hs:
			var k := clampf((s.y - lo) / maxf(hi - lo, 1.0), 0.0, 1.0)
			var col: Color
			if k < 0.35:
				col = Color(0.42, 0.52, 0.34).lerp(Color(0.66, 0.6, 0.36), k / 0.35)
			else:
				col = Color(0.66, 0.6, 0.36).lerp(Color(0.5, 0.36, 0.24), (k - 0.35) / 0.65)
			col.a = (0.06 + 0.09 * k) * rng.randf_range(0.5, 1.4)   # uneven, like a wet brush
			var j := Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
			draw_circle(gps.to_map(Vector3(s.x, 0, s.z)) + j, step * GpsMap.PX * rng.randf_range(0.75, 1.15), col)
		# old-map hill marks on the high ground
		var marks := 0
		for s: Vector3 in hs:
			var k := (s.y - lo) / maxf(hi - lo, 1.0)
			if k > 0.55 and rng.randf() < 0.12:
				var p := gps.to_map(Vector3(s.x, 0, s.z)) + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
				var sz := 5.0 + 6.0 * k
				var ink := Color(0.28, 0.19, 0.11, 0.65)
				draw_polyline(PackedVector2Array([p + Vector2(-sz, sz * 0.5), p + Vector2(0, -sz * 0.6), p + Vector2(sz, sz * 0.5)]), ink, 1.4, true)
				draw_line(p + Vector2(0, -sz * 0.6), p + Vector2(sz * 0.4, sz * 0.5), Color(ink, 0.35), 1.0, true)
				marks += 1
		# the river: blue washes wherever the terrain says there's water, with an inked bank
		var wz := GpsMap.Z0
		var water: Array[Vector2] = []
		while wz < GpsMap.Z0 + GpsMap.H_M:
			var wx := GpsMap.X0
			while wx < GpsMap.X0 + GpsMap.W_M:
				if Terrain.in_water(wx, wz):
					water.append(gps.to_map(Vector3(wx, 0, wz)))
				wx += 4.0
			wz += 4.0
		for p in water:
			draw_circle(p, 5.0, Color(0.27, 0.35, 0.38, 0.5))
		for p in water:
			draw_circle(p, 3.4, Color(0.48, 0.62, 0.66, 0.6))
		# woods: stippled clumps of little ink-and-green trees, off the roads, low down
		for s: Vector3 in hs:
			var k := (s.y - lo) / maxf(hi - lo, 1.0)
			if k < 0.6 and rng.randf() < 0.05 and Terrain.edge_dist(s.x, s.z) > 14.0 and not Terrain.in_water(s.x, s.z):
				var c := gps.to_map(Vector3(s.x, 0, s.z))
				for t in rng.randi_range(4, 9):
					var q := c + Vector2(rng.randf_range(-9, 9), rng.randf_range(-7, 7))
					draw_circle(q, 2.6, Color(0.3, 0.42, 0.26, 0.75))
					draw_arc(q, 2.6, PI * 0.9, PI * 2.1, 6, Color(0.18, 0.16, 0.08, 0.7), 0.8, true)
		var roads: Dictionary = w.roads
		# roads: a double ink line with the paper showing through, slightly wobbly, like a pen
		for key in roads:
			var r: Road = roads[key]
			draw_polyline(_line(r, 0.7, rng), Color(0.22, 0.14, 0.07), r.width * GpsMap.PX + 3.2, true)
		for key in roads:
			var r: Road = roads[key]
			var fill := Color(0.9, 0.82, 0.6) if r.surface != "gravel" else Color(0.78, 0.7, 0.52)
			draw_polyline(_line(r, 0.7, rng), fill, r.width * GpsMap.PX, true)
		# houses: little red-roofed blocks; the tofu shop gets a flag
		if gps.delivery:
			for h: Vector3 in gps.delivery.house_spots():
				var p := gps.to_map(h)
				draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.58, 0.22, 0.13))
				draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.2, 0.1, 0.05), false, 1.0)
		var sp := gps.to_map(w.shop_xf.origin)
		draw_rect(Rect2(sp - Vector2(6, 5), Vector2(12, 10)), Color(0.66, 0.24, 0.1))
		draw_rect(Rect2(sp - Vector2(6, 5), Vector2(12, 10)), Color(0.2, 0.1, 0.05), false, 1.2)
		draw_line(sp + Vector2(0, -5), sp + Vector2(0, -18), Color(0.2, 0.1, 0.05), 1.4)
		draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -18), sp + Vector2(9, -15), sp + Vector2(0, -12)]), Color(0.75, 0.15, 0.08))
		# coffee rings and age
		for k in 3:
			var p := Vector2(rng.randf_range(0, GpsMap.W_M * GpsMap.PX), rng.randf_range(0, GpsMap.H_M * GpsMap.PX))
			draw_arc(p, rng.randf_range(30, 60), 0, TAU, 48, Color(0.45, 0.3, 0.15, 0.12), rng.randf_range(3, 6), true)

	func _line(r: Road, wob: float, rng: RandomNumberGenerator) -> PackedVector2Array:
		var out := PackedVector2Array()
		var ph := rng.randf() * 10.0
		for i in range(0, r.samples, 2):
			var p := gps.to_map(r.pts[i])
			var t := r.tangents[i]
			var n := Vector2(-t.z, t.x).normalized()
			out.append(p + n * sin(i * 0.11 + ph) * wob)
		var last := gps.to_map(r.pts[r.samples - 1])
		if out.is_empty() or out[out.size() - 1] != last:
			out.append(last)
		return out
