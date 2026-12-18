## Autoload: builds the input map in code so keyboard and gamepad both work
## (Odin 2 Mini, Xbox-style pads, keyboard on PC). Also owns the render-resolution toggle.
extends Node

## Internal render sizes (16:9). The picture is scaled up to the screen with hard pixels.
## Default is 1280x720 smooth. Retro mode drops to 640x360 with PS1 wobble and no edge smoothing.
const RESOLUTIONS: Array[Vector2i] = [Vector2i(480, 270), Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720)]
var res_index := 3
var retro := false

const DEADZONE := 0.15

signal resolution_changed


func _ready() -> void:
	_keys("throttle", [KEY_W, KEY_UP])
	_axis("throttle", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("brake", [KEY_S, KEY_DOWN])
	_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("steer_left", [KEY_A, KEY_LEFT])
	_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_keys("steer_right", [KEY_D, KEY_RIGHT])
	_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	# Inertial Drift style: the right stick swings the car's tail.
	_keys("drift_left", [KEY_Z, KEY_J])
	_axis("drift_left", JOY_AXIS_RIGHT_X, -1.0)
	_keys("drift_right", [KEY_X, KEY_L])
	_axis("drift_right", JOY_AXIS_RIGHT_X, 1.0)
	_keys("reset", [KEY_R])
	_button("reset", JOY_BUTTON_Y)
	_keys("toggle_scene", [KEY_TAB])
	_button("toggle_scene", JOY_BUTTON_BACK)
	_keys("toggle_debug", [KEY_F3])
	_button("toggle_debug", JOY_BUTTON_LEFT_STICK)
	_keys("dbg_food", [KEY_1])
	_button("dbg_food", JOY_BUTTON_DPAD_UP)
	_keys("dbg_glow", [KEY_2])
	_button("dbg_glow", JOY_BUTTON_DPAD_RIGHT)
	_keys("dbg_lights", [KEY_3])
	_button("dbg_lights", JOY_BUTTON_DPAD_DOWN)
	_keys("dbg_post", [KEY_4])
	_button("dbg_post", JOY_BUTTON_DPAD_LEFT)
	_keys("cycle_res", [KEY_F2])
	_button("cycle_res", JOY_BUTTON_RIGHT_STICK)
	_keys("dbg_retro", [KEY_5])
	_keys("dbg_rain", [KEY_6])
	_button("dbg_rain", JOY_BUTTON_LEFT_SHOULDER)
	_button("dbg_retro", JOY_BUTTON_RIGHT_SHOULDER)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--res="):
			res_index = clampi(int(a.substr(6)), 0, RESOLUTIONS.size() - 1)
		if a == "--retro":
			retro = true
			res_index = 1
	_apply_res()


func _process(_dt: float) -> void:
	if Input.is_action_just_pressed("cycle_res"):
		res_index = (res_index + 1) % RESOLUTIONS.size()
		_apply_res()


func _apply_res() -> void:
	get_tree().root.content_scale_size = RESOLUTIONS[res_index]
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED if retro else Viewport.MSAA_4X
	RenderingServer.global_shader_parameter_set("psx_retro", 1.0 if retro else 0.0)
	resolution_changed.emit()


## Flip between the smooth look and the crunchy PS1 look.
func set_retro(on: bool) -> void:
	retro = on
	res_index = 1 if on else 3
	_apply_res()


## Multiply HUD layouts (designed at 480x270) by this so text keeps its on-screen size.
func ui_scale() -> float:
	return float(RESOLUTIONS[res_index].y) / 270.0


func res_label() -> String:
	var r := RESOLUTIONS[res_index]
	return "%dx%d" % [r.x, r.y]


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
