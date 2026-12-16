## The delivery loop: pick up at the tofu shop, drive the order to a customer's house, stop on the
## ring by their door, get tipped on how the food looks and how fast you were, head back. Repeat.
## A light beam marks where to go (warm = shop, blue = customer); the HUD shows distance and time.
class_name Delivery
extends Node3D

enum State { PICKUP, DELIVER }

const HOUSE_MODELS := [
	# [scene, front (m from origin to the front wall), back, x min, x max]
	[preload("res://assets/buildings/timber_house.glb"), 3.08, 2.77, -3.74, 3.88],
	[preload("res://assets/buildings/corrugated_house.glb"), 3.39, 4.63, -2.68, 2.82],
	[preload("res://assets/buildings/plaster_cottage.glb"), 3.10, 3.76, -2.65, 2.84],
]
## [road sample, model, family]: on the open (lamp) side, clear of the retaining walls
const HOUSES := [
	[52, 0, "Kuroda"], [150, 2, "Sato"], [196, 1, "Ishikawa"],
	[240, 0, "Mori"], [345, 2, "Hayashi"], [380, 1, "Nakano"],
]
const APRON := 3.0          # forecourt between road edge and house front
const ZONE_R := 4.2         # stop inside this radius (generous: it's a handoff, not parking)...
const STOP_SPEED := 2.0     # ...below this speed (m/s)...
const HOLD := 0.7           # ...for this long
const BASE_TIP := {"bento": 500, "ramen": 600}
const COND_MULT := [1.0, 0.75, 0.4, 0.0]
const REACTIONS := [
	["Still warm! You're a lifesaver.", "Perfect. Same time tomorrow?", "...You drive like a ghost. Thanks."],
	["Bit jostled, but it's fine.", "Smells great. Thanks.", "Hm. It'll do."],
	["...Did you roll the car?", "It's all on one side.", "I asked for soup, not abstract art."],
	["What... is this.", "I'm calling the shop.", "No tip. No words."],
]

var road            # NightRoad
var car: Car
var food: FoodBox
var codec           # Codec
var hazards: Hazards

var state := State.PICKUP
var target := Vector3.ZERO      # zone centre on the ground
var target_i := 0               # road sample of the target
var target_name := ""
var tips := 0
var delivered := 0

var _shop_zone := Vector3.ZERO
var _houses: Array = []         # {zone, i, name}
var _house_idx := -1
var _kinds := ["ramen", "bento"]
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
var _loop_len := 1.0


func build(layer: CanvasLayer) -> void:
	_loop_len = 0.0
	for i in road.SAMPLES:
		_loop_len += road.pts[i].distance_to(road.pts[(i + 1) % road.SAMPLES])
	# the shop's forecourt
	_shop_zone = _zone_at(road.SHOP_AT)
	for h in HOUSES:
		_place_house(h[0], HOUSE_MODELS[h[1]], h[2])
	_beam = _make_beam()
	add_child(_beam)
	_ring = _make_ring()
	add_child(_ring)
	_hud(layer)
	_go_pickup()


## Ground point on the apron in front of a building at sample i (lamp side = -right).
func _zone_at(i: int) -> Vector3:
	return road.pts[i] - road._right(i) * (road.ROAD_WIDTH * 0.5 + 0.6)   # half on the shoulder: room to pull up


func _place_house(i: int, model: Array, family: String) -> void:
	var right: Vector3 = road._right(i)
	var front: float = model[1]
	var back: float = model[2]
	var pos: Vector3 = road.pts[i] - right * (road.ROAD_WIDTH * 0.5 + APRON + front)
	var xf := Transform3D(Basis.looking_at(-right, Vector3.UP), pos)   # local +Z (front) faces the road
	var h: Node3D = (model[0] as PackedScene).instantiate()
	h.transform = xf
	add_child(h)
	Psx.convert_tree(h)
	for m in h.find_children("light_*", "", true, false):
		var l := OmniLight3D.new()
		if String(m.name).begins_with("light_lamp"):
			l.light_color = Color(1.0, 0.78, 0.5)
			l.light_energy = 2.2
			l.omni_range = 6.0
			l.position = Vector3(0, -0.3, 0.6)
			m.add_child(Psx.halo(Color(1.0, 0.75, 0.45), 0.7, 1.0))
		else:
			l.light_color = Color(1.0, 0.75, 0.45)
			l.light_energy = 1.2
			l.omni_range = 4.0
			l.position = Vector3(0, 0, 0.8)
		l.omni_attenuation = 0.8
		m.add_child(l)
	# solid footprint
	var mid := (front - back) * 0.5   # box centre along local z
	var cx: float = (model[3] + model[4]) * 0.5
	var box_xf := Transform3D(xf.basis, xf * Vector3(cx, 0, mid))
	hazards.add_box(box_xf, Vector2((model[4] - model[3]) * 0.5, (front + back) * 0.5))
	_houses.append({"zone": _zone_at(i), "i": i, "name": family, "origin": pos})


