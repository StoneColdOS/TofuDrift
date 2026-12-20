class_name UtilityPoles
extends Node3D
## Rural Japan's telephone poles: grey concrete poles along the roads with a crossarm, the odd
## transformer can, faded ad plates at eye height, and wires sagging pole to pole. In the fog it's
## the wires and pole tops you see first; they make the empty country feel lived in (and lonely).
## Cheap: two MultiMeshes for the poles and one line mesh for every wire on the map.

const GAP := 32.0           # metres between poles
const H := 9.0              # pole height
const ARM_Y := 8.3
const CABLE_Y := 6.6        # the fat telephone cable runs lower

var world   # NightRoad
var _band := Psx.mat(Color(0.7, 0.58, 0.14), null, Vector2.ONE, 0.6)


func build() -> void:
	var concrete := Psx.mat(Color(0.52, 0.52, 0.49), world.TEX_CONCRETE, Vector2(0.4, 2.0), 0.9)
	var dark := Psx.mat(Color(0.2, 0.21, 0.2), null, Vector2.ONE, 0.6)
	var can := Psx.mat(Color(0.42, 0.45, 0.44), null, Vector2.ONE, 0.5)
	var plates: Array[Material] = [Psx.mat(Color(0.86, 0.72, 0.18), null, Vector2.ONE, 0.6),
		Psx.mat(Color(0.25, 0.42, 0.66), null, Vector2.ONE, 0.6), Psx.mat(Color(0.8, 0.78, 0.72), null, Vector2.ONE, 0.6)]
	var plain := _pole_mesh(concrete, dark, null, null)
	var with_can := _pole_mesh(concrete, dark, can, null)
	var avoid: Array[Vector3] = [Vector3(-55, 0, 0)]
	for h in Delivery.HOUSES:
		avoid.append(h[1])
	for sp in world.SHOPS:
		avoid.append(sp[1])
	var xf_plain: Array[Transform3D] = []
	var xf_can: Array[Transform3D] = []
	var plate_xf := [[], [], []]
	var wires := PackedVector3Array()
	var step := int(GAP / Road.SPACING)
	var n := 0
	for key in world.roads:
		var rd: Road = world.roads[key]
		var sd := -rd.lamp_side if absf(rd.lamp_side) == 1.0 else 1.0
		var prev := []   # previous pole's wire anchors in this run
		var i := step / 2
		while i < rd.samples:
			var ok := rd._clear(i, 5.0) and rd.wall_side(i) != sd
			for q in avoid:
				if Vector2(rd.pts[i].x - q.x, rd.pts[i].z - q.z).length() < 12.0:
					ok = false
			if not ok:
				prev = []
				i += step
				continue
			var across := rd.right(i) * sd
			var base := Terrain.on(rd.pts[i] + across * (rd.width * 0.5 + rd.shoulder + 1.2), -0.2)
			# pole's local +X runs across the road (the crossarm), -Z along it
			var b := Basis(across, Vector3.UP, across.cross(Vector3.UP)).rotated(Vector3.UP, randf_range(-0.04, 0.04))
			var xf := Transform3D(b, base)
			if n % 3 == 1:
				xf_can.append(xf)
			else:
				xf_plain.append(xf)
			if n % 2 == 0:
				var k := n % 3
				plate_xf[k].append(xf)
			n += 1
			var anchors := [xf * Vector3(-0.7, ARM_Y + 0.12, 0), xf * Vector3(0.0, ARM_Y + 0.12, 0),
				xf * Vector3(0.7, ARM_Y + 0.12, 0), xf * Vector3(-0.16, CABLE_Y, 0)]
			if not prev.is_empty() and prev[1].distance_to(anchors[1]) < GAP * 1.6:
				for w in anchors.size():
					_catenary(wires, prev[w], anchors[w], 0.35 + 0.25 * float(w == 3))
			prev = anchors
			i += step
	_multi(plain, xf_plain)
	_multi(with_can, xf_can)
	for k in 3:
		var pm := BoxMesh.new()
		pm.size = Vector3(0.36, 0.9, 0.02)
		pm.material = plates[k]
		var shifted: Array[Transform3D] = []
		for xf: Transform3D in plate_xf[k]:
			# on the road-facing side of the pole at eye height
			shifted.append(xf * Transform3D(Basis.IDENTITY, Vector3(-0.17, 1.9, 0)) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
		_multi(pm, shifted)
	if wires.size() > 0:
		var am := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = wires
		am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
		var wm := StandardMaterial3D.new()
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm.albedo_color = Color(0.04, 0.045, 0.045)
		am.surface_set_material(0, wm)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 20.0
		add_child(mi)


## A wire hanging between two anchors: a shallow parabola in 8 straight bits.
func _catenary(out: PackedVector3Array, a: Vector3, b: Vector3, sag: float) -> void:
	var segs := 8
	var last := a
	for s in range(1, segs + 1):
		var t := float(s) / segs
		var p := a.lerp(b, t)
		p.y -= sag * 4.0 * t * (1.0 - t) * (a.distance_to(b) / GAP)
		out.append(last)
		out.append(p)
		last = p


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


## One mesh per pole style: tapered concrete shaft, steel crossarm with insulators, a step bolt
## ladder, and (optionally) a transformer can hung on the road side.
var _parts := {}   # material -> SurfaceTool, while assembling one pole


func _pole_mesh(concrete: Material, dark: Material, can: Material, _plate: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	_parts = {}
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.11
	shaft.bottom_radius = 0.16
	shaft.height = H
	shaft.radial_segments = 8
	_add(am, shaft, Transform3D(Basis.IDENTITY, Vector3(0, H * 0.5, 0)), concrete)
	var arm := BoxMesh.new()
	arm.size = Vector3(1.7, 0.1, 0.1)
	_add(am, arm, Transform3D(Basis.IDENTITY, Vector3(0, ARM_Y, 0)), dark)
	var brace := BoxMesh.new()
	brace.size = Vector3(0.9, 0.05, 0.05)
	for s in [-1.0, 1.0]:
		_add(am, brace, Transform3D(Basis(Vector3.BACK, s * 0.6), Vector3(s * 0.3, ARM_Y - 0.25, 0)), dark)
	var ins := CylinderMesh.new()
	ins.top_radius = 0.04
	ins.bottom_radius = 0.06
	ins.height = 0.18
	ins.radial_segments = 5
	for x in [-0.7, 0.0, 0.7]:
		_add(am, ins, Transform3D(Basis.IDENTITY, Vector3(x, ARM_Y + 0.12, 0)), dark)
	var bolt := BoxMesh.new()
	bolt.size = Vector3(0.36, 0.03, 0.03)
	for k in 6:
		var y := 2.6 + k * 0.42
		_add(am, bolt, Transform3D(Basis(Vector3.UP, (k % 2) * PI * 0.5), Vector3(0, y, 0)), dark)
	var band := CylinderMesh.new()   # the yellow-black warning band at the bottom
	band.top_radius = 0.165
	band.bottom_radius = 0.17
	band.height = 0.5
	band.radial_segments = 8
	_add(am, band, Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)), _band)
	if can:
		var c := CylinderMesh.new()
		c.top_radius = 0.26
		c.bottom_radius = 0.26
		c.height = 0.75
		c.radial_segments = 8
		_add(am, c, Transform3D(Basis.IDENTITY, Vector3(-0.42, ARM_Y - 1.3, 0)), can)
		var lid := CylinderMesh.new()
		lid.top_radius = 0.18
		lid.bottom_radius = 0.28
		lid.height = 0.12
		lid.radial_segments = 8
		_add(am, lid, Transform3D(Basis.IDENTITY, Vector3(-0.42, ARM_Y - 0.86, 0)), can)
	for mat in _parts:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _parts[mat].commit_to_arrays())
		am.surface_set_material(am.get_surface_count() - 1, mat)
	return am


func _add(_am: ArrayMesh, m: PrimitiveMesh, xf: Transform3D, mat: Material) -> void:
	if not _parts.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_parts[mat] = st
	_parts[mat].append_from(m, 0, xf)
