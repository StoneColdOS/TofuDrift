## Things to hit, so the food has something to suffer from.
##   guardrail (right side) and retaining walls (left, where they stand) are solid: bounce off, jolt
##   traffic cones at road works: knocked flying, light jolt
##   fallen rocks under the walls: solid, hard stop, big jolt
##   potholes: a sharp bump that spikes the food
## The car is arcade (no physics body), so collisions are simple checks against the car's
## footprint, done every physics tick. Each hit calls food.hit(strength 0..1) and shakes the camera.
class_name Hazards
extends Node3D

const CAR_HALF := Vector2(0.88, 1.95)   # car footprint half-size: x across, y along
## Road works: [road, first sample, how many, side]: cones taper the lane closed on that side.
const CONE_SPOTS := [["pass", 150, 6, 1.0], ["pass", 300, 7, 1.0], ["pass", 440, 6, -1.0],
	["river", 230, 6, -1.0], ["cross_w", 40, 5, 1.0]]
## Fallen rocks under the pass's retaining walls: [road, sample, cross, size].
const ROCK_SPOTS := [["pass", 80, -2.6, 1.0], ["pass", 96, -1.9, 0.8], ["pass", 225, -2.9, 1.2],
	["pass", 232, -1.6, 0.7], ["pass", 352, -2.4, 1.0], ["river", 380, 2.2, 0.9]]
## Potholes are off: too hard to see at night, so they felt unfair. Only clearly visible things hurt.
## (Format: [sample, cross]. Bring back with a bright marker if wanted.)
const POTHOLES := []

var world               # NightRoad (untyped): roads, nearest(), TEX_* 
var car: Car
var food: FoodBox
var cam: ChaseCam

var _cones: Array = []    # {node, pos, vel, spin, down}
var _rocks: Array = []    # {pos (Vector3), r}
var _holes: Array = []    # {pos, r, cool}
var _rail_cool := 0.0
var _boxes: Array = []    # {xf, half (x across, y = local z), cool}: buildings


func build() -> void:
	var orange := Psx.mat(Color(1.0, 0.42, 0.08), null, Vector2.ONE, 0.6)
	var white := Psx.mat(Color(0.95, 0.95, 0.92), null, Vector2.ONE, 0.5)
	var black := Psx.mat(Color(0.08, 0.08, 0.08))
	for spot in CONE_SPOTS:
		var rd: Road = world.roads[spot[0]]
		for k in spot[2]:
			var i: int = mini(spot[1] + k * 2, rd.samples - 1)
			var edge := rd.width * 0.5 - 0.6
			var cross: float = lerpf(edge, edge - 2.3, float(k) / maxf(spot[2] - 1, 1)) * spot[3]   # taper the lane closed
			var p: Vector3 = rd.pts[i] + rd.right(i) * cross
			var cone := _cone_node(orange, white, black)
			cone.position = Terrain.on(p, 0.02)
			add_child(cone)
			_cones.append({"node": cone, "pos": p, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "down": false, "hit": false})
	var rock_mat := Psx.mat(Color(0.55, 0.52, 0.48), world.TEX_CONCRETE, Vector2(0.5, 0.5), 1.0)
	for spot in ROCK_SPOTS:
		var rd: Road = world.roads[spot[0]]
		var i: int = mini(spot[1], rd.samples - 1)
		var p: Vector3 = rd.pts[i] + rd.right(i) * spot[2]
		var r: float = spot[3]
		var rock := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 1.4
		sm.radial_segments = 7
		sm.rings = 4
		rock.mesh = sm
		rock.material_override = rock_mat
		rock.position = Terrain.on(p, r * 0.45 - 0.1)
		rock.rotation = Vector3(0.2, float(i), 0.15)
		add_child(rock)
		_rocks.append({"pos": p, "r": r * 0.9, "cool": 0.0})
	var hole_mat := Psx.mat(Color(0.25, 0.23, 0.22), world.TEX_GRAVEL, Vector2(0.4, 0.4), 1.0)
	for h in POTHOLES:   # [road, sample, cross]
		var rd: Road = world.roads[h[0]]
		var i: int = h[1]
		var p: Vector3 = rd.pts[i] + rd.right(i) * h[2]
		var hole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.65
		cm.bottom_radius = 0.65
		cm.height = 0.02
		cm.radial_segments = 9
		hole.mesh = cm
		hole.material_override = hole_mat
		hole.position = p + Vector3.UP * 0.05
		hole.scale = Vector3(1.3, 1, 0.9)
		hole.rotation.y = float(i)
		add_child(hole)
		_holes.append({"pos": p, "r": 0.75, "cool": 0.0})


