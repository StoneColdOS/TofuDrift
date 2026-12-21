## The map: a small mountain-village sandbox. The village (tofu shop, houses, a few late shops) sits
## at the bottom; a twisty mountain pass climbs to the summit on the west, a long river road comes back
## down on the east, and a dark gravel farm road runs off the back lane. Every road is a Road node
## (road.gd) that builds its own tarmac, rails, walls, lamps and chevrons; junction pads join them.
extends Node3D

const SKYLINE := preload("res://shaders/skyline.gdshader")
const NEON := [Color(1.0, 0.25, 0.62), Color(0.2, 0.95, 0.92), Color(1.0, 0.62, 0.18), Color(0.55, 1.0, 0.35)]
const TEX_GRASS := preload("res://assets/env/grass.png")
const TEX_GRAVEL := preload("res://assets/env/gravel.png")
const TEX_CONCRETE := preload("res://assets/env/concrete.png")
const TEX_BARK := preload("res://assets/env/bark.png")
const TEX_FOLIAGE := preload("res://assets/env/foliage.png")
const TOFU_SHOP := preload("res://assets/buildings/tofu_shop.glb")
const SHOP_DEPTH := 5.8
const ROAD_WIDEN := 1.15            # every road a touch wider than its spec (room to swing the car round)
const PAD_R := 8.0                  # junction pad radius

# junctions (x east, z south; the summit is north = -z)
const J := {
	"main_w": Vector3(-90, 0, 0), "main_e": Vector3(110, 0, 0),
	"x_w": Vector3(-30, 0, 0), "x_e": Vector3(45, 0, 0),
	"sw": Vector3(-30, 0, 70), "se": Vector3(45, 0, 78),
	"pass_top": Vector3(-60, 0, -750), "river_top": Vector3(90, 0, -770),
	# the old dead ends, now joined up: both town streets meet north of town, and the farm track
	# swings round to come back into the village from the west
	"nw": Vector3(-30, 0, -60), "ne": Vector3(45, 0, -45), "farm_end": Vector3(-260, 0, 228),
}

var roads := {}                     # name -> Road
var junctions: Array[Vector3] = []
var buildings: Array[Vector3] = []  # footprints to keep trees out of
var car: Car
var rng := RandomNumberGenerator.new()
var shop_xf := Transform3D.IDENTITY
var gramps_xf := Transform3D.IDENTITY
var _gramps: GrampsNPC
var shop_road := "main"
var shop_i := 0
# the big loop the demo autopilot drives: pass -> summit -> river (down) -> main street
var demo_pts: Array[Vector3] = []
var demo_tan: Array[Vector3] = []

var _clock_minutes := 4.0 * 60.0 + 12.0
var _hud_time: Label
var _hud_speed: Label
var _hud_hint: Label
var _hud_layer: CanvasLayer
var _flicker_mat: ShaderMaterial
var _flicker_halo: MeshInstance3D
var _flicker_t := 0.0
var _post: ShaderMaterial
var _codec: Codec
var _food: FoodBox
var _post_layer: CanvasLayer
var _env: Environment
var _debug: DebugOverlay
var _splat: FoodBurst
var _hazards: Hazards
var _delivery: Delivery
var weather: Weather
var _prev_vel := Vector2.ZERO
var _flash_t := 0.0
var _story_t := 0.0
var _said := {}
var _cam: ChaseCam
var _hint_timer := 9.0
var _lights: Array[Light3D] = []


func _ready() -> void:
	rng.seed = 4012
	_environment()
	_layout()
	_ground()
	_river()
	_pads()
	_tofu_shop()
	_shops()
	_skyline()
	_spawn_car()
	_hud()   # also places hazards and the delivery houses
	_trees()
	_post = Psx.add_post(self)
	_post_layer = get_child(get_child_count() - 1) as CanvasLayer


# ---------------------------------------------------------------- map layout

func _road(name: String, control: Array, spec: Dictionary) -> Road:
	var r := Road.new()
	r.road_name = name
	for k in spec:
		r.set(k, spec[k])
	r.width *= ROAD_WIDEN
	r.make(control)
	r.keep_clear = junctions
	roads[name] = r
	return r


