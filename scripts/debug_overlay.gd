## Performance overlay for testing on the handheld.
## F3 or L3 (left stick click) shows/hides it. While it's open, flip the costly bits on and off
## to see what the frame rate is paying for:
##   D-pad Up / 1     food inset (its own 3D scene + physics + shadow)
##   D-pad Right / 2  glow (bloom)
##   D-pad Down / 3   street-lamp and shop lights
##   D-pad Left / 4   PS1 post filter (dither / colour)
##   RB / 5           retro look (640x360, PS1 wobble, no edge smoothing)
##   LB / 6           rain on / off
class_name DebugOverlay
extends Control

var env: Environment
var food: FoodBox
var post_layer: CanvasLayer
var lights: Array[Light3D] = []

var _label: Label
var _fps_hist: Array[float] = []
var _flags := {"food": true, "glow": true, "lights": true, "post": true}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.size = Vector2(150, 128)
	bg.position = Vector2(326, 4)
	add_child(bg)
	_label = Label.new()
	_label.position = Vector2(330, 6)
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	add_child(_label)


func _process(dt: float) -> void:
	if Input.is_action_just_pressed("toggle_debug"):
		visible = not visible
	if not visible:
		return
	if Input.is_action_just_pressed("dbg_food"):
		_toggle("food", not _flags["food"])
	if Input.is_action_just_pressed("dbg_glow"):
		_toggle("glow", not _flags["glow"])
	if Input.is_action_just_pressed("dbg_lights"):
		_toggle("lights", not _flags["lights"])
	if Input.is_action_just_pressed("dbg_post"):
		_toggle("post", not _flags["post"])
	if Input.is_action_just_pressed("dbg_retro"):
		InputSetup.set_retro(not InputSetup.retro)
	if Input.is_action_just_pressed("dbg_rain"):
		var w: Weather = get_tree().current_scene.get("weather")
		if w:
			w.set_rain(w.rain < 0.5)
	_fps_hist.append(dt)
	if _fps_hist.size() > 60:
		_fps_hist.pop_front()
	var worst := 0.0
	var sum := 0.0
	for f in _fps_hist:
		worst = maxf(worst, f)
		sum += f
	var avg := sum / _fps_hist.size()
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var vp := get_viewport().get_visible_rect().size
	_label.text = "FPS %d   (%.1f ms, worst %.1f)\ndraws %d   tris %dk   %s\n%s food inset   [Up/1]\n%s glow        [Right/2]\n%s lamp lights [Down/3]\n%s PS1 filter  [Left/4]\n%s retro look  [RB/5]\nrain  [LB/6]" % [
		roundi(1.0 / maxf(avg, 0.0001)), avg * 1000.0, worst * 1000.0,
		draws, int(prims / 1000.0), InputSetup.res_label(),
		_on("food"), _on("glow"), _on("lights"), _on("post"), "[x]" if InputSetup.retro else "[ ]"]


func _on(k: String) -> String:
	return "[x]" if _flags[k] else "[ ]"


func _toggle(k: String, on: bool) -> void:
	_flags[k] = on
	match k:
		"food":
			if food:
				food.visible = on
				food.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"glow":
			if env:
				env.glow_enabled = on
		"lights":
			for l in lights:
				if is_instance_valid(l):
					l.visible = on
		"post":
			if post_layer:
				post_layer.visible = on
