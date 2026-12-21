## The order riding in the car, shown as a small 3D scene with no background (bento box or ramen).
## It runs its own physics: the car's g-forces tilt gravity so the food slides, snaps and hard
## bumps make it hop over dividers, the broth sloshes and spills over the rim. How far things end up
## from where they were packed (plus spilled broth) is the damage: PERFECT, FINE, MESSY, RUINED.
## Models come from assets/food/*.glb (tools/build_food.py). Units inside are centimetres.
class_name FoodBox
extends Control

const W := 196.0
const H := 146.0
const STAGES := ["PERFECT", "FINE", "MESSY", "RUINED"]
const STAGE_AT := [0.0, 0.2, 0.45, 0.75]
const STAGE_COL := [Color(0.5, 1.0, 0.6), Color(0.95, 0.9, 0.45), Color(1.0, 0.6, 0.25), Color(1.0, 0.3, 0.3)]
const SCENES := {"bento": preload("res://assets/food/bento.glb"), "ramen": preload("res://assets/food/ramen.glb"),
	"tofu": preload("res://assets/food/tofu.glb"), "takoyaki": preload("res://assets/food/takoyaki.glb"),
	"gyoza": preload("res://assets/food/gyoza.glb"), "drinks": preload("res://assets/food/drinks.glb"),
	"dessert": preload("res://assets/food/dessert.glb"), "onigiri": preload("res://assets/food/onigiri.glb"),
	"sushi": preload("res://assets/food/sushi.glb"), "karaage": preload("res://assets/food/karaage.glb"),
	"dango": preload("res://assets/food/dango.glb")}
## Per order: inset camera (position, look-at, fov), the container's half size (cm, x across and z
## along: anything past it has left the container), how far a piece may shift before it counts,
## and how touchy it is (multiplies the damage from things moving).
const KINDS := {
	"bento":    {"cam": Vector3(0, 40, 21), "look": Vector3(0, 0.5, 0.8), "fov": 30.0, "half": Vector2(10, 7), "slack": 2.0, "touchy": 1.0},
	"ramen":    {"cam": Vector3(0, 44, 21), "look": Vector3(0, 2.5, 0.8), "fov": 32.0, "half": Vector2(9.2, 9.2), "slack": 4.5, "touchy": 1.0},
	"tofu":     {"cam": Vector3(0, 38, 20), "look": Vector3(0, 0.8, 0.8), "fov": 30.0, "half": Vector2(9, 6), "slack": 1.8, "touchy": 1.0},
	"takoyaki": {"cam": Vector3(0, 36, 19), "look": Vector3(0, 0.6, 0.6), "fov": 30.0, "half": Vector2(8.5, 4.5), "slack": 2.6, "touchy": 0.8},
	"gyoza":    {"cam": Vector3(0, 38, 20), "look": Vector3(0, 0.6, 0.8), "fov": 30.0, "half": Vector2(9.5, 5.5), "slack": 2.0, "touchy": 1.0},
	"drinks":   {"cam": Vector3(0, 44, 27), "look": Vector3(0, 4.0, 0.5), "fov": 32.0, "half": Vector2(9, 4.75), "slack": 3.0, "touchy": 0.8},
	"dessert":  {"cam": Vector3(0, 42, 23), "look": Vector3(0, 2.0, 0.8), "fov": 31.0, "half": Vector2(8.5, 7.5), "slack": 1.0, "touchy": 1.6},
	"onigiri":  {"cam": Vector3(0, 38, 21), "look": Vector3(0, 1.0, 0.8), "fov": 30.0, "half": Vector2(9, 5), "slack": 2.2, "touchy": 0.9},
	"sushi":    {"cam": Vector3(0, 40, 21), "look": Vector3(0, 1.0, 0.8), "fov": 30.0, "half": Vector2(9.5, 5), "slack": 1.6, "touchy": 1.3},
	"karaage":  {"cam": Vector3(0, 38, 20), "look": Vector3(0, 1.0, 0.8), "fov": 30.0, "half": Vector2(8, 5.5), "slack": 2.4, "touchy": 0.8},
	"dango":    {"cam": Vector3(0, 36, 19), "look": Vector3(0, 0.8, 0.6), "fov": 30.0, "half": Vector2(8, 4.5), "slack": 2.0, "touchy": 1.0},
}
const TEA := Color(0.55, 0.62, 0.3)
## What flies out when the order gets knocked: a sauce (drips and puddles in its own colour)
## and crumbs. Ramen and the teas have their own liquids.
const SAUCE := {"bento": Color(0.22, 0.1, 0.05), "tofu": Color(0.25, 0.12, 0.05), "takoyaki": Color(0.32, 0.15, 0.06),
	"gyoza": Color(0.2, 0.09, 0.04), "dessert": Color(0.98, 0.95, 0.9), "onigiri": Color(0.55, 0.1, 0.14),
	"sushi": Color(0.18, 0.08, 0.04), "karaage": Color(0.95, 0.9, 0.7), "dango": Color(0.55, 0.32, 0.1)}