## Positions other things should keep clear of (trees).
func footprints() -> Array:
	return _houses.map(func(h): return h["origin"])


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
	state = State.PICKUP
	_set_target(_shop_zone, road.SHOP_AT, "the tofu shop", Color(1.0, 0.65, 0.3))
	food.clear()


## Start already carrying (demo captures with --food=...).
func start_carrying(kind: String) -> void:
	_kinds = [kind, "bento" if kind == "ramen" else "ramen"]
	_pick_up()


func _pick_up() -> void:
	var kind: String = _kinds[_orders % _kinds.size()]
	_orders += 1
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
	_set_target(h["zone"], h["i"], "the %s house" % h["name"], Color(0.4, 0.85, 1.0))
	_t = 0.0
	_par = _distance_to(h["i"]) / 15.0 + 12.0
	codec.interrupt("general", "Order up. %s for the %s place. Don't keep them waiting." % [kind.capitalize(), h["name"]])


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
	delivered += 1
	var lines: Array = REACTIONS[cond]
	var quote: String = lines[randi() % lines.size()]
	var bonus_txt := ""
	if speed_bonus > 0:
		bonus_txt = "  (+¥%d quick)" % speed_bonus
	elif speed_bonus < 0:
		bonus_txt = "  (¥%d late)" % speed_bonus
	_show_card("%s HOUSE   %s %s\n\"%s\"\nTip ¥%d%s" % [h["name"].to_upper(), food.kind.to_upper(), FoodBox.STAGES[cond], quote, tip, bonus_txt],
		FoodBox.STAGE_COL[cond])
	_go_pickup()


func _set_target(p: Vector3, i: int, label: String, col: Color) -> void:
	target = p
	target_i = i
	target_name = label
	_beam.position = p
	_ring.position = p + Vector3.UP * 0.06
	for mi in _beam.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		m.albedo_color = Color(col.r, col.g, col.b, m.albedo_color.a)
	var rm := _ring.material_override as StandardMaterial3D
	rm.albedo_color = Color(col.r, col.g, col.b, rm.albedo_color.a)


## Metres along the road from the car to sample i (always forward: it's a loop).
func _distance_to(i: int) -> float:
	var ci: int = road._nearest(car.position)
	var steps := posmod(i - ci, road.SAMPLES)
	return _loop_len * float(steps) / road.SAMPLES


## Straight-line distance from the car to the ring's centre.
func target_distance() -> float:
	return Vector2(car.position.x - target.x, car.position.z - target.z).length()


func distance_ahead() -> float:
	return _distance_to(target_i)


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
	_goal.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_goal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_goal.add_theme_constant_override("shadow_offset_x", 1)
	_goal.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_goal)
	_tips_label = Label.new()
	_tips_label.position = Vector2(8, 46)
	_tips_label.add_theme_font_size_override("font_size", 8)
	_tips_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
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
	if state == State.PICKUP:
		_goal.text = "▶ PICK UP at %s   %d m" % [target_name, m]
	else:
		var left := int(ceil(_par - _t))
		var clock := "%d:%02d" % [absi(left) / 60, absi(left) % 60]
		_goal.text = "▶ DELIVER to %s   %d m   %s%s" % [target_name, m, "-" if left < 0 else "", clock]
	if _hold > 0.0:
		_goal.text += "   ■ hold..."
	_tips_label.text = "TIPS ¥%d   (%d delivered)" % [tips, delivered]
	if _card_t > 0.0:
		_card_t -= dt
		if _card_t <= 0.0:
			_card.visible = false
