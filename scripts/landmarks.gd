## Places worth finding: the world-building layer. Rural Japan, long abandoned, wrapped in fog:
## shut-up dojos with torn paper screens, a hillside shrine behind a run of weathered torii,
## stone jizo with faded bibs, a vending machine humming alone in the woods, an overlook at the
## summit, and red spider lilies (higanbana) growing where nobody goes anymore.
## Everything is built from simple shapes here, as placeholders for proper models later.
class_name Landmarks
extends Node3D

var world: Node3D
var codec: Codec
var car: Car

var _rng := RandomNumberGenerator.new()
var _flickers: Array = []        # [OmniLight3D, base energy, material or null, timer]
var _spots: Array = []           # discovery radio lines: [position, who, line, said]
var _m := {}                     # shared materials


func build() -> void:
	_rng.seed = 1960
	_materials()
	# three dojos: one on the pass, one off the farm road, one by the river
	_dojo("pass", 0.3, -1.0, 16.0, 0)
	_dojo("farm", 0.45, -1.0, 13.0, 1)
	_dojo("river", 0.45, -1.0, 14.0, 2)
	_shrine("pass", 0.8, -1.0)
	_vending("pass", 0.58, -1.0)
	_vending("farm", 0.75, 1.0)
	_jizo("lane", 0.6, -1.0)
	_jizo("river", 0.72, -1.0)
	_overlook("summit", 0.45, 1.0)
	_lilies()


# ---------------------------------------------------------------- materials

func _materials() -> void:
	_m.wood = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.2, 0.14, 0.1), 0.05, 11), Vector2(2, 2), 0.9)
	_m.wood_pale = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.36, 0.3, 0.24), 0.05, 12), Vector2(1, 2), 0.9)
	_m.stone = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.3, 0.31, 0.3), 0.06, 13), Vector2(2, 2), 1.0)
	_m.moss_stone = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.24, 0.29, 0.22), 0.07, 14), Vector2(1, 1), 1.0)
	_m.roof = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.12, 0.13, 0.15), 0.04, 15), Vector2(6, 3), 0.7)
	_m.paper = Psx.glow(Color(0.85, 0.78, 0.6), 0.25)
	_m.paper_lit = Psx.glow(Color(1.0, 0.72, 0.42), 1.6)
	_m.dark = Psx.mat(Color(0.01, 0.01, 0.012))
	_m.torii = Psx.mat(Color.WHITE, Psx.noise_tex(32, Color(0.55, 0.12, 0.07), 0.07, 16), Vector2(1, 2), 0.85)
	_m.black = Psx.mat(Color(0.05, 0.05, 0.06), null, Vector2.ONE, 0.6)
	_m.bib = Psx.mat(Color(0.55, 0.08, 0.07), null, Vector2.ONE, 1.0)
	_m.lantern = Psx.glow(Color(1.0, 0.5, 0.25), 2.2)


# ---------------------------------------------------------------- placement

## Origin beside a road (fraction along it, side, setback from the paved edge), sitting on the
## lowest ground under a footprint of the given radius; +Z faces the road.
func _site(road: String, frac: float, side: float, setback: float, radius: float) -> Transform3D:
	var r: Road = world.roads[road]
	var i := clampi(int(r.samples * frac), 2, r.samples - 3)
	var d := r.right(i) * side
	var pos := r.pts[i] + d * (r.width * 0.5 + setback)
	var low := INF
	for k in 13:
		var rr := 0.0 if k == 0 else (radius if k <= 8 else radius * 0.5)
		var o := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * rr
		low = minf(low, Terrain.height(pos.x + o.x, pos.z + o.z))
	pos.y = low - 0.05
	# keep the trees off it
	for k in 5:
		world.buildings.append(pos + Vector3(cos(k * 1.26), 0, sin(k * 1.26)) * radius * 0.6)
	return Transform3D(Basis.looking_at(d, Vector3.UP), pos)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = 220.0
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, segs := 8) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = 220.0
	parent.add_child(mi)
	return mi


func _light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng_: float, flicker: Material = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_
	l.distance_fade_enabled = true
	l.distance_fade_begin = 90.0
	l.distance_fade_length = 25.0
	parent.add_child(l)
	_flickers.append([l, energy, flicker, _rng.randf_range(0.5, 3.0)])
	return l


func _spot_line(at: Vector3, who: String, line: String) -> void:
	_spots.append([at, who, line, false])


# ---------------------------------------------------------------- the dojos

