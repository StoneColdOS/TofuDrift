## Two giants brawling on the ridge: a blocky mech and a hunched kaiju, half-lost in the fog.
## Everything here is placeholder geometry; swap in real models later, keep the animation hooks.
class_name Giants
extends Node3D

signal impact(world_pos: Vector3)

const SIL := preload("res://shaders/silhouette.gdshader")
const CYCLE := 4.6

var _t := 0.0
var _mech: Node3D
var _mech_torso: Node3D
var _mech_arm_r: Node3D
var _mech_arm_l: Node3D
var _kaiju: Node3D
var _kaiju_body: Node3D
var _kaiju_jaw: Node3D
var _flash: MeshInstance3D
var _flash_life := 0.0
var _hit_done := false
var _jets: Array[Node3D] = []


func setup(center: Vector3, toward_center: Vector3) -> void:
	var side := Vector3(-toward_center.z, 0.0, toward_center.x)
	_mech = Node3D.new()
	_mech.position = center - side * 38.0
	add_child(_mech)
	_kaiju = Node3D.new()
	_kaiju.position = center + side * 38.0
	add_child(_kaiju)
	_face(_mech, side)
	_face(_kaiju, -side)
	_mech.scale = Vector3.ONE * 1.5     # ~85 m tall: towering over the ridge, whole body in frame
	_kaiju.scale = Vector3.ONE * 1.5
	_build_mech()
	_build_kaiju()
	_flash = _halo(Color(1.0, 0.55, 0.2), 120.0)
	_flash.visible = false
	add_child(_flash)
	for k in 2:
		var jet := Node3D.new()
		jet.add_child(_box(Vector3(4, 0.8, 1.2), Vector3.ZERO, _sil()))
		jet.add_child(_box(Vector3(1.2, 0.3, 5), Vector3(-0.4, 0, 0), _sil()))
		var blink := _halo(Color(1.0, 0.2, 0.2), 4.0)
		blink.position = Vector3(-2, 0, 0)
		jet.add_child(blink)
		add_child(jet)
		_jets.append(jet)
	set_meta("center", center)


func _face(n: Node3D, dir: Vector3) -> void:
	n.rotation.y = atan2(-dir.z, dir.x)   # local +X points at the opponent


