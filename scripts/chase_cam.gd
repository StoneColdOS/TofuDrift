## Chase camera that follows the car's direction of travel, so drifts show the car sideways.
## B (V on keyboard) cycles: CHASE -> FAR -> BUMPER.
class_name ChaseCam
extends Camera3D

@export var distance := 4.6
@export var height := 3.3

var target: Car
var mode := 0
const MODES := [["CHASE", 5.0, 2.4], ["FAR", 7.2, 3.6], ["BUMPER", 0.0, 0.0]]
var _started := false
var _dir := Vector3.FORWARD
var _shake := 0.0
var _roll := 0.0


## Lift the camera until the line from it to the car clears the hillside, so on a road cut into
## a bank you look over the slope instead of through it.
func _clear_view(from: Vector3, cam: Vector3) -> Vector3:
	for k in range(1, 7):
		var t := k / 6.0
		var p := from.lerp(cam, t)
		var need := Terrain.height(p.x, p.z) + 0.9
		if p.y < need:
			cam.y += (need - p.y) / t
	return cam


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _physics_process(dt: float) -> void:
	if target == null:
		return
	if Input.is_action_just_pressed("cam_mode"):
		mode = (mode + 1) % MODES.size()
		_started = false
	var h := target.heading
	var car_fwd := Vector3(-sin(h), 0.0, -cos(h))
	var move := Vector3(target.vel.x, 0.0, target.vel.y)
	var want := car_fwd
	if move.length() > 3.0:
		# arcade chase: in grip it follows the nose; in a drift it swings round to follow where the
		# car is going, so you see the car hanging sideways across the screen
		var dk := clampf(target.drift_amount * 1.3, 0.0, 1.0)
		var w := lerpf(0.18, 0.75, dk)
		want = (car_fwd * (1.0 - w) + move.normalized() * w).normalized()
	# ease round to the new direction instead of snapping: drifts swing in smoothly
	if not _started:
		_dir = want
	_dir = _dir.slerp(want, 1.0 - exp(-6.0 * dt)).normalized()
	var dir := _dir
	if MODES[mode][0] == "BUMPER":
		# low on the nose, looking down the road: the car's own pitch and roll come through
		var xf := target.body().global_transform
		global_transform = xf * Transform3D(Basis(), Vector3(0, 0.58, target.front_z - 0.12))   # just ahead of the bumper
		fov = lerpf(fov, 74.0 + clampf(absf(target.speed) / target.max_speed, 0.0, 1.0) * 12.0, 1.0 - exp(-3.0 * dt))
		_started = true
		return
	distance = MODES[mode][1]
	height = MODES[mode][2]
	var desired := target.global_position - dir * distance + Vector3.UP * height
	desired = _clear_view(target.global_position + Vector3.UP * 1.0, desired)
	if "--cam=side" in OS.get_cmdline_user_args():   # capture-only: beauty shot through the driver's window
		var right := Vector3(cos(h), 0.0, -sin(h))
		global_position = target.global_position + right * 2.6 + car_fwd * 0.4 + Vector3.UP * 1.25
		look_at(target.global_position + Vector3.UP * 0.85 - right * 0.3, Vector3.UP)
		fov = 50.0
		return
	if not _started:
		global_position = desired
		_started = true
	global_position = global_position.lerp(desired, 1.0 - exp(-10.0 * dt))
	# the lerp can lag into a bank on a fast bend: never let the lens itself go into the ground
	global_position.y = maxf(global_position.y, Terrain.height(global_position.x, global_position.z) + 1.0)
	look_at(target.global_position + Vector3.UP * 0.7 + dir * 4.0, Vector3.UP)
	# lean the horizon a touch into the turn: sells speed and weight
	_roll = lerpf(_roll, clampf(target.yaw_rate * 0.045, -0.07, 0.07), 1.0 - exp(-4.0 * dt))
	rotate_object_local(Vector3.FORWARD, _roll)
	if _shake > 0.001:
		global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_shake = move_toward(_shake, 0.0, dt * 0.9)
	var speed01 := clampf(absf(target.speed) / target.max_speed, 0.0, 1.0)
	fov = lerpf(fov, 64.0 + speed01 * 18.0 + target.drift_amount * 4.0, 1.0 - exp(-3.0 * dt))
