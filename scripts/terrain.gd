## The shape of the land, shared by everything that sits on it.
##
## smooth_h(x, z): the big shape. The village is flat; the land climbs north to the summit, more
##   steeply on the west (the pass) than the east (the river road); mountains wall in the far
##   west and north; gentle rolling everywhere else; plus a few hand-placed crests on straights,
##   where a car at speed gets a small hop. Roads are laid exactly on this.
## height(x, z): smooth_h plus small lumps off the tarmac (uneven ground: fast off-road = bouncy).
##   The car drives on this. On a road the lumps fade to nothing, so the two agree.
class_name Terrain
extends RefCounted

const MAP_MIN := Vector2(-650.0, -1080.0)   # x, z
const MAP_SIZE := Vector2(1300.0, 1500.0)
const CELL := 4.0                           # mask grid resolution (m)
const LUMP := 0.45                          # off-road lump height (m)

static var crests: Array = []               # [Vector2 centre, height, sigma]
static var _roll: FastNoiseLite
static var _lumps: FastNoiseLite
static var _gw := 0
static var _gh := 0
static var _edge: PackedFloat32Array        # distance outside the nearest road's paved edge (m)
static var _water: PackedByteArray          # 1 where the river is


static func _noise() -> void:
	if _roll:
		return
	_roll = FastNoiseLite.new()
	_roll.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_roll.seed = 77
	_roll.frequency = 1.0 / 170.0
	_roll.fractal_octaves = 2
	_lumps = FastNoiseLite.new()
	_lumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_lumps.seed = 5
	_lumps.frequency = 1.0 / 14.0
	_lumps.fractal_octaves = 2


static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## 0 in the village (kept flat so the streets, pads and shops sit level), 1 out in the country.
static func country(x: float, z: float) -> float:
	var dx := maxf(absf(x - 10.0) - 125.0, 0.0)
	var dz := maxf(maxf(-75.0 - z, z - 115.0), 0.0)
	return _ss(0.0, 60.0, Vector2(dx, dz).length())


static func smooth_h(x: float, z: float) -> float:
	_noise()
	var c := country(x, z)
	var climb := 72.0 * _ss(-90.0, -740.0, z) * lerpf(1.0, 0.55, _ss(-150.0, 200.0, x))
	var west := 45.0 * _ss(-290.0, -470.0, x)                 # mountains behind the pass
	var north := 40.0 * _ss(-830.0, -980.0, z)                # the peak behind the summit
	var east := 18.0 * _ss(360.0, 480.0, x)                   # far bank hills
	var h := climb + west + north + east + _roll.get_noise_2d(x, z) * 7.0 * c
	for cr in crests:
		var d2: float = Vector2(x, z).distance_squared_to(cr[0])
		var s: float = cr[2]
		if d2 < 9.0 * s * s:
			h += cr[1] * exp(-d2 / (2.0 * s * s))
	return h


static func height(x: float, z: float) -> float:
	var h := smooth_h(x, z)
	var e := edge_dist(x, z)
	var lump := _ss(2.0, 12.0, e)
	if lump > 0.0 and not in_water(x, z):
		h += _lumps.get_noise_2d(x, z) * LUMP * 2.0 * lump
	return h


## Gradient of height(): (dh/dx, dh/dz).
static func slope(x: float, z: float) -> Vector2:
	var e := 0.6
	return Vector2(height(x + e, z) - height(x - e, z), height(x, z + e) - height(x, z - e)) / (2.0 * e)


static func normal(x: float, z: float) -> Vector3:
	var g := slope(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## Normal of the smooth shape (what roads are built on).
static func smooth_normal(x: float, z: float) -> Vector3:
	var e := 0.8
	var gx := (smooth_h(x + e, z) - smooth_h(x - e, z)) / (2.0 * e)
	var gz := (smooth_h(x, z + e) - smooth_h(x, z - e)) / (2.0 * e)
	return Vector3(-gx, 1.0, -gz).normalized()


## A point moved onto the smooth surface, plus `up` metres.
static func on(p: Vector3, up := 0.0) -> Vector3:
	return Vector3(p.x, smooth_h(p.x, p.z) + up, p.z)


# ---------------------------------------------------------------- road / river masks

## Stamp every road (and the river band) into a coarse grid, so "how far from tarmac am I" is a
## lookup instead of a search. roads: Array of Road (2D points are enough), river: Road or null.
static func build_masks(road_list: Array, river: Road, river_near: float, river_far: float) -> void:
	_noise()
	_gw = int(MAP_SIZE.x / CELL) + 1
	_gh = int(MAP_SIZE.y / CELL) + 1
	_edge = PackedFloat32Array()
	_edge.resize(_gw * _gh)
	_edge.fill(99.0)
	_water = PackedByteArray()
	_water.resize(_gw * _gh)
	for r: Road in road_list:
		var half := r.width * 0.5 + r.shoulder
		var reach := 16.0
		var span := int(ceil((half + reach) / CELL))
		for i in range(0, r.samples, 2):
			var p := r.pts[i]
			var cx := int((p.x - MAP_MIN.x) / CELL)
			var cz := int((p.z - MAP_MIN.y) / CELL)
			for gz in range(maxi(cz - span, 0), mini(cz + span + 1, _gh)):
				for gx in range(maxi(cx - span, 0), mini(cx + span + 1, _gw)):
					var wx := MAP_MIN.x + gx * CELL
					var wz := MAP_MIN.y + gz * CELL
					var d := Vector2(wx - p.x, wz - p.z).length() - half
					var k := gz * _gw + gx
					if d < _edge[k]:
						_edge[k] = d
	if river:
		var span := int(ceil(river_far / CELL)) + 1
		for i in range(0, river.samples, 2):
			var p := river.pts[i]
			var rt := river.right(i)
			var cx := int((p.x - MAP_MIN.x) / CELL)
			var cz := int((p.z - MAP_MIN.y) / CELL)
			for gz in range(maxi(cz - span, 0), mini(cz + span + 1, _gh)):
				for gx in range(maxi(cx - span, 0), mini(cx + span + 1, _gw)):
					var v := Vector3(MAP_MIN.x + gx * CELL - p.x, 0.0, MAP_MIN.y + gz * CELL - p.z)
					var c := v.dot(rt)
					var along := absf(v.dot(river.tangents[i]))
					if c > river_near and c < river_far and along < 3.0:
						_water[gz * _gw + gx] = 1


static func _cell(x: float, z: float) -> Vector2:
	return Vector2((x - MAP_MIN.x) / CELL, (z - MAP_MIN.y) / CELL)


## Metres outside the nearest road's paved edge (negative = on it). Bilinear on the grid.
static func edge_dist(x: float, z: float) -> float:
	if _gw == 0:
		return 99.0
	var c := _cell(x, z)
	var x0 := clampi(int(c.x), 0, _gw - 2)
	var z0 := clampi(int(c.y), 0, _gh - 2)
	var fx := clampf(c.x - x0, 0.0, 1.0)
	var fz := clampf(c.y - z0, 0.0, 1.0)
	var k := z0 * _gw + x0
	var a := lerpf(_edge[k], _edge[k + 1], fx)
	var b := lerpf(_edge[k + _gw], _edge[k + _gw + 1], fx)
	return lerpf(a, b, fz)


static func in_water(x: float, z: float) -> bool:
	if _gw == 0:
		return false
	var c := _cell(x, z)
	var gx := clampi(roundi(c.x), 0, _gw - 1)
	var gz := clampi(roundi(c.y), 0, _gh - 1)
	return _water[gz * _gw + gx] == 1
