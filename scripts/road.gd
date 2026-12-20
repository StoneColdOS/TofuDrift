## One road of the map: a smooth curve through control points, resampled every ~2 m, that builds
## its own tarmac, gravel shoulders, guardrail, retaining walls, street lamps and bend chevrons.
## The world (night_road.gd) lays several of these out and joins them with junction pads.
class_name Road
extends Node3D

const SEGMENT := 10                 # samples per mesh chunk (culling + per-mesh light limits)
const SPACING := 2.0                # metres between samples
const VIS_RANGE := 260.0            # chunks beyond this aren't drawn (fog hides them anyway)

const TEX_ROAD := preload("res://assets/env/road.png")
const TEX_ASPHALT := preload("res://assets/env/asphalt.png")
const TEX_GRAVEL := preload("res://assets/env/gravel.png")
const TEX_RAIL := preload("res://assets/env/guardrail.png")
const TEX_CONCRETE := preload("res://assets/env/concrete.png")

# ---- spec (set before build)
var road_name := ""
var width := 9.0
var shoulder := 2.4
var surface := "road"               # "road" (lines), "asphalt" (plain), "gravel"
var rail_side := 0.0                # +1 right, -1 left, 0 none (right = to your right driving pts[0] -> end)
var wall_ranges: Array = []         # [[from, to, side]]: mossy retaining wall
var lamp_side := -1.0               # +1 / -1, 0 none, 2 alternate both sides
var lamp_every := 14
var chevrons := true
var keep_clear: Array = []          # junction points (Vector3): no rails/lamps/chevrons near them

# ---- built
var pts: Array[Vector3] = []
var tangents: Array[Vector3] = []
var samples := 0
var lights: Array[Light3D] = []

static var _mats := {}


## Catmull-Rom through the control points (open curve), resampled to even spacing.
func make(control: Array) -> void:
	var dense: Array[Vector3] = []
	var n := control.size()
	for s in n - 1:
		var p0: Vector3 = control[maxi(s - 1, 0)]
		var p1: Vector3 = control[s]
		var p2: Vector3 = control[s + 1]
		var p3: Vector3 = control[mini(s + 2, n - 1)]
		for k in 24:
			var t := k / 24.0
			var t2 := t * t
			var t3 := t2 * t
			dense.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	dense.append(control[n - 1])
	pts = [dense[0]]
	var carry := 0.0
	for k in range(1, dense.size()):
		var a: Vector3 = dense[k - 1]
		var b: Vector3 = dense[k]
		var seg := a.distance_to(b)
		while carry + seg >= SPACING:
			var t := (SPACING - carry) / seg
			a = a.lerp(b, t)
			seg = a.distance_to(b)
			pts.append(a)
			carry = 0.0
		carry += seg
	if pts[-1].distance_to(control[n - 1]) > 0.5:
		pts.append(control[n - 1])
	samples = pts.size()
	for i in samples:
		var t := pts[mini(i + 1, samples - 1)] - pts[maxi(i - 1, 0)]
		tangents.append(Vector3(t.x, 0.0, t.z).normalized())   # flat: "right" stays level


## Drape the centre line over the terrain (call once Terrain knows the crests).
func lift() -> void:
	for i in samples:
		pts[i] = Terrain.on(pts[i])


func right(i: int) -> Vector3:
	var t := tangents[i]
	return Vector3(-t.z, 0.0, t.x)


func length() -> float:
	return (samples - 1) * SPACING


func _clear(i: int, extra := 6.0) -> bool:
	for j in keep_clear:
		if Vector2(pts[i].x - j.x, pts[i].z - j.z).length() < width * 0.5 + extra:
			return false
	return true


func has_rail(i: int) -> bool:
	return rail_side != 0.0 and _clear(i, 7.0)


func wall_side(i: int) -> float:
	for w in wall_ranges:
		if i >= w[0] and i < w[1]:
			return w[2]
	return 0.0


static func mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: Material
	match key:
		"road":
			m = Psx.mat(Color.WHITE, TEX_ROAD, Vector2.ONE, 0.55)
		"asphalt":
			m = Psx.mat(Color(0.9, 0.9, 0.9), TEX_ASPHALT, Vector2.ONE, 0.55)
		"gravel":
			m = Psx.mat(Color(0.8, 0.8, 0.8), TEX_GRAVEL, Vector2.ONE, 1.0)
		"rail":
			m = Psx.mat(Color.WHITE, TEX_RAIL, Vector2.ONE, 0.35)
		"wall":
			m = Psx.mat(Color(0.85, 0.85, 0.85), TEX_CONCRETE, Vector2.ONE, 0.9)
		"post":
			m = Psx.mat(Color(0.45, 0.47, 0.52))
		"pole":
			m = Psx.mat(Color(0.22, 0.24, 0.3), null, Vector2.ONE, 0.5)
		"lamp_head":
			m = Psx.glow(Color(1.0, 0.8, 0.5), 7.0)
	_mats[key] = m
	return m