const CRUMB := {"bento": Color(0.96, 0.95, 0.9), "tofu": Color(0.95, 0.93, 0.85), "takoyaki": Color(0.5, 0.35, 0.15),
	"gyoza": Color(0.9, 0.82, 0.6), "dessert": Color(0.96, 0.86, 0.6), "onigiri": Color(0.97, 0.96, 0.92),
	"sushi": Color(0.97, 0.96, 0.92), "karaage": Color(0.72, 0.42, 0.15), "dango": Color(0.95, 0.75, 0.8)}

## Tuning. Car accelerations are m/s^2; the arcade car pulls far more g than a real one,
## so only part of it reaches the food.
const G := 980.0                # cm/s^2
const TILT := 0.2               # share of car acceleration felt by solid food
const BROTH_TILT := 0.18        # share felt by the broth surface
const JERK_SAFE := 200.0         # sudden snaps (m/s^3, smoothed) above this make food hop
const SPILL_SAFE := 0.28
const LEVEL_FULL := 5.6         # broth height in the bowl (cm)
const LEVEL_MIN := 3.6

signal stage_changed(stage: int)
## Fired once, the moment the order hits RUINED: the big blowup. The HUD throws food across the screen.
signal burst(kind: String)

var kind := "bento"
var rate := 1.0                 # multiplies hops and spills (demo captures use --food-fast)
var jerk_safe := JERK_SAFE
var spill_tilt := SPILL_SAFE    # radians of broth tilt before it slops over the rim
var damage := 0.0
var stage := 0

var _vp: SubViewport
var _view: TextureRect
var _cam: Camera3D
var _cam_home := Vector3.ZERO
var _root: Node3D
var _container: AnimatableBody3D
var _broth: AnimatableBody3D
var _items: Array[RigidBody3D] = []
var _home := {}                 # item -> packed position
var _grains := 0
var _puddles := 0
var _drops: Array[RigidBody3D] = []
var _pools: Array = []           # live puddles: [MeshInstance3D, radius, fade tween]
var _splash: Array = []          # little splash droplets: [MeshInstance3D, velocity, life]
const PUDDLE := preload("res://shaders/puddle.gdshader")
var _level := LEVEL_FULL
var _tilt := Vector2.ZERO       # broth surface tilt (rad), spring driven
var _tilt_v := Vector2.ZERO
var _acc := Vector2.ZERO
var _shake := 0.0
var _label: Label
var _rng := RandomNumberGenerator.new()
var _space: RID
var _burst_done := false
var _impact := 0.0              # damage from crashes, on top of what physically moved
var _noodle_meshes: Array = []
var _settle := 0.0              # seconds left before damage counts (food settling in its box)
var _crumbled := 0              # tofu blocks broken up
var _tipped := {}               # drinks: cup -> spilled already


func _ready() -> void:
	size = Vector2(W, H)
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # before size, or it grows to the texture
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture = _vp.get_texture()
	_view.size = Vector2(W, H)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_view)
	_label = Label.new()
	_label.position = Vector2(0, 0)   # top: the controls hint lives along the bottom of the screen
	_label.size = Vector2(W, 10)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)
	_stage_world()
	new_order(kind)


func _process(_dt: float) -> void:
	var px := Vector2i((Vector2(W, H) * InputSetup.ui_scale()).round())
	if _vp.size != px:
		_vp.size = px


## Lights, camera, an invisible floor (the footwell) and invisible walls to keep spills in frame.
func _stage_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.45, 0.6)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.72)
	key.light_energy = 1.5
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 120.0
	key.rotation = Vector3(deg_to_rad(-62), deg_to_rad(-25), 0)
	_vp.add_child(key)
	var fill := OmniLight3D.new()   # the dash glow
	fill.light_color = Color(0.45, 0.7, 1.0)
	fill.light_energy = 0.8
	fill.omni_range = 60.0
	fill.position = Vector3(0, 20, -25)
	_vp.add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	var floor_body := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	fs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(fs)
	_vp.add_child(floor_body)
	for side in [Vector3(15, 0, 0), Vector3(-15, 0, 0), Vector3(0, 0, 12), Vector3(0, 0, -12)]:
		var wall := StaticBody3D.new()
		var ws := CollisionShape3D.new()
		var plane := WorldBoundaryShape3D.new()
		plane.plane = Plane(-side.normalized(), -side.length())
		ws.shape = plane
		wall.add_child(ws)
		_vp.add_child(wall)
	_space = _vp.find_world_3d().space


