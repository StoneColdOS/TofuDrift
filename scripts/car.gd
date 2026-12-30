## Arcade car with Inertial Drift-style twin-stick handling.
## Left stick steers (gently). Right stick swings the tail: the car yaws and loses grip,
## so momentum carries it sideways until you let go.
class_name Car
extends Node3D

signal car_changed(car_name: String)

const WHEEL_RADIUS := 0.31
const DRIVER := preload("res://assets/driver/civilian_seated.glb")   # placeholder driver (monkey: assets/monkey/)
const DRIVER_SCALE := 0.75   # ~1.4 m: the hatch is a little small, so is everyone in it
# Right-hand drive (an Initial D nod). Seat point in the car model's own space (+Z = front).
const SEAT := Vector3(-0.36, 0.62, -0.12)
const PELVIS_HEIGHT := 0.92   # pelvis height in the driver file, before scaling (monkey: 1.23)

@export var accel := 9.12
@export var max_speed := 33.3          # m/s (~120 km/h)
@export var brake_force := 22.0
@export var reverse_max := 8.0
@export var steer_rate := 1.0          # rad/s from the left stick
@export var drift_rate := 1.9          # rad/s from the right stick
@export var grip := 47.0               # how fast sideways slip dies (m/s^2)
@export var drift_grip := 8.0          # grip while the drift stick is held
## Conventional controls: the car breaks into a drift by itself when you flick hard into a corner
## at speed, or tap the brake while turning. The right stick still adds extra angle on top.
@export var auto_drift := true

var vel := Vector2.ZERO                # world velocity on the XZ plane
var heading := 0.0
var yaw_rate := 0.0
var speed := 0.0                       # forward speed, m/s
var slip := 0.0                        # sideways speed, m/s
var drift_amount := 0.0
var heat := 0.0                        # 0..1, builds while sliding fast, fades when you grip up

signal heat_maxed
signal landed(strength: float)         # came down from a hop: closing speed in m/s

const GRAVITY := 13.0                  # arcade gravity in the air: short, punchy hops
const SLOPE_PULL := 8.5                # how hard hills slow you / speed you up (m/s^2 at 100%)

var y_vel := 0.0
var airborne := false
var air_time := 0.0
var _gh_last := 0.0
var _up := Vector3.UP
var _land_cool := 0.0                  # just landed: let the suspension settle before another hop

var ai := false                        # demo autopilot drives instead of the player
var ai_throttle := 0.0
var ai_brake := 0.0
var ai_steer := 0.0
var ai_drift := 0.0

var _spawn := Transform3D.IDENTITY
var _auto := 0.0                       # how far into an automatic drift we are (0..1)
var _steer_s := 0.0                    # smoothed steering (the wheel turns, it doesn't teleport)
var _thr_last := 0.0
var handbrake := 0.0                   # 0..1: rear wheels locked
## --- the tyre model (real_physics): two axles, weight transfer, slip-angle tyres, rear drive
var real_physics := false              # F6 (keyboard) swaps back to the old arcade model
@export var power := 125.0             # engine power, as acceleration x speed (sets the top end)
@export var mu := 1.06                 # tyre grip on tarmac (Grip)
@export var slide_hold := 0.8         # how much grip a tyre keeps once it's fully sliding (Drift grip)
@export var max_lock := 0.6            # front wheel angle at walking pace, rad (Steering)
@export var kick := 0.9                # clutch kick strength when you stamp the gas mid-turn (Drift kick)
@export var assist := 0.6
@export var stick_angle := 0.75         # right stick: full tilt = this slide angle, rad (~43 deg) (Drift angle)
@export var stick_pull := 7.0           # how quickly the car swings to the right-stick angle (Angle pull)
var _beta_prev := 0.0
## --- driving styles (LB / F7 cycles). All but "Real tyres" sit on the classic arcade model.
const STYLES := ["Classic", "Initial D", "Underground", "Easy Delivery", "Real tyres"]
var style := 0
var _st_stab := true          # stamp the gas mid-turn to kick into a drift
var _st_brake := 14.0         # brake-tap entry above this speed (m/s); 999 = off
var _st_hold := 1.0           # how long a drift lasts once you're in it (higher = holds longer)
var _st_align := 1.0          # how hard a slide lines itself back up
var _st_kick := 1.8           # yaw kick on entry
var _style_lbl: Label
var _d_side := 0.0           # touge drift: +1 left, -1 right, locked on entry so it can never flip
var _d_speed := 0.0          # speed going into the drift: the slide carries it, never adds to it
var _d_flat := 0.0           # how long the drift has been not really sideways
var drift_score := 0.0       # running score for the current drift (HUD)
var drift_last := 0.0        # score of the drift that just ended
signal drift_ended(score: float)
# arcade drift: once a drift starts, the left stick picks the direction and the curve,
# the right stick picks the angle. Nothing in the tyres can flip it the other way.
var drifting := false
var _d_dir := 0.0        # +1 = drifting left, -1 = right
var _d_exit := false     # unwinding back to grip
@export var drift_base := 0.38     # angle a drift settles at with the right stick centred, rad (~22 deg) (Drift angle)
@export var drift_stick := 0.42    # extra angle at full right-stick tilt, rad (~24 deg more)
@export var drift_turn := 0.8      # how hard the left stick bends the line mid-drift, rad/s (Drift steering)
@export var drift_swing := 4.0     # how fast the car swings to the angle you ask for (Angle pull)             # countersteer help, 0..1
const WB_A := 1.25                     # CG to front axle (m): a touch rear-heavy, like a drift car
const WB_B := 1.15                     # CG to rear axle (m)
const CG_H := 0.52                     # CG height (m)
const G := 9.81
var rear_slip := 0.0                   # how hard the rear tyres are sliding (m/s): smoke, marks, squeal
var front_slip := 0.0
var wheelspin := 0.0                   # 0..1
var _ax := 0.0                         # longitudinal acceleration (for weight transfer)
var _kick_t := 0.0
## Manual gearbox: an H-pattern on the right stick (1 3 5 across the top, 2 4 R along the
## bottom, click the stick for neutral). Flick into a slot and it stays in gear.
var manual := false                    # parked: automatic is the default again (G on keyboard toggles)
var gear := 1                          # -1 reverse, 0 neutral, 1..5
var rpm := 900.0
var shift_stick := Vector2.ZERO        # where the right stick is (for the shifter on the HUD)
var _shift_cut := 0.0                  # a moment off the power while the clutch is in
const GEAR_TOP: Array[float] = [8.4, 14.2, 20.0, 25.7, 32.5]   # m/s at the redline in each gear
const GEAR_PULL: Array[float] = [1.9, 1.75, 1.6, 1.47, 1.38]  # how hard each gear pulls
const IDLE_RPM := 900.0
const REDLINE := 6500.0
signal shifted(gear: int)
var _power_slide := false             # this slide was started with the pedal
var _punch := 0.0                      # a stab of throttle mid-corner: extra shove for a moment
@export var engine_brake := 4.5        # m/s^2 when you're off the pedal (no long coasting)
## Weight transfer, -1..1: + = load on the nose (braking), - = load on the tail (throttle).
## It decides which end grips: a loaded nose bites into corners, a light tail lets go.
var load_shift := 0.0
var slide_angle := 0.0                 # body angle to the direction of travel (rad)
var steer_gain := 1.0                  # what full steering asks for right now (rad/s), for the autopilot
var align_yaw := 0.0                   # the car's own urge to line up with its travel (rad/s)
var _visual: Node3D
var throttle_in := 0.0                 # what the driver's foot is doing (for exhaust effects)
var brake_in := 0.0
var front_z := -2.0                    # nose and tail of the current body, car space
var rear_z := 2.0
var _tail_mats: Array[ShaderMaterial] = []
var _tail_halos: Array[MeshInstance3D] = []
var _tail_light: OmniLight3D
var _brake_glow := 0.0
# suspension: pitch (nose up +), roll, heave, each a little spring
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _heave := 0.0
var _heave_v := 0.0
var _f_last := 0.0
var fx: CarFx
var audio: CarAudio
var _wheels: Array[Node3D] = []
var _front: Array[Node3D] = []