func _sil(glow := Color.BLACK, energy := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SIL
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("glow_energy", energy)
	return m


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _halo(c: Color, size: float) -> MeshInstance3D:
	var h := Psx.halo(c, size, 1.2)
	(h.material_override as StandardMaterial3D).disable_fog = true
	return h


func _build_mech() -> void:
	var m := _sil()
	for x in [-5.0, 5.0]:
		_mech.add_child(_box(Vector3(6, 22, 7), Vector3(0, 11, x), m))
	_mech_torso = Node3D.new()
	_mech_torso.position.y = 24
	_mech.add_child(_mech_torso)
	_mech_torso.add_child(_box(Vector3(9, 5, 16), Vector3(0, 0, 0), m))
	_mech_torso.add_child(_box(Vector3(11, 16, 18), Vector3(0, 10, 0), m))
	_mech_torso.add_child(_box(Vector3(6, 6, 6), Vector3(0.5, 21, 0), m))
	_mech_torso.add_child(_box(Vector3(0.4, 1.3, 5), Vector3(3.7, 21.5, 0), _sil(Color(0.3, 0.9, 1.0), 2.5)))   # visor
	_mech_torso.add_child(_box(Vector3(0.6, 9, 0.6), Vector3(-1, 27, 2), m))                                       # antenna
	for s in [-1.0, 1.0]:
		_mech_torso.add_child(_box(Vector3(8, 6, 8), Vector3(0, 16, s * 13), m))
		var arm := Node3D.new()
		arm.position = Vector3(0, 15, s * 13)
		_mech_torso.add_child(arm)
		arm.add_child(_box(Vector3(5, 13, 5), Vector3(0, -7, 0), m))
		arm.add_child(_box(Vector3(6, 6, 6), Vector3(0, -15, 0), m))
		if s > 0.0:
			_mech_arm_r = arm
		else:
			_mech_arm_l = arm


func _build_kaiju() -> void:
	var m := _sil()
	for x in [-5.0, 5.0]:
		_kaiju.add_child(_box(Vector3(8, 14, 8), Vector3(-2, 7, x), m))
	_kaiju_body = Node3D.new()
	_kaiju_body.position = Vector3(-2, 14, 0)
	_kaiju.add_child(_kaiju_body)
	var torso := _box(Vector3(14, 22, 14), Vector3(2, 10, 0), m)
	torso.rotation.z = -0.35
	_kaiju_body.add_child(torso)
	for i in 5:   # dorsal spines
		var sp := _box(Vector3(2, 6 - i * 0.6, 2), Vector3(-3 - i * 1.2, 20 - i * 3.5, 0), m)
		sp.rotation.z = 0.4
		_kaiju_body.add_child(sp)
	var head := Node3D.new()
	head.position = Vector3(8, 21, 0)
	_kaiju_body.add_child(head)
	head.add_child(_box(Vector3(10, 6, 7), Vector3(3, 1, 0), m))
	for s in [-1.0, 1.0]:
		head.add_child(_box(Vector3(0.5, 0.9, 1.4), Vector3(8.1, 2, s * 2), _sil(Color(1.0, 0.25, 0.15), 3.0)))  # eyes
	_kaiju_jaw = Node3D.new()
	_kaiju_jaw.position = Vector3(0, -1.5, 0)
	head.add_child(_kaiju_jaw)
	_kaiju_jaw.add_child(_box(Vector3(9, 2, 6), Vector3(3.5, -0.5, 0), m))
	for s in [-1.0, 1.0]:
		_kaiju_body.add_child(_box(Vector3(3, 8, 3), Vector3(8, 10, s * 7), m))
	for i in 4:   # tail
		var seg := _box(Vector3(8, 6 - i, 6 - i), Vector3(-10 - i * 7, -6 - i * 2, 0), m)
		_kaiju_body.add_child(seg)


func _process(dt: float) -> void:
	_t += dt
	var p := fmod(_t, CYCLE)
	_mech_torso.rotation.z = sin(_t * 0.6) * 0.04
	_kaiju_body.rotation.z = sin(_t * 0.8 + 1.0) * 0.05
	_mech_arm_l.rotation.z = 0.5 + sin(_t * 0.9) * 0.15                     # guard up
	# right hook: wind up, swing, land, recover
	var arm := 0.0
	if p < 1.3:
		arm = -0.7 * smoothstep(0.0, 1.3, p)
	elif p < 1.55:
		arm = lerpf(-0.7, 1.55, smoothstep(1.3, 1.55, p))
	elif p < 2.6:
		arm = lerpf(1.55, 0.0, smoothstep(1.9, 2.6, p))
	_mech_arm_r.rotation.z = arm
	_mech_torso.rotation.y = -arm * 0.12
	# kaiju roars before the hit, reels after it
	_kaiju_jaw.rotation.z = -0.5 * clampf(1.0 - absf(p - 0.9) * 2.0, 0.0, 1.0)
	var reel := clampf(1.0 - (p - 1.55) * 1.2, 0.0, 1.0) if p >= 1.55 else 0.0
	_kaiju_body.rotation.z += 0.3 * reel
	if p >= 1.5 and not _hit_done:
		_hit_done = true
		var hit := _kaiju.to_global(Vector3(4, 36, 0))
		_flash.global_position = hit
		_flash_life = 1.0
		impact.emit(hit)
	if p < 1.0:
		_hit_done = false
	_flash_life = maxf(_flash_life - dt * 1.8, 0.0)
	_flash.visible = _flash_life > 0.0
	_flash.scale = Vector3.ONE * (0.6 + (1.0 - _flash_life) * 0.8)
	var c: Vector3 = get_meta("center")
	for k in _jets.size():
		var a := _t * (0.35 + k * 0.12) + k * 2.0
		var r := 70.0 + k * 25.0
		var j := _jets[k]
		j.global_position = c + Vector3(cos(a) * r * 1.8, 150.0 + k * 20.0 + sin(_t + k) * 4.0, sin(a) * r)
		j.rotation.y = -a - PI * 0.5
		j.get_child(2).visible = fmod(_t * 2.0 + k, 1.0) < 0.15
