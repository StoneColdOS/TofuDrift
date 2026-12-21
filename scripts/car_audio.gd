## The car's sound: a 4-cylinder engine (two synthesized loops, on and off throttle, pitched by
## a simple 5-speed gearbox model) and the radio. M / Start flips stations: 3 AM bump -> airy jungle -> jungle -> off.
class_name CarAudio
extends Node

const REC_RPM := 3000.0                      # the loops were recorded at this rpm
const IDLE := 900.0
const REDLINE := 6500.0
const GEAR_TOP: Array[float] = [8.4, 14.2, 20.0, 25.7, 32.5]   # m/s at redline in each gear

var car: Car
var _on: AudioStreamPlayer
var _off: AudioStreamPlayer
var _radio: AudioStreamPlayer
const STATIONS := ["res://assets/audio/bump.ogg", "res://assets/audio/jungle_airy.ogg", "res://assets/audio/jungle.ogg"]
const STATION_DB := [-8.0, -7.0, -9.0]     # the airy one is mixed quieter (more dynamics)
var _station := 0                          # index into STATIONS, or STATIONS.size() for off
const STATION_NAME := ["3 AM BUMP", "AIRY JUNGLE", "NIGHT JUNGLE"]
const STATION_FREQ := ["FM 88.5", "FM 91.7", "FM 104.3"]
var volume := 0.7                          # radio volume 0..1 (RB + up/down)
var _deck: Control                         # the in-dash display, shown while RB is held
var _deck_layer: CanvasLayer
var _deck_a := 0.0
var _idle: AudioStreamPlayer               # a real recorded idle, for when you're crawling or stopped
var _sfx: AudioStreamPlayer                # ignition / door / window / glass one-shots
var _sfx2: AudioStreamPlayer
var _whoosh: AudioStreamPlayer
var _ghost: AudioStreamPlayer3D            # a car you never see, passing somewhere in the fog
var _ghost_t := 60.0
var _ghost_dir := Vector3.ZERO
var _ghost_side := 1.0
var _ghost_life := 0.0
var _warm := 0.0                           # engine fades in after the ignition catches
var _was_air := false
var _gear := 0
var _rpm := IDLE
var _shift_t := 0.0                          # brief throttle cut while changing gear


func _ready() -> void:
	_on = _loop("res://assets/audio/engine_on.wav")
	_off = _loop("res://assets/audio/engine_off.wav")
	_radio = AudioStreamPlayer.new()
	add_child(_radio)
	if "--mute" in OS.get_cmdline_user_args():
		_station = STATIONS.size()
	_tune()
	_idle = _loop("res://assets/audio/sfx/idle.wav")
	_sfx = _one()
	_sfx2 = _one()
	_whoosh = _one()
	_ghost = AudioStreamPlayer3D.new()
	_ghost.stream = load("res://assets/audio/sfx/driveby.ogg")
	_ghost.unit_size = 14.0
	_ghost.max_distance = 140.0
	_ghost.volume_db = -6.0
	_ghost.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	_ghost.top_level = true
	add_child(_ghost)
	_ghost_t = randf_range(45.0, 90.0)
	_deck_layer = CanvasLayer.new()
	_deck_layer.layer = 61
	add_child(_deck_layer)
	_deck = Control.new()
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck.visible = false
	_deck.draw.connect(_draw_deck)
	_deck_layer.add_child(_deck)
	car.shifted.connect(func(_g: int): play("door", -22.0, 2.4))   # the clunk of the lever
	_on.play()
	_off.play()
	_idle.play()
	play("ignition", -6.0)                  # turn the key


func _one() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


## One-shot car sounds: ignition, door, window, glass.
func play(what: String, db := 0.0, pitch := 1.0) -> void:
	var p := _sfx if not _sfx.playing else _sfx2
	p.stream = load("res://assets/audio/sfx/%s.ogg" % what)
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Swapping cars: door shuts, key turns.
func swapped() -> void:
	play("door", -4.0)
	_warm = -0.5
	get_tree().create_timer(0.45).timeout.connect(func(): play("ignition", -7.0))


