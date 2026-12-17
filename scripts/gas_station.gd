## The village gas station: scenery. A bright canopy, two pumps and a kiosk at the east end of
## main street, the brightest thing on the road at 4 AM. (Fuel as a mechanic was tried and
## dropped: the game is about driving and getting lost, not watching a needle.)
class_name GasStation
extends Node3D

const STATION_ROAD := "main"
const STATION_NEAR := Vector3(90, 0, 0)
const STATION_SIDE := 1.0

var world: Node3D


func build() -> void:
	_station()


func _station() -> void:
	var r: Road = world.roads[STATION_ROAD]
	var i: int = world.idx_near(STATION_ROAD, STATION_NEAR)
	var xf: Transform3D = world.place_xf(STATION_ROAD, i, STATION_SIDE, 1.5, 5.0)   # +Z faces the road
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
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
	world._hazards.add_box(Transform3D(xf.basis, xf.origin + xf.basis * Vector3(-3.0, 0, -6.6)), Vector2(3.2, 1.9))


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	return mi
