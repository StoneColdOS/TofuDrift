## Gramps, standing outside the tofu shop (the user's Sushi Master model). He breathes, sways a
## little, and turns to watch you when you pull up.
class_name GrampsNPC
extends Node3D

const MODEL := preload("res://assets/driver/gramps.glb")

var car: Node3D
var _body: Node3D
var _t := 0.0
var _home_yaw := 0.0
var _yaw := 0.0


func _ready() -> void:
	_body = MODEL.instantiate()
	add_child(_body)
	Psx.convert_tree(_body)
	_home_yaw = rotation.y
	_t = randf() * 10.0
	var l := OmniLight3D.new()               # the shop's lantern light catches him
	l.light_color = Color(1.0, 0.78, 0.5)
	l.light_energy = 1.2
	l.omni_range = 3.5
	l.position = Vector3(0.4, 2.0, 1.0)
	add_child(l)


func _process(dt: float) -> void:
	_t += dt
	_body.position.y = sin(_t * 1.6) * 0.008                  # breathing
	_body.rotation.z = sin(_t * 0.7) * 0.015                  # an old man's sway
	var want := 0.0
	if car:
		var d := car.global_position - global_position
		if Vector2(d.x, d.z).length() < 30.0:
			var face := atan2(d.x, d.z) - _home_yaw            # glTF front is +Z
			want = clampf(wrapf(face, -PI, PI), -0.9, 0.9)
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-2.5 * dt))
	_body.rotation.y = _yaw
