## Little things that make the car feel alive on a cold, wet night:
##  - exhaust vapour: it's cold, so the tailpipe breathes white puffs (more when you're on it)
##  - backfire: punch the throttle, or lift off at speed, and the exhaust spits a flame and pops
##  - the driver smokes: an ember in the dark cab that brightens on each drag, and the smoke
##    drifting out of the cracked window and streaming away behind the car
##  - a 90s head unit glowing on the dash (amber display, dancing EQ bars), visible through the
##    rear glass from the chase camera
class_name CarFx
extends Node3D

# positions in the car's own space (forward is -Z, right-hand drive: the driver sits on +X)

var car: Car
var cabin := true                # can you see into the car? (driver, cigarette, radio)
var exhaust := Vector3(0.48, 0.22, 2.03)
var seat := Vector3(0.36, 0.62, 0.12)          # driver's pelvis, in car space
var radio_at := Vector3(0.0, 0.92, -0.62)
var MOUTH: Vector3:
	get: return seat + Vector3(-0.03, 0.53, 0.08)
var WINDOW: Vector3:
	get: return seat + Vector3(0.42, 0.46, -0.07)
var _shadow: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _puffs: Array = []           # [MeshInstance3D, StandardMaterial3D, vel, age, life, size0, size1, alpha, color]
var _free: Array = []
var _vapor_t := 0.0
var _last_thr := 0.0
var _pops := 0
var _pop_t := 0.0
var _pop_cool := 0.0
var _flame: Node3D
var _flame_light: OmniLight3D
var _flame_t := 0.0
var _audio: AudioStreamPlayer3D
var _ember: MeshInstance3D
var _ember_mat: StandardMaterial3D
var _ember_light: OmniLight3D
var _drag_t := 4.0
var _drag := 0.0                 # 0..1 how hard he's pulling on it right now
var _exhale := 0.0               # seconds of exhaled smoke left to push out the window
var _wisp_t := 0.0
var _eq: Array[MeshInstance3D] = []
var _eq_t := 0.0
var _puff_mesh: QuadMesh
var _soft: GradientTexture2D
var _wisps: Array[ImageTexture] = []   # cloudy puff textures (the vapour looks like vapour, not discs)


func build() -> void:
	_rng.randomize()
	_soft = GradientTexture2D.new()
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.5, Color(1, 1, 1, 0.6))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	_soft.gradient = g
	for k in 4:
		_wisps.append(_wisp_tex(k))
	_puff_mesh = QuadMesh.new()
	_puff_mesh.size = Vector2.ONE
	for k in 70:
		_free.append(_new_puff())
	_backfire_parts()
	_shadow_blob()
	if cabin:
		_cigarette()
		_radio()


# ---------------------------------------------------------------- puffs (vapour and smoke)

func _new_puff() -> Array:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = _soft
	var mi := MeshInstance3D.new()
	mi.mesh = _puff_mesh
	mi.material_override = m
	mi.top_level = true
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return [mi, m, Vector3.ZERO, 0.0, 1.0, 0.2, 1.0, 0.3, Color.WHITE]


func _emit(at_local: Vector3, vel: Vector3, life: float, s0: float, s1: float, alpha: float, col: Color) -> void:
	if _free.is_empty():
		return
	var p: Array = _free.pop_back()
	var mi: MeshInstance3D = p[0]
	var pm: StandardMaterial3D = p[1]
	pm.albedo_texture = _wisps[_rng.randi() % _wisps.size()] if s1 > 0.6 else _soft
	pm.uv1_scale = Vector3(-1.0 if _rng.randf() < 0.5 else 1.0, -1.0 if _rng.randf() < 0.5 else 1.0, 1.0)
	mi.global_position = global_transform * at_local
	mi.visible = true
	p[2] = vel
	p[3] = 0.0
	p[4] = life
	p[5] = s0
	p[6] = s1
	p[7] = alpha
	p[8] = col
	_puffs.append(p)


func _car_vel() -> Vector3:
	return Vector3(car.vel.x, car.y_vel, car.vel.y)


