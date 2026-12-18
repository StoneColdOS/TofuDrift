## Grass: thousands of clumps, thick along the verges, sparse out in the meadows, none on the
## tarmac, in the river or in the deep woods. Built in 60 m tiles that only draw near the camera.
class_name GrassField
extends Node3D

const TILE := 60.0
const VERGE := 14.0              # dense band this far out from the road edge
const VERGE_DENSITY := 0.45      # clumps per m² in the verge
const MEADOW_DENSITY := 0.05
const DRAW := 80.0

var world: Node3D


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var mesh := _clump()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	mat.set_shader_parameter("blades", preload("res://assets/env/grass_blades.png"))
	var woods := FastNoiseLite.new()
	woods.seed = 9
	woods.frequency = 1.0 / 120.0
	var nx := int(Terrain.MAP_SIZE.x / TILE)
	var nz := int(Terrain.MAP_SIZE.y / TILE)
	var total := 0
	for tz in nz:
		for tx in nx:
			var x0 := Terrain.MAP_MIN.x + tx * TILE
			var z0 := Terrain.MAP_MIN.y + tz * TILE
			# how close does this tile come to a road?
			var near := INF
			for k in 9:
				near = minf(near, Terrain.edge_dist(x0 + (k % 3) * TILE * 0.5, z0 + (k / 3) * TILE * 0.5))
			var verge_tile := near < VERGE + TILE * 0.5
			var tries := int(TILE * TILE * (VERGE_DENSITY if verge_tile else MEADOW_DENSITY))
			var xfs: Array[Transform3D] = []
			var cols: Array[Color] = []
			for k in tries:
				var x := x0 + rng.randf() * TILE
				var z := z0 + rng.randf() * TILE
				var e := Terrain.edge_dist(x, z)
				if e < 0.4:
					continue                                      # tarmac and shoulder
				var keep := 1.0 if e < VERGE else MEADOW_DENSITY / VERGE_DENSITY
				if not verge_tile:
					keep = 1.0
				keep *= 1.0 - clampf(woods.get_noise_2d(x, z) * 2.2 + 0.4, 0.0, 1.0) * clampf((e - 8.0) / 18.0, 0.0, 1.0) * 0.9
				if rng.randf() > keep or Terrain.in_water(x, z):
					continue
				var s := rng.randf_range(0.7, 1.35) * (1.15 if e > 2.0 else 0.85)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s))
				xfs.append(Transform3D(b, Vector3(x, Terrain.height(x, z) - 0.05, z)))
				var dry := rng.randf()
				cols.append(Color(1.0, 1.0, 1.0).lerp(Color(1.25, 1.05, 0.6), dry * dry))
			if xfs.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = xfs.size()
			for k in xfs.size():
				mm.set_instance_transform(k, xfs[k])
				mm.set_instance_custom_data(k, cols[k])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.visibility_range_end = DRAW
			mi.visibility_range_end_margin = 10.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			total += xfs.size()
	print("grass clumps: ", total)


## Three crossed cards, ~0.9 m wide, ~0.75 m tall.
func _clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.45
	var h := 0.75
	for k in 3:
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0, sin(a)) * w
		var v := [[-d, Vector2(0, 1)], [d, Vector2(1, 1)], [d + Vector3.UP * h, Vector2(1, 0)],
			[-d, Vector2(0, 1)], [d + Vector3.UP * h, Vector2(1, 0)], [-d + Vector3.UP * h, Vector2(0, 0)]]
		for p in v:
			st.set_normal(Vector3.UP)
			st.set_uv(p[1])
			st.add_vertex(p[0])
	return st.commit()