## An abandoned dojo: stone plinth (digs into slopes), a raised veranda, dark timber walls, a row
## of paper screens (some torn out, one faintly lit from inside), a heavy tiled roof that's
## started to sag, a wooden name board, a paper lantern on the eave.
func _dojo(road: String, frac: float, side: float, setback: float, variant: int) -> void:
	var xf := _site(road, frac, side, setback, 8.0)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	var W := 12.0     # width (along the road)
	var D := 9.0      # depth
	var H := 3.4      # wall height
	var cz := -D * 0.5 - 1.6   # building centre, set back behind the veranda
	# plinth and steps
	_box(g, Vector3(W + 1.2, 3.0, D + 1.2), Vector3(0, -1.2, cz), _m.stone)
	_box(g, Vector3(W + 1.0, 0.18, 1.8), Vector3(0, 0.38, -0.95), _m.wood_pale)     # veranda
	_box(g, Vector3(2.6, 0.2, 0.7), Vector3(0, 0.1, 0.4), _m.stone)                  # step
	# inside is dark (you see it through the torn screens)
	_box(g, Vector3(W - 0.4, H - 0.2, D - 0.4), Vector3(0, 0.3 + H * 0.5, cz), _m.dark)
	# side and back walls
	_box(g, Vector3(0.25, H, D), Vector3(-W * 0.5, 0.3 + H * 0.5, cz), _m.wood)
	_box(g, Vector3(0.25, H, D), Vector3(W * 0.5, 0.3 + H * 0.5, cz), _m.wood)
	_box(g, Vector3(W, H, 0.25), Vector3(0, 0.3 + H * 0.5, cz - D * 0.5), _m.wood)
	# front: posts and paper screens
	var front_z := cz + D * 0.5
	var bays := 6
	var bw := W / bays
	var lit_bay := (variant * 2 + 1) % bays
	for b in bays + 1:
		_box(g, Vector3(0.22, H, 0.22), Vector3(-W * 0.5 + b * bw, 0.3 + H * 0.5, front_z), _m.wood)
	for b in bays:
		var x := -W * 0.5 + (b + 0.5) * bw
		var torn := (b + variant) % 3 == 0
		if b == lit_bay:
			_box(g, Vector3(bw - 0.25, H - 0.6, 0.05), Vector3(x, 0.3 + H * 0.5, front_z), _m.paper_lit)
		elif torn:
			# a screen hanging off its frame, the dark room behind
			_box(g, Vector3(bw - 0.25, (H - 0.6) * 0.45, 0.05), Vector3(x, 0.3 + H - 0.9, front_z + 0.08), _m.paper, Vector3(0.15, 0, 0.12))
		else:
			_box(g, Vector3(bw - 0.25, H - 0.6, 0.05), Vector3(x, 0.3 + H * 0.5, front_z), _m.paper)
		# lattice bars
		_box(g, Vector3(bw - 0.25, 0.05, 0.07), Vector3(x, 0.3 + H * 0.5, front_z + 0.03), _m.wood)
	_box(g, Vector3(W, 0.3, 0.3), Vector3(0, 0.3 + H - 0.15, front_z), _m.wood)    # lintel
	# roof: two heavy slabs meeting at a ridge, a little overhang, the whole thing sagging
	var roof := Node3D.new()
	roof.position = Vector3(0, 0.3 + H, cz)
	roof.rotation = Vector3(0, 0, 0.025 * (1 if variant % 2 == 0 else -1))
	g.add_child(roof)
	var pitch := 0.5
	var half := (D + 3.4) * 0.5
	var slab := half / cos(pitch)
	for s in [-1.0, 1.0]:
		_box(roof, Vector3(W + 3.0, 0.35, slab), Vector3(0, half * tan(pitch) * 0.5, s * half * 0.5), _m.roof, Vector3(pitch * s, 0, 0))
	_box(roof, Vector3(W + 3.2, 0.4, 0.6), Vector3(0, half * tan(pitch) + 0.1, 0), _m.roof)       # ridge
	for x in [-1.0, 1.0]:
		_box(roof, Vector3(0.5, 0.35, 0.5), Vector3(x * (W * 0.5 + 1.5), half * tan(pitch) + 0.35, 0), _m.roof, Vector3(0, 0, -0.4 * x))   # ridge ends turned up
	# gable ends filled in
	for x in [-W * 0.5, W * 0.5]:
		var tri := _box(roof, Vector3(0.2, half * tan(pitch), D * 0.6), Vector3(x, half * tan(pitch) * 0.45, 0), _m.wood)
		tri.scale = Vector3(1, 1, 1)
	# name board beside the entrance, and a lantern on the eave
	_box(g, Vector3(0.5, 2.4, 0.08), Vector3(W * 0.5 - 0.6, 1.9, front_z + 0.7), _m.wood_pale, Vector3(0, 0, 0.06))
	var lan := _cyl(g, 0.28, 0.6, Vector3(-W * 0.5 + 1.5, 0.3 + H - 0.4, front_z + 0.9), _m.lantern, 8)
	lan.rotation = Vector3(0, 0, 0.12)
	lan.add_child(Psx.halo(Color(1.0, 0.5, 0.25), 1.6, 0.6))
	_light(g, Vector3(-W * 0.5 + 1.5, 0.3 + H - 0.8, front_z + 1.4), Color(1.0, 0.55, 0.3), 1.6, 9.0, _m.lantern)
	_light(g, Vector3(-W * 0.5 + (lit_bay + 0.5) * bw, 1.6, front_z + 1.2), Color(1.0, 0.7, 0.4), 0.8, 5.0, null)
	# spider lilies crowding the plinth
	_lily_patch(xf * Vector3(0, 0, cz + D * 0.5 + 1.0), 9.0, 70)
	world._hazards.add_box(Transform3D(xf.basis, xf * Vector3(0, 0, cz)), Vector2(W * 0.5 + 0.6, D * 0.5 + 0.6))
	var lines := [
		["general", "Dojo's been shut since the '60s. Nobody trains there. ...Nobody living."],
		["captain", "Lights on in the old dojo again. Keep driving."],
		["general", "Third dojo up here. Same name board on all of them. Don't read it."],
	]
	_spot_line(xf.origin, lines[variant][0], lines[variant][1])


