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
	["summit", Vector3(-30, 0, -778), 1.0, 2, "Kimura"],
	["summit", Vector3(62, 0, -786), 1.0, 1, "Fujita"],
	["pass", Vector3(-110, 0, -705), 1.0, 0, "Saito"],
	["river", Vector3(273, 0, -392), 1.0, 2, "Ueda"],
	["river", Vector3(261, 0, -462), 1.0, 1, "Okada"],
	["river", Vector3(250, 0, -515), -1.0, 0, "Endo"],
]
## Which town each house belongs to (by name); anything not listed is out in the country.
const TOWN_OF := {"Kuroda": "Akiyama", "Sato": "Akiyama", "Ishikawa": "Akiyama", "Mori": "Akiyama",
	"Hoshizora Inn": "Hoshizora", "Kimura": "Hoshizora", "Fujita": "Hoshizora", "Saito": "Hoshizora",
	"Nakano": "Kawabe", "Ueda": "Kawabe", "Okada": "Kawabe", "Endo": "Kawabe"}
const APRON := 3.0          # forecourt between road edge and house front
const ZONE_R := 4.2         # stop inside this radius (generous: it's a handoff, not parking)...
const STOP_SPEED := 2.0     # ...below this speed (m/s)...
const HOLD := 0.7           # ...for this long
## Touchier orders tip better: the cake and the teas pay the most.
const BASE_TIP := {"bento": 500, "ramen": 600, "tofu": 450, "takoyaki": 550, "gyoza": 500, "drinks": 650, "dessert": 800,
	"onigiri": 400, "sushi": 750, "karaage": 450, "dango": 550}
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
const NOWHERE := Vector3(100000, 0, 100000)
var target := NOWHERE           # zone centre on the ground (NOWHERE while you're free)
var target_name := ""
var tips := 0
var delivered := 0

var _houses: Array = []         # {zone, i, name}
var _kinds := ["ramen", "bento", "takoyaki", "tofu", "drinks", "gyoza", "dessert", "onigiri", "sushi", "karaage", "dango"]
var _last_kind := ""
var _forced := ""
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
var _arrow: RouteArrow
var _route := RouteGuide.new()   # road-graph directions for the arrow
var _route_m := 0.0               # metres to the door by road
var _route_pt := Vector3.ZERO     # where the arrow points (a little way along the route)
var _route_t := 0.0


func build(layer: CanvasLayer) -> void:
	for h in HOUSES:
		_place_house(h)
	_beam = _make_beam()
	add_child(_beam)
	_ring = _make_ring()
	add_child(_ring)
	_hud(layer)
	_phone_ui(layer)
	food.clear()
	food.visible = false
	_refresh_offers()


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
	_offers_t -= dt
	if _offers_t <= 0.0 or _offers.size() < OFFERS:
		_refresh_offers()
	_phone_input()
	if not job.is_empty():
		var d := Vector2(car.position.x - target.x, car.position.z - target.z).length()
		var slow := car.vel.length() < STOP_SPEED
		if d < ZONE_R and slow:
			_hold += dt
			if _hold >= HOLD:
				_hold = 0.0
				_arrive()
		else:
			_hold = 0.0
	_update_hud(dt)
	_update_phone()
	# beam and ring pulse
	var pulse := 0.75 + 0.25 * sin(_t * 4.0)
	_beam.scale = Vector3(1, 1, 1) * (0.9 + 0.1 * pulse)
	(_ring.material_override as StandardMaterial3D).albedo_color.a = 0.35 + 0.35 * pulse + (0.3 if _hold > 0.0 else 0.0)


# ---------------------------------------------------------------- jobs

## What each kitchen cooks.
const MENUS := {"Tofu Shop": ["tofu", "bento", "onigiri", "dango", "drinks"],
	"Hoshizora Ramen": ["ramen", "gyoza", "karaage", "drinks"],
	"Kawabe Takoyaki": ["takoyaki", "sushi", "dessert", "karaage"]}
const OFFERS := 4
const KIND_LABEL := {"food": "FOOD", "grocery": "GROCERY", "parcel": "PARCEL"}

var job := {}                     # the job you're on (empty: free to cruise)
var _stop := 0                    # which pickup stop is next
var _offers: Array = []
var _offers_t := 0.0
var _sel := 0
var _phone_open := false
var _phone: PanelContainer
var _phone_text: RichTextLabel


