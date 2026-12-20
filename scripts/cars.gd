## The garage: every car you can drive, and which one you're in. Press X (C on keyboard) to swap.
## Each entry: model file, a display name, paint tuning, where the driver sits, and (for cars
## with a painted greenhouse) the interior to build behind real glass.
class_name Cars
extends RefCounted

const LIST := [
	# Just the white EK9 Type R for now: a scanned-style model with its own full cabin (red seats,
	# dash, wheel) and open windows, so no interior kit and no glass. Right-hand drive, like the
	# real one. (The Midnight Hatchback and Blue Sedan are parked in assets/car until better models.)
	{"name": "EK9 Type R", "scene": "res://assets/car/ek9_white.glb",
	 "pixel": false, "gloss": 0.9, "seat": Vector3(-0.39, 0.62, -0.28),
	 "radio": Vector3(0.0, 0.78, 0.47),
	 "head": Vector3(0.58, 0.70, 0.10), "tail": Vector3(0.66, 0.88, 0.04),
	 "tail_glow": 1.0},
	{"name": "80s Sedan", "scene": "res://assets/car/sedan_80s.glb", "pixel": false, "gloss": 0.8, "seat": Vector3(0.38, 0.74, -0.08), "radio": Vector3(0.0, 0.8, 0.62), "head": Vector3(0.58, 0.76, 0.08), "tail": Vector3(0.58, 0.78, 0.08), "tail_glow": 1.0},
]

static var current := 0


static func spec() -> Dictionary:
	return LIST[current]


static func next() -> Dictionary:
	current = (current + 1) % LIST.size()
	return spec()