func _ready() -> void:
	set_style(1)
	_build_visual()
	audio = CarAudio.new()
	audio.car = self
	add_child(audio)
	var tfx := TyreFx.new()
	tfx.car = self
	add_child(tfx)


## The moving body (sprung, pitched and rolled), for cameras that ride on it.
func body() -> Node3D:
	return _visual


## Swap to the next car in the garage, in place (keeps speed, heading, everything).
func next_car() -> void:
	Cars.next()
	if audio:
		audio.swapped()
	_build_visual()
	car_changed.emit(Cars.spec()["name"])


## Everything you see of the car: the model (from the garage), driver if the cabin is visible,
## lights placed from the body's own size, and the effects (exhaust, shadow, smoke, radio).
func _build_visual() -> void:
	if _visual:
		_visual.queue_free()
	_wheels.clear()
	_front.clear()
	var car_spec := Cars.spec()
	_visual = Node3D.new()
	add_child(_visual)
	var model := (load(car_spec["scene"]) as PackedScene).instantiate() as Node3D
	model.rotation.y = PI  # model faces +Z; game forward is -Z
	_visual.add_child(model)
	Psx.pixel_art = car_spec["pixel"]
	Psx.paint_gloss = car_spec["gloss"]
	Psx.convert_tree(model, true, Color(0.3, 1.0, 0.45))
	Psx.pixel_art = false
	Psx.paint_gloss = 1.4
	if car_spec.has("interior"):
		_interior(model, car_spec["interior"], car_spec["seat"])
	_seat_driver(model, car_spec["seat"], car_spec.get("hide_shell", false))
	for n in model.find_children("Wheel*", "", true, false):
		var nd := n as Node3D
		if nd == null or (nd.get_parent() is Node3D and String(nd.get_parent().name).begins_with("Wheel")):
			continue   # a part inside a wheel pivot, not the wheel itself
		_wheels.append(nd)
		if nd.position.z > 0.0:
			_front.append(nd)
	# size of the body, in car space (forward = -Z)
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := _visual.global_transform.affine_inverse() * m.global_transform if is_inside_tree() else _rel(m, _visual)
		var bb := xf * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var front := box.position.z
	var rear := box.end.z
	front_z = front
	rear_z = rear
	var lamp_y := box.size.y * 0.43
	# Lamp spots default to guesses from the body's size; a car can give its own in cars.gd as
	# Vector3(half-spacing, height, how far in from the bumper), in metres.
	var head: Vector3 = car_spec.get("head", Vector3(0.55, lamp_y, -0.1))
	var tail: Vector3 = car_spec.get("tail", Vector3(0.6, lamp_y + 0.04, 0.0))
	_tail_mats.clear()
	_tail_halos.clear()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.get_surface_override_material_count():
			var mt := m3.get_surface_override_material(i)
			if mt is ShaderMaterial and mt.has_meta("lamp") and mt.get_meta("lamp") == "tail":
				_tail_mats.append(mt)
	for side in [-1.0, 1.0]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(side * head.x, head.y, front + head.z + 0.2)
		lamp.rotation.x = -0.16
		lamp.spot_range = 40.0
		lamp.spot_angle = 34.0
		lamp.light_energy = 9.0
		lamp.light_color = Color(1.0, 0.93, 0.78)
		_visual.add_child(lamp)
		# the lens itself glows...
		var lens := Psx.halo(Color(1.0, 0.92, 0.75), 0.7, 1.2)
		lens.position = Vector3(side * (head.x + 0.05), head.y, front + head.z + 0.05)
		_visual.add_child(lens)
		# ...and the beam shows in the fog and rain
		_visual.add_child(_beam(Vector3(side * head.x, head.y, front + head.z + 0.05)))
	for side in [-1.0, 1.0]:
		var th := Psx.halo(Color(1.0, 0.12, 0.1), 0.32, car_spec.get("tail_glow", 0.7))
		th.position = Vector3(side * tail.x, tail.y, rear - tail.z)
		_visual.add_child(th)
		_tail_halos.append(th)
	# amber side markers / corner lamps (meshes named Amber_*): a soft orange haze round each,
	# and a faint amber spill on the ground by the front corners
	for n in model.find_children("Amber*", "MeshInstance3D", true, false):
		var am := n as MeshInstance3D
		var c: Vector3 = _rel(am, _visual) * am.get_aabb().get_center()
		var out := Vector3(signf(c.x), 0, 0) * 0.05
		var haze := Psx.halo(Color(1.0, 0.5, 0.08), 0.42, 0.85)
		haze.position = c + out
		_visual.add_child(haze)
		if "Corner" in String(n.name):
			var spill := OmniLight3D.new()
			spill.position = c + out * 4.0
			spill.light_color = Color(1.0, 0.5, 0.1)
			spill.omni_range = 1.6
			spill.light_energy = 0.35
			spill.shadow_enabled = false
			_visual.add_child(spill)
	_tail_light = OmniLight3D.new()
	_tail_light.position = Vector3(0, tail.y, rear + 0.1)
	_tail_light.omni_range = 3.5
	_tail_light.light_energy = 0.5
	_tail_light.light_color = Color(1.0, 0.15, 0.12)
	_visual.add_child(_tail_light)
	fx = CarFx.new()
	fx.car = self
	fx.cabin = true
	var st: Vector3 = car_spec["seat"]
	fx.seat = Vector3(-st.x, st.y, -st.z)      # model space -> car space (model is turned around)
	if car_spec.has("radio"):
		# the car has its own head unit: put the glowing display on it, and hide the model's plain one
		var r: Vector3 = car_spec["radio"]
		fx.radio_at = Vector3(-r.x, r.y, -r.z)
		for n in model.find_children("Radio*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).visible = false
	elif car_spec.has("interior"):
		var it: Dictionary = car_spec["interior"]
		# in the centre stack of the kit's dash
		fx.radio_at = Vector3(0.0, st.y - 0.33 + 0.58, -(float(it["dash"]) - 0.05 - 0.28))
	fx.exhaust = _exhaust_point(model, rear)
	_visual.add_child(fx)
	fx.build()


## A headlight beam: a long soft cone, additive, fading out ahead. It's what makes fog read as fog.
func _beam(at: Vector3) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.12
	c.bottom_radius = 3.2
	c.height = 16.0
	c.radial_segments = 12
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = c
	var m := ShaderMaterial.new()
	m.shader = Psx.CONE
	m.set_shader_parameter("color", Color(1.0, 0.9, 0.7))
	m.set_shader_parameter("strength", 0.035)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a cylinder stands on Y with its narrow end (top) up. Tip it over so the narrow end sits at the
	# lamp and the wide end points ahead (-Z), dipped a little towards the road.
	mi.basis = Basis(Vector3.RIGHT, PI * 0.5 - 0.06)
	mi.position = at - mi.basis * Vector3(0, 8.0, 0)   # centre is half a beam ahead of the lamp
	return mi


func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## The tailpipe: the model's own exhaust tip if it has one, else a guess under the rear bumper.
func _exhaust_point(model: Node3D, rear: float) -> Vector3:
	for n in model.find_children("*xhaust*tip*", "Node3D", true, false):
		var m := n as Node3D
		var xf := _rel(m, _visual)
		var c := xf.origin
		if m is MeshInstance3D:
			c = xf * (m as MeshInstance3D).get_aabb().get_center()
		return Vector3(c.x, c.y, maxf(c.z, rear - 0.1) + 0.05)
	return Vector3(0.48, 0.22, rear + 0.03)


## Set by the world: where a reset puts you (nearest road). Falls back to the spawn point.
var reset_hook: Callable


func place(xform: Transform3D) -> void:
	_spawn = xform
	position = xform.origin
	var fwd := -xform.basis.z
	heading = atan2(-fwd.x, -fwd.z)
	position.y = _ground()
	_gh_last = position.y
	y_vel = 0.0
	airborne = false
	_up = _ground_up()
	rotation = Vector3(0, heading, 0)
	vel = Vector2.ZERO
	yaw_rate = 0.0


func _physics_process(dt: float) -> void:
	if Input.is_action_just_pressed("next_car"):
		next_car()
	if Input.is_action_just_pressed("reset"):
		place(reset_hook.call() if reset_hook.is_valid() else _spawn)
	var throttle := Input.get_action_strength("throttle")
	var brake := Input.get_action_strength("brake")
	var steer := Input.get_axis("steer_right", "steer_left")   # + = left
	var drift := Input.get_axis("drift_right", "drift_left")
	var hb := Input.get_action_strength("handbrake")
	if ai:
		throttle = ai_throttle
		brake = ai_brake
		steer = ai_steer
		drift = ai_drift
		hb = 0.0
	if not ai:
		_shifter(dt)
	throttle_in = throttle
	brake_in = maxf(brake, hb)                                 # brake lights come on with the handbrake too
	handbrake = hb
	if not ai:
		# fine steering: a gentle curve so small stick moves make small corrections (full lock is
		# still full lock), and the wheel winds on over ~0.15 s instead of snapping
		var shaped := signf(steer) * pow(absf(steer), 1.35)
		var rate := 14.0 if absf(shaped) > absf(_steer_s) else 18.0
		_steer_s = move_toward(_steer_s, shaped, rate * dt)
		steer = _steer_s

	var rs_mag := absf(drift) if not ai else 0.0
	if not ai and absf(drift) > 0.0:
		# right stick = HOW MUCH angle only; the side comes from the left stick (or the slide you're in),
		# so pushing it "the wrong way" can never throw the car the wrong way
		var side := signf(steer) if absf(steer) > 0.12 else (signf(slide_angle) if absf(slide_angle) > 0.06 else 0.0)
		drift = absf(drift) * side
	if real_physics:
		_tyre_physics(dt, throttle, brake, steer, drift, hb)
		return

	var fwd := Vector2(-sin(heading), -cos(heading))
	var right := Vector2(cos(heading), -sin(heading))
	var f := vel.dot(fwd)
	var l := vel.dot(right)

	var stab := throttle > 0.6 and _thr_last < 0.3            # foot goes down
	_thr_last = throttle
	_punch = maxf(_punch - dt * 1.6, 0.0)
	if auto_drift and not ai:
		# Pedal drifting: turning, then stamp on the gas, and the tail steps out and the car
		# fires off the way the nose points. Keep your foot in to hold the slide, lift to grip up.
		# three ways in, all while steering: tap the brake, stamp the gas, or pull the handbrake.
		# The side is locked to the way you were steering, so the drift can't flip on you.
		var into := absf(steer) > 0.2 and (signf(steer) == _d_side or _d_side == 0.0)
		var entry := false
		if _st_stab and stab and absf(steer) > 0.3 and f > 8.0 and not airborne:
			_punch = 1.0
			entry = true
		elif brake > 0.25 and absf(steer) > 0.3 and f > _st_brake:
			entry = true
		elif hb > 0.5 and absf(steer) > 0.3 and f > 8.0:
			entry = true
		elif rs_mag > 0.35 and absf(steer) > 0.12 and f > 9.0 and _d_side == 0.0:
			entry = true   # the right stick can throw it in too
		if entry and _d_side == 0.0:
			_d_side = signf(steer)
			_d_speed = f
			yaw_rate += _d_side * _st_kick * (0.6 if brake > 0.25 else 1.0)   # the tail steps out
		if entry:
			_auto = 0.95
			_power_slide = true
		elif _d_side != 0.0 and (throttle > 0.3 or into):
			_auto = move_toward(_auto, 0.0, dt * 0.35 / _st_hold)   # gas or steering into it: the drift holds
		elif _d_side != 0.0 and absf(steer) > 0.5 and signf(steer) == -_d_side:
			_auto = move_toward(_auto, 0.0, dt * 2.2)   # counter-steer hard and lift: you straighten out
		else:
			_auto = move_toward(_auto, 0.0, dt * (1.6 if throttle < 0.2 else 1.0) / sqrt(_st_hold))
		# the slide follows your steering: keep turning to hold it, counter-steer to catch it
		# a drift that isn't sideways any more (hit something, or caught it) is over
		if _d_side != 0.0:
			var sideways := slide_angle * _d_side > 0.1
			_d_flat = 0.0 if (sideways or entry) else _d_flat + dt
			if _d_flat > 0.5 or f < 6.0:
				_auto = 0.0
		if _auto < 0.1:
			_power_slide = false
			if _d_side != 0.0:
				_d_side = 0.0
				if drift_score > 50.0:
					drift_last = drift_score
					drift_ended.emit(drift_score)
				drift_score = 0.0
		if _d_side != 0.0:
			drift = _d_side * clampf(_auto * 0.55 + rs_mag * 0.45, 0.0, 1.0)

	if hb > 0.0 and _d_side == 0.0:
		drift = clampf(drift + steer * hb * 1.0, -1.0, 1.0)     # the tail comes round the way you steer
	var flying := airborne and air_time > 0.08
	if flying:
		throttle = 0.0
		brake = 0.0
	else:
		var g := Terrain.slope(position.x, position.z)
		f -= SLOPE_PULL * clampf(g.dot(fwd), -0.6, 0.6) * dt   # uphill slows you, downhill pulls
	if manual and not ai:
		f = _manual_drive(f, throttle, brake, flying, dt)
	else:
		f += throttle * accel * (1.0 - clampf(f / max_speed, 0.0, 1.0) * 0.7) * dt
		if not flying and f > 0.0:
			f = move_toward(f, 0.0, engine_brake * (1.0 - throttle) * clampf(f / 3.0, 0.0, 1.0) * dt)   # engine braking
		if brake > 0.0:
			if f > 0.5:
				f = move_toward(f, 0.0, brake * brake_force * dt)
			else:
				f = move_toward(f, -reverse_max, brake * accel * 0.6 * dt)
	f = move_toward(f, 0.0, (0.6 + 0.012 * f * f) * dt)   # rolling + air drag
	if hb > 0.0 and not flying:
		f = move_toward(f, 0.0, 2.0 * hb * dt)                # locked rears scrub a little; the momentum carries
	f = clampf(f, -reverse_max, max_speed)

	drift_amount = lerpf(drift_amount, absf(drift), 1.0 - exp(-5.0 * dt))
	# --- weight: the nose dips under braking, the tail squats under power (springy, ~0.25 s)
	var want_load := clampf(brake * (1.0 if f > 2.0 else 0.0) * 0.9 - throttle * 0.6, -1.0, 1.0)
	load_shift = lerpf(load_shift, want_load, 1.0 - exp(-7.0 * dt))
	slide_angle = atan2(l, maxf(absf(f), 2.0))
	if not flying:   # no tyres on the road, no grip
		# Progressive tyres: full bite at small angles, softening as you get sideways (so a slide
		# carries and is easy to hold), firming up again near 55 deg so it never spins round.
		var a := absf(slide_angle)
		var tyre := 1.0 - 0.12 * smoothstep(0.15, 0.55, a) + 2.0 * smoothstep(0.7, 1.0, a) * (1.0 - hb)   # handbrake: let it swing past 55 deg
		var g := lerpf(grip, drift_grip, drift_amount) * tyre
		g *= 1.0 - 0.05 * clampf(load_shift, 0.0, 1.0)   # light tail under braking slides more freely
		if drift_amount > 0.25:
			g *= 1.0 - 0.3 * throttle * drift_amount     # power holds the slide (wheelspin)
		g *= 1.0 - 0.55 * _punch * throttle             # the stab breaks the rear loose for a moment
		g *= 1.0 - 0.88 * hb                            # rears locked: the car keeps sliding the way it was going
		var l0 := l
		l = move_toward(l, 0.0, g * dt)
		# momentum carries through: part of the sideways speed the tyres scrub off comes back as
		# forward speed, so a drift flows through the corner instead of bogging down
		if f > 1.0:
			# a slide keeps its speed, but never gains any: no launch out of a drift
			var cap := maxf(_d_speed, 0.0) if _d_side != 0.0 else max_speed
			if f < cap:
				f = minf(f + absf(l0 - l) * 0.5 * smoothstep(0.1, 0.4, drift_amount), cap)

	var speed_factor := clampf(absf(f) / 10.0, 0.0, 1.0) * (1.0 if f >= 0.0 else -1.0)
	if hb > 0.0 and _d_side == 0.0:   # mid handbrake turn the car keeps rotating the same way, even once it's sliding backwards
		speed_factor = lerpf(speed_factor, clampf(vel.length() / 10.0, 0.0, 1.0), hb)
	# steering calms down at high speed (stable on the straights), and bites harder with weight
	# on the nose: brake into a bend and the car tucks in (trail braking)
	var steer_k := steer_rate * (1.0 - 0.12 * clampf((absf(f) - 30.0) / 12.0, 0.0, 1.0))
	steer_k *= 1.0 + 0.4 * clampf(load_shift, 0.0, 1.0)
	# the slide stops winding up past ~40 deg: the drift settles at a held angle instead of spinning
	var over := smoothstep(0.25, 0.5, absf(slide_angle)) * (1.0 - hb)   # no spin guard with the handbrake up
	var over_d := over if signf(drift) == signf(-slide_angle) else 0.0
	var over_s := over * 0.8 if signf(steer) == signf(-slide_angle) else 0.0   # steering into it can't spin you either
	steer_gain = steer_k
	var drift_yaw := 0.0 if _d_side != 0.0 else drift   # mid-drift the angle hold below does the rotating
	var target_yaw := (steer * steer_k * (1.0 - over_s) + drift_yaw * drift_rate * (1.0 - over_d)) * speed_factor
	# touge assist: mid-drift the game holds the angle for you (the left stick bends the line, the
	# right stick asks for more angle), so you steer in and out like the arcade
	if _d_side != 0.0 and not flying and f > 4.0:
		var goal := (0.42 + 0.3 * rs_mag + 0.12 * clampf(steer * _d_side, 0.0, 1.0)) * smoothstep(0.08, 0.45, _auto)
		var cur := slide_angle * _d_side
		target_yaw += _d_side * (goal - cur) * 5.0
		drift_score += dt * absf(f) * 3.6 * clampf(cur, 0.0, 1.0) * 1.2
	# handbrake turn: the faster you're going, the harder the tail swings - no speed, no swing
	if _d_side == 0.0:
		target_yaw += steer * 1.7 * hb * smoothstep(3.0, 13.0, vel.length())
	# a car that's sliding wants to line back up with where it's going; the more grip, the more
	# it does - this is what makes the catch feel smooth instead of snapping straight
	align_yaw = 0.0
	if not flying and absf(f) > 3.0:
		align_yaw = -slide_angle * _st_align * (1.0 - 0.9 * hb) * (2.4 * (1.0 - 0.75 * drift_amount) * (1.0 - absf(steer) * 0.5) + 4.0 * smoothstep(0.45, 0.75, absf(slide_angle)))
		target_yaw += align_yaw
	if flying:
		target_yaw *= 0.3   # a little air control
	# yaw has inertia: it builds and fades over a moment instead of instantly (the car has mass)
	yaw_rate = lerpf(yaw_rate, target_yaw, 1.0 - exp(-(10.0 + 4.0 * (1.0 - drift_amount)) * dt))

	vel = fwd * f + right * l
	heading += yaw_rate * dt
	position += Vector3(vel.x, 0.0, vel.y) * dt
	if absf(position.x) > 600.0 or position.z < -1080.0 or position.z > 420.0:   # left the map
		place(reset_hook.call() if reset_hook.is_valid() else _spawn)
		return
	_vertical(dt, absf(f))
	speed = f
	slip = l
	if absf(f) > 10.0 and (absf(l) > 1.2 or drift_amount > 0.4):
		heat += dt * 0.3 * clampf(absf(l) / 4.0 + drift_amount, 0.5, 1.8)
	else:
		heat -= dt * 0.04
	heat = clampf(heat, 0.0, 1.0)
	if heat >= 1.0:
		heat = 0.35
		heat_maxed.emit()
	rear_slip = 0.0 if flying else absf(l) * 1.3 + hb * absf(f) * 0.5 + _punch * throttle * 6.0
	front_slip = 0.0 if flying else absf(l) * 0.3
	_animate(dt, steer, f, l)


func set_style(i: int) -> void:
	style = i
	real_physics = i == 4
	# defaults = classic (v0.52)
	grip = 47.0; drift_grip = 8.0; drift_rate = 1.9; steer_rate = 1.0
	_st_stab = true; _st_brake = 14.0; _st_hold = 1.0; _st_align = 1.0; _st_kick = 1.8
	match i:
		1:   # Initial D: tap the brake mid-turn, the car locks into a held line, gas carries it
			drift_grip = 3.5; drift_rate = 1.7; _st_stab = true; _st_brake = 10.0
			_st_hold = 2.6; _st_align = 0.4; _st_kick = 1.9
		2:   # Underground: sharp turn-in, quick snappy drifts off the brake or the gas
			steer_rate = 1.3; grip = 52.0; drift_grip = 10.0; drift_rate = 2.3
			_st_brake = 9.0; _st_hold = 0.8; _st_align = 1.3; _st_kick = 2.3
		3:   # Easy Delivery: planted and chill, only the handbrake really slides it
			grip = 60.0; drift_grip = 14.0; drift_rate = 1.4; steer_rate = 1.1
			_st_stab = false; _st_brake = 999.0; _st_hold = 0.6; _st_align = 1.5; _st_kick = 1.0
	if false and _style_lbl:
		_style_lbl.text = "DRIVING: " + STYLES[i].to_upper() + "   (LB / F7 to change)"
		_style_lbl.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(1.6)
		tw.tween_property(_style_lbl, "modulate:a", 0.0, 0.6)


func _make_style_label() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	_style_lbl = Label.new()
	_style_lbl.add_theme_font_size_override("font_size", 22)
	_style_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55))
	_style_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_style_lbl.add_theme_constant_override("outline_size", 6)
	_style_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl.anchor_left = 0.0; _style_lbl.anchor_right = 1.0
	_style_lbl.anchor_top = 0.72; _style_lbl.anchor_bottom = 0.72
	_style_lbl.modulate.a = 0.0
	cl.add_child(_style_lbl)


