## GT-style showroom: the car on a checkered turntable under a spotlight.
## Right stick / J,L spins it. SELECT / TAB goes back to the road.
extends Node3D

const MONKEY := preload("res://assets/driver/civilian.glb")   # placeholder driver, rigged with idle (1.88 m)
const MONKEY_SCALE := 0.75                                     # matches the driver in the car

var _turntable: Node3D
var _spin := 0.0
var _hud: CanvasLayer


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.02, 0.025)
	env.fog_density = 0.09
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	var chk := Psx.checker_tex(Color(0.5, 0.5, 0.5), Color(0.34, 0.34, 0.34), 2)
	floor_mi.material_override = Psx.mat(Color.WHITE, chk, Vector2(33, 33), 0.4)
	add_child(floor_mi)

	_turntable = Node3D.new()
	add_child(_turntable)
	var model := (load(Cars.spec()["scene"]) as PackedScene).instantiate() as Node3D
	Psx.pixel_art = Cars.spec()["pixel"]
	_turntable.add_child(model)
	Psx.convert_tree(model)
	Psx.pixel_art = false
	var monkey := MONKEY.instantiate() as Node3D   # the driver, standing by his car
	monkey.position = Vector3(1.7, 0.0, 1.3)
	monkey.rotation.y = 0.54   # faces +Z like the car, angled toward the camera
	monkey.scale = Vector3.ONE * MONKEY_SCALE
	_turntable.add_child(monkey)
	Psx.convert_tree(monkey)
	var anim := monkey.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim and anim.get_animation_list().size() > 0:
		var idle := anim.get_animation_list()[0]
		anim.get_animation(idle).loop_mode = Animation.LOOP_LINEAR
		anim.play(idle)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, 35, 0)
	key.light_energy = 1.1
	add_child(key)
	var top := SpotLight3D.new()
	top.position = Vector3(0, 9, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.spot_range = 14.0
	top.spot_angle = 32.0
	top.light_energy = 6.0
	add_child(top)

	var cam := Camera3D.new()
	cam.position = Vector3(5.2, 1.9, -4.8)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(0, 0.6, 0), Vector3.UP)
	cam.make_current()

	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = layer
	var l := Label.new()
	l.position = Vector2(8, 6)
	l.text = "MIDNIGHT HATCHBACK\nRS / Z X: spin    SELECT / TAB: drive"
	l.add_theme_font_size_override("font_size", 10)
	layer.add_child(l)
	Psx.add_post(self)


func _process(dt: float) -> void:
	if Input.is_action_just_pressed("toggle_scene"):
		get_tree().change_scene_to_file("res://scenes/night_road.tscn")
		return
	_hud.scale = Vector2.ONE * InputSetup.ui_scale()
	var input := Input.get_axis("drift_left", "drift_right")
	_spin = lerpf(_spin, 0.35 + input * 2.5, 1.0 - exp(-4.0 * dt))
	_turntable.rotation.y += _spin * dt