func _update_puffs(dt: float) -> void:
	for p in _puffs.duplicate():
		p[3] += dt
		var t: float = p[3] / p[4]
		var mi: MeshInstance3D = p[0]
		if t >= 1.0:
			mi.visible = false
			_puffs.erase(p)
			_free.append(p)
			continue
		p[2] = p[2] * (1.0 - 1.6 * dt) + Vector3(0, 0.5, 0) * dt   # air drag, warm air rises
		mi.global_position += p[2] * dt
		mi.scale = Vector3.ONE * lerpf(p[5], p[6], sqrt(t))
		var c: Color = p[8]
		var near := 1.0 - clampf(mi.global_position.distance_to(global_position) / 4.0, 0.0, 1.0)
		c = c.lerp(Color(1.0, 0.35, 0.3), near * near * 0.6)   # lit red by the tail lights
		c.a = p[7] * smoothstep(0.0, 0.12, t) * (1.0 - t)
		var cam := get_viewport().get_camera_3d()
		if cam:   # never let a puff smear across the lens
			c.a *= smoothstep(1.2, 3.5, cam.global_position.distance_to(mi.global_position))
		(p[1] as StandardMaterial3D).albedo_color = c


# ---------------------------------------------------------------- exhaust and backfire

func _backfire_parts() -> void:
	# the flame: two crossed sprites along the pipe (a white-hot core fading through yellow and
	# orange to nothing), additive, so from any angle it reads as a tongue of fire, not a cone
	_flame = Node3D.new()
	_flame.position = exhaust + Vector3(0, 0, 0.04)
	_flame.visible = false
	add_child(_flame)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.albedo_texture = _flame_tex()
	fm.albedo_color = Color(1.0, 0.9, 0.8)
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.7)
	for r in [0.0, PI * 0.5]:
		var leaf := MeshInstance3D.new()
		leaf.mesh = q
		leaf.material_override = fm
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# quad's long side lies along the pipe (+Z, out the back), starting at the tip
		leaf.transform = Transform3D(Basis(Vector3.BACK, r) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.33))
		_flame.add_child(leaf)
	var core := Psx.halo(Color(1.0, 0.62, 0.3), 0.9, 1.4)
	core.position = Vector3(0, 0, 0.06)
	_flame.add_child(core)
	_flame_light = OmniLight3D.new()
	_flame_light.position = exhaust + Vector3(0, 0.2, 0.5)
	_flame_light.light_color = Color(1.0, 0.5, 0.2)
	_flame_light.omni_range = 5.0
	_flame_light.light_energy = 0.0
	add_child(_flame_light)
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = _pop_sound()
	_audio.position = exhaust
	_audio.unit_size = 8.0
	_audio.max_polyphony = 3
	_audio.volume_db = -2.0
	add_child(_audio)


## A backfire "pop", made in code: a crack of noise on top of a low thump, fading fast.
static func _pop_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.22)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.35)                          # take the hiss off
		var crack := lp * exp(-t * 55.0)
		var thump := sin(TAU * (90.0 - t * 160.0) * t) * exp(-t * 18.0)
		var v := clampf((crack * 0.9 + thump * 0.8) * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _exhaust(dt: float) -> void:
	var thr := car.throttle_in
	# cold-morning vapour: a steady breath, thicker under throttle
	_vapor_t -= dt
	if _vapor_t <= 0.0:
		_vapor_t = lerpf(0.09, 0.035, thr)
		var back := car.global_transform.basis.z
		var v := _car_vel() * 0.4 + back * lerpf(0.9, 2.4, thr) + Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(0.1, 0.3), _rng.randf_range(-0.15, 0.15))
		_emit(exhaust + Vector3(0, 0.01, 0.06), v, _rng.randf_range(1.4, 2.2), 0.12, lerpf(0.9, 1.4, thr), lerpf(0.2, 0.32, thr), Color(0.74, 0.76, 0.78))
	# backfire: stab the throttle at speed, or lift off hard when you're really moving
	_pop_cool -= dt
	var spd := absf(car.speed)
	if _pop_cool <= 0.0:
		# rare: a treat now and then, not every time you touch the pedal
		if thr < 0.15 and _last_thr > 0.8 and spd > 20.0 and _rng.randf() < 0.25:
			_start_pops(_rng.randi_range(1, 3))   # overrun crackle after a hard pull
		elif thr > 0.85 and _last_thr < 0.35 and spd > 12.0 and _rng.randf() < 0.06:
			_start_pops(1)
	_last_thr = thr
	if _pops > 0:
		_pop_t -= dt
		if _pop_t <= 0.0:
			_pop()
			_pops -= 1
			_pop_t = _rng.randf_range(0.07, 0.16)
	if _flame_t > 0.0:
		_flame_t -= dt
		var k := clampf(_flame_t / 0.08, 0.0, 1.0)
		_flame.scale = Vector3(0.8 + 0.4 * k, 0.8 + 0.4 * k, 0.5 + 0.9 * k)
		_flame_light.light_energy = 6.0 * k
		if _flame_t <= 0.0:
			_flame.visible = false
			_flame_light.light_energy = 0.0


