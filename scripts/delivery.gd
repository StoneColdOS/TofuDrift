## Orders are optional. By default you just drive: no arrow, no clock, nothing to chase. Stop on
## the ring outside the tofu shop to take an order; then a blue beam marks the customer's door,
## the HUD shows distance and time, and you're tipped on how the food looks and how fast you were.
## Drop it off and you're back to cruising.
class_name Delivery
extends Node3D

enum State { PICKUP, DELIVER }

const HOUSE_MODELS := [
	# [scene, front (m from origin to the front wall), back, x min, x max]
	[preload("res://assets/buildings/timber_house.glb"), 3.08, 2.77, -3.74, 3.88],
	[preload("res://assets/buildings/corrugated_house.glb"), 3.39, 4.63, -2.68, 2.82],
	[preload("res://assets/buildings/plaster_cottage.glb"), 3.10, 3.76, -2.65, 2.84],
]
## Customers all over the map: [road, near point, side, model, family]
const HOUSES := [
	["main", Vector3(22, 0, 0), 1.0, 0, "Kuroda"],
	["cross_w", Vector3(-30, 0, -38), 1.0, 2, "Sato"],
	["cross_e", Vector3(46, 0, 48), -1.0, 1, "Ishikawa"],
	["lane", Vector3(5, 0, 88), 1.0, 0, "Mori"],
	["pass", Vector3(-130, 0, -420), -1.0, 2, "Hayashi"],
	["river", Vector3(275, 0, -380), -1.0, 1, "Nakano"],
	["farm", Vector3(-120, 0, 210), -1.0, 2, "Takeda"],
	["farm", Vector3(-235, 0, 236), 1.0, 0, "Ogawa"],
	["summit", Vector3(15, 0, -792), -1.0, 0, "Hoshizora Inn"],
]
const APRON := 3.0          # forecourt between road edge and house front
const ZONE_R := 4.2         # stop inside this radius (generous: it's a handoff, not parking)...
const STOP_SPEED := 2.0     # ...below this speed (m/s)...
const HOLD := 0.7           # ...for this long
## Touchier orders tip better: the cake and the teas pay the most.
const BASE_TIP := {"bento": 500, "ramen": 600, "tofu": 450, "takoyaki": 550, "gyoza": 500, "drinks": 650, "dessert": 800}
const COND_MULT := [1.0, 0.75, 0.4, 0.0]
const REACTIONS := [
	["Still warm! You're a lifesaver.", "Perfect. Same time tomorrow?", "...You drive like a ghost. Thanks."],
	["Bit jostled, but it's fine.", "Smells great. Thanks.", "Hm. It'll do."],
	["...Did you roll the car?", "It's all on one side.", "I asked for soup, not abstract art."],
	["What... is this.", "I'm calling the shop.", "No tip. No words."],
]

var world           # NightRoad (the map)
var car: Car
var food: FoodBox
var codec           # Codec
var hazards: Hazards

var state := State.PICKUP
var target := Vector3.ZERO      # zone centre on the ground
var target_name := ""
var tips := 0
var delivered := 0

var _shop_zone := Vector3.ZERO
var _houses: Array = []         # {zone, i, name}
var _house_idx := -1
var _kinds := ["ramen", "bento", "takoyaki", "tofu", "drinks", "gyoza", "dessert"]
var _orders := 0
var _hold := 0.0
var _t := 0.0                   # time on this delivery
var _par := 60.0
var _beam: Node3D
var _ring: MeshInstance3D
var _goal: Label
var _tips_label: Label
var _card: PanelContainer
var _card_text: Label
var _card_t := 0.0
var _arrow: Label
var _route := RouteGuide.new()   # road-graph directions for the arrow
var _route_m := 0.0               # metres to the door by road
var _route_pt := Vector3.ZERO     # where the arrow points (a little way along the route)
var _route_t := 0.0