## Height: stick to the ground unless it drops away faster than gravity can follow (a crest at
## speed), then fly a short arc and land. Orientation follows the ground under the four wheels.
func _vertical(dt: float, fwd_speed: float) -> void:
	var gh := _ground()
	var vy_ground := (gh - _gh_last) / dt
	_gh_last = gh
	_land_cool -= dt
	if airborne:
		y_vel -= GRAVITY * dt
		position.y += y_vel * dt
		air_time += dt
		if position.y <= gh:
			var impact := vy_ground - y_vel
			position.y = gh
			airborne = false
			y_vel = vy_ground
			_land_cool = 0.25
			if impact > 1.5 and air_time > 0.1:
				landed.emit(impact)
				_bump(impact)
	elif fwd_speed > 12.0 and _land_cool <= 0.0 and vy_ground < y_vel - GRAVITY * dt - 0.12:
		# the ground fell away faster than we can fall (a crest at speed): keep our upward speed and fly
		airborne = true
		air_time = 0.0
		position.y += y_vel * dt - 0.5 * GRAVITY * dt * dt
		y_vel -= GRAVITY * dt
	else:
		position.y = gh
		y_vel = vy_ground
	var want := _ground_up() if not airborne else _up.rotated(Vector3(cos(heading), 0, -sin(heading)), -0.25 * dt)
	_up = _up.lerp(want, 1.0 - exp(-(14.0 if not airborne else 3.0) * dt)).normalized()
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	var back := -(fwd - _up * fwd.dot(_up)).normalized()
	transform.basis = Basis(_up.cross(back).normalized(), _up, back)


