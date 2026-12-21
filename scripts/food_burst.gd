## The "oh no" moment, in 3D: when the order is ruined, copies of the real food pieces (same models,
## same textures) launch out of the inset corner and fly at the camera, slap against the "glass",
## stick flattened for a moment, slide down and drop away. Broth or soy splats land with drips.
## A transparent full-screen viewport that only renders while a burst is playing.
class_name FoodBurst
extends Control

const GLASS := 16.0        # cm in front of the camera where things hit
const START_DEPTH := 140.0

var _vp: SubViewport
var _view: TextureRect
var _cam: Camera3D
var _root: Node3D
var _bits: Array = []
var _rng := RandomNumberGenerator.new()
var _blob_tex: ImageTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(480, 270)
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.texture = _vp.get_texture()
	_view.size = size
	_view.visible = false
	add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.48, 0.62)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.72)
	key.light_energy = 1.4
	key.rotation = Vector3(deg_to_rad(-35), deg_to_rad(-30), 0)
	_vp.add_child(key)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.near = 1.0
	_cam.far = 400.0
	_vp.add_child(_cam)
	_root = Node3D.new()
	_vp.add_child(_root)
	_blob_tex = _make_blob()


## pieces: MeshInstance3D nodes to copy (the real food). from: HUD point the food comes out of.
func launch(pieces: Array, from: Vector2, kind: String, count := 30) -> void:
	_vp.size = Vector2i((size * InputSetup.ui_scale()).round())
	_view.visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var start_dir := _ray(from)
	var splat_col: Color = {"ramen": Color(0.82, 0.68, 0.48), "drinks": Color(0.55, 0.62, 0.3), "dessert": Color(0.98, 0.96, 0.92),
		"takoyaki": Color(0.36, 0.18, 0.08), "tofu": Color(0.95, 0.93, 0.86), "onigiri": Color(0.97, 0.96, 0.92),
		"sushi": Color(0.94, 0.5, 0.32), "karaage": Color(0.72, 0.42, 0.15), "dango": Color(0.95, 0.72, 0.78)}.get(kind, Color(0.28, 0.15, 0.07))
	for i in count:
		var node: Node3D
		var scale_k := 1.0
		var is_splat := pieces.is_empty() or i % 4 == 3
		var is_noodle := kind == "ramen" and i % 4 == 1
		if is_noodle:
			node = Node3D.new()
			var nm := MeshInstance3D.new()
			nm.mesh = _noodle_mesh()
			nm.material_override = _noodle_mat()
			node.add_child(nm)
			scale_k = _rng.randf_range(0.45, 0.7)
		elif is_splat:
			node = _splat_quad(splat_col if kind != "bento" or i % 2 == 0 else Color(0.97, 0.96, 0.92))
		else:
			var src: MeshInstance3D = _pick(pieces)
			var m := src.duplicate() as MeshInstance3D
			m.transform = Transform3D.IDENTITY
			node = Node3D.new()
			node.add_child(m)
			# centre the piece on its own pivot so it spins nicely
			m.position = -src.get_aabb().get_center()
			scale_k = _rng.randf_range(0.38, 0.6)
		_root.add_child(node)
		# land somewhere across the screen, mostly up and left of the inset
		var land := Vector2(_rng.randf_range(0.04, 0.9), _rng.randf_range(0.05, 0.8)) * size
		var dir_end := _ray(land)
		_bits.append({
			"node": node, "splat": is_splat,
			"p0": start_dir * START_DEPTH * _rng.randf_range(0.8, 1.1),
			"p1": dir_end * GLASS / maxf(-dir_end.z, 0.05),
			"arc": Vector3(0, _rng.randf_range(8, 30), 0),
			"roll": _rng.randf_range(-0.6, 0.6), "roll_v": _rng.randf_range(-5, 5),
			"wob": _rng.randf_range(0.2, 0.5), "ph": _rng.randf() * TAU,
			"dur": _rng.randf_range(0.35, 0.8), "delay": _rng.randf_range(0.0, 0.18),
			"t": 0.0, "stuck": false, "slide": _rng.randf_range(1.0, 3.0), "fall": 0.0,
			"life": _rng.randf_range(1.0, 2.2), "s": scale_k,
			"hits": _rng.randf() < 0.8,   # a few whip past instead of sticking
		})
		node.visible = false


## Prefer the big, recognisable pieces (chashu, eggs, naruto, rice clumps, tofu) over tiny ones.
func _pick(pieces: Array) -> MeshInstance3D:
	var total := 0.0
	var w: Array[float] = []
	for p in pieces:
		var a: AABB = (p as MeshInstance3D).get_aabb()
		var big := a.size.x * a.size.z
		w.append(pow(big, 0.75) + 0.5)
		total += w[-1]
	var roll := _rng.randf() * total
	for i in pieces.size():
		roll -= w[i]
		if roll <= 0.0:
			return pieces[i]
	return pieces[-1]


var _nmat: Material
func _noodle_mat() -> Material:
	if _nmat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.98, 0.85, 0.5)
		m.roughness = 0.35
		m.metallic_specular = 0.7
		_nmat = m
	return _nmat


