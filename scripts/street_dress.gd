class_name StreetDress
extends Node3D
## The small stuff that makes a Japanese back road read as one: orange curve mirrors on junction
## corners, yellow bend-warning diamonds before the tight corners, and the concrete U-gutters with
## grates that run along every town street. Batched: a handful of MultiMeshes and strip meshes.

const TOWN := ["main", "cross_w", "cross_e", "lane", "back"]

var world   # NightRoad
var _parts := {}


func build() -> void:
	_mirrors()
	_bend_signs()
	for key in TOWN:
		if world.roads.has(key):
			_gutter(world.roads[key], 1.0)
			_gutter(world.roads[key], -1.0)


# ---------------------------------------------------------------- curve mirrors

func _mirrors() -> void:
	var orange := Psx.mat(Color(0.86, 0.38, 0.1), null, Vector2.ONE, 0.5)
	var rim := Psx.mat(Color(0.9, 0.42, 0.12), null, Vector2.ONE, 0.4)
	var glass := Psx.mat(Color(0.62, 0.66, 0.68), null, Vector2.ONE, 0.05)
	var am := ArrayMesh.new()
	_parts = {}
	var pole := CylinderMesh.new()
	pole.top_radius = 0.045
	pole.bottom_radius = 0.05
	pole.height = 3.0
	pole.radial_segments = 6
	_add(pole, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)), orange)
	var disc := CylinderMesh.new()   # the mirror: a flat disc facing local -Z, tilted down a bit
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.06
	disc.radial_segments = 14
	var face := Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.RIGHT, -0.12)
	_add(disc, Transform3D(face, Vector3(0, 3.05, -0.06)), glass)
	var ring := CylinderMesh.new()
	ring.top_radius = 0.48
	ring.bottom_radius = 0.48
	ring.height = 0.05
	ring.radial_segments = 14
	_add(ring, Transform3D(face, Vector3(0, 3.05, -0.02)), rim)
	var hood := BoxMesh.new()
	hood.size = Vector3(0.9, 0.05, 0.22)
	_add(hood, Transform3D(Basis.IDENTITY, Vector3(0, 3.55, -0.08)), rim)
	_commit(am)
	var xfs: Array[Transform3D] = []
	for j: Vector3 in world.junctions:
		# stand on a corner, facing back across the junction so drivers see round it
		var best_d := INF
		var corner := Vector3.ZERO
		var facing := Vector3.FORWARD
		for key in world.roads:
			var rd: Road = world.roads[key]
			var i: int = world.idx_near(key, j)
			if Vector2(rd.pts[i].x - j.x, rd.pts[i].z - j.z).length() > 4.0:
				continue
			var k := clampi(i + (6 if i < rd.samples / 2 else -6), 0, rd.samples - 1)
			var p: Vector3 = rd.pts[k] + rd.right(k) * (rd.width * 0.5 + 1.0)
			var d := Vector2(p.x - j.x, p.z - j.z).length()
			if d < best_d:
				best_d = d
				corner = p
				facing = (j - p)
		if best_d == INF:
			continue
		facing.y = 0.0
		var z := -facing.normalized()
		var b := Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)
		xfs.append(Transform3D(b, Terrain.on(corner, -0.1)))
	_multi(am, xfs)


# ---------------------------------------------------------------- bend warnings

func _bend_signs() -> void:
	var back := Psx.mat(Color(0.5, 0.52, 0.5), null, Vector2.ONE, 0.6)
	var post := Road.mat("post")
	for flip in [1.0, -1.0]:   # left- and right-hand bend versions (mirrored artwork)
		var face := Psx.mat(Color.WHITE, _arrow_tex(flip < 0.0), Vector2.ONE, 0.5)
		var am := ArrayMesh.new()
		_parts = {}
		var p := CylinderMesh.new()
		p.top_radius = 0.035
		p.bottom_radius = 0.035
		p.height = 2.2
		p.radial_segments = 6
		_add(p, Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)), post)
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 0.75)
		var diamond := Basis(Vector3.BACK, PI * 0.25)
		_add(q, Transform3D(diamond.rotated(Vector3.UP, PI), Vector3(0, 2.25, -0.03)), face)
		var bk := BoxMesh.new()
		bk.size = Vector3(0.75, 0.75, 0.02)
		_add(bk, Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0, 2.25, 0.0)), back)
		_commit(am)
		var xfs: Array[Transform3D] = []
		for key in world.roads:
			var rd: Road = world.roads[key]
			if rd.surface == "gravel":
				continue
			var last := -999
			for i in range(20, rd.samples - 20, 3):
				var turn := rd.tangents[i - 8].signed_angle_to(rd.tangents[i + 8], Vector3.UP)
				if absf(turn) < 0.75 or i - last < 40 or not rd._clear(i, 8.0):
					continue
				if signf(turn) != flip:
					continue
				last = i
				# one sign each way, ~25 m before the bend, on the right-hand verge
				for dir in [1, -1]:
					var at := clampi(i - dir * 13, 0, rd.samples - 1)
					var t: Vector3 = rd.tangents[at] * float(dir)
					var side := Vector3(-t.z, 0, t.x) * -1.0
					var pos := Terrain.on(rd.pts[at] + side * (rd.width * 0.5 + 1.1), -0.1)
					var b := Basis(t.cross(Vector3.UP).normalized() * -1.0, Vector3.UP, t)   # face oncoming
					var xf := Transform3D(b, pos)
					if dir == -1:   # seen from the other direction the bend turns the other way
						continue
					xfs.append(xf)
		_multi(am, xfs)