## A thump against a guardrail; a really hard one takes a window with it.
func hit(speed_into: float) -> void:
	if speed_into > 11.0:
		play("glass", -5.0)
	play("door", lerpf(-16.0, -4.0, clampf((speed_into - 2.0) / 9.0, 0.0, 1.0)), randf_range(0.7, 0.85))


func _loop(path: String) -> AudioStreamPlayer:
	var s: AudioStreamWAV = load(path)        # looping is set in the .import (uncompressed, so no seam)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	return p


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("radio"):
		_station = (_station + 1) % (STATIONS.size() + 1)
		_tune()


## Hold RB: the dash radio lights up. Left/right change the song, up/down the volume.
func _deck_input(dt: float) -> void:
	var held := Input.is_action_pressed("radio_hold")
	_deck_a = move_toward(_deck_a, 1.0 if held else 0.0, dt * 8.0)
	_deck.visible = _deck_a > 0.01
	if not _deck.visible:
		return
	if held:
		var n := STATIONS.size() + 1
		if Input.is_action_just_pressed("board_take"):
			_station = (_station + 1) % n
			_tune()
		if Input.is_action_just_pressed("board"):
			_station = (_station - 1 + n) % n
			_tune()
		var dv := 0.0
		if Input.is_action_just_pressed("board_up"):
			dv = 0.1
		if Input.is_action_just_pressed("board_down"):
			dv = -0.1
		if dv != 0.0:
			volume = clampf(snappedf(volume + dv, 0.1), 0.0, 1.0)
			if _station < STATIONS.size():
				_radio.volume_db = STATION_DB[_station] + linear_to_db(maxf(volume, 0.001))
	var sc := InputSetup.ui_scale()
	_deck_layer.scale = Vector2(sc, sc)
	var vs := _deck.get_viewport_rect().size / sc
	_deck.size = Vector2(212, 44)
	_deck.position = Vector2(vs.x * 0.5 - 106.0, vs.y - 132.0)   # over the car, clear of the codec and the food box
	_deck.modulate.a = _deck_a
	_deck.queue_redraw()


