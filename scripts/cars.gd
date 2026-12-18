## The garage: every car you can drive, and which one you're in. Press X (C on keyboard) to swap.
## Each entry: model file, a display name, whether you can see into the cabin (the driver, his
## cigarette and the dash radio only exist in a car with real glass), and paint tuning.
class_name Cars
extends RefCounted

const LIST := [
	{"name": "Midnight Hatchback", "scene": "res://assets/car/midnight_hatchback_refined.glb",
	 "cabin": true, "pixel": false, "gloss": 1.4},
	{"name": "EK9 Hatchback", "scene": "res://assets/car/ek9_hatchback.glb",
	 "cabin": false, "pixel": true, "gloss": 1.1},
	{"name": "Blue Sedan", "scene": "res://assets/car/blue_sedan.glb",
	 "cabin": false, "pixel": true, "gloss": 1.1},
]

static var current := 0


static func spec() -> Dictionary:
	return LIST[current]


static func next() -> Dictionary:
	current = (current + 1) % LIST.size()
	return spec()
