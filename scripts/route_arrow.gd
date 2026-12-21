## The direction arrow at the top of the screen, done properly: a little heading-up sketch of the
## roads right around you (faint), with the way to go drawn over them as a bold arrow that bends
## with the road, so you can see which branch to take at a junction before you get there.
class_name RouteArrow
extends Control

const W := 64.0
const H := 50.0
const RANGE := 46.0                     # metres ahead the arrow shows
const K := (H - 10.0) / RANGE           # pixels per metre

var delivery: Delivery
var car: Car
var world: Node
var col := Color(0.92, 0.88, 0.76)

var _roads: Array = []                  # nearby roads as local polylines (refreshed a few times a second)
var _route := PackedVector2Array()
var _t := 0.0


func _ready() -> void:
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(dt: float) -> void:
	if car == null or not visible:
		return
	position = Vector2(get_viewport_rect().size.x / InputSetup.ui_scale() * 0.5 - W * 0.5, 2.0)
	_t -= dt
	if _t <= 0.0:
		_t = 0.1
		_rebuild()
	queue_redraw()


## World -> arrow space: heading-up, the car at the bottom middle.
func _local(p: Vector3) -> Vector2:
	var d := Vector2(p.x - car.position.x, p.z - car.position.z)
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var right := Vector2(-fwd.y, fwd.x)
	return Vector2(W * 0.5, H - 6.0) + Vector2(d.dot(right), -d.dot(fwd)) * K


func _rebuild() -> void:
	# the roads around you, faint
	_roads.clear()
	var r2 := (RANGE * 1.3) * (RANGE * 1.3)
	for r: Road in world.roads.values():
		var line := PackedVector2Array()
		for i in range(0, r.samples, 2):
			var p := r.pts[i]
			var near := Vector2(p.x - car.position.x, p.z - car.position.z).length_squared() < r2
			if near:
				line.append(_local(p))
			elif line.size() > 1:
				_roads.append(line)
				line = PackedVector2Array()
			else:
				line.clear()
		if line.size() > 1:
			_roads.append(line)
	# the way to go
	_route.clear()
	var tgt := delivery.target
	if Vector2(tgt.x - car.position.x, tgt.z - car.position.z).length() < 25.0:
		_route.append(_local(car.position))
		_route.append(_local(tgt))
	else:
		var pts := delivery.route_path(RANGE * 1.6)
		var walked := 0.0
		var last := car.position
		_route.append(_local(car.position))
		for k in range(1, pts.size()):
			var p := pts[k]
			var lp := _local(p)
			if k == 1 and lp.y > H - 6.0 + 2.0 * K:
				continue                                   # the nearest node is behind us: skip it
			walked += Vector2(p.x - last.x, p.z - last.z).length()
			last = p
			_route.append(lp)
			if walked > RANGE:
				break
		_route = _smooth(_smooth(_route))


func _smooth(p: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var out := PackedVector2Array([p[0]])
	for i in p.size() - 1:
		out.append(p[i].lerp(p[i + 1], 0.25))
		out.append(p[i].lerp(p[i + 1], 0.75))
	out.append(p[p.size() - 1])
	return out


func _draw() -> void:
	if car == null:
		return
	# soft dark backing so it reads over bright fog and street lights
	draw_circle(Vector2(W * 0.5, H * 0.55), H * 0.52, Color(0, 0, 0, 0.18))
	for line in _roads:
		draw_polyline(line, Color(0, 0, 0, 0.45), 4.0, true)
		draw_polyline(line, Color(0.85, 0.82, 0.72, 0.35), 2.2, true)
	if _route.size() < 2:
		return
	# clip the route to the box, then draw it bold with an arrowhead on the end
	var pts := PackedVector2Array()
	for p in _route:
		pts.append(p)
		if p.x < 3.0 or p.x > W - 3.0 or p.y < 4.0 or p.y > H:
			break
	if pts.size() < 2:
		return
	var tip := pts[pts.size() - 1]
	var dir := (tip - pts[pts.size() - 2]).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var body := pts.duplicate()
	body[body.size() - 1] = tip - dir * 4.0
	draw_polyline(body, Color(0, 0, 0, 0.8), 6.5, true)
	draw_polyline(body, col, 3.6, true)
	var side := Vector2(-dir.y, dir.x)
	var head := PackedVector2Array([tip + dir * 2.0, tip - dir * 6.0 + side * 5.0, tip - dir * 6.0 - side * 5.0])
	draw_colored_polygon(head, col)
	draw_polyline(head + PackedVector2Array([head[0]]), Color(0, 0, 0, 0.8), 1.2, true)
	# you
	draw_circle(Vector2(W * 0.5, H - 6.0), 2.4, Color(0, 0, 0, 0.8))
	draw_circle(Vector2(W * 0.5, H - 6.0), 1.5, col)
