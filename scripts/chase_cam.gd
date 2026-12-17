## Chase camera that follows the car's direction of travel, so drifts show the car sideways.
class_name ChaseCam
extends Camera3D

@export var distance := 4.6
@export var height := 3.3

var target: Car
var _started := false
var _shake := 0.0


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _physics_process(dt: float) -> void:
	if target == null:
		return
	var h := target.heading
	var car_fwd := Vector3(-sin(h), 0.0, -cos(h))
	var move := Vector3(target.vel.x, 0.0, target.vel.y)
	var dir := car_fwd
	if move.length() > 3.0:
		dir = (car_fwd * 0.35 + move.normalized() * 0.65).normalized()
	var desired := target.global_position - dir * distance + Vector3.UP * height
	desired.y = maxf(desired.y, Terrain.height(desired.x, desired.z) + 1.3)   # never inside a hill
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
	look_at(target.global_position + Vector3.UP * 0.6 + dir * 3.0, Vector3.UP)
	if _shake > 0.001:
		global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_shake = move_toward(_shake, 0.0, dt * 0.9)
	var speed01 := clampf(absf(target.speed) / target.max_speed, 0.0, 1.0)
	fov = lerpf(fov, 66.0 + speed01 * 14.0, 1.0 - exp(-3.0 * dt))
