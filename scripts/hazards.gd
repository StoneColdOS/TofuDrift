## Things to hit, so the food has something to suffer from.
##   guardrail (right side) and retaining walls (left, where they stand) are solid: bounce off, jolt
##   traffic cones at road works, plus bins, crates and A-frame signs around town: knocked
##   flying (heavier things fly less and slow you more), then they reset once you're gone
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

var _cones: Array = []    # props: {node, pos, home, vel, spin, down, hit, kind, rad, mass, away}
## Knockable props: radius (m), mass (cone = light), and how far they lie down when they settle.
const PROP := {"cone": [0.22, 0.3, 0.2], "sign": [0.35, 0.5, 0.12], "bin": [0.32, 0.8, 0.3], "crate": [0.38, 1.1, 0.38]}
## Town props: [road, every n samples, cross (m beyond the lane edge), kinds to cycle]
const PROP_RUNS := [["main", 9, 1.3, ["bin", "sign", "crate"]], ["cross_w", 11, 1.1, ["bin", "crate"]],
	["cross_e", 11, 1.1, ["sign", "bin"]], ["lane", 10, 1.0, ["bin", "crate"]], ["back", 9, 1.0, ["crate", "bin", "sign"]],
	["farm", 23, 0.8, ["crate"]], ["west", 26, 0.8, ["crate"]]]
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
			_add_prop("cone", cone, p)
	var mats := {
		"wood": Psx.mat(Color(0.55, 0.38, 0.22), world.TEX_GRAVEL, Vector2(0.6, 0.6), 0.9),
		"bin": Psx.mat(Color(0.16, 0.32, 0.22), null, Vector2.ONE, 0.5),
		"lid": Psx.mat(Color(0.1, 0.18, 0.13), null, Vector2.ONE, 0.5),
		"white": white, "red": Psx.mat(Color(0.8, 0.12, 0.1), null, Vector2.ONE, 0.5), "black": black}
	var prng := RandomNumberGenerator.new()
	prng.seed = 77
	var avoid: Array[Vector3] = [Vector3(-55, 0, 0)]   # the tofu shop
	for h in Delivery.HOUSES:
		avoid.append(h[1])
	for sp in world.SHOPS:
		avoid.append(sp[1])
	for run in PROP_RUNS:
		if not world.roads.has(run[0]):
			continue
		var rd: Road = world.roads[run[0]]
		var kinds: Array = run[3]
		var k := 0
		var i: int = int(run[1]) / 2 + 4
		while i < rd.samples - 6:
			var p0: Vector3 = rd.pts[i]
			var near_junction := false
			for j: Vector3 in world.junctions:
				if Vector2(p0.x - j.x, p0.z - j.z).length() < 14.0:
					near_junction = true
			for q: Vector3 in avoid:   # keep the shop ring, doorsteps and shopfronts clear
				if Vector2(p0.x - q.x, p0.z - q.z).length() < 11.0:
					near_junction = true
			if not near_junction:
				var side := 1.0 if k % 2 == 0 else -1.0
				var cross: float = (rd.width * 0.5 + float(run[2]) + prng.randf_range(-0.2, 0.3)) * side
				var p: Vector3 = p0 + rd.right(i) * cross
				var kind: String = kinds[k % kinds.size()]
				var node := _prop_node(kind, mats)
				node.position = Terrain.on(p, 0.02)
				node.rotation.y = prng.randf_range(-PI, PI) if kind != "sign" else atan2(-rd.right(i).x, -rd.right(i).z)
				add_child(node)
				_add_prop(kind, node, p)
				# crates come in little stacks of two now and then
				if kind == "crate" and prng.randf() < 0.4:
					var top := _prop_node("crate", mats)
					top.position = Terrain.on(p, 0.78)
					top.rotation.y = node.rotation.y + prng.randf_range(-0.4, 0.4)
					add_child(top)
					_add_prop("crate", top, p)
				k += 1
			i += int(run[1])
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


func _add_prop(kind: String, node: Node3D, p: Vector3) -> void:
	var spec: Array = PROP[kind]
	_cones.append({"node": node, "pos": node.position, "home": node.position, "rot": node.rotation,
		"vel": Vector3.ZERO, "spin": Vector3.ZERO, "down": false, "hit": false, "kind": kind,
		"rad": spec[0], "mass": spec[1], "away": 0.0})


