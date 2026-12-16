## Vibe slice: a foggy 4 AM loop road with streetlights, neon shops and the navy hatch.
## Everything is generated here so it is easy to tweak numbers and re-run.
extends Node3D

const SKYLINE := preload("res://shaders/skyline.gdshader")
const ROAD_WIDTH := 9.0
const SAMPLES := 400            # points around the loop (~2 m apart)
const SEGMENT := 10             # samples per road mesh piece (keeps per-mesh light counts low)
const LAMP_EVERY := 14          # samples between streetlights (~28 m)
const NEON := [Color(1.0, 0.25, 0.62), Color(0.2, 0.95, 0.92), Color(1.0, 0.62, 0.18), Color(0.55, 1.0, 0.35)]

var pts: Array[Vector3] = []
var tangents: Array[Vector3] = []
var car: Car
var rng := RandomNumberGenerator.new()

var _clock_minutes := 4.0 * 60.0 + 12.0
var _hud_time: Label
var _hud_speed: Label
var _hud_hint: Label
var _hud_layer: CanvasLayer
var _flicker_mat: ShaderMaterial
var _flicker_halo: MeshInstance3D
var _flicker_t := 0.0
var _post: ShaderMaterial
var _codec: Codec
var _food: FoodBox
var _post_layer: CanvasLayer
var _env: Environment
var _debug: DebugOverlay
var _splat: FoodBurst
var _hazards: Hazards
var _delivery: Delivery
var _prev_vel := Vector2.ZERO
var _orders := 0
var _flash_t := 0.0
var _story_t := 0.0
var _said := {}
var _cam: ChaseCam
var _hint_timer := 9.0


func _ready() -> void:
	rng.seed = 4012
	_environment()
	_build_curve()
	_ground()
	_road()
	_shoulders()
	_walls()
	_guardrail()
	_lamps()
	_shops()
	_tofu_shop()
	_trees()
	_chevrons()
	_skyline()
	_spawn_car()
	_hud()
	_post = Psx.add_post(self)
	_post_layer = get_child(get_child_count() - 1) as CanvasLayer


func _physics_process(dt: float) -> void:
	_feed_food(dt)
	if not "--autopilot" in OS.get_cmdline_user_args():
		return
	_autopilot()


## The order in the passenger footwell feels what the car does.
func _feed_food(dt: float) -> void:
	if _debug.food == null:
		_wire_debug()
	if not _food.visible:
		return
	var a := (car.vel - _prev_vel) / dt
	_prev_vel = car.vel
	if a.length() > 80.0:   # teleport (reset / respawn), not a real hit
		a = Vector2.ZERO
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var right := Vector2(cos(car.heading), -sin(car.heading))
	_food.feed(Vector2(a.dot(right), a.dot(fwd)), dt)
	# off the tarmac: gravel rumble shakes it up
	var best := _nearest(car.position)
	var cross := absf((car.position - pts[best]).dot(_right(best)))
	if cross > ROAD_WIDTH * 0.5 + 0.3 and absf(car.speed) > 6.0:
		_food.bump(dt * 0.06)
		_cam.shake(0.15)


