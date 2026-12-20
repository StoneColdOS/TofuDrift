## The car's sound: a 4-cylinder engine (two synthesized loops, on and off throttle, pitched by
## a simple 5-speed gearbox model) and the radio playing jungle. M / Start turns the radio off and on.
class_name CarAudio
extends Node

const REC_RPM := 3000.0                      # the loops were recorded at this rpm
const IDLE := 900.0
const REDLINE := 7200.0
const GEAR_TOP: Array[float] = [8.0, 13.5, 19.0, 24.5, 31.0]   # m/s at redline in each gear

var car: Car
var _on: AudioStreamPlayer
var _off: AudioStreamPlayer
var _radio: AudioStreamPlayer
var _radio_on := true
var _gear := 0
var _rpm := IDLE
var _shift_t := 0.0                          # brief throttle cut while changing gear


func _ready() -> void:
	_on = _loop("res://assets/audio/engine_on.wav")
	_off = _loop("res://assets/audio/engine_off.wav")
	_radio = AudioStreamPlayer.new()
	var m: AudioStreamOggVorbis = load("res://assets/audio/jungle.ogg")
	m.loop = true
	_radio.stream = m
	_radio.volume_db = -9.0
	add_child(_radio)
	if "--mute" not in OS.get_cmdline_user_args():
		_radio.play()
	_on.play()
	_off.play()


func _loop(path: String) -> AudioStreamPlayer:
	var s: AudioStreamWAV = load(path)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = s.data.size() / 2           # 16-bit mono: frames = bytes / 2
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	return p


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("radio"):
		_radio_on = not _radio_on
		var tw := create_tween()
		if _radio_on:
			if not _radio.playing:
				_radio.play()
			tw.tween_property(_radio, "volume_db", -9.0, 0.4)
		else:
			tw.tween_property(_radio, "volume_db", -60.0, 0.4)


func _process(dt: float) -> void:
	if car == null:
		return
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
	var load_on := clampf(thr, 0.0, 1.0)
	var level := lerpf(-14.0, -4.0, clampf((_rpm - IDLE) / (REDLINE - IDLE), 0.0, 1.0))
	_on.volume_db = level + linear_to_db(maxf(load_on, 0.001)) * 0.5
	_off.volume_db = level - 3.0 + linear_to_db(maxf(1.0 - load_on, 0.001)) * 0.5