func _start_pops(n: int) -> void:
	_pops = n
	_pop_t = 0.0
	_pop_cool = 10.0


func _pop() -> void:
	_flame.visible = true
	_flame.rotation.z = _rng.randf() * TAU
	_flame_t = _rng.randf_range(0.06, 0.1)
	_audio.pitch_scale = _rng.randf_range(0.8, 1.25)
	_audio.play()
	var back := car.global_transform.basis.z
	_emit(exhaust + Vector3(0, 0, 0.3), _car_vel() * 0.3 + back * 2.5 + Vector3.UP * 0.4, 0.9, 0.3, 1.2, 0.35, Color(0.35, 0.35, 0.38))


# ---------------------------------------------------------------- the cigarette

func _cigarette() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.007
	c.bottom_radius = 0.007
	c.height = 0.085
	c.radial_segments = 6
	c.rings = 1
	var cig := MeshInstance3D.new()
	cig.mesh = c
	cig.material_override = Psx.mat(Color(0.92, 0.9, 0.85), null, Vector2.ONE, 0.9)
	cig.position = MOUTH + Vector3(0.02, -0.01, -0.045)
	cig.rotation = Vector3(PI * 0.5 - 0.25, 0.4, 0)
	add_child(cig)
	_ember = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.009
	s.height = 0.018
	s.radial_segments = 6
	s.rings = 3
	_ember.mesh = s
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_mat.albedo_color = Color(1.0, 0.4, 0.1)
	_ember_mat.emission_enabled = true
	_ember_mat.emission = Color(1.0, 0.35, 0.08)
	_ember_mat.emission_energy_multiplier = 4.0
	_ember.material_override = _ember_mat
	_ember.position = Vector3(0, -0.045, 0)
	cig.add_child(_ember)
	_ember.add_child(Psx.halo(Color(1.0, 0.45, 0.15), 0.14, 1.0))
	_ember_light = OmniLight3D.new()
	_ember_light.light_color = Color(1.0, 0.45, 0.15)
	_ember_light.omni_range = 0.9
	_ember_light.light_energy = 0.6
	_ember.add_child(_ember_light)


func _smoke(dt: float) -> void:
	_drag_t -= dt
	if _drag_t <= 0.0:
		_drag_t = _rng.randf_range(7.0, 13.0)
		_drag = 1.0
	if _drag > 0.0:
		_drag = maxf(_drag - dt / 1.6, 0.0)
		if _drag == 0.0:
			_exhale = 1.3   # a beat later, he blows it out the window
	var glow := 0.45 + 0.55 * sin(clampf(_drag, 0.0, 1.0) * PI)
	_ember_mat.emission_energy_multiplier = 2.0 + 6.0 * glow
	_ember_light.light_energy = 0.3 + 1.3 * glow
	var out := car.global_transform.basis.x       # driver's side
	var back := car.global_transform.basis.z
	# exhale: a stream of puffs out of the window, torn backwards by the air
	if _exhale > 0.0:
		_exhale -= dt
		_wisp_t -= dt
		if _wisp_t <= 0.0:
			_wisp_t = 0.06
			var v := _car_vel() * 0.55 + out * 0.9 + back * 0.6 + Vector3.UP * 0.15
			_emit(WINDOW, v, _rng.randf_range(1.0, 1.6), 0.12, 0.9, 0.3, Color(0.78, 0.8, 0.85))
	else:
		# between drags: a thin thread leaking out of the gap
		_wisp_t -= dt
		if _wisp_t <= 0.0:
			_wisp_t = 0.35
			var v := _car_vel() * 0.6 + out * 0.4 + Vector3.UP * 0.2
			_emit(WINDOW, v, 1.0, 0.06, 0.4, 0.14, Color(0.75, 0.77, 0.82))


# ---------------------------------------------------------------- the radio