func _nearest(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in SAMPLES:
		var d := p.distance_squared_to(pts[i])
		if d < bd:
			bd = d
			best = i
	return best


## Give the debug overlay handles to everything it can switch off (built by now).
func _wire_debug() -> void:
	_debug.env = _env
	_debug.food = _food
	_debug.post_layer = _post_layer
	for l in find_children("*", "OmniLight3D", true, false):
		if not car.is_ancestor_of(l):
			_debug.lights.append(l)


## Placeholder for real deliveries: orders alternate bento / ramen. R (reset) starts a new one.
func _next_order() -> void:
	_orders += 1
	_food.new_order("ramen" if _orders % 2 == 1 else "bento")


func _on_food_stage(stage: int) -> void:
	match stage:
		1:
			_say_once("food1", "monkey", "...Something just rolled over back there.")
		2:
			if _food.kind == "ramen":
				_say_once("food2r", "general", "Courier. Is that soup on my upholstery?")
			else:
				_say_once("food2b", "general", "Courier. That box is rattling. Ease up.")
		3:
			pass   # the blowup has its own line (_on_food_burst)


## The order just got wrecked: food across the screen, a jolt, and somebody on the radio noticed.
func _on_food_burst(kind: String) -> void:
	_splat.launch(_food.burst_pieces(), _food.position + _food.size * 0.5, kind, 22)
	_cam.shake(0.7)
	if kind == "ramen":
		_codec.interrupt("general", "...Courier. Was that the RAMEN?")
	else:
		_codec.interrupt("captain", "That's not dinner anymore. That's modern art.")


## Demo driver used for captures (`-- --autopilot`). It uses the same inputs a player would:
## gas/brake, left stick, right stick. Holds a drift angle into every real bend.
func _autopilot() -> void:
	var best := 0
	var bd := INF
	for i in SAMPLES:
		var d := car.position.distance_squared_to(pts[i])
		if d < bd:
			bd = d
			best = i
	var heading_at := func(i: int) -> float:
		var t := tangents[i % SAMPLES]
		return atan2(-t.x, -t.z)
	var path_h: float = heading_at.call(best + 3)
	var bend := wrapf(heading_at.call(best + 18) - heading_at.call(best + 2), -PI, PI)
	var cross := (car.position - pts[best]).dot(_right(best))       # + = right of centre
	if absf(cross) > 9.0:   # demo only: put it back on the road if it ever leaves
		car.place(Transform3D(Basis.looking_at(tangents[best], Vector3.UP), pts[best]))
		return
	var travel := atan2(-car.vel.x, -car.vel.y) if car.vel.length() > 3.0 else car.heading
	if _delivery and not "--wild" in OS.get_cmdline_user_args():
		var dist := _delivery.distance_ahead()
		if dist < 35.0:   # demo: ease over toward the ring on the lamp side
			cross += (ROAD_WIDTH * 0.5 + 0.6) * clampf(1.6 * (1.0 - dist / 35.0), 0.0, 1.3)
	if "--wild" in OS.get_cmdline_user_args():   # demo only: weave across the road to hit things
		cross -= sin(Engine.get_physics_frames() / 60.0 * 1.1) * 5.4
	var want_travel := path_h + atan(0.25 * cross)
	var drift_angle := clampf(bend * 0.8, -0.45, 0.45) if absf(bend) > 0.22 else 0.0
	var want_heading := want_travel + drift_angle + 1.5 * wrapf(want_travel - travel, -PI, PI)
	var yaw_cmd := 3.2 * wrapf(want_heading - car.heading, -PI, PI) - 0.25 * car.yaw_rate
	var sf := maxf(clampf(absf(car.speed) / 10.0, 0.0, 1.0), 0.25)
	var total := yaw_cmd / sf
	var steer := clampf(total / car.steer_rate, -1.0, 1.0)
	var drift := clampf((total - steer * car.steer_rate) / car.drift_rate, -1.0, 1.0)
	if drift_angle != 0.0:
		drift = clampf(drift + signf(drift_angle) * 0.45, -1.0, 1.0)   # keep the tail loose
	var target_speed := lerpf(28.0, 14.0, clampf(absf(bend) / 0.8, 0.0, 1.0))
	if _delivery and not "--wild" in OS.get_cmdline_user_args():   # demo: pull up on the delivery ring
		var dist := _delivery.distance_ahead()
		if dist < 70.0:
			target_speed = minf(target_speed, maxf(dist * 0.3, 1.2))
	car.ai_steer = steer
	car.ai_drift = drift
	car.ai_throttle = 1.0 if car.speed < target_speed else 0.0
	car.ai_brake = clampf((car.speed - target_speed - 3.0) / 6.0, 0.0, 1.0)
	if _delivery and not "--wild" in OS.get_cmdline_user_args() and _delivery.target_distance() < 2.5:
		car.ai_throttle = 0.0   # demo: on the ring, stop and wait for the handoff
		car.ai_brake = 1.0
	car.ai = true


func _process(dt: float) -> void:
	if Input.is_action_just_pressed("toggle_scene"):
		get_tree().change_scene_to_file("res://scenes/showroom.tscn")
		return
	_flicker(dt)
	_update_grade(dt)
	_radio(dt)
	_clock_minutes += dt * 0.5   # one in-game minute every two seconds
	var hm := int(_clock_minutes)
	_hud_time.text = "%02d:%02d AM" % [hm / 60, hm % 60]
	_hud_speed.text = "%3d km/h" % int(absf(car.speed) * 3.6)
	_hint_timer -= dt
	_hud_hint.modulate.a = clampf(_hint_timer, 0.0, 1.0)
	_hud_layer.scale = Vector2.ONE * InputSetup.ui_scale()
	_hud_speed.text += "   " + InputSetup.res_label()


# ---------------------------------------------------------------- world

func _environment() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.36, 0.6)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.08, 0.16)
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.75     # handheld pass: tighter and gentler (was 1.1 / 1.15 / bloom 0.06)
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lvl in 7:
		env.set_glow_level(lvl, [0.0, 1.0, 0.6, 0.25, 0.0, 0.0, 0.0][lvl])   # small halos only, no wide haze
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-35, -40, 0)
	moon.light_color = Color(0.55, 0.62, 0.95)
	moon.light_energy = 0.18
	add_child(moon)