func build(layer: CanvasLayer) -> void:
	_shop_zone = world.zone_at(world.shop_road, world.shop_i, -1.0)
	for h in HOUSES:
		_place_house(h)
	_beam = _make_beam()
	add_child(_beam)
	_ring = _make_ring()
	add_child(_ring)
	_hud(layer)
	_go_pickup()


func _place_house(h: Array) -> void:
	var model: Array = HOUSE_MODELS[h[3]]
	var front: float = model[1]
	var back: float = model[2]
	var i: int = world.idx_near(h[0], h[1])
	var side: float = h[2]
	var xf: Transform3D = world.place_xf(h[0], i, side, APRON, front)
	var house: Node3D = (model[0] as PackedScene).instantiate()
	house.transform = xf
	add_child(house)
	Psx.convert_tree(house)
	for m in house.find_children("light_*", "", true, false):
		var l := OmniLight3D.new()
		if String(m.name).begins_with("light_lamp"):
			l.light_color = Color(1.0, 0.78, 0.5)
			l.light_energy = 2.2
			l.omni_range = 6.0
			l.position = Vector3(0, -0.3, 0.6)
			m.add_child(Psx.halo(Color(1.0, 0.75, 0.45), 0.5, 0.7))
		else:
			l.light_color = Color(1.0, 0.75, 0.45)
			l.light_energy = 1.2
			l.omni_range = 4.0
			l.position = Vector3(0, 0, 0.8)
		l.omni_attenuation = 0.8
		l.distance_fade_enabled = true
		l.distance_fade_begin = 80.0
		l.distance_fade_length = 25.0
		m.add_child(l)
	# solid footprint
	var mid := (front - back) * 0.5   # box centre along local z
	var cx: float = (model[3] + model[4]) * 0.5
	var box_xf := Transform3D(xf.basis, xf * Vector3(cx, 0, mid))
	hazards.add_box(box_xf, Vector2((model[4] - model[3]) * 0.5, (front + back) * 0.5))
	_houses.append({"zone": world.zone_at(h[0], i, side), "name": h[4], "origin": xf.origin})


func _process(dt: float) -> void:
	if car == null:
		return
	_t += dt
	var d := Vector2(car.position.x - target.x, car.position.z - target.z).length()
	var slow := car.vel.length() < STOP_SPEED
	if d < ZONE_R and slow:
		_hold += dt
		if _hold >= HOLD:
			_hold = 0.0
			if state == State.PICKUP:
				_pick_up()
			else:
				_deliver()
	else:
		_hold = 0.0
	_update_hud(dt)
	# beam and ring pulse
	var pulse := 0.75 + 0.25 * sin(_t * 4.0)
	_beam.scale = Vector3(1, 1, 1) * (0.9 + 0.1 * pulse)
	(_ring.material_override as StandardMaterial3D).albedo_color.a = 0.35 + 0.35 * pulse + (0.3 if _hold > 0.0 else 0.0)


func _go_pickup() -> void:
	state = State.PICKUP   # "cruising": the shop ring waits quietly for whenever you want work
	_set_target(_shop_zone, "the tofu shop", Color(1.0, 0.65, 0.3))
	if _route.pos.is_empty():
		_route.build(world.roads)
	_route.aim(target)                    # the map shows the way back to the shop too
	food.clear()
	food.visible = false


## Start already carrying (demo captures with --food=...).
func start_carrying(kind: String) -> void:
	_kinds = [kind]
	for k in FoodBox.SCENES:
		if k != kind:
			_kinds.append(k)
	_pick_up()


