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

## Godot vibe slice

Open `project.godot` in **Godot 4.5+** and press F5. You start on a foggy 4 AM loop road in the navy hatch.

| Action | Gamepad (Odin) | Keyboard |
|---|---|---|
| Gas / brake | RT / LT | W / S |
| Steer (gentle) | Left stick | ← / → or A / D |
| Drift (swing the tail) | Right stick | Z / X (or J / L) |
| Reset car | Y | R |
| Showroom ↔ road | Select | Tab |
| Cycle resolution | R3 (click right stick) | F2 |

- `scripts/car.gd`: arcade handling, Inertial Drift style. Tune `steer_rate`, `drift_rate`, `grip`, `drift_grip` in the inspector or the file.
- `scripts/night_road.gd`: builds the road loop, streetlights, neon shops, trees, sky. All numbers at the top.
- Heat: sliding fast fills the HEAT bar (`car.gd`), which shifts the colour grade (`psx_post.gdshader`). At max it fires the wireframe flash (`grid_flash` global in `psx.gdshader`). Radio calls: `scripts/codec.gd`, lines in `_radio()`; portraits from `tools/portraits.py` or, from concept art, `tools/portrait_from_image.py` (crop → 64px, limited palette, scanlines, talking frame). Chevron boards: `_chevrons()`.
- Courier (player): `assets/monkey/courier.blend` (rigged, idle action). Re-export for Godot with `python3 tools/export_courier.py`. Shown at 0.72 scale (~1.4 m) in the showroom.
- Giants (switched off, kept for later): `scripts/giants.gd` (placeholder mech + kaiju, punch cycle, impact flash, jets), silhouettes via `shaders/silhouette.gdshader`; impacts shake the camera (`ChaseCam.shake`).
- Glow: bloom in `_environment()`, halo sprites + light beams via `Psx.halo()` / `Psx.cone()`, one flickering neon sign (`_flicker`).
- `shaders/psx.gdshader` (vertex snap, nearest textures), `shaders/psx_post.gdshader` (colour banding + dither), `shaders/skyline.gdshader` (ridge + stars).
- Resolution: renders at 640×360 by default and scales up with hard pixels. Cycle 480×270 / 640×360 / 960×540 / 1280×720 in-game with R3 or F2, or launch with `-- --res=0..3`.
- Demo autopilot for captures: `godot --path . -- --autopilot`

### Putting it on the Odin 2 Mini

Easiest: copy `export/tofudrift.apk` to the Odin (USB, cloud drive, or a link), tap it, and allow
"install unknown apps" for whatever app opened it. To update later, install the new APK over the
old one; it must be signed with the same key (`export/tofudrift_key.pem`, keep it, it's not in git).

Build it: `GODOT=/path/to/godot sh tools/build_android.sh` (see the script for the one-time setup).

Performance overlay: L3 (left stick click) or F3. While it's open, D-pad Up/Right/Down/Left turns
the food inset, glow, lamp lights and the PS1 filter on and off, so you can see what costs frames.