func _build_curve() -> void:
	# A wobbly loop, ~800 m around: tight bends and a couple of sweepers.
	for i in SAMPLES:
		var t := TAU * i / SAMPLES
		var r := 120.0 * (1.0 + 0.22 * sin(3.0 * t) + 0.1 * cos(5.0 * t + 0.6))
		pts.append(Vector3(cos(t) * r, 0.0, sin(t) * r))
	for i in SAMPLES:
		tangents.append((pts[(i + 1) % SAMPLES] - pts[(i - 1 + SAMPLES) % SAMPLES]).normalized())


func _right(i: int) -> Vector3:
	var t := tangents[i]
	return Vector3(-t.z, 0.0, t.x)


const TEX_ROAD := preload("res://assets/env/road.png")
const TEX_GRASS := preload("res://assets/env/grass.png")
const TEX_GRAVEL := preload("res://assets/env/gravel.png")
const TEX_RAIL := preload("res://assets/env/guardrail.png")
const TEX_CONCRETE := preload("res://assets/env/concrete.png")
const TEX_BARK := preload("res://assets/env/bark.png")
const TEX_FOLIAGE := preload("res://assets/env/foliage.png")
const TOFU_SHOP := preload("res://assets/buildings/tofu_shop.glb")
const SHOP_AT := 9                 # sample just ahead of the start line: home base, lamp side of the road
const SHOP_DEPTH := 5.8            # building depth (m), front faces the road
var _shop_xf := Transform3D.IDENTITY
const WALL_STRETCHES := [[70, 130], [270, 320]]   # sample ranges with a retaining wall on the lamp side


func _ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(700, 700)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var gm := Psx.mat(Color(0.75, 0.8, 0.75), TEX_GRASS, Vector2(175, 175), 1.0)   # ~4 m tiles
	gm.set_shader_parameter("grid_size", 8.0)
	# No PS1 vertex snap on the ground: it's one huge 4-corner quad, and snapping its far-off
	# corners warped it up over the road ("disappearing street").
	gm.set_shader_parameter("snap", false)
	mi.material_override = gm
	add_child(mi)