## Ground under the car: the average under the four wheels (soaks up small lumps like suspension).
func _ground() -> float:
	var fwd := Vector2(-sin(heading), -cos(heading))
	var rt := Vector2(cos(heading), -sin(heading))
	var p := Vector2(position.x, position.z)
	var h := 0.0
	for o in [fwd * 1.25 + rt * 0.75, fwd * 1.25 - rt * 0.75, -fwd * 1.25 + rt * 0.75, -fwd * 1.25 - rt * 0.75]:
		h += Terrain.height(p.x + o.x, p.y + o.y)
	return h * 0.25


func _ground_up() -> Vector3:
	var fwd := Vector2(-sin(heading), -cos(heading))
	var rt := Vector2(cos(heading), -sin(heading))
	var p := Vector2(position.x, position.z)
	var hf := Terrain.height(p.x + fwd.x * 1.25, p.y + fwd.y * 1.25)
	var hb := Terrain.height(p.x - fwd.x * 1.25, p.y - fwd.y * 1.25)
	var hr := Terrain.height(p.x + rt.x * 0.75, p.y + rt.y * 0.75)
	var hl := Terrain.height(p.x - rt.x * 0.75, p.y - rt.y * 0.75)
	var F := Vector3(fwd.x * 2.5, hf - hb, fwd.y * 2.5)
	var R := Vector3(rt.x * 1.5, hr - hl, rt.y * 1.5)
	return R.cross(F).normalized()


