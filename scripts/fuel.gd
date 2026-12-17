## Fuel and the village gas station. Not a survival meter: gas costs tips, and running dry just
## means a tow back to the station (that costs more). A full tank lasts a good few orders, so the
## real decision is "top up before the long run up the river road, or risk it?"
class_name Fuel
extends Node3D

const STATION_ROAD := "main"
const STATION_NEAR := Vector3(90, 0, 0)
const STATION_SIDE := 1.0
const TANK_SECONDS := 330.0      # seconds of full throttle on a full tank (~8 km of hard driving)
const IDLE_BURN := 0.06          # a trickle while the engine is just running
const PRICE_FULL := 600          # yen for a whole tank (about one good ramen tip)
const PUMP_RATE := 0.22          # tank per second while pumping
const TOW_COST := 1500
const ZONE_R := 3.6
const LOW := 0.2

var world: Node3D
var car: Car
var delivery: Delivery
var codec: Codec

var level := 0.55                # start part-full, so the station gets found early
var station := Vector3.ZERO      # pump zone (on the forecourt)
var _held := 0.0
var _pumping := false
var _done_here := false          # filled up: drive off before it'll pump again
var _bill := 0.0
var _low_said := false
var _empty_t := 0.0
var _towing := 0.0
var _gauge: Label
var _bar: ColorRect
var _bar_bg: ColorRect
var _note: Label
var _ring: MeshInstance3D


func build(layer: CanvasLayer) -> void:
	_station()
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0, 0, 0, 0.55)
	_bar_bg.position = Vector2(36, 59)
	_bar_bg.size = Vector2(52, 5)
	layer.add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.position = Vector2(37, 60)
	_bar.size = Vector2(50, 3)
	layer.add_child(_bar)
	_gauge = _label(layer, Vector2(8, 56), Color(0.85, 0.85, 0.9))
	_gauge.text = "FUEL"
	_note = _label(layer, Vector2(94, 56), Color(1.0, 0.75, 0.35))


func _label(layer: CanvasLayer, pos: Vector2, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(l)
	return l


# ---------------------------------------------------------------- the station

func _station() -> void:
	var r: Road = world.roads[STATION_ROAD]
	var i: int = world.idx_near(STATION_ROAD, STATION_NEAR)
	var xf: Transform3D = world.place_xf(STATION_ROAD, i, STATION_SIDE, 1.5, 5.0)   # +Z faces the road
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	station = xf.origin + xf.basis.z * 1.2
	var concrete := Road.mat("asphalt")
	var post_m := Psx.mat(Color(0.75, 0.76, 0.8), null, Vector2.ONE, 0.5)
	var roof_m := Psx.mat(Color(0.92, 0.93, 0.95), null, Vector2.ONE, 0.6)
	var stripe := Psx.glow(Color(1.0, 0.35, 0.2), 4.0)
	# forecourt slab
	g.add_child(_box(Vector3(14, 0.12, 11), Vector3(0, 0.0, 0.5), concrete))
	# canopy: four posts, a white roof, a glowing red band
	for x in [-4.5, 4.5]:
		for z in [-2.6, 3.4]:
			g.add_child(_box(Vector3(0.3, 4.6, 0.3), Vector3(x, 2.3, z), post_m))
	g.add_child(_box(Vector3(11, 0.5, 7.5), Vector3(0, 4.85, 0.5), roof_m))
	g.add_child(_box(Vector3(11.1, 0.35, 0.06), Vector3(0, 4.85, 4.27), stripe))
	g.add_child(_box(Vector3(11.1, 0.35, 0.06), Vector3(0, 4.85, -3.27), stripe))
	# underside lights: the whole forecourt glows, the brightest thing on the street
	var under := Psx.glow(Color(0.95, 0.97, 1.0), 6.0)
	for x in [-3.0, 0.0, 3.0]:
		g.add_child(_box(Vector3(1.6, 0.05, 0.4), Vector3(x, 4.58, 0.5), under))
	var light := OmniLight3D.new()
	light.position = Vector3(0, 4.0, 0.5)
	light.omni_range = 14.0
	light.light_energy = 5.0
	light.light_color = Color(0.92, 0.96, 1.0)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 110.0
	light.distance_fade_length = 30.0
	g.add_child(light)
	# two pumps on an island in the middle
	g.add_child(_box(Vector3(6.0, 0.25, 1.0), Vector3(0, 0.13, -1.9), post_m))
	for x in [-1.8, 1.8]:
		g.add_child(_box(Vector3(0.8, 1.6, 0.55), Vector3(x, 1.05, -1.9), Psx.mat(Color(0.85, 0.15, 0.12), null, Vector2.ONE, 0.4)))
		g.add_child(_box(Vector3(0.5, 0.35, 0.05), Vector3(x, 1.45, -1.61), Psx.glow(Color(0.4, 1.0, 0.55), 3.0)))
	# kiosk at the back with a lit window
	var wall := Psx.noise_tex(32, Color(0.2, 0.21, 0.26), 0.03, 7)
	g.add_child(_box(Vector3(6, 3.2, 3.5), Vector3(-3.0, 1.6, -6.6), Psx.mat(Color.WHITE, wall, Vector2(2, 1))))
	g.add_child(_box(Vector3(3.2, 1.4, 0.06), Vector3(-3.0, 1.5, -4.82), Psx.glow(Color(1.0, 0.85, 0.55), 1.2)))
	# tall price sign by the road
	g.add_child(_box(Vector3(0.25, 6.0, 0.25), Vector3(6.4, 3.0, 4.6), post_m))
	g.add_child(_box(Vector3(2.0, 2.6, 0.3), Vector3(6.4, 6.6, 4.6), Psx.glow(Color(1.0, 0.55, 0.15), 5.0)))
	var halo := Psx.halo(Color(1.0, 0.6, 0.25), 3.5, 0.5)
	halo.position = Vector3(6.4, 6.6, 5.0)
	g.add_child(halo)
	# the pump spot: a soft ring on the slab
	var torus := TorusMesh.new()
	torus.inner_radius = 2.9
	torus.outer_radius = 3.15
	torus.rings = 24
	torus.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.05, 1)
	_ring.material_override = Psx.glow(Color(0.4, 1.0, 0.55), 2.0)
	_ring.position = station + Vector3.UP * 0.1
	add_child(_ring)
	world._hazards.add_box(Transform3D(xf.basis, xf.origin + xf.basis * Vector3(-3.0, 0, -6.6)), Vector2(3.2, 1.9))


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	return mi