func _shops(role: String) -> Array:
	return world.shop_spots.filter(func(sp): return sp["role"] == role)


func _house_town(h: Dictionary) -> String:
	return TOWN_OF.get(h["name"], "the hills")


func _where(h: Dictionary) -> String:
	return h["name"] if h["name"].ends_with("Inn") else "%s house" % h["name"]


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _make_offer() -> Dictionary:
	var roll := randf()
	var h: Dictionary = _houses[randi() % _houses.size()]
	if roll < 0.45:
		var kitchens := _shops("food")
		var sp: Dictionary = kitchens[randi() % kitchens.size()]
		var menu: Array = MENUS.get(sp["name"], _kinds)
		var kind: String = menu[randi() % menu.size()]
		var dist := _flat(sp["zone"], h["zone"]) * 1.3
		return {"type": "food", "kind": kind, "stops": [sp], "drop": h, "dist": dist,
			"pay": int(round((BASE_TIP[kind] + dist * 0.35) / 10.0)) * 10,
			"title": "%s from %s" % [kind.capitalize(), sp["name"]]}
	elif roll < 0.75:
		var stores := _shops("grocery")
		stores.shuffle()
		var n := mini(2 + randi() % 2, stores.size())
		var first: Dictionary = stores[0]
		stores.sort_custom(func(x, y): return _flat(x["zone"], first["zone"]) < _flat(y["zone"], first["zone"]))
		var stops := stores.slice(0, n)
		if randf() < 0.4 and n > 1:   # now and then one of the stops is over in another town
			var far := _shops("grocery").filter(func(x): return x["town"] != first["town"])
			if not far.is_empty():
				stops[n - 1] = far[randi() % far.size()]
		var dist := 0.0
		for k in range(1, stops.size()):
			dist += _flat(stops[k - 1]["zone"], stops[k]["zone"]) * 1.3
		dist += _flat(stops[stops.size() - 1]["zone"], h["zone"]) * 1.3
		return {"type": "grocery", "stops": stops, "drop": h, "dist": dist,
			"pay": int(round((150 * stops.size() + dist * 0.3) / 10.0)) * 10,
			"title": "Grocery run: %d stops" % stops.size()}
	var posts := _shops("post")
	var po: Dictionary = posts[randi() % posts.size()]
	var away := _houses.filter(func(x): return _house_town(x) != po["town"])
	if not away.is_empty():
		h = away[randi() % away.size()]
	var pd := _flat(po["zone"], h["zone"]) * 1.3
	return {"type": "parcel", "stops": [po], "drop": h, "dist": pd,
		"pay": int(round((150 + pd * 0.55) / 10.0)) * 10,
		"title": "Parcel from %s" % po["name"]}


func _refresh_offers() -> void:
	_offers_t = 75.0
	while _offers.size() < OFFERS:
		_offers.append(_make_offer())
	if _offers_t > 0.0 and randf() < 0.5 and job.is_empty() and not _phone_open:
		_offers[randi() % _offers.size()] = _make_offer()   # the board turns over now and then


func _accept(o: Dictionary) -> void:
	job = o
	_stop = 0
	_offers.erase(o)
	_t = 0.0
	food.clear()
	food.visible = false
	_go_to_stop()
	var who := "general" if randf() < 0.5 else "captain"
	match o["type"]:
		"food":
			var warn: String = {"drinks": " Lids are loose.", "dessert": " Gently.", "takoyaki": " They roll.", "tofu": " It breaks if you look at it.",
				"sushi": " The fish slides off the rice.", "dango": " Skewers roll."}.get(o["kind"], "")
			codec.interrupt(who, "%s is up at %s, for the %s.%s" % [String(o["kind"]).capitalize(), o["stops"][0]["name"], _where(o["drop"]), warn])
		"grocery":
			codec.interrupt(who, "Shopping list for the %s. %d stops. Don't forget the eggs." % [_where(o["drop"]), o["stops"].size()])
		"parcel":
			codec.interrupt(who, "Parcel at %s, going to %s. Long way. Pays well." % [o["stops"][0]["name"], _house_town(o["drop"])])