func _layout() -> void:
	for k in J:
		junctions.append(J[k])
	var village := {"width": 8.0, "shoulder": 1.6, "lamp_side": 2.0, "lamp_every": 11, "chevrons": false}
	_road("main", [J.main_w, Vector3(-60, 0, 2), J.x_w, Vector3(5, 0, -3), J.x_e, Vector3(80, 0, 2), J.main_e], village)
	var street := {"width": 7.0, "shoulder": 1.4, "surface": "asphalt", "lamp_side": -1.0, "lamp_every": 12, "chevrons": false}
	_road("cross_w", [J.nw, Vector3(-32, 0, -25), J.x_w, Vector3(-28, 0, 35), J.sw], street)
	_road("cross_e", [J.ne, J.x_e, Vector3(47, 0, 40), J.se], street)
	_road("lane", [J.sw, Vector3(5, 0, 88), J.se], street)
	_road("pass", [J.main_w, Vector3(-150, 0, -40), Vector3(-180, 0, -110), Vector3(-130, 0, -170),
		Vector3(-170, 0, -240), Vector3(-240, 0, -300), Vector3(-200, 0, -380), Vector3(-130, 0, -420),
		Vector3(-170, 0, -500), Vector3(-230, 0, -560), Vector3(-190, 0, -640), Vector3(-120, 0, -700), J.pass_top],
		{"width": 9.0, "rail_side": 1.0, "lamp_side": -1.0, "lamp_every": 16,
		 "wall_ranges": [[60, 110, -1.0], [200, 262, -1.0], [330, 385, -1.0]]})
	_road("summit", [J.pass_top, Vector3(15, 0, -792), J.river_top],
		{"width": 9.0, "lamp_side": 2.0, "lamp_every": 10, "chevrons": false})
	# the river road: long sweepers, broken up by two tight sections (an S over the gully past the
	# first bend, then a chain of switchbacks on the climb to the summit)
	_road("river", [J.main_e, Vector3(170, 0, -30), Vector3(230, 0, -120), Vector3(265, 0, -250),
		Vector3(298, 0, -282), Vector3(262, 0, -318), Vector3(290, 0, -350),
		Vector3(275, 0, -380), Vector3(255, 0, -500),
		Vector3(226, 0, -538), Vector3(262, 0, -574), Vector3(214, 0, -606), Vector3(240, 0, -648),
		Vector3(184, 0, -680), Vector3(160, 0, -720), J.river_top],
		{"width": 9.0, "rail_side": 1.0, "lamp_side": -1.0, "lamp_every": 18})
	# the farm track wriggles between the fields
	_road("farm", [J.sw, Vector3(-55, 0, 140), Vector3(-92, 0, 150), Vector3(-86, 0, 185),
		Vector3(-120, 0, 210), Vector3(-150, 0, 248), Vector3(-190, 0, 240), Vector3(-218, 0, 212),
		J.farm_end],
		{"width": 6.5, "shoulder": 0.0, "surface": "gravel", "lamp_side": 0.0, "chevrons": false})
	# back street: from the top of cross_w round behind the town to the top of cross_e
	_road("back", [J.nw, Vector3(-24, 0, -84), Vector3(4, 0, -94), Vector3(34, 0, -78), J.ne], street)
	# west lane: the end of the farm track sweeps north through the fields back to the village
	_road("west", [J.farm_end, Vector3(-292, 0, 188), Vector3(-288, 0, 128), Vector3(-252, 0, 80),
		Vector3(-204, 0, 46), Vector3(-152, 0, 18), J.main_w],
		{"width": 6.5, "shoulder": 0.0, "surface": "gravel", "lamp_side": 0.0, "chevrons": false})
	_crests()
	Terrain.build_masks(roads.values(), roads.river, RIVER_NEAR + roads.river.width * 0.5, RIVER_FAR + roads.river.width * 0.5)
	for k in junctions.size():
		junctions[k] = Terrain.on(junctions[k])
	for r: Road in roads.values():
		r.lift()
	for r in roads.values():
		add_child(r)
		r.build()
		_lights.append_array(r.lights)
	# the demo loop
	var rev := func(a: Array) -> Array:
		var b := a.duplicate()
		b.reverse()
		return b
	demo_pts.append_array(roads.main.pts)                        # past the shop, east
	demo_pts.append_array(roads.river.pts.slice(1))              # up the river road
	demo_pts.append_array(rev.call(roads.summit.pts).slice(1))   # across the top
	demo_pts.append_array(rev.call(roads.pass.pts).slice(1, -1)) # down the pass, back to the village
	var n := demo_pts.size()
	for i in n:
		demo_tan.append((demo_pts[(i + 1) % n] - demo_pts[(i - 1 + n) % n]).normalized())


## Crests: smooth humps across a few straights. Hit one fast and the car hops; take it slow and
## it's just a bump. [road, fraction along it, height (m)]. Kept away from junctions and houses.
const CRESTS := [["farm", 0.35, 2.6], ["farm", 0.65, 2.8], ["farm", 0.93, 2.2],
	["river", 0.1, 2.2], ["river", 0.27, 2.6], ["river", 0.58, 2.4], ["river", 0.85, 2.0],
	["lane", 0.25, 1.6], ["summit", 0.7, 2.2], ["pass", 0.04, 1.8]]
const CREST_SIGMA := 5.5
const RIVER_NEAR := 9.0             # water band beside the river road, from its edge
const RIVER_FAR := 54.0


func _crests() -> void:
	Terrain.crests.clear()
	var avoid: Array[Vector3] = junctions.duplicate()
	for h in Delivery.HOUSES:
		avoid.append(h[1])
	avoid.append(Vector3(-55, 0, 0))   # tofu shop
	for sp in SHOPS:
		avoid.append(sp[1])
	for c in CRESTS:
		var r: Road = roads[c[0]]
		var i := int(r.samples * float(c[1]))
		var p := r.pts[i]
		var ok := true
		for a in avoid:
			if Vector2(p.x - a.x, p.z - a.z).length() < 30.0:
				ok = false
		if ok:
			Terrain.crests.append([Vector2(p.x, p.z), float(c[2]), CREST_SIGMA])


## Closest road point to p: {road, i, cross (+ = right of centre), dist, pad (on a junction)}.
func nearest(p: Vector3) -> Dictionary:
	var best_r: Road = null
	var best_i := 0
	var bd := INF
	for r: Road in roads.values():
		for i in range(0, r.samples, 3):
			var d := _flat_d2(p, r.pts[i])
			if d < bd:
				bd = d
				best_r = r
				best_i = i
	for i in range(maxi(best_i - 3, 0), mini(best_i + 4, best_r.samples)):
		var d := _flat_d2(p, best_r.pts[i])
		if d <= bd:
			bd = d
			best_i = i
	var pad := false
	for j in junctions:
		if Vector2(p.x - j.x, p.z - j.z).length() < PAD_R:
			pad = true
	var off := p - best_r.pts[best_i]
	off.y = 0.0
	return {"road": best_r, "i": best_i, "cross": off.dot(best_r.right(best_i)),
		"dist": sqrt(bd), "pad": pad}


static func _flat_d2(a: Vector3, b: Vector3) -> float:
	return (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)