# ---------------------------------------------------------------- shrine and torii

## A run of weathered torii climbing away from the road to a little shrine with stone lanterns.
func _shrine(road: String, frac: float, side: float) -> void:
	var xf := _site(road, frac, side, 3.0, 4.0)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	var gates := 5
	for k in gates:
		var z := -1.0 - k * 3.2
		var y := Terrain.height((xf * Vector3(0, 0, z)).x, (xf * Vector3(0, 0, z)).z) - xf.origin.y
		_torii(g, Vector3(0, y, z), 1.0 - k * 0.05)
	var sz := -1.0 - gates * 3.2 - 3.0
	var sp := xf * Vector3(0, 0, sz)
	var sy := Terrain.height(sp.x, sp.z) - xf.origin.y
	for k in 5:
		world.buildings.append(xf * Vector3(0, 0, -2.0 - k * 4.0))
	# the shrine (hokora) on a stone base
	_box(g, Vector3(2.6, 1.6, 2.6), Vector3(0, sy + 0.2, sz), _m.moss_stone)
	_box(g, Vector3(1.6, 1.4, 1.4), Vector3(0, sy + 1.7, sz), _m.wood)
	_box(g, Vector3(1.2, 0.9, 0.05), Vector3(0, sy + 1.7, sz + 0.71), _m.paper_lit)
	for s in [-1.0, 1.0]:
		_box(g, Vector3(2.2, 0.15, 1.3), Vector3(0, sy + 2.7, sz + s * 0.45), _m.roof, Vector3(0.6 * s, 0, 0))
	_light(g, Vector3(0, sy + 1.8, sz + 1.3), Color(1.0, 0.7, 0.4), 1.2, 6.0, _m.paper_lit)
	# stone lanterns (toro) either side
	for x in [-2.4, 2.4]:
		_cyl(g, 0.18, 1.0, Vector3(x, sy + 0.9, sz + 1.6), _m.stone, 6)
		_box(g, Vector3(0.6, 0.45, 0.6), Vector3(x, sy + 1.6, sz + 1.6), _m.stone)
		_box(g, Vector3(0.36, 0.25, 0.36), Vector3(x, sy + 1.6, sz + 1.6), _m.lantern)
		_box(g, Vector3(0.8, 0.15, 0.8), Vector3(x, sy + 1.92, sz + 1.6), _m.stone)
	_lily_patch(sp, 10.0, 120)
	_lily_patch(xf * Vector3(0, 0, -6), 6.0, 50)
	_spot_line(xf.origin, "captain", "...Shrine's still got a candle going. Who's lighting it?")