## Nothing in the car (between orders): the corner is empty.
func clear() -> void:
	if _root:
		_root.queue_free()
		_root = null
	_items.clear()
	_drops.clear()
	_puffs.clear()
	_splash.clear()
	_broth = null
	_container = null
	damage = 0.0
	stage = 0
	visible = false


## Fresh order: throws away the old one and packs a new one neatly.
func new_order(what: String) -> void:
	kind = what
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	damage = 0.0
	stage = 0
	_level = LEVEL_FULL
	_tilt = Vector2.ZERO
	_tilt_v = Vector2.ZERO
	_grains = 0
	_puddles = 0
	_drops.clear()
	_burst_done = false
	_impact = 0.0
	_noodle_meshes.clear()
	_items.clear()
	_home.clear()
	_crumbled = 0
	_tipped.clear()
	_broth = null
	_container = null
	_settle = 0.8
	_rng.seed = 77
	if _root:
		_root.queue_free()
	_root = Node3D.new()
	_vp.add_child(_root)
	var src: Node3D = SCENES[kind].instantiate()
	_root.add_child(src)
	Psx.convert_tree(src)
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.65
	pmat.bounce = 0.05
	var noodles: MeshInstance3D = null
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var n := String(m.name)
		var xf := m.global_transform
		if n.begins_with("item_"):
			var b := RigidBody3D.new()
			b.physics_material_override = pmat
			b.linear_damp = 0.4
			b.angular_damp = 1.0
			b.continuous_cd = true
			var aabb := m.get_aabb()
			b.mass = clampf(aabb.size.x * aabb.size.y * aabb.size.z * 0.02, 0.05, 6.0)
			# simplifying a small hull can collapse it (the cake fell through the world): only big meshes
			var many := m.mesh.get_faces().size() > 900
			_adopt(b, m, m.mesh.create_convex_shape(true, many), xf)
			_items.append(b)
			_home[b] = xf.origin
		elif n.begins_with("static_"):
			# all container pieces share one body; box parts get solid colliders, the bowl a trimesh
			if _container == null:
				_container = AnimatableBody3D.new()
				_root.add_child(_container)
			m.get_parent().remove_child(m)
			_container.add_child(m)
			m.global_transform = xf
			var cs := CollisionShape3D.new()
			if n.begins_with("static_bowl"):
				_bowl_walls()
			elif n == "static_box_0":
				# the floor: a thick slab under the visible one so thin slices can't sink into it
				var fb := xf * m.get_aabb()
				var slab := BoxShape3D.new()
				slab.size = Vector3(fb.size.x, 4.0, fb.size.z)
				cs.shape = slab
				_container.add_child(cs)
				cs.global_transform = Transform3D(Basis.IDENTITY, Vector3(fb.get_center().x, fb.end.y - 2.0, fb.get_center().z))
			else:
				cs.shape = m.mesh.create_convex_shape(true, true)
				_container.add_child(cs)
				cs.global_transform = xf
		elif n == "broth":
			_broth = AnimatableBody3D.new()
			var r := m.get_aabb().size.x * 0.5
			var slab := BoxShape3D.new()
			slab.size = Vector3(r * 2.0, 3.0, r * 2.0)   # thick, so small toppings can't tunnel through
			_adopt(_broth, m, slab, xf, Vector3(0, -1.5, 0))
		elif n == "noodles":
			noodles = m
	if noodles and _broth:
		noodles.get_parent().remove_child(noodles)
		_broth.add_child(noodles)
		noodles.transform = Transform3D(Basis.IDENTITY, Vector3(0, -LEVEL_FULL, 0))   # strands are modelled in bowl space
	# a bit of room around the container so spills and flung pieces stay in the picture
	var spec: Dictionary = KINDS[kind]
	_cam_home = spec.cam
	_cam.fov = spec.fov
	_cam.position = _cam_home
	_cam.look_at(spec.look)
	_splash.clear()
	_puffs.clear()
	_pools.clear()
	if kind == "ramen":
		_make_steam()
	_label.text = kind.to_upper() + "  " + STAGES[0]
	_label.add_theme_color_override("font_color", STAGE_COL[0])