func on_pavement(p: Vector3) -> bool:
	var n := nearest(p)
	return n.pad or absf(n.cross) < n.road.width * 0.5 + 0.3


## Sample on a road closest to a point (for authoring by position).
func idx_near(road_name: String, p: Vector3) -> int:
	var r: Road = roads[road_name]
	var best := 0
	var bd := INF
	for i in r.samples:
		var d := _flat_d2(p, r.pts[i])
		if d < bd:
			bd = d
			best = i
	return best


## Transform for a building beside a road: side +1/-1, `apron` between the road edge and its front,
## `front` = distance from the building's origin to its front wall. Its local +Z faces the road.
func place_xf(road_name: String, i: int, side: float, apron: float, front: float) -> Transform3D:
	var r: Road = roads[road_name]
	var d := r.right(i) * side
	var pos := r.pts[i] + d * (r.width * 0.5 + apron + front)
	# sit it on the lowest ground under its footprint: the uphill side digs in, nothing floats
	var low := INF
	for k in 9:
		var o := Vector3.ZERO if k == 0 else Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 4.2
		low = minf(low, Terrain.height(pos.x + o.x, pos.z + o.z))
	pos.y = minf(low, Terrain.smooth_h(r.pts[i].x, r.pts[i].z) + 0.05) - 0.08
	buildings.append(pos)
	return Transform3D(Basis.looking_at(d, Vector3.UP), pos)


## Ground point on the apron in front of a building (delivery ring).
func zone_at(road_name: String, i: int, side: float) -> Vector3:
	var r: Road = roads[road_name]
	return Terrain.on(r.pts[i] + r.right(i) * side * (r.width * 0.5 + 0.6))


# ---------------------------------------------------------------- frame

var car_dirt := 0.0
var _wet := 0.0


## Mud builds up while you're off the tarmac at speed; rain slowly rinses it. The paint is wet
## while it rains and dries off a minute or so after.
func _weather_on_car(dt: float) -> void:
	if not on_pavement(car.position) and absf(car.speed) > 3.0:
		car_dirt = minf(car_dirt + dt * 0.035 * clampf(absf(car.speed) / 15.0, 0.3, 1.5), 1.0)
	var rain := weather.rain if weather else 0.0
	car_dirt = maxf(car_dirt - dt * 0.003 * rain, 0.0)
	_wet = move_toward(_wet, rain, dt * (0.2 if rain > _wet else 0.015))
	RenderingServer.global_shader_parameter_set("car_dirt", car_dirt)
	RenderingServer.global_shader_parameter_set("car_wet", _wet)


func _physics_process(dt: float) -> void:
	_weather_on_car(dt)
	_feed_food(dt)
	if not "--autopilot" in OS.get_cmdline_user_args():
		return
	_autopilot()


## The order in the passenger footwell feels what the car does.
func _feed_food(dt: float) -> void:
	if _debug.food == null:
		_wire_debug()
	if not _food.visible:
		return
	var a := (car.vel - _prev_vel) / dt
	_prev_vel = car.vel
	if a.length() > 80.0:   # teleport (reset / respawn), not a real hit
		a = Vector2.ZERO
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	var right := Vector2(cos(car.heading), -sin(car.heading))
	_food.feed(Vector2(a.dot(right), a.dot(fwd)), dt)
	# off the tarmac: gravel and grass rumble shakes it up
	if absf(car.speed) > 6.0 and not on_pavement(car.position):
		_food.bump(dt * 0.04)
		_cam.shake(0.08)


## Give the debug overlay handles to everything it can switch off (built by now).
func _wire_debug() -> void:
	_debug.env = _env
	_debug.food = _food
	_debug.post_layer = _post_layer
	for l in find_children("*", "OmniLight3D", true, false):
		if not car.is_ancestor_of(l):
			_debug.lights.append(l)


func _on_food_stage(stage: int) -> void:
	match stage:
		1:
			_say_once("food1", "monkey", "...Something just rolled over back there.")
		2:
			if _food.kind == "ramen":
				_say_once("food2r", "general", "Kid. Is that soup on my upholstery?")
			elif _food.kind == "drinks":
				_say_once("food2d", "general", "Kid. The floor is sticky. Why is the floor sticky?")
			elif _food.kind == "dessert":
				_say_once("food2c", "captain", "That cake is leaning. Cakes don't lean.")
			else:
				_say_once("food2b", "general", "Kid. That box is rattling. Ease up.")


## The order just got wrecked: food across the screen, a jolt, and somebody on the radio noticed.
func _on_food_burst(kind: String) -> void:
	_splat.launch(_food.burst_pieces(), _food.position + _food.size * 0.5, kind, 22)
	_cam.shake(0.7)
	if kind == "ramen":
		_codec.interrupt("general", "...Kid. Was that the RAMEN?")
	elif kind == "dessert":
		_codec.interrupt("general", "...Somebody's birthday is ruined. You know that, right?")
	elif kind == "drinks":
		_codec.interrupt("captain", "Tea everywhere. Very calming. For the seats.")
	else:
		_codec.interrupt("captain", "That's not dinner anymore. That's modern art.")