func _pick_up() -> void:
	var kind: String = _kinds[_orders % _kinds.size()] if _orders < _kinds.size() else _kinds[randi() % _kinds.size()]
	_orders += 1
	if car.audio:
		car.audio.play("window", -8.0)       # window down, bag in, window up
	food.new_order(kind)
	food.visible = true
	# a house that isn't right next door and isn't the last one
	var options := []
	for k in _houses.size():
		if k != _house_idx:
			options.append(k)
	_house_idx = options[randi() % options.size()]
	var h: Dictionary = _houses[_house_idx]
	state = State.DELIVER
	var where := "the %s" % h["name"] if h["name"].ends_with("Inn") else "the %s house" % h["name"]
	_set_target(h["zone"], where, Color(0.4, 0.85, 1.0))
	if _route.pos.is_empty():
		_route.build(world.roads)
	_route.aim(target)
	_route_t = 0.0
	var r := _route.steer(car.position)
	_route_m = r[1]
	_route_pt = r[0]
	_t = 0.0
	_par = _route_m * 1.15 / 12.0 + 20.0   # by road, with a little slack
	var what: String = {"drinks": "Two teas", "dessert": "A strawberry cake", "tofu": "Silken tofu"}.get(kind, kind.capitalize())
	var warn: String = {"drinks": " Lids are loose.", "dessert": " Gently.", "takoyaki": " They roll.", "tofu": " It breaks if you look at it."}.get(kind, "")
	codec.interrupt("general", "Order up. %s for %s.%s Don't keep them waiting." % [what, where, warn])


func _deliver() -> void:
	var h: Dictionary = _houses[_house_idx]
	var cond: int = food.stage
	var base: int = BASE_TIP[food.kind]
	var cond_tip := int(round(base * COND_MULT[cond]))
	var speed_bonus := 0
	if cond < 3:
		var spare := clampf((_par - _t) / _par, -0.5, 0.5)
		speed_bonus = int(round(base * 0.4 * spare / 10.0)) * 10
	var tip := maxi(cond_tip + speed_bonus, 0)
	tips += tip
	if car.audio:
		car.audio.play("window", -8.0)
	delivered += 1
	var lines: Array = REACTIONS[cond]
	var quote: String = lines[randi() % lines.size()]
	var bonus_txt := ""
	if speed_bonus > 0:
		bonus_txt = "  (+¥%d quick)" % speed_bonus
	elif speed_bonus < 0:
		bonus_txt = "  (¥%d late)" % speed_bonus
	_show_card("%s   %s %s\n\"%s\"\nTip ¥%d%s" % [(h["name"] if h["name"].ends_with("Inn") else h["name"] + " house").to_upper(), food.kind.to_upper(), FoodBox.STAGES[cond], quote, tip, bonus_txt],
		FoodBox.STAGE_COL[cond])
	_go_pickup()


func _set_target(p: Vector3, label: String, col: Color) -> void:
	target = p
	target_name = label
	_beam.position = p
	_ring.position = p + Vector3.UP * 0.06
	for mi in _beam.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		m.albedo_color = Color(col.r, col.g, col.b, m.albedo_color.a)
	var rm := _ring.material_override as StandardMaterial3D
	rm.albedo_color = Color(col.r, col.g, col.b, rm.albedo_color.a)


## Straight-line distance from the car to the ring's centre.
func target_distance() -> float:
	return Vector2(car.position.x - target.x, car.position.z - target.z).length()


func distance_ahead() -> float:
	return _route_m if state == State.DELIVER and _route_m > 0.0 else target_distance()


# ---------------------------------------------------------------- visuals + HUD

