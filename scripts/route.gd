class_name RouteGuide
extends RefCounted
## Turn-by-turn for the delivery arrow. The roads become a graph (a node every ~8 m along each
## road, with roads that meet joined up at their junctions). When an order starts we flood the
## graph from the house once, so every node knows how far it is from the door by road. After that
## steering the arrow is cheap: find the node under the car and walk "downhill" a little way.

const EVERY := 4          # road samples between nodes (~8 m)
const JOIN := 9.0         # nodes of different roads closer than this are a junction

var pos: Array[Vector3] = []
var links: Array = []          # per node: Array of [other node, metres]
var dist := PackedFloat32Array()
var _built := false


func build(roads: Dictionary) -> void:
	var road_of: Array[int] = []
	var r := 0
	for key in roads:
		var rd: Road = roads[key]
		var first := pos.size()
		var i := 0
		while true:
			pos.append(rd.pts[i])
			road_of.append(r)
			links.append([])
			if pos.size() - 1 > first:
				_link(pos.size() - 2, pos.size() - 1)
			if i == rd.samples - 1:
				break
			i = mini(i + EVERY, rd.samples - 1)
		r += 1
	# junctions: bucket nodes on a 10 m grid so we only compare neighbours
	var grid := {}
	for k in pos.size():
		var key := Vector2i(floori(pos[k].x / 10.0), floori(pos[k].z / 10.0))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(k)
	for a in pos.size():
		var c := Vector2i(floori(pos[a].x / 10.0), floori(pos[a].z / 10.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for b in grid.get(c + Vector2i(dx, dz), []):
					if b > a and road_of[a] != road_of[b] and _flat(pos[a], pos[b]) < JOIN:
						_link(a, b)
	_built = true


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _link(a: int, b: int) -> void:
	var d := _flat(pos[a], pos[b])
	links[a].append([b, d])
	links[b].append([a, d])


## Distance-to-goal for every node (Dijkstra from the goal; runs once per order).
func aim(goal: Vector3) -> void:
	var n := pos.size()
	dist.resize(n)
	dist.fill(INF)
	var start := nearest(goal)
	dist[start] = _flat(goal, pos[start])
	var open: Array[int] = [start]
	var done := PackedByteArray()
	done.resize(n)
	while not open.is_empty():
		var best := 0
		for k in open.size():
			if dist[open[k]] < dist[open[best]]:
				best = k
		var u: int = open[best]
		open.remove_at(best)
		if done[u] == 1:
			continue
		done[u] = 1
		for e in links[u]:
			var v: int = e[0]
			var nd: float = dist[u] + float(e[1])
			if nd < dist[v]:
				dist[v] = nd
				open.append(v)


func nearest(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for k in pos.size():
		var d := _flat(p, pos[k])
		if d < bd:
			bd = d
			best = k
	return best


## Where the arrow should point: a spot ~`ahead` m further along the best route from `from`.
## Also returns the route length to the goal. -> [point, metres]
func steer(from: Vector3, ahead := 30.0) -> Array:
	if not _built or dist.is_empty():
		return [from, 0.0]
	var cur := nearest(from)
	var total: float = dist[cur] + _flat(from, pos[cur])
	# if the node under us is behind (we've passed it), start from its better neighbour
	var walked := 0.0
	var p := cur
	while walked < ahead:
		var nxt := -1
		for e in links[p]:
			if dist[e[0]] < dist[p] - 0.01 and (nxt == -1 or dist[e[0]] < dist[nxt]):
				nxt = e[0]
		if nxt == -1:
			break
		walked += _flat(pos[p], pos[nxt])
		p = nxt
	return [pos[p], total]


## The route itself, for the map: points from `from` along the best way to the goal (up to `max_m`).
func path(from: Vector3, max_m := 600.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not _built or dist.is_empty():
		return out
	out.append(from)
	var p := nearest(from)
	var walked := 0.0
	while walked < max_m:
		out.append(pos[p])
		var nxt := -1
		for e in links[p]:
			if dist[e[0]] < dist[p] - 0.01 and (nxt == -1 or dist[e[0]] < dist[nxt]):
				nxt = e[0]
		if nxt == -1:
			break
		walked += _flat(pos[p], pos[nxt])
		p = nxt
	return out
