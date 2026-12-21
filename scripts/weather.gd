## Weather: fog that sits in the valleys and rain that comes and goes. Tuned to be moody, not
## blinding: the road stays readable 80-100 m ahead, lamps glow through it, and far hills fade
## into a grey wall. While it rains the tarmac goes wet and shiny under the lamps.
class_name Weather
extends Node3D

const DROPS := 900
const FOG := Color(0.16, 0.18, 0.17)   # Silent Hill f: grey with a sick green cast
const SKY_TOP := Color(0.02, 0.025, 0.07)   # skyline shader's sky_top    # pale enough to read as fog, not just "more night"
const DRY_ROUGH := {"road": 0.55, "asphalt": 0.55, "gravel": 1.0}
const WET_ROUGH := {"road": 0.28, "asphalt": 0.3, "gravel": 0.6}

var env: Environment
var rain := 0.0                  # current intensity 0..1
var _target := 0.0
var cycle := false               # showers coming and going on their own (off until the real weather system)
var _t := 0.0
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.randomize()
	# fog: a pale grey-blue wall, thicker low down (mist pooling in the valleys and the village)
	env.fog_enabled = true
	env.fog_light_color = FOG
	env.fog_light_energy = 1.0
	env.fog_density = 0.022
	env.fog_sky_affect = 1.0     # the open sky above the skyline ring is pure fog (no seam at its top edge)
	env.fog_height = 12.0
	env.fog_height_density = 0.035
	env.background_color = Color(0.05, 0.055, 0.08)
	# the skyline shader works in linear light; convert so its haze matches the fog exactly
	RenderingServer.global_shader_parameter_set("haze_color", FOG.srgb_to_linear())
	# rain streaks
	var quad := QuadMesh.new()
	quad.size = Vector2(0.02, 0.75)
	quad.center_offset = Vector3(0, -0.45, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = DROPS
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for k in DROPS:
		mm.set_instance_transform(k, Transform3D(Basis(), Vector3(rng.randf() * 30.0, rng.randf() * 16.0, rng.randf() * 30.0)))
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/rain.gdshader")
	_mat.set_shader_parameter("count", float(DROPS))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.extra_cull_margin = 16384.0   # it lives wherever the camera is
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_t = _rng.randf_range(120.0, 240.0)
	_apply()


func _process(dt: float) -> void:
	# showers come and go: a few minutes of rain, a couple dry, drifting between
	_t -= dt
	if cycle and _t <= 0.0:
		_target = 0.0 if _target > 0.5 else _rng.randf_range(0.6, 1.0)
		_t = _rng.randf_range(150.0, 300.0) if _target > 0.0 else _rng.randf_range(90.0, 180.0)
	rain = move_toward(rain, _target, dt / 20.0)   # ~20 s to roll in or ease off
	_apply()


func set_rain(on: bool) -> void:
	_target = 1.0 if on else 0.0
	rain = _target
	_t = 240.0
	_apply()


func _apply() -> void:
	_mat.set_shader_parameter("amount", rain)
	for k in DRY_ROUGH:
		Road.mat(k).set_shader_parameter("roughness", lerpf(DRY_ROUGH[k], WET_ROUGH[k], clampf(rain * 1.5, 0.0, 1.0)))
	env.fog_density = lerpf(0.02, 0.026, rain)
	var haze := lerpf(0.75, 0.95, rain)
	RenderingServer.global_shader_parameter_set("sky_haze", haze)
	env.background_color = FOG   # (fully fogged anyway: the open sky above the ring is fog colour)