## A wavy noodle strand (a few cm of tube), lying in the XZ plane so it shows face-on when stuck.
func _noodle_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var length := _rng.randf_range(4.0, 8.0)
	var amp := _rng.randf_range(0.3, 0.8)
	var freq := _rng.randf_range(1.5, 3.0)
	var rad := 0.16
	var rings: Array = []
	for k in n:
		var t := float(k) / (n - 1)
		var c := Vector3((t - 0.5) * length, 0, sin(t * TAU * freq * 0.5) * amp)
		var nxt := Vector3((t + 0.01 - 0.5) * length, 0, sin((t + 0.01) * TAU * freq * 0.5) * amp)
		var tan := (nxt - c).normalized()
		var side := tan.cross(Vector3.UP).normalized()
		var ring: Array = []
		for q in 5:
			var a := q / 5.0 * TAU
			ring.append([c + (side * cos(a) + Vector3.UP * sin(a)) * rad, side * cos(a) + Vector3.UP * sin(a)])
		rings.append(ring)
	for k in n - 1:
		for q in 5:
			var a: Array = rings[k][q]
			var b: Array = rings[k][(q + 1) % 5]
			var c: Array = rings[k + 1][(q + 1) % 5]
			var d: Array = rings[k + 1][q]
			for v in [a, b, c, a, c, d]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()


func _ray(hud: Vector2) -> Vector3:
	var px := hud / size * Vector2(_vp.size)
	return _cam.project_ray_normal(px)


func _process(dt: float) -> void:
	if _bits.is_empty():
		if _view.visible:
			_view.visible = false
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	for b in _bits:
		var n: Node3D = b["node"]
		b["t"] += dt
		var t: float = b["t"] - b["delay"]
		if t < 0.0:
			continue
		n.visible = true
		if not b["stuck"]:
			var k := clampf(t / b["dur"], 0.0, 1.0)
			var e := k * k   # accelerating toward the camera
			var p: Vector3 = (b["p0"] as Vector3).lerp(b["p1"], e) + (b["arc"] as Vector3) * sin(k * PI)
			if not b["hits"]:
				p = (b["p0"] as Vector3).lerp((b["p1"] as Vector3) * 0.4 + Vector3(0, 0, 10), e)
			n.position = p
			# tumble a little but keep the top (the cut face: swirl, yolk, naruto) turned to the player
			b["roll"] += b["roll_v"] * dt
			var w: float = b["wob"] * sin(t * 9.0 + b["ph"])
			n.rotation = Vector3(PI * 0.5 + w, w * 0.7, b["roll"]) if not b["splat"] else Vector3(0, 0, b["roll"])
			n.scale = Vector3.ONE * b["s"]
			if k >= 1.0:
				if b["hits"]:
					b["stuck"] = true
					b["t"] = b["delay"]
					# SPLAT: squashed flat against the glass, facing the player
					if b["splat"]:
						n.rotation = Vector3(0, 0, b["roll"])
						n.scale = Vector3(1.3, 1.3, 1.0) * b["s"]
					else:   # squashed flat against the glass, face to the player
						n.rotation = Vector3(PI * 0.5, 0, b["roll"])
						n.scale = Vector3(1.3, 0.45, 1.3) * b["s"]
				else:
					b["t"] = 99.0   # gone past
		else:
			# slide down the glass, then let go
			if t > b["life"]:
				b["fall"] += 60.0 * dt
			n.position.y -= (b["slide"] + b["fall"]) * dt
			if b["splat"]:   # drips stretch as it runs
				n.scale.y = minf(n.scale.y + dt * 0.25, 2.2)
	_bits = _bits.filter(_keep)


func _keep(b: Dictionary) -> bool:
	var n: Node3D = b["node"]
	var gone: bool = (not b["stuck"] and b["t"] > 50.0) or (b["stuck"] and n.position.y < -GLASS * 0.8)
	if gone:
		n.queue_free()
	return not gone


## A flat irregular splat with drips, lit like the food.
func _splat_quad(col: Color) -> Node3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1) * _rng.randf_range(1.0, 2.0)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = _blob_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.roughness = 0.15
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material_override = m
	var holder := Node3D.new()
	holder.add_child(q)
	return holder


## Blob mask: a lumpy splat with a couple of drips running down.
func _make_blob() -> ImageTexture:
	var s := 48
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var blobs := []
	for k in 9:
		var a := r.randf() * TAU
		var d := r.randf_range(0.0, 0.28)
		blobs.append([Vector2(0.5 + cos(a) * d, 0.42 + sin(a) * d * 0.8), r.randf_range(0.09, 0.2)])
	var drips := [[0.38, 0.95], [0.6, 0.8], [0.52, 0.7]]
	for y in s:
		for x in s:
			var p := Vector2(x + 0.5, y + 0.5) / s
			var inside := false
			for b in blobs:
				if p.distance_to(b[0]) < b[1]:
					inside = true
			for d in drips:
				if absf(p.x - d[0]) < 0.035 and p.y > 0.4 and p.y < d[1]:
					inside = true
			var shade := 1.05 - 0.45 * p.distance_to(Vector2(0.42, 0.36)) + r.randf_range(-0.06, 0.06)
			img.set_pixel(x, y, Color(shade, shade, shade, 1.0 if inside else 0.0))
	for k in 10:   # little fat droplets / highlights
		var c := Vector2i(r.randi_range(12, 36), r.randi_range(8, 28))
		if img.get_pixelv(c).a > 0.5:
			img.set_pixelv(c, Color(1.35, 1.3, 1.2, 1.0))
			img.set_pixelv(c + Vector2i(1, 0), Color(1.2, 1.15, 1.05, 1.0))
	return ImageTexture.create_from_image(img)