func _road_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for y in 64:
		for x in 64:
			var d := r.randf_range(-0.035, 0.035)
			var c := Color(0.16 + d, 0.165 + d, 0.19 + d)
			if x <= 2 or x >= 61:
				c = Color(0.75, 0.75, 0.7)            # edge lines
			elif x >= 31 and x <= 32 and y < 32:
				c = Color(0.85, 0.72, 0.3)            # dashed centre line
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _road() -> void:
	var m := Psx.mat(Color.WHITE, TEX_ROAD, Vector2.ONE, 0.55)
	m.set_shader_parameter("grid_size", 3.0)
	var dist := 0.0
	for s in range(0, SAMPLES, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(s, s + SEGMENT):
			var a := i % SAMPLES
			var b := (i + 1) % SAMPLES
			var seg := pts[a].distance_to(pts[b])
			var v0 := dist / 10.0
			var v1 := (dist + seg) / 10.0
			dist += seg
			var al := pts[a] - _right(a) * ROAD_WIDTH * 0.5 + Vector3.UP * 0.04
			var ar := pts[a] + _right(a) * ROAD_WIDTH * 0.5 + Vector3.UP * 0.04
			var bl := pts[b] - _right(b) * ROAD_WIDTH * 0.5 + Vector3.UP * 0.04
			var br := pts[b] + _right(b) * ROAD_WIDTH * 0.5 + Vector3.UP * 0.04
			for v in [[al, Vector2(0, v0)], [bl, Vector2(0, v1)], [ar, Vector2(1, v0)],
					[ar, Vector2(1, v0)], [bl, Vector2(0, v1)], [br, Vector2(1, v1)]]:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


## Gravel strips between the tarmac edge and the grass, both sides.
func _shoulders() -> void:
	var m := Psx.mat(Color(0.8, 0.8, 0.8), TEX_GRAVEL, Vector2.ONE, 1.0)
	var w := 2.4
	for s in range(0, SAMPLES, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(s, s + SEGMENT):
			var a := i % SAMPLES
			var b := (i + 1) % SAMPLES
			for sd: float in [-1.0, 1.0]:
				var in_a := pts[a] + _right(a) * sd * ROAD_WIDTH * 0.5 + Vector3.UP * 0.03
				var in_b := pts[b] + _right(b) * sd * ROAD_WIDTH * 0.5 + Vector3.UP * 0.03
				var out_a := in_a + _right(a) * sd * w
				var out_b := in_b + _right(b) * sd * w
				var v0 := float(i) * 2.0 / 2.4
				var v1 := float(i + 1) * 2.0 / 2.4
				var quad := [[in_a, Vector2(0, v0)], [in_b, Vector2(0, v1)], [out_a, Vector2(1, v0)],
						[out_a, Vector2(1, v0)], [in_b, Vector2(0, v1)], [out_b, Vector2(1, v1)]]
				if sd < 0.0:
					quad = [quad[0], quad[2], quad[1], quad[3], quad[5], quad[4]]   # keep faces pointing up
				for v in quad:
					st.set_normal(Vector3.UP)
					st.set_uv(v[1])
					st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


## Mossy concrete retaining walls on the lamp side for a couple of stretches: mountain-pass feel.
func _walls() -> void:
	var m := Psx.mat(Color(0.85, 0.85, 0.85), TEX_CONCRETE, Vector2.ONE, 0.9)
	var off := ROAD_WIDTH * 0.5 + 2.6
	var h := 3.6
	for rng_pair in WALL_STRETCHES:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(rng_pair[0], rng_pair[1]):
			var a := i % SAMPLES
			var b := (i + 1) % SAMPLES
			var pa := pts[a] - _right(a) * off
			var pb := pts[b] - _right(b) * off
			var n := _right(a)   # faces the road
			var u0 := float(i) * 2.0 / h
			var u1 := float(i + 1) * 2.0 / h
			for v in [[pa, Vector2(u0, 1)], [pa + Vector3.UP * h, Vector2(u0, 0)], [pb, Vector2(u1, 1)],
					[pb, Vector2(u1, 1)], [pa + Vector3.UP * h, Vector2(u0, 0)], [pb + Vector3.UP * h, Vector2(u1, 0)]]:
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


func _guardrail() -> void:
	var rail := Psx.mat(Color.WHITE, TEX_RAIL, Vector2.ONE, 0.35)
	var off := ROAD_WIDTH * 0.5 + 0.9
	for s in range(0, SAMPLES, SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(s, s + SEGMENT):
			var a := i % SAMPLES
			var b := (i + 1) % SAMPLES
			var pa := pts[a] + _right(a) * off
			var pb := pts[b] + _right(b) * off
			var n := -_right(a)
			var u0 := float(i) * 2.0 / 1.2   # samples are ~2 m apart; one rail tile per 1.2 m
			var u1 := float(i + 1) * 2.0 / 1.2
			for v in [[pa + Vector3.UP * 0.45, Vector2(u0, 1)], [pb + Vector3.UP * 0.45, Vector2(u1, 1)],
					[pa + Vector3.UP * 0.75, Vector2(u0, 0)], [pa + Vector3.UP * 0.75, Vector2(u0, 0)],
					[pb + Vector3.UP * 0.45, Vector2(u1, 1)], [pb + Vector3.UP * 0.75, Vector2(u1, 0)]]:
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = rail
		add_child(mi)
	# posts
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 0.75, 0.12)
	post.material = Psx.mat(Color(0.45, 0.47, 0.52))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post
	mm.instance_count = SAMPLES / 2
	for k in mm.instance_count:
		var i := k * 2
		mm.set_instance_transform(k, Transform3D(Basis(), pts[i] + _right(i) * off + Vector3.UP * 0.37))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _lamps() -> void:
	var pole_m := Psx.mat(Color(0.22, 0.24, 0.3), null, Vector2.ONE, 0.5)
	var head_m := Psx.glow(Color(1.0, 0.8, 0.5), 7.0)
	for i in range(0, SAMPLES, LAMP_EVERY):
		var g := Node3D.new()
		var side := -_right(i)
		g.position = pts[i] + side * (ROAD_WIDTH * 0.5 + 1.4)
		g.rotation.y = atan2(side.x, side.z)   # local -Z points at the road
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.1
		cyl.height = 6.6
		cyl.radial_segments = 6
		pole.mesh = cyl
		pole.material_override = pole_m
		pole.position.y = 3.3
		g.add_child(pole)
		var arm := MeshInstance3D.new()
		var arm_mesh := BoxMesh.new()
		arm_mesh.size = Vector3(0.1, 0.1, 2.0)
		arm.mesh = arm_mesh
		arm.material_override = pole_m
		arm.position = Vector3(0, 6.5, -1.0)
		g.add_child(arm)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.45, 0.12, 0.7)
		head.mesh = head_mesh
		head.material_override = head_m
		head.position = Vector3(0, 6.42, -2.0)
		g.add_child(head)
		var h := Psx.halo(Color(1.0, 0.72, 0.4), 2.2, 0.8)
		h.position = Vector3(0, 6.25, -2.0)
		g.add_child(h)
		var beam := Psx.cone(Color(1.0, 0.72, 0.42), 6.2, 2.6)
		beam.position = Vector3(0, 3.2, -2.0)
		g.add_child(beam)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 5.8, -2.0)
		light.omni_range = 18.0
		light.light_energy = 6.0
		light.omni_attenuation = 0.8
		light.light_color = Color(1.0, 0.7, 0.4)
		g.add_child(light)
		add_child(g)