## Solid bowl collision: a ring of thick slabs following the inside wall, plus the bottom.
## (A trimesh of the thin bowl surface lets fast little pieces slip through.)
func _bowl_walls() -> void:
	var segs := [[Vector2(3.8, 1.25), Vector2(7.6, 4.8)], [Vector2(7.6, 4.8), Vector2(8.6, 7.4)]]
	for k in 24:
		var a := k / 24.0 * TAU
		for sg in segs:
			var p0: Vector2 = sg[0]
			var p1: Vector2 = sg[1]
			var mid := (p0 + p1) * 0.5
			var length := p0.distance_to(p1)
			var slope := atan2(p1.y - p0.y, p1.x - p0.x)
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(1.0, length, TAU * mid.x / 24.0 * 1.3)
			cs.shape = bx
			var out := Vector3(cos(a), 0, sin(a))
			# box local Y runs along the wall; push it half a thickness outward so its face is the wall
			var b := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -(PI * 0.5 - slope))
			var nrm := b * Vector3(1, 0, 0)
			cs.transform = Transform3D(b, out * mid.x + Vector3.UP * mid.y + nrm * 0.5)
			_container.add_child(cs)
	var bottom := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 4.0
	cyl.height = 1.2
	bottom.shape = cyl
	bottom.position = Vector3(0, 0.6, 0)
	_container.add_child(bottom)


func _adopt(body: CollisionObject3D, mi: MeshInstance3D, shape: Shape3D, xf: Transform3D, shape_off := Vector3.ZERO) -> void:
	_root.add_child(body)
	body.global_transform = xf
	mi.get_parent().remove_child(mi)
	body.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = shape_off
	body.add_child(cs)


## accel: car-frame acceleration (x = to the right, y = forward), m/s^2. Call every physics tick.
func feed(accel: Vector2, dt: float) -> void:
	if dt <= 0.0 or _root == null:
		return
	var prev := _acc
	_acc = _acc.lerp(accel, 1.0 - exp(-12.0 * dt))
	var jerk := (_acc - prev).length() / dt   # on the smoothed signal: per-frame noise isn't a snap
	# Felt gravity: real gravity plus the push opposite to how the car accelerates.
	# Food frame: -Z is the car's nose, +X its right side.
	var push := Vector3(-_acc.x, 0.0, _acc.y) * TILT * 100.0
	var g := Vector3(0, -G, 0) + push
	PhysicsServer3D.area_set_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR, g.normalized())
	PhysicsServer3D.area_set_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY, g.length())
	if jerk > jerk_safe and _settle <= 0.0:
		_hop(clampf((jerk - jerk_safe) / 300.0, 0.0, 1.0) * rate)
	_slosh(dt)
	_shake = move_toward(_shake, 0.0, dt * 3.0)
	_cam.position = _cam_home + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * _shake * 0.35
	_settle_drops()
	_update_splash(dt)
	_update_steam()
	_measure()


## Direct knock (off-road rumble, a bang). amount ~ how hard.
func bump(amount: float) -> void:
	_hop(clampf(amount * 120.0, 0.0, 1.0) * rate)


## A crash or a hard bump (guardrail, rock, pothole, cone). k: 0 = nothing .. 1 = full slam.
## Much harder than road-noise hops: a wall slam really throws things around.
func hit(k: float) -> void:
	if _settle > 0.0 or _root == null:
		return
	k = clampf(k, 0.0, 1.0)
	_hop(k * rate, 5.0)
	_impact += k * 0.1 * rate   # every knock counts a little, even if nothing lands far away
	_tilt_v += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * k * 4.0   # broth sloshes hard


func _hop(k: float, power := 1.0) -> void:
	if k <= 0.02:
		return
	_shake = maxf(_shake, k)
	for b in _items:
		var up := _rng.randf_range(0.3, 1.0) * k * 32.0 * power
		var side := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * k * 12.0 * power
		b.apply_central_impulse((Vector3.UP * up + side) * b.mass)
		b.apply_torque_impulse(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * k * b.mass * 4.0)
	_tilt_v += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * k * 2.0
	if kind == "bento" and k > 0.25 and _grains < 70:
		_rice_grains(int(k * 8.0))
	if k > 0.3 and SAUCE.has(kind) and not _items.is_empty():
		for i in int(k * 5.0 * power) + 1:   # sauce flicks off the food and spatters the floor
			var src: RigidBody3D = _items[_rng.randi() % _items.size()]
			_spill_drop(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.4, 0.8), SAUCE[kind], src.global_position + Vector3.UP)
	if k > 0.35 and CRUMB.has(kind) and _grains < 90:
		_crumbs(int(k * 6.0 * power) + 1, CRUMB[kind])
	if kind == "tofu" and k > 0.4:
		_crumble()


