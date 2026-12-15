# tofudrift

Working title. A creepy-cozy, pre-dawn delivery game: drift an 80s hatch down a foggy mountain pass, throw packages, refuel, upgrade. PS1 / early Gran Turismo look.

## Car (assets/car)

- `hatch.blend` – Blender scene: car + GT-style showroom
- `hatch.glb` – car only, ready to import into Godot
- `textures/` – low-res painted textures (nearest filtering)
- `renders/` – showroom shots

Rebuild everything:

```
pip install bpy pillow
python3 tools/car_textures.py
python3 tools/build_car.py            # front + rear renders
SAMPLES=16 python3 tools/build_car.py -- side top   # quick inspection angles
```

## Midnight Hatchback (main car, navy blue)

`midnight_hatchback_rounded.blend` / `.glb` is the rounded variant (≈26k tris: smoother panels, arches, wheels). The original faceted version (≈5.8k tris) is kept alongside it.

`midnight_hatchback_refined.blend` / `.glb` is the current pick: all-navy monochrome body, rebuilt one-piece rear with a narrow black trim and wrap lenses (≈30k tris).

`assets/car/midnight_hatchback.blend` is the hand-built model (≈5.8k tris, packed pixel textures, wheel pivots, studio lights and cameras).
`midnight_hatchback.glb` is the car alone for Godot.

```
python3 tools/render_showroom.py assets/car/midnight_hatchback.blend --paint green   # or blue; add --glb to re-export
```