func _go_to_stop() -> void:
	state = State.PICKUP
	var sp: Dictionary = job["stops"][_stop]
	var verb: String = {"food": "PICK UP at", "grocery": "SHOP at", "parcel": "COLLECT at"}[job["type"]]
	_set_target(sp["zone"], "%s %s" % [verb, sp["name"]], Color(1.0, 0.65, 0.3))
	_aim()


func _aim() -> void:
	if _route.pos.is_empty():
		_route.build(world.roads)
	_route.aim(target)
	_route_t = 0.0
	var r := _route.steer(car.position)
	_route_m = r[1]
	_route_pt = r[0]


## Pulled up at the current stop.
func _arrive() -> void:
	if car.audio:
		car.audio.play("window", -8.0)       # window down, hand it over, window up
	if state == State.PICKUP:
		_stop += 1
		if _stop < job["stops"].size():
			_show_card("GOT IT  (%d / %d)" % [_stop, job["stops"].size()], Color(1.0, 0.75, 0.4))
			_go_to_stop()
			return
		var h: Dictionary = job["drop"]
		state = State.DELIVER
		_set_target(h["zone"], "DELIVER to the %s" % _where(h), Color(0.4, 0.85, 1.0))
		_aim()
		_t = 0.0
		_par = _route_m * 1.15 / 12.0 + 20.0
		if job["type"] == "food":
			food.new_order(job["kind"])
			food.visible = true
	else:
		_deliver()


## Start already carrying (demo captures with --food=...).
func start_carrying(kind: String) -> void:
	var o := _make_offer()
	while o["type"] != "food":
		o = _make_offer()
	o["kind"] = kind
	_accept(o)
	_stop = job["stops"].size() - 1
	state = State.PICKUP
	_arrive()


func _deliver() -> void:
	var h: Dictionary = job["drop"]
	var pay: int = job["pay"]
	var head := "%s   %s" % [_where(h).to_upper(), KIND_LABEL[job["type"]]]
	var lines := ""
	var col := Color(0.6, 1.0, 0.7)
	if job["type"] == "food":
		var cond: int = food.stage
		pay = int(round(pay * COND_MULT[cond] / 10.0)) * 10
		var bonus := 0
		if cond < 3:
			var spare := clampf((_par - _t) / _par, -0.5, 0.5)
			bonus = int(round(BASE_TIP[food.kind] * 0.4 * spare / 10.0)) * 10
		pay = maxi(pay + bonus, 0)
		var quotes: Array = REACTIONS[cond]
		lines = "%s %s\n\"%s\"\n" % [food.kind.to_upper(), FoodBox.STAGES[cond], quotes[randi() % quotes.size()]]
		if bonus != 0:
			lines += "(%s¥%d %s)  " % ["+" if bonus > 0 else "", bonus, "quick" if bonus > 0 else "late"]
		col = FoodBox.STAGE_COL[cond]
	elif job["type"] == "grocery":
		var spare := clampf((_par - _t) / _par, -0.5, 0.5)
		var bonus := int(round(pay * 0.3 * spare / 10.0)) * 10
		pay += bonus
		lines = "\"%s\"\n" % ["Everything's here. Even the eggs.", "You got the right milk!", "Thank you, I couldn't get out tonight."][randi() % 3]
	else:
		lines = "\"%s\"\n" % ["All the way from %s? Thank you." % job["stops"][0]["town"], "Finally. It's been weeks.", "...Is it ticking? It's fine."][randi() % 3]
	tips += pay
	delivered += 1
	_show_card("%s\n%sPaid ¥%d" % [head, lines, pay], col)
	job = {}
	target = NOWHERE
	state = State.PICKUP
	food.clear()
	food.visible = false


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
	_arrow = RouteArrow.new()
	_arrow.delivery = self
	_arrow.car = car
	_arrow.world = world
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
	var on_job := not job.is_empty()
	_beam.visible = on_job
	_ring.visible = on_job
	_arrow.visible = on_job
	_tips_label.visible = true
	if not on_job:
		_goal.text = "▲ Jobs on your phone (D-pad up / P)" if not _phone_open else ""
	else:
		var step := ""
		if state == State.PICKUP and job["stops"].size() > 1:
			step = " (%d/%d)" % [_stop + 1, job["stops"].size()]
		_goal.text = "▶ %s%s   %d m" % [target_name, step, m]
		if state == State.DELIVER and job["type"] != "parcel":
			var left := int(ceil(_par - _t))
			_goal.text += "   %s%d:%02d" % ["-" if left < 0 else "", absi(left) / 60, absi(left) % 60]
	if _hold > 0.0:
		_goal.text += "   ■ hold..."
	_route_t -= dt
	if on_job and _route_t <= 0.0:
		_route_t = 0.15
		var r := _route.steer(car.position)
		_route_pt = r[0]
		_route_m = r[1]
	_arrow.col = Color(0.95, 0.66, 0.36) if state == State.PICKUP else Color(0.93, 0.9, 0.8)
	_tips_label.text = "¥%d   (%d jobs)" % [tips, delivered]
	if _card_t > 0.0:
		_card_t -= dt
		if _card_t <= 0.0:
			_card.visible = false