## Broth: a tilting surface on a spring. Past spill_tilt it slops over the rim and the level drops.
func _slosh(dt: float) -> void:
	if _broth == null:
		return
	# The surface lines up square to felt gravity: it rises on the side the broth is pushed toward.
	var push := Vector2(-_acc.x, _acc.y) * BROTH_TILT * 100.0 / G
	var target := -push                     # surface normal lean (x, z)
	_tilt_v += ((target - _tilt) * 26.0 - _tilt_v * 3.5) * dt
	_tilt += _tilt_v * dt
	_tilt = _tilt.limit_length(0.5)
	var normal := Vector3(_tilt.x, 1.0, _tilt.y).normalized()
	_broth.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), Vector3(0, _level, 0))
	var over := _tilt.length() - spill_tilt * (1.0 + (LEVEL_FULL - _level) * 0.8)
	if over > 0.0 and _level > LEVEL_MIN:
		var n := mini(int(over * 30.0 * rate) + 1, 3)
		for i in n:
			_spill_drop(Vector3(-_tilt.x, 0, -_tilt.y).normalized())
		_level = maxf(LEVEL_MIN, _level - over * 0.6 * rate * dt * 10.0)


func _spill_drop(dir: Vector3, power := 1.0, col := Color(0.8, 0.66, 0.48), from := Vector3.INF) -> void:
	if _drops.size() > (90 if _burst_done else 40) or dir == Vector3.ZERO:
		return
	var b := RigidBody3D.new()
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.6
	sm.radial_segments = 6
	sm.rings = 3
	mi.mesh = sm
	mi.material_override = Psx.mat(col, null, Vector2.ONE, 0.15)
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	cs.shape = sh
	b.add_child(cs)
	b.mass = 0.05
	b.set_meta("col", col)
	_root.add_child(b)
	var a := atan2(dir.z, dir.x) + _rng.randf_range(-0.5, 0.5)
	var out := Vector3(cos(a), 0, sin(a))
	b.global_position = out * 9.0 + Vector3(0, 7.4, 0) if from == Vector3.INF else from + out * 1.5
	b.linear_velocity = (out * _rng.randf_range(8, 20) + Vector3.UP * _rng.randf_range(5, 15)) * power
	_drops.append(b)


## Drops that land on the footwell floor turn into flat puddles.
func _settle_drops() -> void:
	for b in _drops.duplicate():
		if not is_instance_valid(b):
			_drops.erase(b)
			continue
		if b.global_position.y < 0.6 and b.linear_velocity.length() < 6.0:
			var r := _rng.randf_range(0.9, 1.9)
			var spot := _in_frame(Vector3(b.global_position.x, 0.03 + _puddles * 0.002, b.global_position.z), r * 1.8)
			var pool := _pool_near(spot)
			if not pool.is_empty():
				# lands in an existing puddle: it spreads a little wider instead of stacking a new blob
				var pm2: MeshInstance3D = pool[0]
				pm2.scale = Vector3(minf(pm2.scale.x * 1.1, 2.6), 1.0, minf(pm2.scale.z * 1.1, 1.9))
				pool[1] = pool[1] * 1.1
				_fade_puddle(pm2, pool)
				_splash_at(pm2.position, b.linear_velocity.length())
			elif _puddles < 24:
				var p := MeshInstance3D.new()
				var qm := PlaneMesh.new()
				qm.size = Vector2(r * 2.6, r * 2.6)
				p.mesh = qm
				var pm := ShaderMaterial.new()
				pm.shader = PUDDLE
				pm.set_shader_parameter("seed", _rng.randf() * 100.0)
				var dc: Color = b.get_meta("col", Color(0.72, 0.56, 0.36))
				pm.set_shader_parameter("broth", dc.lerp(dc.darkened(0.15), _rng.randf()))
				p.material_override = pm
				p.position = spot
				p.scale = Vector3(_rng.randf_range(1.0, 1.5), 1, 1)
				p.rotation.y = _rng.randf() * TAU
				_root.add_child(p)
				_puddles += 1
				var spread := p.create_tween()
				spread.tween_method(func(v: float): pm.set_shader_parameter("spread", v), 0.0, 1.0, 0.25).set_ease(Tween.EASE_OUT)
				_splash_at(p.position, b.linear_velocity.length())
				var entry := [p, r * maxf(p.scale.x, 1.0), null]
				_pools.append(entry)
				_fade_puddle(p, entry)
			_drops.erase(b)
			b.queue_free()


## A drop hits the floor: a ring of tiny droplets jumps out and falls back.
func _splash_at(pos: Vector3, speed: float) -> void:
	var n := _rng.randi_range(5, 8)
	for k in n:
		if _splash.size() > 60:
			return
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = _rng.randf_range(0.1, 0.2)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		mi.material_override = SPLASH_MAT
		mi.position = pos + Vector3.UP * 0.1
		_root.add_child(mi)
		var a := k / float(n) * TAU + _rng.randf_range(-0.3, 0.3)
		var out := _rng.randf_range(4.0, 9.0) * clampf(speed / 6.0, 0.6, 1.4)
		_splash.append([mi, Vector3(cos(a) * out, _rng.randf_range(5.0, 10.0), sin(a) * out), 0.0])