## A black plastic head unit with a recessed amber LCD, text only.
func _draw_deck() -> void:
	var f := ThemeDB.fallback_font
	var r := Rect2(Vector2.ZERO, _deck.size)
	_deck.draw_rect(r, Color(0.06, 0.06, 0.07))
	_deck.draw_rect(r, Color(0.25, 0.25, 0.27), false, 1.0)
	for x in [9.0, 203.0]:
		_deck.draw_circle(Vector2(x, 22), 5.0, Color(0.16, 0.16, 0.17))
		_deck.draw_circle(Vector2(x, 22), 2.0, Color(0.3, 0.3, 0.32))
	_deck.draw_rect(Rect2(18, 5, 176, 34), Color(0.1, 0.06, 0.02))
	var amber := Color(1.0, 0.62, 0.15)
	var dim := Color(0.35, 0.2, 0.05)
	var on := _station < STATIONS.size()
	var freq: String = STATION_FREQ[_station] if on else "----"
	var title: String = STATION_NAME[_station] if on else "RADIO OFF"
	_deck.draw_string(f, Vector2(24, 18), freq, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, amber)
	_deck.draw_string(f, Vector2(82, 18), title, HORIZONTAL_ALIGNMENT_LEFT, 108, 10, amber)
	_deck.draw_string(f, Vector2(24, 33), "VOL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, amber)
	for k in 10:
		var lit := float(k) < volume * 10.0 - 0.01
		_deck.draw_rect(Rect2(46 + k * 7, 26 + (9 - k) * 0.4, 5, 7 - (9 - k) * 0.4), amber if lit else dim)
	_deck.draw_string(f, Vector2(122, 33), "◀▶ song  ▲▼ vol", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim.lightened(0.4))


## Switch to the current station (or silence), with a quick dip so it doesn't cut hard.
func _tune() -> void:
	if _station >= STATIONS.size():
		create_tween().tween_property(_radio, "volume_db", -60.0, 0.3)
		return
	var m: AudioStreamOggVorbis = load(STATIONS[_station])
	m.loop = true
	_radio.stream = m
	_radio.volume_db = -30.0
	_radio.play()
	create_tween().tween_property(_radio, "volume_db", STATION_DB[_station] + linear_to_db(maxf(volume, 0.001)), 0.6)


func _process(dt: float) -> void:
	if car == null:
		return
	_deck_input(dt)
	var f := absf(car.speed)
	var thr := car.throttle_in
	# gearbox: up near redline, down when it lugs
	var r: float = f / GEAR_TOP[_gear] * REDLINE
	if r > REDLINE * 0.92 and _gear < GEAR_TOP.size() - 1:
		_gear += 1
		_shift_t = 0.18
	elif _gear > 0 and f / GEAR_TOP[_gear - 1] * REDLINE < REDLINE * 0.62:
		_gear -= 1
	var want: float = maxf(IDLE + thr * 300.0, f / GEAR_TOP[_gear] * REDLINE)
	if car.manual and not car.ai:   # your gearbox, your revs
		want = car.rpm
		thr = thr if car._shift_cut <= 0.0 else 0.0
	# wheelspin: sliding on the gas, or in the air, the revs flare up
	want += car.drift_amount * thr * 1600.0
	if car.airborne:
		want = lerpf(want, REDLINE * 0.9, thr)
	want = minf(want, REDLINE)
	_shift_t = maxf(_shift_t - dt, 0.0)
	if _shift_t > 0.0:
		thr = 0.0
	_rpm = lerpf(_rpm, want, 1.0 - exp(-(9.0 if want > _rpm else 5.0) * dt))
	if _rpm > REDLINE * 0.98 and thr > 0.5:   # bouncing off the limiter
		_rpm -= 350.0
	var pitch := _rpm / REC_RPM
	_on.pitch_scale = pitch
	_off.pitch_scale = pitch
	_warm = minf(_warm + dt / 1.4, 1.0)
	var warm := clampf(_warm - 0.6, 0.0, 0.4) / 0.4          # engine comes in as the ignition catches
	# the recorded idle carries the low revs; the synth takes over as they climb
	var lo := 1.0 - clampf((_rpm - IDLE - 300.0) / 1400.0, 0.0, 1.0)
	_idle.pitch_scale = clampf(_rpm / IDLE, 0.8, 1.9)
	_idle.volume_db = -11.0 + linear_to_db(maxf(lo * warm, 0.0001))
	var hi := maxf(1.0 - lo, 0.0001) * warm
	_air_whoosh(f)
	_ghost_car(dt)
	var load_on := clampf(thr, 0.0, 1.0)
	var level := lerpf(-26.0, -15.0, clampf((_rpm - IDLE) / (REDLINE - IDLE), 0.0, 1.0))
	_on.volume_db = level + linear_to_db(maxf(load_on, 0.001)) * 0.5 + linear_to_db(hi)
	_off.volume_db = level - 3.0 + linear_to_db(maxf(1.0 - load_on, 0.001)) * 0.5 + linear_to_db(hi)


## Wind rush when you launch off a crest at speed.
func _air_whoosh(f: float) -> void:
	if car.airborne and not _was_air and f > 18.0 and not _whoosh.playing:
		_whoosh.stream = load("res://assets/audio/sfx/swoosh.ogg")
		_whoosh.volume_db = -10.0
		_whoosh.pitch_scale = randf_range(0.85, 1.05)
		_whoosh.play()
	_was_air = car.airborne


## Every minute or two, an unseen car passes somewhere out in the fog. Never there when you look.
func _ghost_car(dt: float) -> void:
	if _ghost_life > 0.0:
		_ghost_life -= dt
		_ghost.global_position += _ghost_dir * 32.0 * dt
		return
	_ghost_t -= dt
	if _ghost_t > 0.0:
		return
	_ghost_t = randf_range(70.0, 150.0)
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	_ghost_dir = -fwd if randf() < 0.6 else fwd
	_ghost_life = 3.6
	_ghost.global_position = car.global_position + side * randf_range(18.0, 30.0) - _ghost_dir * 55.0 + Vector3.UP
	_ghost.pitch_scale = randf_range(0.85, 1.05)
	_ghost.play()