func _torii(parent: Node3D, at: Vector3, s: float) -> void:
	var g := Node3D.new()
	g.position = at
	g.scale = Vector3.ONE * s
	g.rotation.z = _rng.randf_range(-0.03, 0.03)   # leaning, the way old ones do
	parent.add_child(g)
	for x in [-1.8, 1.8]:
		_cyl(g, 0.2, 4.4, Vector3(x, 2.2, 0), _m.torii, 8)
		_cyl(g, 0.26, 0.5, Vector3(x, 0.25, 0), _m.black, 8)
	_box(g, Vector3(4.2, 0.24, 0.26), Vector3(0, 3.55, 0), _m.torii)            # nuki
	_box(g, Vector3(5.4, 0.3, 0.45), Vector3(0, 4.35, 0), _m.torii)             # kasagi
	_box(g, Vector3(5.8, 0.16, 0.55), Vector3(0, 4.56, 0), _m.black)
	for x in [-1.0, 1.0]:
		_box(g, Vector3(0.6, 0.16, 0.55), Vector3(x * 2.95, 4.66, 0), _m.black, Vector3(0, 0, -0.35 * x))   # upturned tips
	_box(g, Vector3(0.2, 0.8, 0.2), Vector3(0, 3.95, 0), _m.torii)             # gakuzuka


# ---------------------------------------------------------------- small things

## A vending machine alone in the trees, humming, its panel the only light for half a kilometre.
func _vending(road: String, frac: float, side: float) -> void:
	var xf := _site(road, frac, side, 2.5, 1.5)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	_box(g, Vector3(1.1, 1.9, 0.8), Vector3(0, 0.95, 0), Psx.mat(Color(0.82, 0.84, 0.88), null, Vector2.ONE, 0.5))
	var panel := Psx.glow(Color(0.75, 0.9, 1.0), 3.0)
	_box(g, Vector3(0.9, 0.95, 0.04), Vector3(0, 1.35, 0.41), panel)
	var cols := [Color(1, 0.3, 0.2), Color(0.3, 0.6, 1), Color(1, 0.85, 0.3), Color(0.4, 0.9, 0.4)]
	for row in 2:
		for c in 4:
			_box(g, Vector3(0.14, 0.24, 0.04), Vector3(-0.3 + c * 0.2, 1.55 - row * 0.4, 0.44), Psx.glow(cols[(c + row) % 4], 2.0))
	_box(g, Vector3(0.7, 0.2, 0.05), Vector3(0, 0.45, 0.41), _m.black)
	var h := Psx.halo(Color(0.75, 0.9, 1.0), 3.0, 0.5)
	h.position = Vector3(0, 1.4, 0.8)
	g.add_child(h)
	_light(g, Vector3(0, 1.5, 1.4), Color(0.75, 0.9, 1.0), 2.0, 7.0, panel)
	world._hazards.add_box(Transform3D(xf.basis, xf.origin), Vector2(0.7, 0.6))
	_spot_line(xf.origin, "captain", "Vending machine out here? Who restocks it? ...Don't buy anything.")


## A row of little stone jizo by the road, faded red bibs.
func _jizo(road: String, frac: float, side: float) -> void:
	var xf := _site(road, frac, side, 1.2, 2.5)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	for k in 6:
		var x := -1.9 + k * 0.75
		var p := xf * Vector3(x, 0, 0)
		var y := Terrain.height(p.x, p.z) - xf.origin.y
		var sc := _rng.randf_range(0.8, 1.05)
		var body := _cyl(g, 0.2 * sc, 0.6 * sc, Vector3(x, y + 0.3 * sc, 0), _m.moss_stone, 6)
		body.rotation.z = _rng.randf_range(-0.08, 0.08)
		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.15 * sc
		sm.height = 0.3 * sc
		sm.radial_segments = 6
		sm.rings = 3
		head.mesh = sm
		head.material_override = _m.moss_stone
		head.position = Vector3(x, y + 0.72 * sc, 0)
		g.add_child(head)
		_box(g, Vector3(0.34 * sc, 0.22 * sc, 0.05), Vector3(x, y + 0.5 * sc, 0.19 * sc), _m.bib, Vector3(0.2, 0, 0))
	_lily_patch(xf.origin, 4.0, 25)


