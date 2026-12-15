## Arcade car with Inertial Drift-style twin-stick handling.
## Left stick steers (gently). Right stick swings the tail: the car yaws and loses grip,
## so momentum carries it sideways until you let go.
class_name Car
extends Node3D

const MODEL := preload("res://assets/car/midnight_hatchback_refined.glb")
const GHOST := preload("res://assets/car/midnight_hatchback.glb")   # light faceted copy for afterimages
const GHOSTS := 6
const WHEEL_RADIUS := 0.31

@export var accel := 11.0
@export var max_speed := 42.0          # m/s (~150 km/h)
@export var brake_force := 22.0
@export var reverse_max := 8.0
@export var steer_rate := 1.0          # rad/s from the left stick
@export var drift_rate := 1.9          # rad/s from the right stick
@export var grip := 28.0               # how fast sideways slip dies (m/s^2)
@export var drift_grip := 3.5          # grip while the drift stick is held

var vel := Vector2.ZERO                # world velocity on the XZ plane
var heading := 0.0
var yaw_rate := 0.0
var speed := 0.0                       # forward speed, m/s
var slip := 0.0                        # sideways speed, m/s
var drift_amount := 0.0
var heat := 0.0                        # 0..1, builds while sliding fast, fades when you grip up

signal heat_maxed

var ai := false                        # demo autopilot drives instead of the player
var ai_throttle := 0.0
var ai_brake := 0.0
var ai_steer := 0.0
var ai_drift := 0.0

var _spawn := Transform3D.IDENTITY
var _visual: Node3D
var _wheels: Array[Node3D] = []
var _front: Array[Node3D] = []
var _ghosts: Array[Node3D] = []
var _ghost_mats: Array[StandardMaterial3D] = []
var _ghost_life: Array[float] = []
var _ghost_next := 0
var _ghost_timer := 0.0


func _ready() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var model := MODEL.instantiate() as Node3D
	model.rotation.y = PI  # model faces +Z; game forward is -Z
	_visual.add_child(model)
	Psx.convert_tree(model, true, Color(0.3, 1.0, 0.45))
	for n in model.find_children("Wheel pivot*", "", true, false):
		_wheels.append(n)
		if n.position.z > 0.0:
			_front.append(n)
	for side in [-1.0, 1.0]:
		var head := SpotLight3D.new()
		head.position = Vector3(side * 0.55, 0.62, -1.95)
		head.rotation.x = -0.16
		head.spot_range = 40.0
		head.spot_angle = 34.0
		head.light_energy = 9.0
		head.light_color = Color(1.0, 0.93, 0.78)
		_visual.add_child(head)
	for side in [-1.0, 1.0]:
		var th := Psx.halo(Color(1.0, 0.12, 0.1), 0.9, 1.0)
		th.position = Vector3(side * 0.6, 0.66, 2.0)
		_visual.add_child(th)
	for k in GHOSTS:   # afterimages: additive ghost copies left behind while drifting
		var g := GHOST.instantiate() as Node3D
		g.top_level = true
		g.visible = false
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.no_depth_test = false
		gm.albedo_color = Color(0.35, 0.5, 1.0, 0.0)
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = gm
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		_ghosts.append(g)
		_ghost_mats.append(gm)
		_ghost_life.append(0.0)
	var tail := OmniLight3D.new()
	tail.position = Vector3(0, 0.6, 2.1)
	tail.omni_range = 3.5
	tail.light_energy = 0.5
	tail.light_color = Color(1.0, 0.15, 0.12)
	_visual.add_child(tail)


func place(xform: Transform3D) -> void:
	_spawn = xform
	position = xform.origin
	var fwd := -xform.basis.z
	heading = atan2(-fwd.x, -fwd.z)
	rotation = Vector3(0, heading, 0)
	vel = Vector2.ZERO
	yaw_rate = 0.0


func _physics_process(dt: float) -> void:
	if Input.is_action_just_pressed("reset"):
		place(_spawn)
	var throttle := Input.get_action_strength("throttle")
	var brake := Input.get_action_strength("brake")
	var steer := Input.get_axis("steer_right", "steer_left")   # + = left
	var drift := Input.get_axis("drift_right", "drift_left")
	if ai:
		throttle = ai_throttle
		brake = ai_brake
		steer = ai_steer
		drift = ai_drift

	var fwd := Vector2(-sin(heading), -cos(heading))
	var right := Vector2(cos(heading), -sin(heading))
	var f := vel.dot(fwd)
	var l := vel.dot(right)

	f += throttle * accel * (1.0 - clampf(f / max_speed, 0.0, 1.0) * 0.7) * dt
	if brake > 0.0:
		if f > 0.5:
			f = move_toward(f, 0.0, brake * brake_force * dt)
		else:
			f = move_toward(f, -reverse_max, brake * accel * 0.6 * dt)
	f = move_toward(f, 0.0, (0.6 + 0.012 * f * f) * dt)   # rolling + air drag
	f = clampf(f, -reverse_max, max_speed)

	drift_amount = lerpf(drift_amount, absf(drift), 1.0 - exp(-5.0 * dt))
	l = move_toward(l, 0.0, lerpf(grip, drift_grip, drift_amount) * dt)

	var speed_factor := clampf(absf(f) / 10.0, 0.0, 1.0) * (1.0 if f >= 0.0 else -1.0)
	var target_yaw := (steer * steer_rate + drift * drift_rate) * speed_factor
	yaw_rate = lerpf(yaw_rate, target_yaw, 1.0 - exp(-6.0 * dt))

	vel = fwd * f + right * l
	heading += yaw_rate * dt
	position += Vector3(vel.x, 0.0, vel.y) * dt
	if Vector2(position.x, position.z).length() > 330.0:
		place(_spawn)
	rotation.y = heading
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
	_animate(dt, steer, f, l)
	_afterimages(dt)


func _animate(dt: float, steer: float, f: float, l: float) -> void:
	var k := 1.0 - exp(-6.0 * dt)
	_visual.rotation.z = lerpf(_visual.rotation.z, clampf(l * 0.01 + yaw_rate * f * 0.003, -0.07, 0.07), k)
	_visual.rotation.x = lerpf(_visual.rotation.x, 0.0, k)
	for w in _wheels:
		w.rotation.x += f * dt / WHEEL_RADIUS
	for w in _front:
		w.rotation.y = lerpf(w.rotation.y, steer * 0.42, k)


func _afterimages(dt: float) -> void:
	_ghost_timer -= dt
	if (drift_amount > 0.35 or absf(slip) > 3.0) and absf(speed) > 12.0 and _ghost_timer <= 0.0:
		_ghost_timer = 0.07
		var g := _ghosts[_ghost_next]
		g.global_transform = _visual.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		_ghost_life[_ghost_next] = 1.0
		_ghost_next = (_ghost_next + 1) % GHOSTS
	for k in GHOSTS:
		_ghost_life[k] = maxf(_ghost_life[k] - dt * 3.2, 0.0)
		# skip the newest ghost (it sits on the car) so the trail starts behind you
		_ghosts[k].visible = _ghost_life[k] > 0.0 and _ghost_life[k] < 0.8
		_ghost_mats[k].albedo_color.a = _ghost_life[k] * 0.14