## Demo driver used for captures (`-- --autopilot`): laps the big loop (pass, summit, river road,
## main street) with the same inputs a player has, and pulls up on a delivery ring it passes.
func _autopilot() -> void:
	var n := demo_pts.size()
	var best := 0
	var bd := INF
	for i in range(0, n, 2):
		var d := _flat_d2(car.position, demo_pts[i])
		if d < bd:
			bd = d
			best = i
	var heading_at := func(i: int) -> float:
		var t := demo_tan[posmod(i, n)]
		return atan2(-t.x, -t.z)
	var rgt := Vector3(-demo_tan[best].z, 0, demo_tan[best].x)
	var path_h: float = heading_at.call(best + 3)
	var bend := wrapf(heading_at.call(best + 18) - heading_at.call(best + 2), -PI, PI)
	var cross := (car.position - demo_pts[best]).dot(rgt)   # rgt is level, so height doesn't count
	if absf(cross) > 12.0:   # demo only: put it back on the road if it ever leaves
		car.place(Transform3D(Basis.looking_at(demo_tan[best], Vector3.UP), demo_pts[best]))
		return
	var wild := "--wild" in OS.get_cmdline_user_args()
	var tgt_d := _delivery.target_distance() if _delivery else INF
	var tgt_cross := 0.0
	if _delivery and not wild and tgt_d < 40.0:
		tgt_cross = clampf((_delivery.target - demo_pts[best]).dot(rgt), -7.0, 7.0)
		cross -= tgt_cross * clampf(1.6 * (1.0 - tgt_d / 40.0), 0.0, 1.0)   # ease over to the ring
	if wild:   # demo only: weave across the road to hit things
		cross -= sin(Engine.get_physics_frames() / 60.0 * 1.1) * 5.4
	var travel := atan2(-car.vel.x, -car.vel.y) if car.vel.length() > 3.0 else car.heading
	var want_travel := path_h + atan(0.25 * cross)
	var drift_angle := clampf(bend * 0.8, -0.45, 0.45) if absf(bend) > 0.22 else 0.0
	var want_heading := want_travel + drift_angle + 1.5 * wrapf(want_travel - travel, -PI, PI)
	var yaw_cmd := 3.2 * wrapf(want_heading - car.heading, -PI, PI) - 0.25 * car.yaw_rate
	var sf := maxf(clampf(absf(car.speed) / 10.0, 0.0, 1.0), 0.25)
	var total := (yaw_cmd - car.align_yaw) / sf   # the car lines itself up a bit; ask for the rest
	var steer := clampf(total / car.steer_gain, -1.0, 1.0)
	var drift := clampf((total - steer * car.steer_gain) / car.drift_rate, -1.0, 1.0)
	if drift_angle != 0.0:
		drift = clampf(drift + signf(drift_angle) * 0.25, -1.0, 1.0)   # keep the tail loose (softer tyres slide plenty)
	var target_speed := lerpf(28.0, 14.0, clampf(absf(bend) / 0.8, 0.0, 1.0))
	var ahead := (_delivery.target - car.position).dot(Vector3(demo_tan[best].x, 0, demo_tan[best].z)) if _delivery else -1.0
	if _delivery and not wild and tgt_d < 70.0 and ahead > -2.0 and absf(tgt_cross) < 7.0:
		target_speed = minf(target_speed, maxf(tgt_d * 0.3, 1.2))
	car.ai_steer = steer
	car.ai_drift = drift
	car.ai_throttle = 1.0 if car.speed < target_speed else 0.0
	car.ai_brake = clampf((car.speed - target_speed - 3.0) / 6.0, 0.0, 1.0)
	if _delivery and not wild and tgt_d < 2.5:
		car.ai_throttle = 0.0   # demo: on the ring, stop and wait for the handoff
		car.ai_brake = 1.0
	car.ai = true


func _process(dt: float) -> void:
	if Input.is_action_just_pressed("toggle_scene"):
		get_tree().change_scene_to_file("res://scenes/showroom.tscn")
		return
	_flicker(dt)
	_update_grade(dt)
	_radio(dt)
	_clock_minutes += dt * 0.5   # one in-game minute every two seconds
	var hm := int(_clock_minutes)
	_hud_time.text = "%02d:%02d AM" % [hm / 60, hm % 60]
	_hud_speed.text = "%3d km/h" % int(absf(car.speed) * 3.6)
	_hint_timer -= dt
	_hud_hint.modulate.a = clampf(_hint_timer, 0.0, 1.0)
	_hud_layer.scale = Vector2.ONE * InputSetup.ui_scale()


# ---------------------------------------------------------------- world

func _environment() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.42)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.08, 0.16)
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.75     # handheld pass: tighter and gentler (was 1.1 / 1.15 / bloom 0.06)
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lvl in 7:
		env.set_glow_level(lvl, [0.0, 1.0, 0.6, 0.25, 0.0, 0.0, 0.0][lvl])   # small halos only, no wide haze
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	weather = Weather.new()
	weather.env = env
	add_child(weather)
	weather.build()
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-35, -40, 0)
	moon.light_color = Color(0.55, 0.62, 0.95)
	moon.light_energy = 0.18
	add_child(moon)


## The land: a height grid (Terrain.height) cut into tiles, so far tiles drop out on the handheld.
## It dips a little under the tarmac (roads are draped on top) and under the river.
const GROUND_STEP := 5.0
const GROUND_TILE := 24             # cells per tile side (120 m)


