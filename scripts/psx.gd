## PS1 look helpers: materials, texture generation, full-screen finish.
class_name Psx
extends RefCounted

const SURFACE := preload("res://shaders/psx.gdshader")
const POST := preload("res://shaders/psx_post.gdshader")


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
static func convert_tree(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D:
				mi.set_surface_override_material(i, from_base(src))


static func from_base(b: BaseMaterial3D) -> ShaderMaterial:
	var m := mat(b.albedo_color, b.albedo_texture, Vector2(b.uv1_scale.x, b.uv1_scale.y), b.roughness)
	m.set_shader_parameter("metallic", b.metallic)
	if b.emission_enabled:
		m.set_shader_parameter("emission", b.emission)
		m.set_shader_parameter("emission_energy", b.emission_energy_multiplier)
	# Make the car's lamps actually glow at night.
	var n := b.resource_name.to_lower()
	var lamp := 0.0
	if "headlight" in n:
		lamp = 2.2
	elif "brake" in n or "tail" in n:
		lamp = 1.4
	elif "amber" in n or "signal" in n:
		lamp = 0.8
	if lamp > 0.0:
		m.set_shader_parameter("emission_from_tex", true)
		m.set_shader_parameter("emission_energy", lamp)
	return m


static func add_post(parent: Node) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = POST
	rect.material = m
	layer.add_child(rect)
	parent.add_child(layer)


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