static var SPLASH_MAT: Material = _splash_mat()


static func _splash_mat() -> Material:
	var m := Psx.mat(Color(0.78, 0.62, 0.4), null, Vector2.ONE, 0.08)
	m.set_shader_parameter("emission", Color(1.0, 0.9, 0.7))
	m.set_shader_parameter("emission_energy", 0.15)
	return m


func _update_splash(dt: float) -> void:
	for s in _splash.duplicate():
		var mi: MeshInstance3D = s[0]
		if not is_instance_valid(mi):
			_splash.erase(s)
			continue
		s[2] += dt
		s[1].y -= 40.0 * dt
		mi.position += s[1] * dt
		mi.scale = Vector3.ONE * clampf(1.0 - s[2] * 1.6, 0.05, 1.0)
		if mi.position.y < 0.05 or s[2] > 0.6:
			mi.queue_free()
			_splash.erase(s)


## Steam off the hot broth: soft puffs that rise, swell and fade, leaning with the car's
## pushes, thinning out as the bowl empties. Plain billboards (additive, so they read in the
## see-through food view), animated by hand.
const STEAM_PUFFS := 12
const STEAM_LIFE := 1.7
var _puffs: Array = []           # [MeshInstance3D, StandardMaterial3D, age, start xz]
var _steam_k := 1.0


func _make_steam() -> void:
	_puffs.clear()
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = g
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for k in STEAM_PUFFS:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.no_depth_test = false
		m.albedo_texture = soft
		m.albedo_color = Color(0, 0, 0)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mi)
		var start := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 6.0)
		_puffs.append([mi, m, float(k) / STEAM_PUFFS * STEAM_LIFE, start])


func _update_steam() -> void:
	if _puffs.is_empty() or not is_instance_valid(_puffs[0][0]):
		return
	var dt := get_physics_process_delta_time()
	var full := clampf((_level - LEVEL_MIN) / (LEVEL_FULL - LEVEL_MIN), 0.0, 1.0)
	_steam_k = lerpf(0.35, 1.0, full) * (0.25 if _burst_done else 1.0)
	var lean := (Vector2(-_acc.x, _acc.y) * 0.4).limit_length(3.0)
	for p in _puffs:
		p[2] += dt
		if p[2] > STEAM_LIFE:
			p[2] -= STEAM_LIFE
			p[3] = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 6.0)
		var t: float = p[2] / STEAM_LIFE
		var mi: MeshInstance3D = p[0]
		var rise := t * 6.0
		var sway := sin(t * 5.0 + p[3].x) * 0.6
		mi.position = Vector3(p[3].x + sway + lean.x * t * t * 2.0, _level + 0.8 + rise, p[3].y + lean.y * t * t * 2.0)
		mi.scale = Vector3.ONE * lerpf(2.5, 6.5, t)
		var a := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.5, 1.0, t)) * 0.22 * _steam_k
		p[1].albedo_color = Color(a, a, a * 1.04)


## Puddles sit for a few seconds, then shrink into the floor and vanish, so a messy drive
## doesn't bury the food view. The damage they caused stays counted.
func _fade_puddle(p: MeshInstance3D, entry: Array) -> void:
	if entry[2] and entry[2].is_valid():
		entry[2].kill()   # topped up: start the clock again
	var full := p.scale
	var tw := p.create_tween()
	entry[2] = tw
	tw.tween_interval(_rng.randf_range(3.0, 4.5))
	tw.tween_property(p, "scale", Vector3(full.x * 0.15, 1.0, full.z * 0.15), 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		_puddles = maxi(_puddles - 1, 0)
		_pools.erase(entry)
		p.queue_free())


func _pool_near(at: Vector3) -> Array:
	for e in _pools:
		var n: MeshInstance3D = e[0]
		if is_instance_valid(n) and Vector2(n.position.x - at.x, n.position.z - at.z).length() < e[1] * 2.2:
			return e
	return []


## Slide a floor point toward the container until a circle of radius r around it is on screen
## (clear of the label strip at the bottom), so spills never get cut off by the inset's edge.
func _in_frame(p: Vector3, r: float) -> Vector3:
	var size := Vector2(_vp.size)
	var safe := Rect2(size * Vector2(0.04, 0.12), size * Vector2(0.92, 0.84))   # clear of the label strip at the top
	var min_r := 10.2 + r * 0.5 if kind == "ramen" else 0.0   # stay clear of the bowl's foot
	var a0 := atan2(p.z, p.x)
	var r0 := maxf(Vector2(p.x, p.z).length(), min_r)
	# try the landing spot, then pull it in, then swing it round the bowl (the sides have room)
	for step in 13:
		var a := a0 + (step + 1) / 2 * 0.25 * (1.0 if step % 2 == 0 else -1.0)
		var rr := r0
		while rr >= min_r:
			var q := Vector3(cos(a) * rr, p.y, sin(a) * rr)
			if _fits(q, r, safe):
				return q
			rr *= 0.9
	return p