func _shops() -> void:
	var wall := Psx.noise_tex(32, Color(0.17, 0.18, 0.24), 0.03, 3)
	var spots := [55, 150, 248, 335]
	for k in spots.size():
		var i: int = spots[k]
		var col: Color = NEON[k % NEON.size()]
		var g := Node3D.new()
		var side := _right(i)
		g.position = pts[i] + side * (ROAD_WIDTH * 0.5 + 7.5)
		g.rotation.y = atan2(side.x, side.z)   # local -Z faces the road
		g.add_child(_box(Vector3(9, 4.6, 6), Vector3(0, 2.3, 0), Psx.mat(Color.WHITE, wall, Vector2(3, 2))))
		g.add_child(_box(Vector3(9.4, 0.3, 6.4), Vector3(0, 4.7, 0), Psx.mat(Color(0.1, 0.11, 0.15))))
		var sign_m := Psx.glow(col, 9.0)
		g.add_child(_box(Vector3(4.4, 1.1, 0.12), Vector3(0, 3.6, -3.06), sign_m))
		g.add_child(_box(Vector3(4.0, 0.75, 0.14), Vector3(0, 3.6, -3.08), Psx.mat(Color(0.06, 0.03, 0.07))))
		for x in [-1.3, -0.45, 0.4, 1.25]:
			g.add_child(_box(Vector3(0.5, 0.42, 0.16), Vector3(x, 3.6, -3.1), sign_m))
		var sh := Psx.halo(col, 4.5, 0.6)
		sh.position = Vector3(0, 3.6, -3.5)
		g.add_child(sh)
		if k == 1:
			_flicker_mat = sign_m
			_flicker_halo = sh
		g.add_child(_box(Vector3(3.0, 1.8, 0.08), Vector3(-2.2, 1.3, -3.04), Psx.glow(Color(0.35, 0.25, 0.1), 0.6)))
		g.add_child(_box(Vector3(0.8, 1.7, 0.7), Vector3(3.2, 0.85, -3.45), Psx.glow(Color(0.85, 0.92, 1.0), 1.4)))
		var vh := Psx.halo(Color(0.75, 0.85, 1.0), 1.2, 0.35)
		vh.position = Vector3(3.2, 0.95, -3.95)
		g.add_child(vh)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.0, -5.5)
		light.omni_range = 16.0
		light.light_energy = 6.0
		light.omni_attenuation = 0.8
		light.light_color = col
		g.add_child(light)
		add_child(g)