func _cone_node(orange: Material, white: Material, black: Material) -> Node3D:
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.2
	cm.height = 0.62
	cm.radial_segments = 8
	body.mesh = cm
	body.material_override = orange
	body.position.y = 0.33
	n.add_child(body)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.105
	bm.bottom_radius = 0.135
	bm.height = 0.12
	bm.radial_segments = 8
	band.mesh = bm
	band.material_override = white
	band.position.y = 0.4
	n.add_child(band)
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.44, 0.05, 0.44)
	base.mesh = box
	base.material_override = black
	base.position.y = 0.025
	n.add_child(base)
	return n


func _physics_process(dt: float) -> void:
	if car == null:
		return
	_rail_cool = maxf(_rail_cool - dt, 0.0)
	_edges()
	_hit_cones()
	_hit_rocks()
	_hit_holes(dt)
	_hit_boxes(dt)
	_fly_cones(dt)


## Car position in its own frame: x across (right +), y along (forward +).
func _local(p: Vector3) -> Vector2:
	var d := Vector2(p.x - car.position.x, p.z - car.position.z)
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var right := Vector2(cos(car.heading), -sin(car.heading))
	return Vector2(d.dot(right), d.dot(fwd))


func _jolt(k: float, shake: float) -> void:
	if food:
		food.hit(k)
	if cam:
		cam.shake(shake)


## Guardrails and retaining walls (wherever the nearest road has them) are solid.
func _edges() -> void:
	var n: Dictionary = world.nearest(car.position)
	if n.pad:
		return   # junctions are open
	var r: Road = n.road
	var i: int = n.i
	var right: Vector3 = r.right(i)
	var cross: float = n.cross
	var ws := r.wall_side(i)
	for side: float in [1.0, -1.0]:
		var lim := INF
		if r.rail_side == side and r.has_rail(i):
			lim = r.width * 0.5 + 0.9 - CAR_HALF.x
		if ws == side:
			lim = minf(lim, r.width * 0.5 + 2.6 - CAR_HALF.x)
		if cross * side <= lim:
			continue
		var nrm := Vector2(right.x, right.z) * side          # outward, toward the barrier
		var vn := car.vel.dot(nrm)
		car.position += right * side * (lim - absf(cross))   # back onto the line
		if vn > 0.0:
			car.vel -= nrm * vn * 1.5                         # bounce off
			car.vel *= 0.9                                    # and scrub some speed
			_glance(r, i, clampf(vn / 8.0, 0.25, 0.8))
			if vn > 1.5 and _rail_cool <= 0.0:
				_jolt(clampf(vn / 14.0, 0.1, 1.0), clampf(vn / 20.0, 0.1, 0.8))
				_rail_cool = 0.25


func _glance_near(amount: float) -> void:
	var n: Dictionary = world.nearest(car.position)
	_glance(n.road, n.i, amount)


## Arcade glance: swing the car back toward the road's direction (whichever way it's facing
## along it) so a barrier deflects you instead of pinning you nose-first against it.
func _glance(r: Road, i: int, amount: float) -> void:
	var t: Vector3 = r.tangents[i]
	var along := atan2(-t.x, -t.z)
	if absf(wrapf(along - car.heading, -PI, PI)) > PI * 0.5:
		along = wrapf(along + PI, -PI, PI)   # driving the other way round
	car.heading = lerp_angle(car.heading, along, amount)
	car.yaw_rate *= 0.3
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var keep := maxf(car.vel.length(), 4.0) * 0.85
	car.vel = car.vel.lerp(fwd * keep, amount)   # keep rolling along the barrier


func _hit_cones() -> void:
	for c in _cones:
		if c["hit"]:
			continue
		var l := _local(c["pos"])
		if absf(l.x) < CAR_HALF.x + 0.2 and absf(l.y) < CAR_HALF.y + 0.2:
			c["hit"] = true
			var v := Vector3(car.vel.x, 0, car.vel.y)
			c["vel"] = v * randf_range(1.0, 1.3) + Vector3(randf_range(-3, 3), randf_range(3.5, 6.5), randf_range(-3, 3))
			c["spin"] = Vector3(randf_range(-12, 12), randf_range(-6, 6), randf_range(-12, 12))
			car.vel *= 0.96
			_jolt(clampf(0.12 + v.length() / 120.0, 0.12, 0.4), 0.15)