func _ground() -> void:
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/ground.gdshader")
	gm.set_shader_parameter("t_grass", preload("res://assets/env/ground_grass.png"))
	gm.set_shader_parameter("t_mud", preload("res://assets/env/ground_mud.png"))
	gm.set_shader_parameter("t_forest", preload("res://assets/env/ground_forest.png"))
	gm.set_shader_parameter("t_moss", preload("res://assets/env/ground_moss.png"))
	gm.set_shader_parameter("t_roadside", preload("res://assets/env/ground_roadside.png"))
	var patches := FastNoiseLite.new()
	patches.seed = 31
	patches.frequency = 1.0 / 45.0
	var woods := FastNoiseLite.new()
	woods.seed = 9
	woods.frequency = 1.0 / 120.0
	var nx := int(Terrain.MAP_SIZE.x / GROUND_STEP) + 1
	var nz := int(Terrain.MAP_SIZE.y / GROUND_STEP) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for gz in nz:
		for gx in nx:
			var x := Terrain.MAP_MIN.x + gx * GROUND_STEP
			var z := Terrain.MAP_MIN.y + gz * GROUND_STEP
			var h := Terrain.height(x, z)
			var e := Terrain.edge_dist(x, z)
			h -= 0.45 * (1.0 - clampf((e - 0.5) / 2.5, 0.0, 1.0))   # tuck under the tarmac
			if Terrain.in_water(x, z):
				h -= 1.0
			hs[gz * nx + gx] = h
	var ws := PackedColorArray()        # texture weights per vertex: mud, forest, moss, roadside
	ws.resize(nx * nz)
	var ns := PackedVector3Array()
	ns.resize(nx * nz)
	for gz in nz:
		for gx in nx:
			var l := hs[gz * nx + maxi(gx - 1, 0)]
			var r := hs[gz * nx + mini(gx + 1, nx - 1)]
			var u := hs[maxi(gz - 1, 0) * nx + gx]
			var d := hs[mini(gz + 1, nz - 1) * nx + gx]
			var n := Vector3(l - r, 2.0 * GROUND_STEP, u - d).normalized()
			ns[gz * nx + gx] = n
			var x := Terrain.MAP_MIN.x + gx * GROUND_STEP
			var z := Terrain.MAP_MIN.y + gz * GROUND_STEP
			var e := Terrain.edge_dist(x, z)
			var steep := 1.0 - n.y                                   # 0 flat .. ~0.3 a real bank
			var country := Terrain.country(x, z)
			var roadside := 1.0 - clampf((e - 0.5) / 4.5, 0.0, 1.0)
			var mud := clampf((steep - 0.06) / 0.12, 0.0, 1.0) * 0.85
			var forest := clampf(woods.get_noise_2d(x, z) * 2.2 + 0.4, 0.0, 1.0) * clampf((e - 8.0) / 18.0, 0.0, 1.0) * lerpf(0.3, 1.0, country)
			var moss := clampf((patches.get_noise_2d(x, z) - 0.15) * 3.0, 0.0, 1.0) * (1.0 - roadside) * 0.9
			if Terrain.in_water(x, z):
				mud = 1.0
			ws[gz * nx + gx] = Color(mud, forest, moss, roadside)
	for tz in range(0, nz - 1, GROUND_TILE):
		for tx in range(0, nx - 1, GROUND_TILE):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for gz in range(tz, mini(tz + GROUND_TILE, nz - 1)):
				for gx in range(tx, mini(tx + GROUND_TILE, nx - 1)):
					var quad := [Vector2i(gx, gz), Vector2i(gx + 1, gz), Vector2i(gx, gz + 1),
						Vector2i(gx + 1, gz), Vector2i(gx + 1, gz + 1), Vector2i(gx, gz + 1)]   # clockwise from above
					for c: Vector2i in quad:
						var x := Terrain.MAP_MIN.x + c.x * GROUND_STEP
						var z := Terrain.MAP_MIN.y + c.y * GROUND_STEP
						st.set_normal(ns[c.y * nx + c.x])
						st.set_color(ws[c.y * nx + c.x])
						st.set_uv(Vector2(x, z) / 4.0)
						st.add_vertex(Vector3(x, hs[c.y * nx + c.x], z))
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = gm
			mi.visibility_range_end = 340.0
			add_child(mi)


## Dark water beside the river road (the rail side), just far enough out to read as a river at night.
func _river() -> void:
	var r: Road = roads.river
	var m := Psx.mat(Color(0.04, 0.07, 0.13), null, Vector2.ONE, 0.04)
	for s in range(0, r.samples - 1, Road.SEGMENT):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in range(s, mini(s + Road.SEGMENT, r.samples - 1)):
			var b := a + 1
			var near := r.width * 0.5 + RIVER_NEAR + 1.0
			var far := r.width * 0.5 + RIVER_FAR - 1.0
			# the river runs down the valley beside the road: its surface follows the land, a bit below
			var ia := Terrain.on(r.pts[a] + r.right(a) * near, -0.45)
			var ib := Terrain.on(r.pts[b] + r.right(b) * near, -0.45)
			var oa := Terrain.on(r.pts[a] + r.right(a) * far, -0.45)
			var ob := Terrain.on(r.pts[b] + r.right(b) * far, -0.45)
			for v in [ia, oa, ib, ib, oa, ob]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.visibility_range_end = Road.VIS_RANGE
		add_child(mi)


## Plain asphalt discs where roads meet, laid over the joins so no lines cross the junction.
func _pads() -> void:
	var m := Road.mat("asphalt")
	for j in junctions:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ring := func(rad: float, a: float) -> Vector3:
			return Terrain.on(j + Vector3(cos(a), 0, sin(a)) * rad, 0.075)
		for k in 20:
			var a0 := k * TAU / 20.0
			var a1 := (k + 1) * TAU / 20.0
			var c := Terrain.on(j, 0.075)
			var tri := [c, ring.call(PAD_R * 0.5, a1), ring.call(PAD_R * 0.5, a0),
				ring.call(PAD_R * 0.5, a0), ring.call(PAD_R * 0.5, a1), ring.call(PAD_R, a0),
				ring.call(PAD_R, a0), ring.call(PAD_R * 0.5, a1), ring.call(PAD_R, a1)]
			for v: Vector3 in tri:
				st.set_normal(Terrain.smooth_normal(v.x, v.z))
				st.set_uv(Vector2(v.x, v.z) / 8.0)
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