# ---------------------------------------------------------------- heat, flash, radio

# The wireframe flash is kept for story moments (e.g. the Old Tunnel): set _flash_t = 0.75 to fire it.

## The warm colour shift while drifting hard stays as pure feel (no gauge any more).
func _update_grade(dt: float) -> void:
	_post.set_shader_parameter("heat", car.heat)
	var flash := 0.0
	if _flash_t > 0.0:
		_flash_t -= dt
		flash = clampf(minf(_flash_t, 0.75 - _flash_t) * 14.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("grid_flash", flash)


func _radio(dt: float) -> void:
	_story_t += dt
	if _story_t > 2.5:
		_say_once("intro", "general", "Pass is slick tonight. Don't be a hero.")
		_say_once("intro_reply", "monkey", "...Yeah, yeah. Heard you the first time.")
	if car.heat > 0.5:
		_say_once("tires", "general", "Easy on the tires! Those aren't free.")
		_say_once("tires_reply", "monkey", "Put it on my tab.")
	if car.position.distance_to(pts[150]) < 45.0:
		_say_once("arcade", "captain", "Arcade order's going cold. Move it!")
	if car.position.distance_to(pts[250]) < 45.0:
		_say_once("ridge", "general", "Courier. Stay off the ridge road tonight.")
	if car.position.distance_to(pts[300]) < 45.0:
		_say_once("ridge2", "captain", "You didn't hear that from us.")


func _say_once(key: String, who: String, line: String) -> void:
	if _said.has(key):
		return
	_said[key] = true
	_codec.say(who, line)


## Red/white chevron boards on the outside of every real bend.
func _chevrons() -> void:
	var img := Image.create(32, 8, false, Image.FORMAT_RGB8)
	for y in 8:
		for x in 32:
			var c := Color(0.75, 0.08, 0.1)
			var u := (x + absi(y - 4)) % 8
			if u < 3:
				c = Color(0.95, 0.95, 0.92)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var mats := []
	for dir in [1.0, -1.0]:
		var m := Psx.mat(Color.WHITE, tex, Vector2(dir, 1.0), 0.6)
		m.set_shader_parameter("emission_from_tex", true)
		m.set_shader_parameter("emission_energy", 0.45)
		mats.append(m)
	var board := QuadMesh.new()
	board.size = Vector2(2.4, 0.6)
	var last := -99
	for i in range(0, SAMPLES, 3):
		var h0 := atan2(-tangents[(i - 6 + SAMPLES) % SAMPLES].x, -tangents[(i - 6 + SAMPLES) % SAMPLES].z)
		var h1 := atan2(-tangents[(i + 6) % SAMPLES].x, -tangents[(i + 6) % SAMPLES].z)
		var bend := wrapf(h1 - h0, -PI, PI)
		if absf(bend) < 0.3 or i - last < 5:
			continue
		last = i
		var outside := _right(i) if bend > 0.0 else -_right(i)   # left bend -> boards on the right
		var mi := MeshInstance3D.new()
		mi.mesh = board
		mi.position = pts[i] + outside * (ROAD_WIDTH * 0.5 + 1.0) + Vector3.UP * 1.05
		mi.rotation.y = atan2(-outside.x, -outside.z)          # +Z faces the road
		var basis_x := Vector3(cos(mi.rotation.y), 0.0, -sin(mi.rotation.y))
		mi.material_override = mats[0] if basis_x.dot(tangents[i]) > 0.0 else mats[1]
		add_child(mi)


## One neon sign stutters like a dying tube. Creepy-cozy.
func _flicker(dt: float) -> void:
	_flicker_t -= dt
	if _flicker_t > 0.0:
		return
	var on := rng.randf() > 0.25
	_flicker_t = rng.randf_range(0.03, 0.12) if not on else rng.randf_range(0.2, 2.5)
	_flicker_mat.set_shader_parameter("emission_energy", 9.0 if on else 0.6)
	_flicker_halo.visible = on


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	return mi


## The tofu shop: home base, right by the start. Its sign, paper lantern and vending machines light
## the forecourt. Built as one merged mesh (tools/export_shop.py) to keep draw calls down.
func _tofu_shop() -> void:
	var i := SHOP_AT
	var right := _right(i)
	var gap := 2.4   # concrete apron between the road edge and the shop front
	var pos := pts[i] - right * (ROAD_WIDTH * 0.5 + gap + SHOP_DEPTH * 0.5)
	_shop_xf = Transform3D(Basis.looking_at(-right, Vector3.UP), pos)   # local +Z (the front) faces the road
	var shop: Node3D = TOFU_SHOP.instantiate()
	shop.transform = _shop_xf
	add_child(shop)
	Psx.convert_tree(shop)
	for m in shop.find_children("light_*", "", true, false):
		var n := String(m.name)
		var l := OmniLight3D.new()
		if n.begins_with("light_lantern"):
			l.light_color = Color(1.0, 0.72, 0.4)
			l.light_energy = 3.5
			l.omni_range = 7.0
			m.add_child(Psx.halo(Color(1.0, 0.7, 0.35), 0.8, 0.8))
		elif n.begins_with("light_vending"):
			l.light_color = Color(0.8, 0.9, 1.0)
			l.light_energy = 1.3
			l.omni_range = 4.0
			l.position = Vector3(0, 0, 1.0)   # just in front of the machine
		else:   # the sign
			l.light_color = Color(1.0, 0.93, 0.8)
			l.light_energy = 1.6
			l.omni_range = 5.0
			l.position = Vector3(0, -0.6, 1.2)
		l.omni_attenuation = 0.8
		m.add_child(l)


func _trees() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.5
	cone.height = 5.0
	cone.radial_segments = 5
	cone.rings = 1
	cone.material = Psx.mat(Color(0.55, 0.65, 0.6), TEX_FOLIAGE, Vector2(3, 2), 1.0)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.26
	trunk.height = 1.4
	trunk.radial_segments = 5
	trunk.rings = 1
	trunk.material = Psx.mat(Color(0.7, 0.7, 0.7), TEX_BARK, Vector2(2, 1), 1.0)
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < 520 and tries < 6000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(20.0, 300.0)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var near := INF
		for i in range(0, SAMPLES, 4):
			near = minf(near, p.distance_squared_to(pts[i]))
		if near < 13.0 * 13.0:
			continue
		if p.distance_to(_shop_xf.origin) < 9.0:   # no trees through the tofu shop
			continue
		var in_house := false
		for h in Delivery.HOUSES:   # ...or the customers' houses
			if p.distance_to(pts[h[0]] - _right(h[0]) * (ROAD_WIDTH * 0.5 + 6.5)) < 8.0:
				in_house = true
		if in_house:
			continue
		var sc := rng.randf_range(0.7, 1.8)
		spots.append(Transform3D(Basis().scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.4), sc)), p + Vector3.UP * 3.4 * sc))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = spots.size()
	for k in spots.size():
		mm.set_instance_transform(k, spots[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	# trunks under the cones
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.mesh = trunk
	tm.instance_count = spots.size()
	for k in spots.size():
		tm.set_instance_transform(k, spots[k] * Transform3D(Basis(), Vector3(0, -3.1, 0)))
	var tmi := MultiMeshInstance3D.new()
	tmi.multimesh = tm
	add_child(tmi)


func _giants() -> void:
	# On the ridge beyond the far side of the loop, behind the trees, in the fog.
	var g := Giants.new()
	add_child(g)
	var a := deg_to_rad(75.0)   # dead ahead of the starting straight
	var center := Vector3(cos(a), 0.0, sin(a)) * 385.0
	g.setup(center, -center.normalized())
	g.impact.connect(func(pos: Vector3):
		var d := car.position.distance_to(pos)
		_cam.shake(clampf(1.2 - d / 450.0, 0.15, 0.6) * 0.35)
		if d < 420.0:
			_say_once("giants", "general", "...Eyes on the road, kid. Don't look up there."))


func _skyline() -> void:
	var ring := CylinderMesh.new()
	ring.top_radius = 420.0
	ring.bottom_radius = 420.0
	ring.height = 400.0
	ring.radial_segments = 48
	ring.cap_top = false
	ring.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = SKYLINE
	var mi := MeshInstance3D.new()
	mi.mesh = ring
	mi.material_override = m
	mi.position.y = 150.0
	add_child(mi)


func _spawn_car() -> void:
	car = Car.new()
	add_child(car)
	var xf := Transform3D(Basis.looking_at(tangents[0], Vector3.UP), pts[0])
	car.place(xf)
	var cam := ChaseCam.new()
	cam.far = 1000.0
	cam.target = car
	add_child(cam)
	cam.make_current()
	_cam = cam


func _hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_hud_layer = layer
	_hud_time = _label(layer, Vector2(8, 6), 12, Color(1.0, 0.85, 0.55))
	_hud_speed = _label(layer, Vector2(8, 22), 10, Color(0.8, 0.9, 1.0))
	_hud_hint = _label(layer, Vector2(8, 236), 9, Color(0.85, 0.85, 0.9))
	_codec = Codec.new()
	layer.add_child(_codec)
	_food = FoodBox.new()
	_food.position = Vector2(282, 104)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--food="):
			_food.kind = a.substr(7)
		if a == "--food-fast":
			_food.rate = 2.0      # demo only: touchier food so a short clip shows every stage
			_food.jerk_safe = 45.0
			_food.spill_tilt = 0.14
	layer.add_child(_food)
	_food.stage_changed.connect(_on_food_stage)
	_food.burst.connect(_on_food_burst)
	_splat = FoodBurst.new()
	layer.add_child(_splat)   # on top of the whole HUD
	_debug = DebugOverlay.new()
	layer.add_child(_debug)
	_hazards = Hazards.new()
	_hazards.road = self
	_hazards.car = car
	_hazards.food = _food
	_hazards.cam = _cam
	add_child(_hazards)
	_hazards.build()
	_hazards.add_box(_shop_xf, Vector2(5.0, SHOP_DEPTH * 0.5))   # don't drive into the shop
	_delivery = Delivery.new()
	_delivery.road = self
	_delivery.car = car
	_delivery.food = _food
	_delivery.codec = _codec
	_delivery.hazards = _hazards
	add_child(_delivery)
	_delivery.build(layer)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--food="):   # demo captures: start already carrying this order
			_delivery.start_carrying(a.substr(7))
	_hud_hint.text = "LS steer  RS drift  RT gas  LT brake  Y reset  SELECT showroom  R3 resolution  L3 perf\nkeys: arrows/WASD  Z/X drift  R reset  TAB showroom  F2 resolution  F3 perf"


func _label(parent: Node, pos: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	parent.add_child(l)
	return l