func _fits(q: Vector3, r: float, safe: Rect2) -> bool:
	for off in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if not safe.has_point(_cam.unproject_position(q + off)):
			return false
	return true


## BAM. Everything launches out of the container at once, with extra debris. Happens once per order.
func _burst() -> void:
	_burst_done = true
	_shake = 1.0
	for b in _items:
		var out := Vector3(b.global_position.x, 0, b.global_position.z)
		out = out.normalized() if out.length() > 0.5 else Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		var v := out * _rng.randf_range(35, 80) + Vector3.UP * _rng.randf_range(70, 140)
		b.apply_central_impulse(v * b.mass)
		b.apply_torque_impulse(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * b.mass * 30.0)
	if kind == "ramen":
		_level = LEVEL_MIN
		for i in 40:
			_spill_drop(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(1.0, 2.2))
		_noodle_bits(10)
	elif kind == "drinks":
		for i in 30:
			_spill_drop(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(1.0, 2.0), TEA)
	elif kind == "bento":
		_rice_grains(45)
	if SAUCE.has(kind):
		for i in 28:
			_spill_drop(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(1.0, 2.0), SAUCE[kind], Vector3(_rng.randf_range(-4, 4), 4, _rng.randf_range(-3, 3)))
	if CRUMB.has(kind):
		_crumbs(30, CRUMB[kind])
	burst.emit(kind)


## The real food pieces (their mesh nodes) for the full-screen blowup to copy.
func burst_pieces() -> Array:
	var out: Array = []
	for b in _items:
		if is_instance_valid(b) and b.get_child_count() > 0 and b.get_child(0) is MeshInstance3D:
			out.append(b.get_child(0))
	return out


## Loose noodle pieces thrown out of the bowl in the blowup.
func _noodle_bits(n: int) -> void:
	for i in n:
		var g := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.17
		cm.height = _rng.randf_range(2.0, 4.0)
		cm.radial_segments = 4
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = Psx.mat(Color(0.98, 0.86, 0.5))
		g.add_child(mi)
		_noodle_meshes.append(mi)
		var cs := CollisionShape3D.new()
		var sh := CapsuleShape3D.new()
		sh.radius = cm.radius
		sh.height = cm.height
		cs.shape = sh
		g.add_child(cs)
		g.mass = 0.02
		_root.add_child(g)
		g.global_position = Vector3(_rng.randf_range(-4, 4), LEVEL_FULL + 1.0, _rng.randf_range(-4, 4))
		g.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		g.linear_velocity = Vector3(_rng.randf_range(-40, 40), _rng.randf_range(60, 110), _rng.randf_range(-40, 40))
		g.angular_velocity = Vector3(_rng.randf_range(-10, 10), _rng.randf_range(-10, 10), _rng.randf_range(-10, 10))


func _rice_grains(n: int) -> void:
	var rice: RigidBody3D = null
	for b in _items:
		if "rice" in String(b.get_child(0).name):
			rice = b
	if rice == null:
		return
	for i in n:
		var g := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.25, 0.55)
		mi.mesh = bm
		mi.material_override = Psx.mat(Color(0.96, 0.95, 0.9))
		g.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = bm.size
		cs.shape = bs
		g.add_child(cs)
		g.mass = 0.01
		_root.add_child(g)
		g.global_position = rice.global_position + Vector3(_rng.randf_range(-3, 3), 2.5, _rng.randf_range(-5, 5))
		g.linear_velocity = Vector3(_rng.randf_range(-30, 30), _rng.randf_range(10, 30), _rng.randf_range(-30, 30))
		g.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		_grains += 1