## The late-night shops (placeholders until real models): neon sign, lit window, a vending machine.
## [road, near point, side]
## Three towns: Akiyama (the village, home of the tofu shop), Hoshizora (the onsen town strung
## along the summit road) and Kawabe (the riverside town on the river road's long straight).
## Shops: [road, near point, side, name, role (food / grocery / post), town]
const SHOPS := [
	["main", Vector3(-8, 0, 0), -1.0, "KUMO MART", "grocery", "Akiyama"],
	["main", Vector3(72, 0, 0), -1.0, "HANA MARKET", "grocery", "Akiyama"],
	["cross_e", Vector3(45, 0, -28), 1.0, "YAMADA PHARMACY", "grocery", "Akiyama"],
	["river", Vector3(205, 0, -85), -1.0, "RIVERSIDE LIQUOR", "grocery", "Akiyama"],
	["cross_w", Vector3(-30, 0, -14), -1.0, "AKIYAMA POST", "post", "Akiyama"],
	["summit", Vector3(-22, 0, -786), -1.0, "HOSHIZORA RAMEN", "food", "Hoshizora"],
	["summit", Vector3(52, 0, -789), -1.0, "ONSEN MART", "grocery", "Hoshizora"],
	["summit", Vector3(-46, 0, -766), 1.0, "SUMMIT POST", "post", "Hoshizora"],
	["river", Vector3(268, 0, -408), -1.0, "KAWABE TAKOYAKI", "food", "Kawabe"],
	["river", Vector3(263, 0, -443), -1.0, "KAWABE MARKET", "grocery", "Kawabe"],
	["river", Vector3(258, 0, -478), -1.0, "KAWABE POST", "post", "Kawabe"],
]
## Everywhere you can pick something up: {name, role, town, zone}. The tofu shop is added first.
var shop_spots: Array = []


func _shops() -> void:
	var wall := Psx.noise_tex(32, Color(0.17, 0.18, 0.24), 0.03, 3)
	for k in SHOPS.size():
		var spec: Array = SHOPS[k]
		var i := idx_near(spec[0], spec[1])
		var col: Color = NEON[k % NEON.size()]
		# these boxes face the road with local -Z, so flip the placement basis
		var xf := place_xf(spec[0], i, spec[2], 2.5, 3.0)
		var g := Node3D.new()
		g.transform = Transform3D(xf.basis.rotated(Vector3.UP, PI), xf.origin)
		g.add_child(_box(Vector3(9, 4.6, 6), Vector3(0, 2.3, 0), Psx.mat(Color.WHITE, wall, Vector2(3, 2))))
		g.add_child(_box(Vector3(9.4, 0.3, 6.4), Vector3(0, 4.7, 0), Psx.mat(Color(0.1, 0.11, 0.15))))
		var sign_m := Psx.glow(col, 9.0)
		g.add_child(_box(Vector3(4.4, 1.1, 0.12), Vector3(0, 3.6, -3.06), sign_m))
		g.add_child(_box(Vector3(4.0, 0.75, 0.14), Vector3(0, 3.6, -3.08), Psx.mat(Color(0.06, 0.03, 0.07))))
		for x in [-1.3, -0.45, 0.4, 1.25]:
			g.add_child(_box(Vector3(0.5, 0.42, 0.16), Vector3(x, 3.6, -3.1), sign_m))
		var title := Label3D.new()                 # the shop's name in lights over the door
		title.text = spec[3]
		title.font_size = 64
		title.pixel_size = 0.0105
		title.modulate = col.lightened(0.3)
		title.outline_size = 8
		title.outline_modulate = Color(0.05, 0.03, 0.06)
		title.position = Vector3(0, 4.95, -3.25)
		title.rotation.y = PI
		title.shaded = false
		g.add_child(title)
		shop_spots.append({"name": String(spec[3]).capitalize(), "role": spec[4], "town": spec[5], "zone": zone_at(spec[0], i, spec[2])})
		var sh := Psx.halo(col, 4.5, 0.6)
		sh.position = Vector3(0, 3.6, -3.5)
		g.add_child(sh)
		if k == 1:
			_flicker_mat = sign_m
			_flicker_halo = sh
		g.add_child(_box(Vector3(3.0, 1.8, 0.08), Vector3(-2.2, 1.3, -3.04), Psx.glow(Color(0.35, 0.25, 0.1), 0.6)))
		g.add_child(_box(Vector3(0.8, 1.7, 0.7), Vector3(3.2, 0.85, -3.45), Psx.glow(Color(0.85, 0.92, 1.0), 1.4)))
		var vh := Psx.halo(Color(0.75, 0.85, 1.0), 1.2, 0.35)
		vh.position = Vector3(3.2, 0.95, -3.95)
		g.add_child(vh)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.0, -5.5)
		light.omni_range = 16.0
		light.light_energy = 6.0
		light.omni_attenuation = 0.8
		light.light_color = col
		light.distance_fade_enabled = true
		light.distance_fade_begin = 100.0
		light.distance_fade_length = 30.0
		g.add_child(light)
		add_child(g)
		_shop_boxes.append(xf)


var _shop_boxes: Array[Transform3D] = []


