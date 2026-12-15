## Autoload: builds the input map in code so keyboard and gamepad both work
## (Odin 2 Mini, Xbox-style pads, keyboard on PC).
extends Node

const DEADZONE := 0.15


func _ready() -> void:
	_keys("throttle", [KEY_W, KEY_UP])
	_axis("throttle", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("brake", [KEY_S, KEY_DOWN])
	_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("steer_left", [KEY_A])
	_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_keys("steer_right", [KEY_D])
	_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	# Inertial Drift style: the right stick swings the car's tail.
	_keys("drift_left", [KEY_J, KEY_LEFT])
	_axis("drift_left", JOY_AXIS_RIGHT_X, -1.0)
	_keys("drift_right", [KEY_L, KEY_RIGHT])
	_axis("drift_right", JOY_AXIS_RIGHT_X, 1.0)
	_keys("reset", [KEY_R])
	_button("reset", JOY_BUTTON_Y)
	_keys("toggle_scene", [KEY_TAB])
	_button("toggle_scene", JOY_BUTTON_BACK)


func _ensure(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, DEADZONE)


func _keys(action: StringName, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


func _axis(action: StringName, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)


func _button(action: StringName, button: JoyButton) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)