## Damage only ever goes up: how far the food got from where it was packed, what left the
## container, and (ramen) how much broth is on the floor.
func _measure() -> void:
	if _settle > 0.0:
		_settle -= get_physics_process_delta_time()
		if _settle <= 0.0:
			for b in _items:
				_home[b] = b.global_position   # packed = where it settled
		return
	var moved := 0.0
	var out := 0
	for b in _items:
		var p := b.global_position
		var d := Vector2(p.x - _home[b].x, p.z - _home[b].z).length()
		var spec: Dictionary = KINDS[kind]
		var half: Vector2 = spec.half
		moved += clampf((d - float(spec.slack)) / 5.0, 0.0, 1.0) * float(spec.touchy)
		var outside := Vector2(p.x, p.z).length() > half.x if kind == "ramen" else (absf(p.x) > half.x or absf(p.z) > half.y)
		if outside:
			out += 1
	var n := maxf(float(_items.size()), 1.0)
	var d := moved / n * 0.7 + float(out) / n * 1.6 + float(_grains) / 70.0 * 0.25 + _impact
	if kind == "ramen":
		d += (LEVEL_FULL - _level) / (LEVEL_FULL - LEVEL_MIN) * 0.5
	if kind == "tofu":
		d += _crumbled * 0.12
	if kind == "drinks":
		d += _tip_cups()
	damage = clampf(maxf(damage, d), 0.0, 1.0)
	var s := 0
	for i in STAGE_AT.size():
		if damage >= STAGE_AT[i]:
			s = i
	if s != stage:
		stage = s
		_label.text = kind.to_upper() + "  " + STAGES[s]
		_label.add_theme_color_override("font_color", STAGE_COL[s])
		_shake = maxf(_shake, 0.6)
		stage_changed.emit(s)
		_shake = 1.0
		if SAUCE.has(kind) and not _items.is_empty() and s < 3:
			for i in 6 + s * 4:
				var src: RigidBody3D = _items[_rng.randi() % _items.size()]
				_spill_drop(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.6, 1.2), SAUCE[kind], src.global_position + Vector3.UP)
		if s == 3 and not _burst_done:
			_burst()


## Tofu: a hard knock breaks one silken block into four rough chunks.
func _crumble() -> void:
	for b in _items:
		var nm := String(b.get_child(0).name)
		if not nm.begins_with("item_tofu") or b.has_meta("chunk"):
			continue
		var mi := b.get_child(0) as MeshInstance3D
		var mat := mi.get_active_material(0)
		var at := b.global_position
		var v := b.linear_velocity
		_items.erase(b)
		_home.erase(b)
		b.queue_free()
		for k in 4:
			var c := RigidBody3D.new()
			c.set_meta("chunk", true)
			var cm := MeshInstance3D.new()
			cm.name = "item_tofu_chunk"
			var bx := BoxMesh.new()
			bx.size = Vector3(_rng.randf_range(1.8, 2.4), _rng.randf_range(1.6, 2.6), _rng.randf_range(1.8, 2.4))
			cm.mesh = bx
			cm.material_override = mat
			c.add_child(cm)
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = bx.size
			cs.shape = sh
			c.add_child(cs)
			c.mass = 0.3
			_root.add_child(c)
			c.global_position = at + Vector3((k % 2) * 2.2 - 1.1, 0.6, (k / 2) * 2.2 - 1.1)
			c.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * 0.6
			c.linear_velocity = v + Vector3(_rng.randf_range(-8, 8), _rng.randf_range(4, 10), _rng.randf_range(-8, 8))
			_items.append(c)
			_home[c] = at
		_crumbled += 1
		return


## Drinks: a cup leaning past ~55 deg slops tea out of the lid; tipped over is most of the damage.
func _tip_cups() -> float:
	var d := 0.0
	for b in _items:
		if not String(b.get_child(0).name).begins_with("item_cup"):
			continue
		var up := b.global_transform.basis.y
		if up.y < 0.55:
			d += 0.35
			if not _tipped.has(b):
				_tipped[b] = true
				_shake = maxf(_shake, 0.7)
				var top := b.global_position + up * 5.5
				for i in 10:
					_spill_drop(Vector3(up.x, 0, up.z).normalized() if Vector2(up.x, up.z).length() > 0.05 else Vector3.RIGHT, 0.8, TEA, top)
	return d


## Crumbs and bits: little chunks in the food's colour that skitter round the footwell.
func _crumbs(n: int, col: Color) -> void:
	if _items.is_empty():
		return
	var m := Psx.mat(col)
	for i in n:
		var src: RigidBody3D = _items[_rng.randi() % _items.size()]
		var g := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := _rng.randf_range(0.2, 0.45)
		bm.size = Vector3(sz, sz * 0.8, sz * 1.3)
		mi.mesh = bm
		mi.material_override = m
		g.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = bm.size
		cs.shape = bs
		g.add_child(cs)
		g.mass = 0.01
		_root.add_child(g)
		g.global_position = src.global_position + Vector3(_rng.randf_range(-1.5, 1.5), 1.5, _rng.randf_range(-1.5, 1.5))
		g.linear_velocity = Vector3(_rng.randf_range(-25, 25), _rng.randf_range(10, 28), _rng.randf_range(-25, 25))
		g.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		_grains += 1