func _mesh(size: Vector3, at: Vector3, m: Material, cyl := false, top := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if cyl:
		var c := CylinderMesh.new()
		c.top_radius = top if top > 0.0 else size.x
		c.bottom_radius = size.x
		c.height = size.y
		c.radial_segments = 10
		mi.mesh = c
	else:
		var b := BoxMesh.new()
		b.size = size
		mi.mesh = b
	mi.material_override = m
	mi.position = at
	return mi


func _prop_node(kind: String, m: Dictionary) -> Node3D:
	var n := Node3D.new()
	match kind:
		"bin":   # a wheelie bin: tapered body, lid, two little wheels
			n.add_child(_mesh(Vector3(0.27, 0.95, 0), Vector3(0, 0.5, 0), m.bin, true, 0.31))
			n.add_child(_mesh(Vector3(0.66, 0.06, 0.66), Vector3(0, 1.0, 0.02), m.lid))
			for x in [-0.2, 0.2]:
				n.add_child(_mesh(Vector3(0.07, 0.05, 0), Vector3(x, 0.07, -0.26), m.black, true))
		"crate":   # a wooden produce crate with darker slats
			n.add_child(_mesh(Vector3(0.74, 0.74, 0.74), Vector3(0, 0.37, 0), m.wood))
			for y in [0.18, 0.56]:
				n.add_child(_mesh(Vector3(0.76, 0.07, 0.76), Vector3(0, y, 0), m.black))
		"sign":   # an A-frame "slow" board: two white panels leaning together, red band
			for s in [-1.0, 1.0]:
				var panel := _mesh(Vector3(0.62, 0.95, 0.04), Vector3(0, 0.46, s * 0.17), m.white)
				panel.rotation.x = s * 0.2
				n.add_child(panel)
				var band := _mesh(Vector3(0.64, 0.16, 0.045), Vector3(0, 0.62, s * 0.2), m.red)
				band.rotation.x = s * 0.2
				n.add_child(band)
	return n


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
			if car.handbrake < 0.3:   # mid-handbrake-turn the rail just bounces you; it doesn't straighten the car
				_glance(r, i, clampf(vn / 8.0, 0.25, 0.8))
			if vn > 1.5 and _rail_cool <= 0.0:
				_jolt(clampf(vn / 14.0, 0.1, 1.0), clampf(vn / 20.0, 0.1, 0.8))
				if car.audio and vn > 3.0:
					car.audio.hit(vn)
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
		var rad: float = c["rad"]
		if absf(l.x) < CAR_HALF.x + rad and absf(l.y) < CAR_HALF.y + rad:
			c["hit"] = true
			var mass: float = c["mass"]
			var v := Vector3(car.vel.x, 0, car.vel.y)
			var fling := 1.25 / sqrt(mass + 0.2)           # light cones fly, crates mostly tumble
			var side := Vector3(c["pos"].x - car.position.x, 0, c["pos"].z - car.position.z).normalized()
			c["vel"] = v * randf_range(0.8, 1.1) * fling + side * randf_range(1.0, 3.0) + Vector3(0, randf_range(2.5, 5.5) * fling, 0)
			c["spin"] = Vector3(randf_range(-12, 12), randf_range(-6, 6), randf_range(-12, 12)) * fling
			car.vel *= 1.0 - 0.035 * mass
			for o in _cones:   # whatever was stacked on it comes down too
				if not o["hit"] and Vector2(o["pos"].x - c["pos"].x, o["pos"].z - c["pos"].z).length() < 0.3:
					o["hit"] = true
					o["vel"] = c["vel"] * 0.6 + Vector3(0, 1.5, 0)
					o["spin"] = c["spin"] * 0.7
			_jolt(clampf((0.04 + v.length() / 160.0) * (0.4 + 0.6 * mass), 0.04, 0.3), 0.08 + 0.1 * mass)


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


## Knocked props fly, bounce and come to rest on their sides; once you're well away (out of
## sight in the fog) they quietly stand back up where they were, so the town isn't wrecked for good.
func _fly_cones(dt: float) -> void:
	for c in _cones:
		if not c["hit"]:
			continue
		var n: Node3D = c["node"]
		if c["down"]:
			var far := Vector2(car.position.x - c["home"].x, car.position.z - c["home"].z).length() > 70.0
			c["away"] = c["away"] + dt if far else 0.0
			if c["away"] > 8.0:
				c["hit"] = false
				c["down"] = false
				c["away"] = 0.0
				c["pos"] = c["home"]
				n.position = c["home"]
				n.rotation = c["rot"]
			continue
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
				c["pos"].y = gy + float(PROP[c["kind"]][2])
		n.position = c["pos"]