func build() -> void:
	_surface()
	_shoulders()
	if rail_side != 0.0:
		_rail()
	_walls()
	if lamp_side != 0.0:
		_lamps()
	if chevrons:
		_chevrons()


func _chunk(st: SurfaceTool, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.visibility_range_end = VIS_RANGE
	add_child(mi)


func _surface() -> void:
	var m := mat(surface)
	var tile := 20.0 if surface == "road" else (width * 2.0 if surface == "asphalt" else width)   # road/asphalt tex = 20 m long
	for s in range(0, samples - 1, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in range(s, mini(s + SEGMENT, samples - 1)):
			var b := a + 1
			var v0 := a * SPACING / tile
			var v1 := b * SPACING / tile
			var al := Terrain.on(pts[a] - right(a) * width * 0.5, 0.06)
			var ar := Terrain.on(pts[a] + right(a) * width * 0.5, 0.06)
			var bl := Terrain.on(pts[b] - right(b) * width * 0.5, 0.06)
			var br := Terrain.on(pts[b] + right(b) * width * 0.5, 0.06)
			for v in [[al, Vector2(0, v0)], [bl, Vector2(0, v1)], [ar, Vector2(1, v0)],
					[ar, Vector2(1, v0)], [bl, Vector2(0, v1)], [br, Vector2(1, v1)]]:
				st.set_normal(Terrain.smooth_normal(v[0].x, v[0].z))
				st.set_uv(v[1])
				st.add_vertex(v[0])
		_chunk(st, m)


func _shoulders() -> void:
	if shoulder <= 0.0:
		return
	var m := mat("gravel")
	for s in range(0, samples - 1, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in range(s, mini(s + SEGMENT, samples - 1)):
			var b := a + 1
			for sd: float in [-1.0, 1.0]:
				var in_a := Terrain.on(pts[a] + right(a) * sd * width * 0.5, 0.05)
				var in_b := Terrain.on(pts[b] + right(b) * sd * width * 0.5, 0.05)
				var out_a := Terrain.on(in_a + right(a) * sd * shoulder, 0.05)
				var out_b := Terrain.on(in_b + right(b) * sd * shoulder, 0.05)
				var v0 := a * SPACING / 2.4
				var v1 := b * SPACING / 2.4
				var quad := [[in_a, Vector2(0, v0)], [in_b, Vector2(0, v1)], [out_a, Vector2(1, v0)],
						[out_a, Vector2(1, v0)], [in_b, Vector2(0, v1)], [out_b, Vector2(1, v1)]]
				if sd < 0.0:
					quad = [quad[0], quad[2], quad[1], quad[3], quad[5], quad[4]]   # keep faces up
				for v in quad:
					st.set_normal(Terrain.smooth_normal(v[0].x, v[0].z))
					st.set_uv(v[1])
					st.add_vertex(v[0])
		_chunk(st, m)


func _rail() -> void:
	var off := width * 0.5 + 0.9
	var posts: Array[Transform3D] = []
	for s in range(0, samples - 1, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for a in range(s, mini(s + SEGMENT, samples - 1)):
			var b := a + 1
			if not has_rail(a) or not has_rail(b):
				continue
			any = true
			var pa := Terrain.on(pts[a] + right(a) * off * rail_side)
			var pb := Terrain.on(pts[b] + right(b) * off * rail_side)
			var n := -right(a) * rail_side
			var u0 := a * SPACING / 1.2
			var u1 := b * SPACING / 1.2
			var quad := [[pa + Vector3.UP * 0.45, Vector2(u0, 1)], [pb + Vector3.UP * 0.45, Vector2(u1, 1)],
					[pa + Vector3.UP * 0.75, Vector2(u0, 0)], [pa + Vector3.UP * 0.75, Vector2(u0, 0)],
					[pb + Vector3.UP * 0.45, Vector2(u1, 1)], [pb + Vector3.UP * 0.75, Vector2(u1, 0)]]
			for v in quad:
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
			if a % 2 == 0:
				posts.append(Transform3D(Basis(), pa + Vector3.UP * 0.37))
		if any:
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat("rail")
			mi.visibility_range_end = VIS_RANGE
			add_child(mi)
	if posts.is_empty():
		return
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 0.75, 0.12)
	post.material = mat("post")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post
	mm.instance_count = posts.size()
	for k in posts.size():
		mm.set_instance_transform(k, posts[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _walls() -> void:
	var off := width * 0.5 + 2.6
	var h := 4.4
	for w in wall_ranges:
		var side: float = w[2]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in range(w[0], mini(w[1], samples - 1)):
			var b := a + 1
			var pa := Terrain.on(pts[a] + right(a) * off * side, -0.8)   # footing buried in the bank
			var pb := Terrain.on(pts[b] + right(b) * off * side, -0.8)
			var n := -right(a) * side   # faces the road
			var u0 := a * SPACING / h
			var u1 := b * SPACING / h
			var quad := [[pa, Vector2(u0, 1)], [pa + Vector3.UP * h, Vector2(u0, 0)], [pb, Vector2(u1, 1)],
					[pb, Vector2(u1, 1)], [pa + Vector3.UP * h, Vector2(u0, 0)], [pb + Vector3.UP * h, Vector2(u1, 0)]]
			if side > 0.0:
				quad = [quad[0], quad[2], quad[1], quad[3], quad[5], quad[4]]
			for v in quad:
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
		_chunk(st, mat("wall"))


func _lamps() -> void:
	var k := 0
	for i in range(lamp_every / 2, samples, lamp_every):
		if not _clear(i, 4.0):
			continue
		var sd := lamp_side
		if lamp_side == 2.0:
			sd = 1.0 if k % 2 == 0 else -1.0
		k += 1
		if wall_side(i) == sd:
			continue
		var side := right(i) * sd
		var g := Node3D.new()
		g.position = Terrain.on(pts[i] + side * (width * 0.5 + 1.4), -0.1)
		g.rotation.y = atan2(side.x, side.z)   # local -Z points at the road
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.1
		cyl.height = 6.6
		cyl.radial_segments = 6
		pole.mesh = cyl
		pole.material_override = mat("pole")
		pole.position.y = 3.3
		g.add_child(pole)
		var arm := MeshInstance3D.new()
		var arm_mesh := BoxMesh.new()
		arm_mesh.size = Vector3(0.1, 0.1, 2.0)
		arm.mesh = arm_mesh
		arm.material_override = mat("pole")
		arm.position = Vector3(0, 6.5, -1.0)
		g.add_child(arm)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.45, 0.12, 0.7)
		head.mesh = head_mesh
		head.material_override = mat("lamp_head")
		head.position = Vector3(0, 6.42, -2.0)
		g.add_child(head)
		var h := Psx.halo(Color(1.0, 0.72, 0.4), 2.2, 0.8)
		h.position = Vector3(0, 6.25, -2.0)
		g.add_child(h)
		var beam := Psx.cone(Color(1.0, 0.72, 0.42), 6.2, 2.6)
		beam.position = Vector3(0, 3.2, -2.0)
		g.add_child(beam)
		for c in g.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).visibility_range_end = 180.0
		var light := OmniLight3D.new()
		light.position = Vector3(0, 5.8, -2.0)
		light.omni_range = 18.0
		light.light_energy = 6.0
		light.omni_attenuation = 0.8
		light.light_color = Color(1.0, 0.7, 0.4)
		light.distance_fade_enabled = true   # far lamps switch off: keeps the handheld's light count down
		light.distance_fade_begin = 90.0
		light.distance_fade_length = 30.0
		g.add_child(light)
		lights.append(light)
		add_child(g)


static var _chev_mats: Array = []


func _chevrons() -> void:
	if _chev_mats.is_empty():
		var img := Image.create(32, 8, false, Image.FORMAT_RGB8)
		for y in 8:
			for x in 32:
				var c := Color(0.75, 0.08, 0.1)
				if (x + absi(y - 4)) % 8 < 3:
					c = Color(0.95, 0.95, 0.92)
				img.set_pixel(x, y, c)
		var tex := ImageTexture.create_from_image(img)
		for dir in [1.0, -1.0]:
			var m := Psx.mat(Color.WHITE, tex, Vector2(dir, 1.0), 0.6)
			m.set_shader_parameter("emission_from_tex", true)
			m.set_shader_parameter("emission_energy", 0.45)
			_chev_mats.append(m)
	var board := QuadMesh.new()
	board.size = Vector2(2.4, 0.6)
	var last := -99
	for i in range(6, samples - 6, 3):
		var h0 := atan2(-tangents[i - 6].x, -tangents[i - 6].z)
		var h1 := atan2(-tangents[i + 6].x, -tangents[i + 6].z)
		var bend := wrapf(h1 - h0, -PI, PI)
		if absf(bend) < 0.3 or i - last < 5 or not _clear(i, 6.0):
			continue
		last = i
		var outside := right(i) if bend > 0.0 else -right(i)   # left bend -> boards on the right
		var off := width * 0.5 + (1.0 if outside.dot(right(i) * rail_side) <= 0.0 else 1.25)
		var mi := MeshInstance3D.new()
		mi.mesh = board
		mi.position = Terrain.on(pts[i] + outside * off, 1.05)
		mi.rotation.y = atan2(-outside.x, -outside.z)          # +Z faces the road
		var basis_x := Vector3(cos(mi.rotation.y), 0.0, -sin(mi.rotation.y))
		mi.material_override = _chev_mats[0] if basis_x.dot(tangents[i]) > 0.0 else _chev_mats[1]
		mi.visibility_range_end = 180.0
		add_child(mi)