# ---------------------------------------------------------------- the phone

func _phone_ui(layer: CanvasLayer) -> void:
	_phone = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.05, 0.92)
	sb.border_color = Color(0.55, 0.62, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(6)
	_phone.add_theme_stylebox_override("panel", sb)
	_phone_text = RichTextLabel.new()
	_phone_text.bbcode_enabled = true
	_phone_text.fit_content = true
	_phone_text.scroll_active = false
	_phone_text.custom_minimum_size = Vector2(210, 0)
	_phone_text.add_theme_font_size_override("normal_font_size", 8)
	_phone_text.add_theme_font_size_override("bold_font_size", 9)
	_phone.add_child(_phone_text)
	_phone.visible = false
	layer.add_child(_phone)


func _phone_input() -> void:
	if Input.is_action_just_pressed("phone"):
		_phone_open = not _phone_open
		if car.audio:
			car.audio.play("door", -26.0, 2.2)          # a little click
	if not _phone_open:
		return
	if not job.is_empty():
		if Input.is_action_just_pressed("phone_ok"):   # drop the job
			job = {}
			target = NOWHERE
			food.clear()
			food.visible = false
			_phone_open = false
		return
	if Input.is_action_just_pressed("phone_next"):
		_sel = (_sel + 1) % maxi(_offers.size(), 1)
	if Input.is_action_just_pressed("phone_prev"):
		_sel = (_sel - 1 + _offers.size()) % maxi(_offers.size(), 1)
	if Input.is_action_just_pressed("phone_ok") and not _offers.is_empty():
		_accept(_offers[clampi(_sel, 0, _offers.size() - 1)])
		_phone_open = false


func _update_phone() -> void:
	_phone.visible = _phone_open
	if not _phone_open:
		return
	var t := "[b][color=#c8d0b0]KAMI JOBS[/color][/b]   [color=#8a9078]%s[/color]\n" % ("on a job" if not job.is_empty() else "%d near you" % _offers.size())
	if not job.is_empty():
		t += "\n[color=#f0e0b0]%s[/color]\n%s\nPays about ¥%d\n\n[color=#c08060]▼ drop this job[/color]" % [job["title"], target_name, job["pay"]]
	else:
		for k in _offers.size():
			var o: Dictionary = _offers[k]
			var c := "#ffe6a8" if k == _sel else "#9aa088"
			var mark := "▶ " if k == _sel else "   "
			t += "[color=%s]%s%s  %s  ¥%d[/color]\n" % [c, mark, KIND_LABEL[o["type"]], o["title"], o["pay"]]
			t += "[color=%s]      → %s, %s  ·  %.1f km[/color]\n" % [c, _where(o["drop"]), _house_town(o["drop"]), o["dist"] / 1000.0]
		t += "\n[color=#8a9078]◀ ▶ choose   ▼ take it   ▲ close[/color]"
	_phone_text.text = t
	_phone.reset_size()
	var w: float = get_viewport().get_visible_rect().size.x / InputSetup.ui_scale()
	_phone.position = Vector2(w - _phone.size.x - 8.0, 70.0)


## For the map: the road route from the car toward the current target, and the houses.
func route_path(max_m := 600.0) -> PackedVector3Array:
	return _route.path(car.position, max_m)


func house_spots() -> Array:
	var out := []
	for h in _houses:
		out.append(h["origin"])
	return out