## The body on its springs: squats when you floor it, dives when you brake, leans out of
## corners and bounces when you land. Plus wheels, steering, and brake lights.
func _animate(dt: float, steer: float, f: float, l: float) -> void:
	var a_long := (f - _f_last) / maxf(dt, 0.001)
	_f_last = f
	var want_pitch := clampf(a_long * 0.0045 - load_shift * 0.025, -0.07, 0.05)   # + nose up (accelerating)
	var want_roll := clampf(l * 0.012 + yaw_rate * f * 0.0035, -0.085, 0.085)
	var spring := func(x: float, v: float, target: float, k: float, c: float) -> Vector2:
		var acc := k * (target - x) - c * v
		v += acc * dt
		return Vector2(x + v * dt, v)
	var p: Vector2 = spring.call(_pitch, _pitch_v, want_pitch, 110.0, 12.0)
	_pitch = p.x
	_pitch_v = p.y
	var r: Vector2 = spring.call(_roll, _roll_v, want_roll, 90.0, 11.0)
	_roll = r.x
	_roll_v = r.y
	var h: Vector2 = spring.call(_heave, _heave_v, 0.0, 140.0, 10.0)
	_heave = h.x
	_heave_v = h.y
	_visual.rotation = Vector3(_pitch, 0.0, _roll)
	_visual.position.y = _heave
	for w in _wheels:
		w.rotation.x += f * dt / WHEEL_RADIUS
	for w in _front:
		w.rotation.y = lerpf(w.rotation.y, steer * 0.42, 1.0 - exp(-6.0 * dt))
	# brake lights: flare when the brake's on (or reversing)
	var on := 1.0 if brake_in > 0.1 or f < -0.5 else 0.0
	_brake_glow = move_toward(_brake_glow, on, dt * 12.0)
	for m in _tail_mats:
		m.set_shader_parameter("emission_energy", 1.2 + 3.5 * _brake_glow)
	for th in _tail_halos:
		th.scale = Vector3.ONE * (1.0 + 0.9 * _brake_glow)
	if _tail_light:
		_tail_light.light_energy = 0.5 + 2.5 * _brake_glow


## Landing kicks the springs (called from the hop code).
func _bump(strength: float) -> void:
	_heave_v -= clampf(strength * 0.12, 0.0, 1.2)
	_pitch_v -= clampf(strength * 0.05, 0.0, 0.5)


## A cabin for cars that came with painted windows: a dark tub (floor, door panels, firewall),
## a fabric headliner, and the interior kit placed to fit: grey bucket seats, rear bench, dash
## with glowing gauges, steering wheel on the driver's side, centre console.
const KIT := preload("res://assets/car/interior_kit.glb")