func _make_beam() -> Node3D:
	var n := Node3D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.0))
	grad.set_color(1, Color(1, 1, 1, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	for layer in [[0.5, 1.0], [1.1, 0.5]]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = layer[0]
		cm.bottom_radius = layer[0]
		cm.height = 60.0
		cm.radial_segments = 10
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_texture = gt
		m.albedo_color = Color(1, 1, 1, layer[1])
		m.disable_fog = true
		mi.material_override = m
		mi.position.y = 30.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


func _make_ring() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = ZONE_R - 0.35
	tm.outer_radius = ZONE_R
	tm.rings = 24
	tm.ring_segments = 4
	mi.mesh = tm
	mi.scale = Vector3(1, 0.05, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1, 1, 1, 0.6)
	m.disable_fog = true
	mi.material_override = m
	return mi


func _hud(layer: CanvasLayer) -> void:
	_goal = Label.new()
	_goal.position = Vector2(8, 34)
	_goal.add_theme_font_size_override("font_size", 9)
	_goal.add_theme_color_override("font_color", Color(0.86, 0.82, 0.68))
	_goal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_goal.add_theme_constant_override("shadow_offset_x", 1)
	_goal.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_goal)
	_arrow = Label.new()
	_arrow.position = Vector2(232, 4)
	_arrow.size = Vector2(16, 16)
	_arrow.pivot_offset = Vector2(8, 8)
	_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow.text = "▲"
	_arrow.add_theme_font_size_override("font_size", 14)
	_arrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_arrow.add_theme_constant_override("shadow_offset_x", 1)
	_arrow.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_arrow)
	_tips_label = Label.new()
	_tips_label.position = Vector2(8, 46)
	_tips_label.add_theme_font_size_override("font_size", 8)
	_tips_label.add_theme_color_override("font_color", Color(0.7, 0.76, 0.62))
	_tips_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_tips_label.add_theme_constant_override("shadow_offset_x", 1)
	_tips_label.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_tips_label)
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.07, 0.9)
	sb.border_color = Color(0.3, 0.9, 1.0)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	_card.add_theme_stylebox_override("panel", sb)
	_card_text = Label.new()
	_card_text.add_theme_font_size_override("font_size", 9)
	_card_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_card_text)
	_card.visible = false
	layer.add_child(_card)


func _show_card(text: String, col: Color) -> void:
	_card_text.text = text
	_card_text.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.3))
	_card.visible = true
	_card.reset_size()
	_card.position = Vector2(240 - _card.size.x * 0.5, 70)
	_card_t = 4.5


func _update_hud(dt: float) -> void:
	var m := int(distance_ahead())
	var working := state == State.DELIVER
	_beam.visible = working
	_arrow.visible = working
	_tips_label.visible = delivered > 0
	if not working:
		_goal.text = "■ Tofu shop: stop on the ring to take an order" if m < 60 else ""
	else:
		var left := int(ceil(_par - _t))
		var clock := "%d:%02d" % [absi(left) / 60, absi(left) % 60]
		_goal.text = "▶ DELIVER to %s   %d m   %s%s" % [target_name, m, "-" if left < 0 else "", clock]
	if _hold > 0.0:
		_goal.text = ("Taking the order..." if not working else _goal.text + "   ■ hold...")
	# arrow at the top: points along the route (a spot ~30 m ahead on the best roads), relative to
	# where the car is facing; it swings round before a turn-off and points back if you overshoot
	_route_t -= dt
	if working and _route_t <= 0.0:
		_route_t = 0.15
		var r := _route.steer(car.position)
		_route_pt = r[0]
		_route_m = r[1]
	var aim_at := _route_pt if working else target
	if working and target_distance() < 25.0:
		aim_at = target   # last stretch: straight at the door
	var to := Vector2(aim_at.x - car.position.x, aim_at.z - car.position.z)
	var fwd := Vector2(-sin(car.heading), -cos(car.heading))
	_arrow.rotation = fwd.angle_to(to)
	_arrow.add_theme_color_override("font_color", Color(0.9, 0.62, 0.36) if state == State.PICKUP else Color(0.9, 0.88, 0.78))
	_tips_label.text = "TIPS ¥%d   (%d delivered)" % [tips, delivered]
	if _card_t > 0.0:
		_card_t -= dt
		if _card_t <= 0.0:
			_card.visible = false


## For the map: the road route from the car toward the current target, and the houses.
func route_path(max_m := 600.0) -> PackedVector3Array:
	return _route.path(car.position, max_m)


func house_spots() -> Array:
	var out := []
	for h in _houses:
		out.append(h["origin"])
	return out
