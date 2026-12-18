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
	# GPT's refined EK9: rounded body, real glass, and its own cabin (floor, door cards, dash, wheel,
	# radio). It only needs seats: "kit" lists which interior-kit pieces to add, sitting on its floor.
	{"name": "EK9 Hatchback", "scene": "res://assets/car/ek9_refined.glb",
	 "pixel": true, "gloss": 1.1, "seat": Vector3(-0.36, 0.66, -0.2),
	 "interior": {"kit": ["Seat", "RearBench"], "floor": 0.38, "rear": -0.85, "scale": 0.9},
	 "radio": Vector3(0.0, 0.715, 0.36)},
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