func _arrow_tex(mirror: bool) -> ImageTexture:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.92, 0.72, 0.1))
	for y in s:
		for x in s:
			if x < 2 or y < 2 or x > s - 3 or y > s - 3:
				img.set_pixel(x, y, Color(0.08, 0.08, 0.08))
	# a bold bent arrow (up, then hooks right), drawn on the diamond's diagonal axes
	for t in range(7, 25):
		for w in range(-2, 2):
			img.set_pixel(clampi(t, 0, s - 1), clampi(s - 1 - t + w + 2, 0, s - 1), Color(0.06, 0.06, 0.06))
	for t in range(0, 9):
		for w in range(-2, 2):
			img.set_pixel(clampi(24 - t + w, 0, s - 1), clampi(7 + w, 0, s - 1), Color(0.06, 0.06, 0.06))
			img.set_pixel(clampi(24 + w, 0, s - 1), clampi(7 + t, 0, s - 1), Color(0.06, 0.06, 0.06))
	if mirror:
		img.flip_x()
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- gutters

## Concrete U-ditch along a town street: a pale lip, a dark slot, grates every few metres.
func _gutter(rd: Road, side: float) -> void:
	var lip := Psx.mat(Color(0.56, 0.56, 0.53), world.TEX_CONCRETE, Vector2(0.5, 0.5), 0.9)
	var slot := Psx.mat(Color(0.05, 0.06, 0.06), null, Vector2.ONE, 0.2)
	var grate := Psx.mat(Color(0.18, 0.19, 0.19), null, Vector2.ONE, 0.4)
	var st_lip := SurfaceTool.new()
	st_lip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_slot := SurfaceTool.new()
	st_slot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grates: Array[Transform3D] = []
	var off := rd.width * 0.5 + 0.12
	for a in range(0, rd.samples - 1):
		var b := a + 1
		if not rd._clear(a, 2.0) or not rd._clear(b, 2.0):
			continue
		var ra := rd.right(a) * side
		var rb := rd.right(b) * side
		# lip | slot | lip, from the road edge outward
		var bands := [[0.0, 0.12, st_lip, 0.04], [0.12, 0.42, st_slot, 0.0], [0.42, 0.56, st_lip, 0.04]]
		for band in bands:
			var y: float = band[3]
			var a0 := Terrain.on(rd.pts[a] + ra * (off + band[0]), y)
			var a1 := Terrain.on(rd.pts[a] + ra * (off + band[1]), y)
			var b0 := Terrain.on(rd.pts[b] + rb * (off + band[0]), y)
			var b1 := Terrain.on(rd.pts[b] + rb * (off + band[1]), y)
			var st: SurfaceTool = band[2]
			for v in [[a0, 0.0], [b0, 1.0], [a1, 0.0], [a1, 0.0], [b0, 1.0], [b1, 1.0]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v[1] * 0.5, (a * Road.SPACING) * 0.5))
				st.add_vertex(v[0])
		if a % 4 == 0:
			var c := Terrain.on(rd.pts[a] + ra * (off + 0.27), 0.03)
			var t := rd.tangents[a]
			grates.append(Transform3D(Basis(Vector3.UP, atan2(t.x, t.z)), c))
	for pair in [[st_lip, lip], [st_slot, slot]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (pair[0] as SurfaceTool).commit()
		mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var gm := BoxMesh.new()
	gm.size = Vector3(0.34, 0.02, 0.6)
	gm.material = grate
	_multi(gm, grates)


# ---------------------------------------------------------------- helpers

func _add(m: PrimitiveMesh, xf: Transform3D, mat: Material) -> void:
	if not _parts.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_parts[mat] = st
	_parts[mat].append_from(m, 0, xf)


func _commit(am: ArrayMesh) -> void:
	for mat in _parts:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _parts[mat].commit_to_arrays())
		am.surface_set_material(am.get_surface_count() - 1, mat)


func _multi(mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