## A double-DIN-ish 90s head unit: black faceplate, amber display, dancing EQ bars, two knobs.
## Faces back into the cabin, so from the chase cam you catch its glow through the rear glass.
func _radio() -> void:
	var g := Node3D.new()
	g.position = radio_at
	g.rotation.x = -0.35
	add_child(g)
	var face := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.24, 0.07, 0.03)
	face.mesh = b
	face.material_override = Psx.mat(Color(0.03, 0.03, 0.035), null, Vector2.ONE, 0.4)
	g.add_child(face)
	var disp := MeshInstance3D.new()
	var d := BoxMesh.new()
	d.size = Vector3(0.12, 0.03, 0.005)
	disp.mesh = d
	disp.material_override = Psx.glow(Color(1.0, 0.62, 0.15), 6.0)
	disp.position = Vector3(-0.01, 0.006, 0.016)
	g.add_child(disp)
	for k in 7:
		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.008, 0.02, 0.004)
		bar.mesh = bb
		bar.material_override = Psx.glow(Color(0.35, 1.0, 0.55), 4.0)
		bar.position = Vector3(-0.055 + k * 0.012, 0.0, 0.019)
		g.add_child(bar)
		_eq.append(bar)
	for x in [-0.1, 0.1]:
		var knob := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.012
		c.bottom_radius = 0.012
		c.height = 0.015
		c.radial_segments = 8
		knob.mesh = c
		knob.material_override = Psx.mat(Color(0.2, 0.2, 0.22), null, Vector2.ONE, 0.3)
		knob.rotation.x = PI * 0.5
		knob.position = Vector3(x, 0, 0.02)
		g.add_child(knob)
	var h := Psx.halo(Color(1.0, 0.6, 0.2), 1.0, 1.2)
	h.position = Vector3(0, 0, 0.04)
	g.add_child(h)
	# its glow fills the cabin: that warm wash is what you see through the rear glass
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.45)
	l.light_energy = 0.7
	l.omni_range = 1.1
	l.position = Vector3(0, 0.05, 0.15)
	g.add_child(l)


func _radio_tick(dt: float) -> void:
	_eq_t -= dt
	if _eq_t > 0.0:
		return
	_eq_t = 0.09
	for k in _eq.size():
		var v := clampf(_rng.randf_range(0.2, 1.0) * (1.0 - absf(k - 3) * 0.08), 0.15, 1.0)
		_eq[k].scale = Vector3(1, v, 1)
		_eq[k].position.y = -0.01 + 0.01 * v


## A soft dark pool under the car: grounds it (no more floating), and stays on the road when you hop.
func _shadow_blob() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2.3, 4.9)
	q.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0.6)
	m.albedo_texture = _soft
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow = MeshInstance3D.new()
	_shadow.mesh = q
	_shadow.material_override = m
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)


func _update_shadow() -> void:
	var p := car.global_position
	var g := Terrain.height(p.x, p.z)
	var up := Terrain.normal(p.x, p.z)
	var fwd := Vector3(-sin(car.heading), 0, -cos(car.heading))
	var back := -(fwd - up * fwd.dot(up)).normalized()
	_shadow.global_transform = Transform3D(Basis(up.cross(back).normalized(), up, back), Vector3(p.x, g + 0.09, p.z))
	var lift := clampf((p.y - g) / 3.0, 0.0, 1.0)   # fainter and wider in the air
	_shadow.scale = Vector3.ONE * (1.0 + lift * 0.4)
	(_shadow.material_override as StandardMaterial3D).albedo_color.a = 0.6 * (1.0 - lift * 0.7)


func _process(dt: float) -> void:
	if car == null:
		return
	_exhaust(dt)
	if cabin:
		_smoke(dt)
		_radio_tick(dt)
	_update_puffs(dt)
	_update_shadow()


## A soft, cloudy puff (seeded noise inside a round falloff), so vapour reads as vapour.
func _wisp_tex(seed_i: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 31 + seed_i * 17
	n.frequency = 0.09
	n.fractal_octaves = 3
	var s := 48
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5, y - s * 0.5).length() / (s * 0.5)
			var v := clampf(n.get_noise_2d(x, y) * 0.9 + 0.55, 0.0, 1.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.35 + 0.65 * v)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Flame sprite: hot white root at the bottom (the pipe end), yellow, orange, ragged tip.
func _flame_tex() -> ImageTexture:
	var w := 16
	var h := 48
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.25
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := float(y) / (h - 1)          # 0 = at the pipe, 1 = tip
		var col := Color(1.0, 0.96, 0.85).lerp(Color(1.0, 0.7, 0.2), smoothstep(0.0, 0.35, t)).lerp(Color(0.9, 0.28, 0.05), smoothstep(0.35, 0.9, t))
		for x in w:
			var u := absf(float(x) / (w - 1) - 0.5) * 2.0
			var width := lerpf(0.75, 0.15, t) + n.get_noise_2d(x * 0.3, y) * 0.15
			var a := clampf(1.0 - u / maxf(width, 0.05), 0.0, 1.0) * (1.0 - smoothstep(0.6, 1.0, t))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)