## The tofu shop: home base on the main street. Built as one merged mesh (tools/export_shop.py).
func _tofu_shop() -> void:
	shop_i = idx_near(shop_road, Vector3(-55, 0, 0))
	shop_xf = place_xf(shop_road, shop_i, -1.0, 2.4, SHOP_DEPTH * 0.5)
	shop_spots.push_front({"name": "Tofu Shop", "role": "food", "town": "Akiyama", "zone": zone_at(shop_road, shop_i, -1.0)})
	var shop: Node3D = TOFU_SHOP.instantiate()
	shop.transform = shop_xf
	add_child(shop)
	Psx.convert_tree(shop)
	# Gramps keeps an eye on the place from beside the door
	gramps_xf = Transform3D(shop_xf.basis, shop_xf * Vector3(3.1, 0.0, SHOP_DEPTH * 0.5 + 1.1))
	gramps_xf.origin.y = Terrain.height(gramps_xf.origin.x, gramps_xf.origin.z)
	_gramps = GrampsNPC.new()
	_gramps.transform = gramps_xf
	add_child(_gramps)
	for m in shop.find_children("light_*", "", true, false):
		var n := String(m.name)
		var l := OmniLight3D.new()
		if n.begins_with("light_lantern"):
			l.light_color = Color(1.0, 0.72, 0.4)
			l.light_energy = 3.5
			l.omni_range = 7.0
			m.add_child(Psx.halo(Color(1.0, 0.7, 0.35), 0.8, 0.8))
		elif n.begins_with("light_vending"):
			l.light_color = Color(0.8, 0.9, 1.0)
			l.light_energy = 1.3
			l.omni_range = 4.0
			l.position = Vector3(0, 0, 1.0)   # just in front of the machine
		else:   # the sign
			l.light_color = Color(1.0, 0.93, 0.8)
			l.light_energy = 1.6
			l.omni_range = 5.0
			l.position = Vector3(0, -0.6, 1.2)
		l.omni_attenuation = 0.8
		m.add_child(l)


# ---------------------------------------------------------------- grade, radio