# ---------------------------------------------------------------- burning, pumping, towing

func _physics_process(dt: float) -> void:
	if car == null:
		return
	if _towing > 0.0:
		_tow_step(dt)
		return
	var thr := 0.0 if car.airborne else Input.get_action_strength("throttle")
	if car.ai:
		thr = car.ai_throttle
	if not _pumping:
		level = maxf(level - (thr + IDLE_BURN) * dt / TANK_SECONDS, 0.0)
	car.no_gas = level <= 0.0
	_pump(dt)
	if level < LOW and not _low_said:
		_low_said = true
		codec.say("captain", "Your needle's on E, hotshot. Gas station's on main street, east end.")
	if level > LOW + 0.1:
		_low_said = false
	if car.no_gas and absf(car.speed) < 1.0:
		_empty_t += dt
		if _empty_t > 1.5:
			_tow()
	else:
		_empty_t = 0.0


func _pump(dt: float) -> void:
	var d := Vector2(car.position.x - station.x, car.position.z - station.z).length()
	if d > ZONE_R + 2.0:
		_done_here = false
	var inside := d < ZONE_R and absf(car.speed) < 2.0 and not _done_here
	if inside and level < 0.97:
		_held += dt
	else:
		_held = 0.0
		if _pumping:
			_finish()
	if _held > 0.6 and not _pumping:
		_pumping = true
		_bill = 0.0
	if _pumping:
		var add := minf(PUMP_RATE * dt, 1.0 - level)
		level += add
		_bill += add * PRICE_FULL
		if level >= 0.995:
			_finish()


func _finish() -> void:
	_pumping = false
	_done_here = true
	var cost := int(round(_bill))
	if cost <= 0:
		return
	delivery.tips -= cost
	codec.say("captain", "Topped up. ¥%d off your tips." % cost)


func _tow() -> void:
	_towing = 2.0
	codec.interrupt("general", "Out of gas? On the mountain? ...I'm sending the tow truck. It's coming out of your tips.")


func _tow_step(dt: float) -> void:
	_towing -= dt
	if _towing > 0.0:
		return
	var r: Road = world.roads[STATION_ROAD]
	var i: int = world.idx_near(STATION_ROAD, station)
	car.place(Transform3D(Basis.looking_at(r.tangents[i], Vector3.UP), r.pts[i]))
	level = 0.25
	delivery.tips -= TOW_COST
	_empty_t = 0.0


func _process(_dt: float) -> void:
	if _bar == null:
		return
	_bar.size.x = 50.0 * level
	_bar.color = Color(1.0, 0.3, 0.25) if level < LOW else Color(0.95, 0.8, 0.35)
	if _pumping:
		_note.text = "PUMPING  ¥%d" % int(round(_bill))
	elif _towing > 0.0:
		_note.text = "TOW TRUCK ON THE WAY"
	elif car and car.no_gas:
		_note.text = "OUT OF GAS"
	elif level < LOW:
		_note.text = "GAS %d m" % int(Vector2(car.position.x - station.x, car.position.z - station.z).length())
	else:
		_note.text = ""
	if _ring:
		_ring.visible = level < 0.995