func _interior(model: Node3D, it: Dictionary, seat: Vector3) -> void:
	if it.has("kit"):
		_kit_seats(model, it, seat)
		return
	var belt: float = it["belt"]
	var roof: float = it["roof"]
	var dash_z: float = it["dash"]
	var back_z: float = it["back"]
	var floor_y := seat.y - 0.33
	var mid_z := (dash_z + back_z) * 0.5
	var length := dash_z - back_z + 0.3
	# the tub: one box seen from inside (front faces culled), so nothing shows through to the shell
	var tub_m := StandardMaterial3D.new()
	tub_m.albedo_color = Color(0.05, 0.05, 0.055)
	tub_m.roughness = 1.0
	tub_m.cull_mode = BaseMaterial3D.CULL_FRONT
	var tub := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(1.44, roof - floor_y + 0.1, length)
	tub.mesh = tb
	tub.material_override = tub_m
	tub.position = Vector3(0, (floor_y + roof) * 0.5, mid_z)
	model.add_child(tub)
	var liner := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(1.38, 0.03, length - 0.3)
	liner.mesh = lb
	liner.material_override = Psx.mat(Color(0.32, 0.32, 0.33), null, Vector2.ONE, 0.95)
	liner.position = Vector3(0, roof - 0.04, mid_z)
	model.add_child(liner)
	var kit := KIT.instantiate() as Node3D
	var pieces := {}
	for c in kit.get_children():
		pieces[String(c.name)] = c
	var place := func(piece: String, pos: Vector3) -> Node3D:
		var src: Node3D = pieces[piece]
		var n := src.duplicate() as Node3D
		n.position = pos
		model.add_child(n)
		Psx.convert_tree(n)
		return n
	for x in [-0.36, 0.36]:
		place.call("Seat", Vector3(x, floor_y, seat.z))
	place.call("RearBench", Vector3(0, floor_y, float(it["rear"])))
	place.call("Dash", Vector3(0, floor_y, dash_z - 0.05))
	place.call("Wheel", Vector3(seat.x, floor_y + 0.78, seat.z + 0.5))
	place.call("Console", Vector3(0, floor_y, seat.z + 0.1))
	# the gauges glow green (the kit's emission doesn't survive the material conversion)
	var g := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.32, 0.09, 0.01)
	g.mesh = gb
	g.material_override = Psx.glow(Color(0.35, 1.0, 0.55), 2.5)
	g.position = Vector3(seat.x, floor_y + 0.76, dash_z - 0.05 - 0.222)
	model.add_child(g)
	kit.free()
	if it["shelf"]:
		var sh := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(1.3, 0.03, 0.3)
		sh.mesh = sb
		sh.material_override = Psx.mat(Color(0.05, 0.05, 0.055))
		sh.position = Vector3(0, belt + 0.02, back_z + 0.12)
		model.add_child(sh)


## For a car that brought its own cabin: just add the kit's seats (and bench) on its floor.
func _kit_seats(model: Node3D, it: Dictionary, seat: Vector3) -> void:
	var kit := KIT.instantiate() as Node3D
	var sc: float = it.get("scale", 1.0)
	for piece in it["kit"]:
		var src := kit.get_node(String(piece)) as Node3D
		var spots: Array = [Vector3(-0.36, 0, seat.z), Vector3(0.36, 0, seat.z)] if piece == "Seat" else [Vector3(0, 0, float(it["rear"]))]
		for p in spots:
			var n := src.duplicate() as Node3D
			n.position = Vector3(p.x, float(it["floor"]), p.z)
			n.scale = Vector3.ONE * sc
			model.add_child(n)
			Psx.convert_tree(n)
	kit.free()