## The summit overlook: a bench and a coin telescope pointed down at the village lights.
func _overlook(road: String, frac: float, side: float) -> void:
	var xf := _site(road, frac, side, 2.0, 2.0)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	_box(g, Vector3(1.8, 0.08, 0.45), Vector3(-1.2, 0.48, 0), _m.wood_pale)
	_box(g, Vector3(1.8, 0.4, 0.06), Vector3(-1.2, 0.75, -0.22), _m.wood_pale)
	for x in [-1.9, -0.5]:
		_box(g, Vector3(0.08, 0.48, 0.4), Vector3(x, 0.24, 0), _m.black)
	_cyl(g, 0.06, 1.1, Vector3(1.2, 0.55, 0), _m.black, 6)
	var scope := _cyl(g, 0.16, 0.6, Vector3(1.2, 1.25, -0.05), Psx.mat(Color(0.2, 0.45, 0.4), null, Vector2.ONE, 0.4), 8)
	scope.rotation = Vector3(PI * 0.5 - 0.25, 0, 0)
	_spot_line(xf.origin, "general", "Whole village from up here. ...Fewer lights than last year.")


# ---------------------------------------------------------------- spider lilies

var _lily_mesh: ArrayMesh


func _lily() -> ArrayMesh:
	if _lily_mesh:
		return _lily_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(0.15, 0.3, 0.12)
	var red := Color(0.85, 0.06, 0.05)
	var quad := func(a: Vector3, b: Vector3, w: Vector3, c: Color):
		for v in [a - w, a + w, b + w, a - w, b + w, b - w, a - w, b + w, a + w, a - w, b - w, b + w]:   # both sides
			st.set_color(c)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	quad.call(Vector3(0, 0, 0), Vector3(0, 0.55, 0), Vector3(0.015, 0, 0), green)
	quad.call(Vector3(0, 0, 0), Vector3(0, 0.55, 0), Vector3(0, 0, 0.015), green)
	# the head: thin curled petals and long stamens fanning out and up
	for k in 6:
		var a := k * TAU / 6.0
		var out := Vector3(cos(a), 0, sin(a))
		quad.call(Vector3(0, 0.55, 0), Vector3(0, 0.62, 0) + out * 0.13, out.cross(Vector3.UP) * 0.022, red)
		quad.call(Vector3(0, 0.56, 0), Vector3(0, 0.75, 0) + out * 0.17, out.cross(Vector3.UP) * 0.006, red)
	_lily_mesh = st.commit()
	return _lily_mesh


var _lily_mat: ShaderMaterial


func _lily_patch(center: Vector3, radius: float, count: int) -> void:
	if _lily_mat == null:
		_lily_mat = Psx.mat(Color.WHITE, null, Vector2.ONE, 0.9)
		_lily_mat.set_shader_parameter("use_vertex_color", true)
		_lily_mat.set_shader_parameter("emission", Color.WHITE)
		_lily_mat.set_shader_parameter("emission_energy", 0.45)   # they almost glow in the fog
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _lily()
	mm.instance_count = count
	for k in count:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * radius
		var p := center + Vector3(cos(a), 0, sin(a)) * r
		if world.on_pavement(p):
			p += Vector3(cos(a), 0, sin(a)) * radius   # not on the road
		p.y = Terrain.height(p.x, p.z) - 0.03
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3))
		mm.set_instance_transform(k, Transform3D(b, p))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _lily_mat
	mi.visibility_range_end = 120.0
	add_child(mi)


## Drifts of lilies along the country roads, thickest in the lonely stretches.
func _lilies() -> void:
	for spec in [["farm", 0.15, 1.0], ["farm", 0.3, -1.0], ["farm", 0.6, 1.0], ["farm", 0.85, -1.0],
			["river", 0.2, -1.0], ["river", 0.35, -1.0], ["river", 0.66, -1.0],
			["pass", 0.15, 1.0], ["pass", 0.45, -1.0], ["pass", 0.7, 1.0], ["summit", 0.25, -1.0], ["lane", 0.85, 1.0]]:
		var r: Road = world.roads[spec[0]]
		var i := clampi(int(r.samples * spec[1]), 0, r.samples - 1)
		var c: Vector3 = r.pts[i] + r.right(i) * float(spec[2]) * (r.width * 0.5 + r.shoulder + 4.0)
		_lily_patch(c, 5.0, 60)


# ---------------------------------------------------------------- life

func _process(dt: float) -> void:
	# lanterns and screens gutter now and then
	for f in _flickers:
		f[3] -= dt
		if f[3] <= 0.0:
			var dim := _rng.randf() < 0.3
			f[3] = _rng.randf_range(0.04, 0.15) if dim else _rng.randf_range(0.8, 4.0)
			(f[0] as OmniLight3D).light_energy = f[1] * (0.25 if dim else 1.0)
	if car == null or codec == null:
		return
	for s in _spots:
		if not s[3] and Vector2(car.position.x - s[0].x, car.position.z - s[0].z).length() < 28.0:
			s[3] = true
			codec.say(s[1], s[2])
