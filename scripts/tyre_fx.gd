## Drift effects from the tyres: smoke pouring off the rear wheels when they slide or spin,
## black rubber laid on the road behind every sliding wheel, and the squeal of the tyres.
class_name TyreFx
extends Node3D

const MARKS := 1600                 # skid mark pieces kept on the road (oldest get reused)
const MARK_W := 0.24
const SQUEAL := preload("res://assets/audio/sfx/squeal.wav")

var car: Car
var _mm: MultiMesh
var _next := 0
var _last: Dictionary = {}          # wheel -> last mark position
var _smoke: Array[CPUParticles3D] = []
var _squeal: AudioStreamPlayer
var _sq := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	# --- skid marks: one multimesh of thin quads laid on the road
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(MARK_W, 1.0)
	q.orientation = PlaneMesh.FACE_Y
	_mm.mesh = q
	_mm.instance_count = MARKS
	for i in MARKS:
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -999, 0)))
		_mm.set_instance_color(i, Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.02)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.6
	mat.render_priority = -1
	mmi.material_override = mat
	add_child(mmi)
	# --- smoke off each rear wheel
	for k in 2:
		var p := CPUParticles3D.new()
		p.amount = 90
		p.lifetime = 2.2
		p.local_coords = false
		p.emitting = false
		var m := QuadMesh.new()
		m.size = Vector2(1, 1)
		p.mesh = m
		var sm := StandardMaterial3D.new()
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.vertex_color_use_as_albedo = true
		sm.albedo_texture = _soft_tex()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # reads in the dark, like smoke caught in the lights
		sm.roughness = 1.0
		p.material_override = sm
		p.direction = Vector3(0, 1, 0)
		p.spread = 70.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 0.35, 0)
		p.damping_min = 0.6
		p.damping_max = 1.2
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.9))
		sc.add_point(Vector2(1, 4.8))
		p.scale_amount_curve = sc
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.2
		var gr := Gradient.new()
		gr.set_color(0, Color(0.62, 0.62, 0.64, 0.55))
		gr.set_color(1, Color(0.4, 0.42, 0.44, 0.0))
		p.color_ramp = gr
		add_child(p)
		_smoke.append(p)
	_squeal = AudioStreamPlayer.new()
	_squeal.stream = SQUEAL
	_squeal.volume_db = -80.0
	add_child(_squeal)
	_squeal.play()


func _soft_tex() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


func _process(dt: float) -> void:
	if car == null:
		return
	var rear := car.rear_wheels()
	var front := car.front_wheels()
	var rs := car.rear_slip
	var fs := car.front_slip
	var on_ground := not car.airborne
	var spd := car.vel.length()
	# smoke: heavy rear slip at speed, or a burnout
	var smoke := clampf((rs - 5.0) / 9.0, 0.0, 1.0) if on_ground and spd > 2.0 else 0.0
	for k in mini(rear.size(), 2):
		var p := _smoke[k]
		p.global_position = rear[k].global_position + Vector3(0, -0.2, 0)
		p.emitting = smoke > 0.05
		p.color = Color(1, 1, 1, 0.3 + 0.7 * smoke)   # thicker smoke the harder they slide
	# marks
	if on_ground:
		for w in rear:
			_mark(w, clampf((rs - 4.0) / 7.0, 0.0, 1.0))
		for w in front:
			_mark(w, clampf((fs - 3.0) / 8.0, 0.0, 1.0) * 0.8)
	# squeal: rises with the slide, pitch with it too
	var want := clampf(maxf(rs - 4.0, fs - 4.0) / 8.0, 0.0, 1.0) * (1.0 if on_ground and spd > 3.0 else 0.0)
	_sq = lerpf(_sq, want, 1.0 - exp(-10.0 * dt))
	_squeal.volume_db = -14.0 + linear_to_db(maxf(_sq, 0.0005))
	_squeal.pitch_scale = 0.88 + 0.25 * _sq + 0.05 * sin(Time.get_ticks_msec() * 0.011)


func _mark(w: Node3D, k: float) -> void:
	var p := w.global_position
	p.y -= Car.WHEEL_RADIUS - 0.03
	if k <= 0.02:
		_last.erase(w)
		return
	if not _last.has(w):
		_last[w] = p
		return
	var a: Vector3 = _last[w]
	var d := p - a
	var len := Vector2(d.x, d.z).length()
	if len < 0.3:
		return
	if len > 3.0:   # teleported or flew: start a fresh line
		_last[w] = p
		return
	var mid := (a + p) * 0.5
	var z := Vector3(d.x, 0, d.z).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var b := Basis(x * 1.0, Vector3.UP, z * len)
	_mm.set_instance_transform(_next, Transform3D(b, mid))
	_mm.set_instance_color(_next, Color(0.01, 0.01, 0.01, 0.55 + 0.4 * k))
	_next = (_next + 1) % MARKS
	_last[w] = p
