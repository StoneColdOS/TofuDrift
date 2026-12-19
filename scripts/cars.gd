## The garage: every car you can drive, and which one you're in. Press X (C on keyboard) to swap.
## Each entry: model file, a display name, paint tuning, where the driver sits, and (for cars
## with a painted greenhouse) the interior to build behind real glass.
class_name Cars
extends RefCounted

const LIST := [
	{"name": "Midnight Hatchback", "scene": "res://assets/car/midnight_hatchback_refined.glb",
	 "pixel": false, "gloss": 1.4, "seat": Vector3(-0.36, 0.62, -0.12), "hide_shell": true},
	# The pixel-art cars come with a flat painted greenhouse; the game swaps the painted windows for
	# real glass and builds an interior behind it. Interior numbers are in the model's own space
	# (+Z = front, metres): beltline and roof height, where the windscreen and rear glass meet the
	# body (the cabin runs between them), and where the rear bench sits.
	# The white EK9 Type R: a scanned-style model with its own full cabin (red seats, dash, wheel)
	# and open windows, so it needs no interior kit and no glass. Right-hand drive, like the real one.
	{"name": "EK9 Type R", "scene": "res://assets/car/ek9_white.glb",
	 "pixel": false, "gloss": 0.9, "seat": Vector3(-0.39, 0.62, -0.28),
	 "radio": Vector3(0.0, 0.78, 0.47),
	 "head": Vector3(0.58, 0.70, 0.10), "tail": Vector3(0.66, 0.88, 0.04),
	 "tail_glow": 1.8},
	{"name": "Blue Sedan", "scene": "res://assets/car/blue_sedan.glb",
	 "pixel": true, "gloss": 1.1, "seat": Vector3(-0.36, 0.5, 0.05),
	 "interior": {"belt": 0.98, "roof": 1.38, "dash": 0.4, "rear": -0.5, "back": -0.89, "shelf": true}},
]

static var current := 0


static func spec() -> Dictionary:
	return LIST[current]


static func next() -> Dictionary:
	current = (current + 1) % LIST.size()
	return spec()
