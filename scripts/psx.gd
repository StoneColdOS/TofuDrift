## PS1 look helpers: materials, texture generation, full-screen finish.
class_name Psx
extends RefCounted

const SURFACE := preload("res://shaders/psx.gdshader")
const POST := preload("res://shaders/psx_post.gdshader")
const CONE := preload("res://shaders/light_cone.gdshader")

static var _halo_tex: GradientTexture2D


static func mat(color: Color, tex: Texture2D = null, uv_scale := Vector2.ONE, rough := 0.8) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("uv_scale", uv_scale)
	if tex:
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("has_tex", true)
	return m


static func glow(color: Color, energy := 3.0) -> ShaderMaterial:
	var m := mat(color)
	m.set_shader_parameter("emission", color)
	m.set_shader_parameter("emission_energy", energy)
	return m


## Swap every standard material under `root` (e.g. an imported .glb) for the PS1 shader.
## Pixel-art models (tiny hand-painted textures): sample them with hard texels even in the smooth
## look, and treat their painted windows as solid, glossy surfaces rather than see-through glass.
static var pixel_art := false
static var paint_gloss := 1.4


static func convert_tree(root: Node, object_grid := false, grid_color := Color(0.25, 0.55, 1.0)) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D:
				var m := from_base(src)
				if object_grid and m is ShaderMaterial:
					m.set_shader_parameter("car_body", not m.has_meta("lamp"))
					m.set_shader_parameter("grid_object_space", true)
					m.set_shader_parameter("grid_size", 0.35)
					m.set_shader_parameter("grid_color", grid_color)
				mi.set_surface_override_material(i, m)


const GLASS := preload("res://shaders/car_glass.gdshader")


static func from_base(b: BaseMaterial3D) -> Material:
	var lname := b.resource_name.to_lower()
	if "glass" in lname or "windshield" in lname or ("window" in lname and "gasket" not in lname):
		return _glass(b)   # every car gets real glass now (the interior is built behind it)
	var m := mat(b.albedo_color, b.albedo_texture, Vector2(b.uv1_scale.x, b.uv1_scale.y), b.roughness)
	if pixel_art and b.albedo_texture:
		m.set_shader_parameter("crisp", true)
	m.set_shader_parameter("metallic", b.metallic)
	if b.emission_enabled:
		m.set_shader_parameter("emission", b.emission)
		m.set_shader_parameter("emission_energy", b.emission_energy_multiplier)
		if b.emission_texture:   # textured glow (e.g. a cigarette ember): use the surface colour
			m.set_shader_parameter("emission_from_tex", true)
	# Car paint and chrome: glossy, with the fake night reflection.
	if "paint" in lname:
		m.set_shader_parameter("roughness", 0.22)
		m.set_shader_parameter("metallic", 0.35)
		m.set_shader_parameter("albedo", b.albedo_color.lightened(0.04))
		m.set_shader_parameter("gloss", paint_gloss)
	elif "alloy silver" in lname or "exhaust" in lname or "mirror reflection" in lname:
		m.set_shader_parameter("roughness", 0.25)
		m.set_shader_parameter("gloss", 0.7)
	elif "trim" in lname or "molding" in lname:
		m.set_shader_parameter("roughness", 0.35)
		m.set_shader_parameter("gloss", 0.4)
	# Make the car's lamps actually glow at night.
	var n := b.resource_name.to_lower()
	var lamp := 0.0
	if "headlight" in n:
		lamp = 3.5
	elif "brake" in n or "tail" in n:
		lamp = 2.5
	elif "amber" in n or "signal" in n:
		lamp = 0.8
	if lamp > 0.0:
		m.set_shader_parameter("emission_from_tex", true)
		m.set_shader_parameter("emission_energy", lamp)
		m.set_meta("lamp", "head" if "headlight" in n else ("amber" if lamp < 1.0 else "tail"))
		if "lens" in n:   # the separate glass pieces cut from the scan: tidy, glossy, tinted glow
			m.set_shader_parameter("gloss", 1.0)
			m.set_shader_parameter("roughness", 0.15)
			if "amber" in n:
				m.set_shader_parameter("lamp_tint", Vector3(1.3, 0.55, 0.12))
			elif "headlight" in n:
				m.set_shader_parameter("emission_energy", 1.5)
				m.set_shader_parameter("lamp_tint", Vector3(1.0, 0.95, 0.86))
			else:
				m.set_shader_parameter("lamp_tint", Vector3(1.6, 0.16, 0.12))
	return m


static func add_post(parent: Node) -> ShaderMaterial:
	var layer := CanvasLayer.new()
	layer.layer = -1   # under every HUD layer: grades the 3D world only, text stays clean
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = POST
	rect.material = m
	layer.add_child(rect)
	parent.add_child(layer)
	return m


## Noisy single-colour texture (asphalt, grass, walls).
static func noise_tex(size: int, base: Color, amount: float, seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var d := rng.randf_range(-amount, amount)
			img.set_pixel(x, y, Color(base.r + d, base.g + d, base.b + d))
	return ImageTexture.create_from_image(img)


static func checker_tex(a: Color, b: Color, seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var c := a if ((x / 32) + (y / 32)) % 2 == 0 else b
			var d := rng.randf_range(-0.04, 0.04)
			img.set_pixel(x, y, Color(c.r + d, c.g + d, c.b + d))
	return ImageTexture.create_from_image(img)


## Soft additive glow sprite that always faces the camera.
static func halo(color: Color, size: float, strength := 1.0) -> MeshInstance3D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.18, Color(1, 1, 1, 0.35))   # tighter core, faster falloff: less fuzz
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(1.0, 0.5)
		_halo_tex.width = 64
		_halo_tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = false
	m.albedo_texture = _halo_tex
	m.albedo_color = Color(color.r * strength, color.g * strength, color.b * strength, 1.0)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Faint light beam (cone) for streetlights.
static func cone(color: Color, height: float, radius: float) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.25
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 12
	c.cap_top = false
	c.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = CONE
	m.set_shader_parameter("color", color)
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Car glass stays see-through (tinted) so you can spot the driver inside.
static func _glass(_b: BaseMaterial3D) -> Material:
	# Tinted, reflective at glancing angles, see-through face-on so the driver still shows.
	var g := ShaderMaterial.new()
	g.shader = GLASS
	return g