## The warm colour shift while drifting hard stays as pure feel.
func _update_grade(dt: float) -> void:
	_post.set_shader_parameter("heat", car.heat)
	var flash := 0.0
	if _flash_t > 0.0:
		_flash_t -= dt
		flash = clampf(minf(_flash_t, 0.75 - _flash_t) * 14.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("grid_flash", flash)


func _radio(dt: float) -> void:
	_story_t += dt
	if _story_t > 2.5:
		_say_once("intro", "general", "Roads are slick tonight, kid. Don't be a hero.")
		_say_once("intro_reply", "monkey", "...Yeah, yeah. Heard you the first time.")
	if car.heat > 0.5:
		_say_once("tires", "general", "Easy on the tires! Those aren't free.")
		_say_once("tires_reply", "monkey", "Put it on my tab.")
	if _flat(car.position, Vector3(-170, 0, -240)) < 45.0:
		_say_once("ridge", "general", "Kid. Stay off the ridge road tonight.")
	if _flat(car.position, Vector3(-190, 0, -640)) < 45.0:
		_say_once("ridge2", "captain", "You didn't hear that from me.")
	if _flat(car.position, Vector3(265, 0, -250)) < 45.0:
		_say_once("river", "captain", "River road's the long way. Your call, kid.")


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _say_once(key: String, who: String, line: String) -> void:
	if _said.has(key):
		return
	_said[key] = true
	_codec.say(who, line)


## One neon sign stutters like a dying tube. Creepy-cozy.
func _flicker(dt: float) -> void:
	_flicker_t -= dt
	if _flicker_t > 0.0 or _flicker_mat == null:
		return
	var on := rng.randf() > 0.25
	_flicker_t = rng.randf_range(0.03, 0.12) if not on else rng.randf_range(0.2, 2.5)
	_flicker_mat.set_shader_parameter("emission_energy", 9.0 if on else 0.6)
	_flicker_halo.visible = on


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	return mi


## Cedar forest over the whole map, kept off the roads, buildings and river. Planted in tiles so
## far tiles drop out (visibility range): matters on the handheld.
func _trees() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.5
	cone.height = 5.0
	cone.radial_segments = 5
	cone.rings = 1
	cone.material = Psx.mat(Color(0.55, 0.65, 0.6), TEX_FOLIAGE, Vector2(3, 2), 1.0)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.26
	trunk.height = 1.4
	trunk.radial_segments = 5
	trunk.rings = 1
	trunk.material = Psx.mat(Color(0.7, 0.7, 0.7), TEX_BARK, Vector2(2, 1), 1.0)
	# coarse grid of road points for fast "too close to a road" checks
	var cell := 24.0
	var grid := {}
	for r: Road in roads.values():
		for i in range(0, r.samples, 2):
			var key := Vector2i(floori(r.pts[i].x / cell), floori(r.pts[i].z / cell))
			if not grid.has(key):
				grid[key] = []
			grid[key].append([r.pts[i], r.width * 0.5 + r.shoulder + 6.0])
	var river: Road = roads.river
	var tiles := {}
	var tile := 120.0
	var placed := 0
	var tries := 0
	while placed < 1500 and tries < 9000:
		tries += 1
		var p := Vector3(rng.randf_range(-480, 480), 0, rng.randf_range(-960, 300))
		var key := Vector2i(floori(p.x / cell), floori(p.z / cell))
		var bad := false
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for e in grid.get(key + Vector2i(dx, dz), []):
					if Vector2(p.x - e[0].x, p.z - e[0].z).length() < e[1]:
						bad = true
		if bad:
			continue
		for b in buildings:
			if Vector2(p.x - b.x, p.z - b.z).length() < 11.0:
				bad = true
		if bad:
			continue
		if Terrain.in_water(p.x, p.z) or Terrain.in_water(p.x + 3.0, p.z) or Terrain.in_water(p.x - 3.0, p.z):
			continue   # that's the river
		p.y = Terrain.height(p.x, p.z) - 0.2
		var sc := rng.randf_range(0.7, 1.8)
		var xf := Transform3D(Basis().scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.4), sc)), p + Vector3.UP * 3.4 * sc)
		var tk := Vector2i(floori(p.x / tile), floori(p.z / tile))
		if not tiles.has(tk):
			tiles[tk] = []
		tiles[tk].append(xf)
		placed += 1
	for tk in tiles:
		var xfs: Array = tiles[tk]
		for pair in [[cone, Transform3D.IDENTITY], [trunk, Transform3D(Basis(), Vector3(0, -3.1, 0))]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pair[0]
			mm.instance_count = xfs.size()
			for k in xfs.size():
				mm.set_instance_transform(k, xfs[k] * pair[1])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.visibility_range_end = 300.0
			add_child(mmi)


func _nearest_on(r: Road, p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in range(0, r.samples, 4):
		var d := p.distance_squared_to(r.pts[i])
		if d < bd:
			bd = d
			best = i
	return best


func _skyline() -> void:
	var ring := CylinderMesh.new()
	ring.top_radius = 950.0
	ring.bottom_radius = 950.0
	ring.height = 700.0
	ring.radial_segments = 64
	ring.cap_top = false
	ring.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = SKYLINE
	var mi := MeshInstance3D.new()
	mi.mesh = ring
	mi.material_override = m
	mi.position = Vector3(0, 250.0, -330)
	add_child(mi)


func _spawn_car() -> void:
	car = Car.new()
	add_child(car)
	var r: Road = roads.main
	var i := idx_near("main", Vector3(-78, 0, 0))
	car.place(Transform3D(Basis.looking_at(r.tangents[i], Vector3.UP), r.pts[i]))
	car.reset_hook = _reset_spot
	car.landed.connect(_on_landed)
	car.car_changed.connect(func(n: String): _codec.interrupt("captain", "%s, huh? Don't scratch it." % n))
	var cam := ChaseCam.new()
	cam.far = 1000.0
	cam.target = car
	add_child(cam)
	cam.make_current()
	_cam = cam


## Coming down from a hop: the order bounces (a small hop is a giggle, a big one hurts).
func _on_landed(strength: float) -> void:
	_cam.shake(clampf(strength * 0.05, 0.08, 0.45))
	if _food.visible:
		_food.hit(clampf((strength - 1.5) / 7.0, 0.08, 0.8))


## Reset (Y / R): back onto the nearest road, pointing the way you were roughly going.
func _reset_spot() -> Transform3D:
	var n := nearest(car.position)
	var r: Road = n.road
	var t := r.tangents[n.i]
	var fwd := Vector3(-sin(car.heading), 0, -cos(car.heading))
	if t.dot(fwd) < 0.0:
		t = -t
	return Transform3D(Basis.looking_at(t, Vector3.UP), r.pts[n.i])


func _hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_hud_layer = layer
	_hud_time = _label(layer, Vector2(8, 6), 12, Color(0.86, 0.82, 0.7))
	_hud_speed = _label(layer, Vector2(8, 22), 10, Color(0.68, 0.72, 0.66))
	_hud_hint = _label(layer, Vector2(8, 236), 9, Color(0.72, 0.72, 0.68))
	_codec = Codec.new()
	layer.add_child(_codec)
	_codec.visible = false   # no character dialog box: the food sits on the left, the gear stick on the right
	_food = FoodBox.new()
	_food.position = Vector2(6, 92)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--food="):
			_food.kind = a.substr(7)
		if a == "--food-fast":
			_food.rate = 2.0      # demo only: touchier food so a short clip shows every stage
			_food.jerk_safe = 45.0
			_food.spill_tilt = 0.14
	layer.add_child(_food)
	_food.stage_changed.connect(_on_food_stage)
	_food.burst.connect(_on_food_burst)
	_splat = FoodBurst.new()
	layer.add_child(_splat)   # on top of the whole HUD
	var shifter := ShifterHud.new()
	shifter.car = car
	layer.add_child(shifter)
	_debug = DebugOverlay.new()
	layer.add_child(_debug)
	_hazards = Hazards.new()
	_hazards.world = self
	_hazards.car = car
	_hazards.food = _food
	_hazards.cam = _cam
	add_child(_hazards)
	_hazards.build()
	_hazards.add_box(shop_xf, Vector2(5.0, SHOP_DEPTH * 0.5))   # don't drive into the shop
	_hazards.add_box(gramps_xf, Vector2(0.5, 0.5))               # ...or Gramps
	_gramps.car = car
	for xf in _shop_boxes:
		_hazards.add_box(xf, Vector2(4.7, 3.2))
	_delivery = Delivery.new()
	_delivery.world = self
	_delivery.car = car
	_delivery.food = _food
	_delivery.codec = _codec
	_delivery.hazards = _hazards
	add_child(_delivery)
	_delivery.build(layer)
	# (the hand-painted corner map, GpsMap, is parked for now: the route arrow does the job)
	var station := GasStation.new()
	station.world = self
	add_child(station)
	station.build()
	var poles := UtilityPoles.new()
	poles.world = self
	add_child(poles)
	poles.build()
	var dress := StreetDress.new()
	dress.world = self
	add_child(dress)
	dress.build()
	var marks := Landmarks.new()
	marks.world = self
	marks.codec = _codec
	marks.car = car
	add_child(marks)
	marks.build()
	var grass := GrassField.new()
	grass.world = self
	add_child(grass)
	grass.build()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--food="):   # demo captures: start already carrying this order
			_delivery.start_carrying(a.substr(7))
	_hud_hint.text = "LS steer (turn, then stamp RT to drift)  RT gas  LT brake  A handbrake  D-pad◀ job board  RS gear stick (click = N)  Y reset  X car  B camera  hold RB radio  L3 perf\nkeys: arrows/WASD (turn, then stamp W to drift)  SPACE handbrake  P job board  Q/E gears  G auto/manual  Z/X extra angle  R reset  C car  V camera  TAB showroom  hold SHIFT radio  F3 perf"


func _label(parent: Node, pos: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	parent.add_child(l)
	return l