func _hit_rocks() -> void:
	for r in _rocks:
		r["cool"] = maxf(r["cool"] - get_physics_process_delta_time(), 0.0)
		var l := _local(r["pos"])
		var rad: float = r["r"]
		var px := CAR_HALF.x + rad - absf(l.x)
		var py := CAR_HALF.y + rad - absf(l.y)
		if px <= 0.0 or py <= 0.0:
			continue
		var d := Vector2(car.position.x - r["pos"].x, car.position.z - r["pos"].z)
		var n := d.normalized() if d.length() > 0.01 else Vector2(0, 1)   # away from the rock
		var vn := car.vel.dot(n)
		car.position += Vector3(n.x, 0, n.y) * minf(px, py) * 0.6
		if vn < 0.0:
			car.vel -= n * vn * 1.6
			car.vel *= 0.55
			_glance_near(0.3)
			if -vn > 2.0 and r["cool"] <= 0.0:   # a real impact, not leaning on it
				r["cool"] = 0.4
				_jolt(clampf(-vn / 16.0, 0.2, 1.0), clampf(-vn / 15.0, 0.2, 1.0))


func _hit_holes(dt: float) -> void:
	for h in _holes:
		h["cool"] = maxf(h["cool"] - dt, 0.0)
		if h["cool"] > 0.0:
			continue
		var l := _local(h["pos"])
		# a wheel drops in if the hole is under either side of the car
		if absf(absf(l.x) - 0.7) < h["r"] and absf(l.y) < CAR_HALF.y - 0.3:
			var spd := car.vel.length()
			if spd > 4.0:
				h["cool"] = 0.8
				car.vel *= 0.96
				_jolt(clampf(spd / 45.0, 0.12, 0.65), clampf(spd / 60.0, 0.1, 0.5))


## A solid building footprint (oriented box on the ground).
func add_box(xf: Transform3D, half: Vector2) -> void:
	_boxes.append({"xf": xf, "half": half, "cool": 0.0})


func _hit_boxes(dt: float) -> void:
	var rad := 1.3   # the car as a circle is plenty for walls
	for b in _boxes:
		b["cool"] = maxf(b["cool"] - dt, 0.0)
		var xf: Transform3D = b["xf"]
		var d := car.position - xf.origin
		var ax := xf.basis.x.normalized()
		var az := xf.basis.z.normalized()
		var lp := Vector2(d.dot(ax), d.dot(az))
		var half: Vector2 = b["half"]
		var closest := Vector2(clampf(lp.x, -half.x, half.x), clampf(lp.y, -half.y, half.y))
		var off := lp - closest
		if off.length() >= rad:
			continue
		if off.length() < 0.001:   # centre inside the box: push out the nearest face
			off = Vector2(0, signf(lp.y) if lp.y != 0.0 else 1.0)
		var nl := off.normalized()
		var n3 := ax * nl.x + az * nl.y
		var n := Vector2(n3.x, n3.z)
		car.position += n3 * (rad - (lp - closest).length())
		var vn := car.vel.dot(n)
		if vn < 0.0:
			car.vel -= n * vn * 1.5
			car.vel *= 0.6
			_glance_near(0.3)
			if -vn > 2.0 and b["cool"] <= 0.0:
				b["cool"] = 0.4
				_jolt(clampf(-vn / 15.0, 0.2, 1.0), clampf(-vn / 15.0, 0.2, 1.0))


## Knocked cones fly, bounce and come to rest on their sides.
func _fly_cones(dt: float) -> void:
	for c in _cones:
		if not c["hit"] or c["down"]:
			continue
		var n: Node3D = c["node"]
		c["vel"].y -= 9.8 * dt
		c["pos"] += c["vel"] * dt
		n.rotation += c["spin"] * dt
		var gy := Terrain.height(c["pos"].x, c["pos"].z)
		if c["pos"].y < gy and c["vel"].y < 0.0:
			c["pos"].y = gy
			c["vel"] = Vector3(c["vel"].x * 0.55, -c["vel"].y * 0.3, c["vel"].z * 0.55)
			c["spin"] *= 0.5
			if c["vel"].length() < 1.0:
				c["down"] = true
				n.rotation = Vector3(PI * 0.5, n.rotation.y, 0)
				c["pos"].y = gy + 0.2
		n.position = c["pos"]
