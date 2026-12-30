## Autoload: builds the input map in code so keyboard and gamepad both work
## (Odin 2 Mini, Xbox-style pads, keyboard on PC). Also owns the render-resolution toggle.
extends Node

## Internal render sizes (16:9). The picture is scaled up to the screen with hard pixels.
## Default is 1280x720 smooth. Retro mode drops to 640x360 with PS1 wobble and no edge smoothing.
const RESOLUTIONS: Array[Vector2i] = [Vector2i(480, 270), Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720)]
var res_index := 2
var retro := false
## The overall look, cycled with RB (5) in the perf overlay:
##   0 SMOOTH  1280x720, edge smoothing, filtered textures
##   1 PS2     960x540, light edge smoothing, every texture crisp (hard texels), no wobble
##   2 PS1     640x360, no smoothing, wobbling vertices, hard texels
const LOOKS := ["SMOOTH", "PS2", "PS1"]
var look := 1                    # start in the PS2 look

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
	_keys("next_car", [KEY_C])
	_keys("cam_mode", [KEY_V])
	_button("cam_mode", JOY_BUTTON_B)
	_button("next_car", JOY_BUTTON_X)
	_button("reset", JOY_BUTTON_Y)
	_keys("toggle_scene", [KEY_TAB])
	_button("toggle_scene", JOY_BUTTON_BACK)
	# the job board lives on the D-pad: left opens it, up/down choose, right takes the job
	_keys("board", [KEY_P])
	_button("board", JOY_BUTTON_DPAD_LEFT)
	_keys("board_up", [KEY_BRACKETLEFT])
	_button("board_up", JOY_BUTTON_DPAD_UP)
	_keys("board_down", [KEY_BRACKETRIGHT])
	_button("board_down", JOY_BUTTON_DPAD_DOWN)
	_keys("board_take", [KEY_ENTER])
	_button("board_take", JOY_BUTTON_DPAD_RIGHT)
	_keys("handbrake", [KEY_SPACE])
	_button("handbrake", JOY_BUTTON_A)
	_keys("radio", [KEY_M])
	_button("radio", JOY_BUTTON_START)
	_keys("toggle_debug", [KEY_F3])
	_button("toggle_debug", JOY_BUTTON_LEFT_STICK)
	_keys("dbg_food", [KEY_1])
	_keys("dbg_glow", [KEY_2])
	_keys("dbg_lights", [KEY_3])
	_keys("dbg_post", [KEY_4])
	_keys("cycle_res", [KEY_F2])
	# the gear stick is the right stick; click it for neutral. Keyboard: Q / E shift down / up, G auto/manual
	_button("cycle_res", JOY_BUTTON_RIGHT_STICK)
	_keys("shift_neutral", [KEY_N])
	_keys("shift_up", [KEY_E])
	_keys("shift_down", [KEY_Q])
	_keys("toggle_manual", [KEY_G])
	_keys("toggle_physics", [KEY_F6])
	_keys("dbg_retro", [KEY_5])
	_keys("dbg_rain", [KEY_6])
	_keys("drift_style", [KEY_F7])
	_button("drift_style", JOY_BUTTON_LEFT_SHOULDER)   # LB cycles the driving style
	_button("radio_hold", JOY_BUTTON_RIGHT_SHOULDER)   # hold for the dash radio
	_keys("radio_hold", [KEY_SHIFT])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--res="):
			res_index = clampi(int(a.substr(6)), 0, RESOLUTIONS.size() - 1)
		if a == "--retro":
			look = 2
			res_index = 1
		if a.begins_with("--look="):
			look = int(a.substr(7))
			res_index = [3, 2, 1][look]
	_apply_res()


func _process(_dt: float) -> void:
	if Input.is_action_just_pressed("cycle_res"):
		res_index = (res_index + 1) % RESOLUTIONS.size()
		_apply_res()


func _apply_res() -> void:
	retro = look == 2
	if look == 1:
		res_index = mini(res_index, 2)
	get_tree().root.content_scale_size = RESOLUTIONS[res_index]
	get_tree().root.msaa_3d = [Viewport.MSAA_4X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED][look]
	RenderingServer.global_shader_parameter_set("psx_retro", 1.0 if look == 2 else 0.0)
	RenderingServer.global_shader_parameter_set("psx_crisp", 1.0 if look >= 1 else 0.0)
	resolution_changed.emit()


func set_retro(on: bool) -> void:
	set_look(2 if on else 0)


func cycle_look() -> void:
	set_look((look + 1) % LOOKS.size())


func set_look(l: int) -> void:
	look = l
	res_index = [3, 2, 1][look]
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