func _seat_driver(model: Node3D, seat: Vector3, hide_shell: bool) -> void:
	var d := DRIVER.instantiate() as Node3D
	d.scale = Vector3.ONE * DRIVER_SCALE
	d.position = seat - Vector3(0, PELVIS_HEIGHT * DRIVER_SCALE, 0)
	model.add_child(d)
	Psx.convert_tree(d)
	# the cigarette ember (only if the driver smokes): a tiny warm light glowing in the dark cab
	var cig := d.find_child("*igarette*", true, false) as Node3D
	if cig:
		var ember := OmniLight3D.new()
		ember.light_color = Color(1.0, 0.45, 0.15)
		ember.light_energy = 1.4
		ember.omni_range = 0.9
		cig.add_child(ember)
		ember.add_child(Psx.halo(Color(1.0, 0.5, 0.2), 0.12 / DRIVER_SCALE, 1.4))
	# dashboard instrument glow: soft cool light on his face from below the windshield
	var dash := OmniLight3D.new()
	dash.light_color = Color(0.45, 0.75, 1.0)
	dash.light_energy = 1.1
	dash.omni_range = 1.3
	dash.position = seat + Vector3(0.0, 0.45, 0.55)
	model.add_child(dash)
	# The Midnight Hatchback's cabin shell is solid behind the glass; hide it so you can see in.
	if hide_shell:
		for mi in model.find_children("Cabin*pillars*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visible = false


# ---------------------------------------------------------------- manual gearbox

const _GATE := {Vector2i(-1, -1): 1, Vector2i(-1, 1): 2, Vector2i(0, -1): 3, Vector2i(0, 1): 4,
	Vector2i(1, -1): 5, Vector2i(1, 1): -1}


func _shifter(dt: float) -> void:
	_shift_cut = maxf(_shift_cut - dt, 0.0)
	if Input.is_action_just_pressed("toggle_manual"):
		manual = not manual
		gear = 1
	if not manual:
		return
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	shift_stick = v if v.length() > 0.15 else Vector2.ZERO
	var want := gear
	if v.length() > 0.75 and absf(v.y) > 0.55:      # flicked into a slot: it latches there
		var col := -1 if v.x < -0.35 else (1 if v.x > 0.35 else 0)
		want = _GATE[Vector2i(col, -1 if v.y < 0.0 else 1)]
	if Input.is_action_just_pressed("shift_neutral"):
		want = 0
	# keyboard: sequential, Q down E up (R, N, 1..5)
	if Input.is_action_just_pressed("shift_up"):
		want = mini(gear + 1, 5) if gear >= 0 else 0
	if Input.is_action_just_pressed("shift_down"):
		want = gear - 1 if gear > 0 else -1
	if want != gear:
		if want == -1 and speed > 2.0:
			return                                       # no reverse while rolling forward: it just grinds
		gear = want
		_shift_cut = 0.14
		shifted.emit(gear)


func _manual_drive(f: float, throttle: float, brake: float, flying: bool, dt: float) -> float:
	var thr := throttle if _shift_cut <= 0.0 else 0.0
	if gear > 0:
		var top: float = GEAR_TOP[gear - 1]
		var rn := f / top
		# torque: weak when lugging a tall gear, strong through the middle, gone at the limiter
		var torque := clampf(0.45 + 1.4 * rn, 0.45, 1.0) * (1.0 - smoothstep(0.94, 1.0, rn))
		if not flying:
			f += thr * accel * GEAR_PULL[gear - 1] * torque * dt
			if f > 0.0:   # engine braking, harder in the low gears
				f = move_toward(f, 0.0, engine_brake * (0.5 + 0.5 * GEAR_PULL[gear - 1]) * (1.0 - thr) * clampf(f / 3.0, 0.0, 1.0) * dt)
		var free := IDLE_RPM + thr * 2200.0               # clutch slipping off the line
		rpm = clampf(maxf(rn * REDLINE, free if f < top * 0.3 else 0.0), IDLE_RPM, REDLINE)
		if rn > 0.995 and thr > 0.3:
			rpm = REDLINE - randf() * 400.0               # bouncing off the limiter
	elif gear == -1:
		if f > 0.5:
			f = move_toward(f, 0.0, thr * brake_force * 0.5 * dt)
		elif not flying:
			f = move_toward(f, -reverse_max, thr * accel * 0.9 * dt)
		rpm = clampf(IDLE_RPM + absf(f) / reverse_max * 4000.0 + thr * 600.0, IDLE_RPM, REDLINE)
	else:
		rpm = move_toward(rpm, IDLE_RPM + thr * (REDLINE - IDLE_RPM), dt * (9000.0 if thr > 0.1 else 4000.0))
	if brake > 0.0:
		f = move_toward(f, 0.0, brake * brake_force * dt)
	return f


# ---------------------------------------------------------------- tyre model

## Pacejka-style tyre: grip climbs to a peak around 10-12 deg of slip, then eases off to
## `slide_hold` of the peak when fully sideways. Returns the force factor for a slip angle.
func _tyre(alpha: float) -> float:
	var x := atan(9.0 * absf(alpha))
	var y := sin(1.42 * x)
	if absf(alpha) > 0.2:   # past the peak: settle at slide_hold rather than dropping off a cliff
		y = lerpf(y, slide_hold, smoothstep(0.2, 0.7, absf(alpha)))
	return y * signf(alpha)


func _tyre_physics(dt: float, throttle: float, brake: float, steer: float, drift: float, hb: float) -> void:
	var flying := airborne and air_time > 0.08
	var fwd := Vector2(-sin(heading), -cos(heading))
	var left := Vector2(-cos(heading), sin(heading))
	var u := vel.dot(fwd)          # forward speed
	var v := vel.dot(left)         # sideways speed (+ left)
	var r := yaw_rate              # + = turning left
	var spd := vel.length()
	# --- the driver's inputs
	var stab := throttle > 0.6 and _thr_last < 0.3
	_thr_last = throttle
	_kick_t = maxf(_kick_t - dt, 0.0)
	if stab and absf(steer) > 0.3 and u > 6.0 and not ai:
		_kick_t = 0.26 * kick     # clutch kick: the rear lets go for a moment
	# steering lock shrinks with speed (calm on the straights), but opens up when you're sideways
	# so you can always catch it
	var beta := atan2(v, maxf(absf(u), 1.0))                 # body slip angle (+ = sliding left... nose right of travel)
	var lock := lerpf(max_lock, 0.16, clampf(spd / 26.0, 0.0, 1.0)) + absf(beta) * 0.9
	var delta := steer * minf(lock, 0.7)
	if not ai and spd > 5.0:   # countersteer help: the front wheels lean into the slide a little on their own
		delta += -beta * assist * smoothstep(0.08, 0.35, absf(beta)) * (1.0 - 0.6 * absf(steer))
	# right stick = drift angle: tilt it and the car swings its tail out to that angle and holds it
	# (+ drift = left, and a left drift means the nose points left of travel: beta negative)
	var sw := 0.0
	# the stick only says HOW MUCH angle; the turn (left stick) says which way, so it can never
	# throw you the wrong way. No steer: deepen whatever slide you're already in.
	var d_dir := signf(steer) if absf(steer) > 0.15 else (-signf(beta) if absf(beta) > 0.05 else signf(drift))
	var beta_goal := -d_dir * absf(drift) * stick_angle
	var beta_rate := (beta - _beta_prev) / maxf(dt, 0.001)
	_beta_prev = beta
	if sw > 0.0:
		delta += -beta * 0.35 * sw   # the fronts point down the road while the tail is out
	delta = clampf(delta, -0.75, 0.75)
	var sp_pre := sqrt(u * u + v * v)
	_drift_state(dt, spd, throttle, steer, drift, hb)
	var steps := 4
	var h := dt / steps
	var m := 1150.0
	var iz := 1650.0
	var L := WB_A + WB_B
	var rs_acc := 0.0
	var fs_acc := 0.0
	for _i in steps:
		var ue := maxf(absf(u), 3.0)
		# weight: braking loads the nose, power loads the tail
		var fz_f := m * G * WB_B / L - m * _ax * CG_H / L
		var fz_r := m * G * WB_A / L + m * _ax * CG_H / L
		fz_f = maxf(fz_f, 1500.0)
		fz_r = maxf(fz_r, 1500.0)
		var grip_k := mu
		if drift != 0.0:   # the old drift stick still loosens the rear a bit
			grip_k *= 1.0
		# --- longitudinal: rear-wheel drive, engine power, brakes, engine braking, drag
		var drive := 0.0
		if not flying:
			if u > -0.5 or brake <= 0.05:
				drive = throttle * minf(accel * 0.82, power / maxf(absf(u), 4.0)) * m
			if brake > 0.05:
				if u > 0.6:
					drive -= brake * brake_force * m * 0.42         # rear share of the brakes
				else:
					drive = -brake * accel * 0.6 * m                 # reverse
			if throttle < 0.1 and u > 0.5:
				drive -= engine_brake * m * 0.8 * (1.0 - throttle)
			drive *= 1.0 + 0.35 * (1.0 if _kick_t > 0.0 else 0.0)
		var rear_max := mu * 1.05 * fz_r
		var spin := 0.0
		if absf(drive) > rear_max:   # more torque than the tyres can take: wheelspin
			spin = clampf((absf(drive) - rear_max) / rear_max, 0.0, 1.0)
			drive = signf(drive) * rear_max * (1.0 - 0.1 * spin)
		if hb > 0.0 and absf(u) > 0.5:   # handbrake: the rears lock and drag
			drive = lerpf(drive, -signf(u) * rear_max * 0.42, hb)
		# the rear's grip circle: what's left for cornering after drive/brake/lock
		var use := clampf(absf(drive) / rear_max, 0.0, 1.0)
		var lat_r := rear_max * 1.12 * (1.0 - 0.28 * use * use)      # the grip circle, softened so the gas alone stays tidy
		lat_r *= 1.0 - 0.15 * spin                             # spinning tyres hold less sideways
		# deep in a slide the rears find their feet again, so it flows out instead of crabbing
		lat_r *= 1.0 + 0.5 * smoothstep(0.3, 0.8, absf(beta)) * (1.0 - hb)
		lat_r *= 1.0 - 0.65 * hb
		if _kick_t > 0.0:
			lat_r *= 0.64
		lat_r *= 1.0 - 0.5 * sw   # the stick frees the rear so the angle can be held
		lat_r = maxf(lat_r, rear_max * 0.12)
		var front_brake := brake * brake_force * m * 0.58 if (brake > 0.05 and u > 0.6) else 0.0
		# the fronts let go a touch before the rears (stable at the limit); power, the clutch kick,
		# lifting off or the handbrake is what brings the tail round
		var lat_f := sqrt(maxf(pow(mu * 0.93 * fz_f, 2.0) - front_brake * front_brake, 0.0))
		# slip angles and lateral forces
		var a_f := atan2(v + WB_A * r, ue) - delta * signf(u + 0.01)
		var a_r := atan2(v - WB_B * r, ue)
		var fy_f := -lat_f * _tyre(a_f)
		var fy_r := -lat_r * _tyre(a_r)
		if flying:
			fy_f = 0.0
			fy_r = 0.0
			drive = 0.0
			front_brake = 0.0
		var fx := drive - front_brake * signf(u) - (0.4 + 0.0028 * u * u) * m * signf(u) - 2.0 * u
		# slope: uphill slows you, downhill pulls
		if not flying:
			var gs := Terrain.slope(position.x, position.z)
			fx -= SLOPE_PULL * clampf(gs.dot(fwd), -0.6, 0.6) * m
		var du := (fx - fy_f * sin(delta)) / m + v * r
		var dv := (fy_r + fy_f * cos(delta)) / m - u * r
		var dr := (WB_A * fy_f * cos(delta) - WB_B * fy_r) / iz
		# keep it a fun car on a thumbstick: past ~45 deg the car resists spinning round
		# (not with the handbrake up), and yaw is lightly damped
		if absf(beta) > 0.55 + 0.4 * sw and hb < 0.3:
			dr += -signf(r) * (absf(beta) - 0.55 - 0.4 * sw) * 10.0 * absf(r)
		if sw > 0.0:   # steer the slide angle toward the stick (more yaw left = beta goes down)
			dr += sw * (stick_pull * (beta - beta_goal) * 2.0 + 1.6 * beta_rate)
		if hb < 0.3 and _kick_t <= 0.0 and sw < 0.1:   # yaw damping: the tail settles instead of wagging
			dr -= r * 0.5 * smoothstep(0.1, 0.35, absf(beta))
		if hb < 0.3 and sw < 0.1:   # no snap-back: as a slide unwinds near straight, ease it in instead of whipping past
			dr += 1.4 * beta_rate * (1.0 - smoothstep(0.25, 0.6, absf(beta))) * smoothstep(4.0, 9.0, spd)
		if hb > 0.0:   # handbrake turn: steer swings the tail, harder with speed
			dr += steer * hb * 2.6 * smoothstep(3.0, 13.0, spd)
		if flying:
			dr = -r * 0.5
			du = (-(0.4 + 0.0028 * u * u) * signf(u))
			dv = 0.0
		_ax = lerpf(_ax, du - v * r, 1.0 - exp(-8.0 * h))
		var sp0 := sqrt(u * u + v * v)
		u += du * h
		v += dv * h
		# a slide keeps its momentum: give back part of the speed the tyres scrubbed sideways
		if not flying and absf(beta) > 0.12 and sp0 > 3.0:
			var sp1 := sqrt(u * u + v * v)
			if sp1 < sp0 and sp1 > 0.1:
				var keep := (sp0 - sp1) * 0.85 * smoothstep(0.12, 0.35, absf(beta))
				u *= (sp1 + keep) / sp1
				v *= (sp1 + keep) / sp1
		r += dr * h
		# low speed: blend to plain geometry so the car turns on its wheels, never slides about
		var kin := clampf(1.0 - (sqrt(u * u + v * v) - 1.5) / 3.0, 0.0, 1.0)
		if kin > 0.0 and not flying:
			r = lerpf(r, u * tan(delta) / L, kin)
			v = lerpf(v, 0.0, kin)
		u = clampf(u, -reverse_max, max_speed + 2.0)
		rs_acc += absf(v - WB_B * r) + spin * 6.0 + (hb * absf(u) * 0.6)
		fs_acc += absf(v + WB_A * r - u * tan(delta)) * 0.5 + (front_brake / m) * 0.15
	if drifting and not flying:
		# arcade drift: speed carries, the line bends with the left stick, the body holds the angle
		var b_cur := atan2(v, maxf(u, 0.5))
		var want := 0.0
		if not _d_exit:
			var counter := absf(steer) if signf(steer) == -_d_dir else 0.0
			want = clampf(drift_base + drift_stick * absf(drift) + 0.1 * throttle - 0.3 * counter, 0.12, 0.85)
		var b_new := lerpf(b_cur, -_d_dir * want, 1.0 - exp(-drift_swing * dt))
		var w_path := _d_dir * 0.3 + steer * drift_turn
		if _d_exit:
			w_path = steer * drift_turn * 0.7
		r = w_path - (b_new - b_cur) / maxf(dt, 0.001)
		var sp := sp_pre + dt * (throttle * 3.6 - 1.4 - brake * 9.0 - hb * 3.0 - 0.0012 * sp_pre * sp_pre)
		sp = clampf(sp, 0.0, max_speed)
		u = sp * cos(b_new)
		v = sp * sin(b_new)
		rs_acc = steps * (absf(v) + 2.0)
		if _d_exit and absf(b_new) < 0.06:
			drifting = false
			_d_exit = false
	rear_slip = rs_acc / steps if not flying else 0.0
	front_slip = fs_acc / steps if not flying else 0.0
	wheelspin = clampf(rear_slip / 10.0, 0.0, 1.0)
	yaw_rate = r
	vel = fwd * u + left * v
	heading += yaw_rate * dt
	position += Vector3(vel.x, 0.0, vel.y) * dt
	if absf(position.x) > 600.0 or position.z < -1080.0 or position.z > 420.0:
		place(reset_hook.call() if reset_hook.is_valid() else _spawn)
		return
	# --- what the rest of the game reads
	throttle_in = throttle
	speed = u
	slip = -v
	slide_angle = atan2(-v, maxf(absf(u), 2.0))
	drift_amount = lerpf(drift_amount, clampf((absf(slide_angle) - 0.08) / 0.4, 0.0, 1.0), 1.0 - exp(-6.0 * dt))
	load_shift = lerpf(load_shift, clampf(-_ax / 9.0, -1.0, 1.0), 1.0 - exp(-7.0 * dt))
	steer_gain = maxf(absf(u), 1.0) * tan(lerpf(max_lock, 0.1, clampf(spd / 26.0, 0.0, 1.0))) / (WB_A + WB_B)
	align_yaw = 0.0
	_vertical(dt, absf(u))
	if absf(u) > 10.0 and (absf(v) > 1.2 or drift_amount > 0.4):
		heat += dt * 0.3 * clampf(absf(v) / 4.0 + drift_amount, 0.5, 1.8)
	else:
		heat -= dt * 0.04
	heat = clampf(heat, 0.0, 1.0)
	if heat >= 1.0:
		heat = 0.35
		heat_maxed.emit()
	_animate(dt, delta / 0.42, u, -v)


func _drift_state(dt: float, spd: float, throttle: float, steer: float, drift: float, hb: float) -> void:
	if ai:
		drifting = false
		return
	if not drifting:
		var asks := absf(drift) > 0.25 or _kick_t > 0.0 or (hb > 0.5 and absf(steer) > 0.3)
		var dir := signf(steer) if absf(steer) > 0.12 else 0.0   # only the left stick picks the side
		if asks and dir != 0.0 and spd > 7.0:
			drifting = true
			_d_exit = false
			_d_dir = dir
		return
	if spd < 4.0:
		drifting = false
		_d_exit = false
		return
	# flick the left stick hard the other way to switch sides (a transition)
	if absf(steer) > 0.75 and signf(steer) == -_d_dir and absf(drift) < 0.25 and throttle < 0.5:
		_d_dir = -_d_dir
	# let go of everything and it straightens out
	var holding := absf(drift) > 0.15 or throttle > 0.3 or hb > 0.3 or (absf(steer) > 0.25 and signf(steer) == _d_dir)
	_d_exit = not holding


func rear_wheels() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for w in _wheels:
		if not _front.has(w):
			out.append(w)
	return out


func front_wheels() -> Array[Node3D]:
	return _front
