"""Render a car .blend in the PS1 / early-Gran Turismo showroom style.

python3 tools/render_showroom.py assets/car/midnight_hatchback.blend [--paint green|blue] [--glb]

- Standard colour (punchier than AgX), low internal resolution, nearest-neighbour upscale.
- --paint green recolours the body to Midori Green; blue keeps the original.
- --glb also exports the car (everything under the master transform) for Godot.
"""
import argparse
import os
import sys

import bpy
from PIL import Image

PAINTS = {  # linear RGB for "01 body paint" and "02 chamfer paint"
    "green": ((0.017, 0.141, 0.061, 1), (0.024, 0.17, 0.075, 1)),
    "blue": None,
}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ap = argparse.ArgumentParser()
ap.add_argument("blend")
ap.add_argument("--paint", default="blue", choices=PAINTS)
ap.add_argument("--glb", action="store_true")
ap.add_argument("--samples", type=int, default=48)
ap.add_argument("--res", type=int, default=400, help="internal render width (4:3)")
a = ap.parse_args(argv)

blend = os.path.abspath(a.blend)
out_dir = os.path.join(os.path.dirname(blend), "renders")
os.makedirs(out_dir, exist_ok=True)
stem = os.path.splitext(os.path.basename(blend))[0]

bpy.ops.wm.open_mainfile(filepath=blend, load_ui=False, use_scripts=False)
s = bpy.context.scene

if PAINTS[a.paint]:
    body, chamfer = PAINTS[a.paint]
    bpy.data.materials["01 • midnight blue paint"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = body
    bpy.data.materials["02 • chamfer paint"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = chamfer

s.view_settings.view_transform = "Standard"
s.view_settings.look = "None"
s.render.engine = "CYCLES"
s.cycles.device = "CPU"
s.cycles.samples = a.samples
s.cycles.use_denoising = True
s.render.resolution_x, s.render.resolution_y = a.res, a.res * 3 // 4
s.render.resolution_percentage = 100
s.render.filter_size = 0.6  # slightly aliased edges, like the PS1

for cam in [o for o in bpy.data.objects if o.type == "CAMERA"]:
    s.camera = cam
    tag = cam.name.split("•")[-1].strip().replace(" ", "_")
    path = os.path.join(out_dir, f"{stem}_{a.paint}_{tag}.png")
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = Image.open(path)
    im.resize((im.width * 3, im.height * 3), Image.NEAREST).save(path.replace(".png", "_3x.png"))
    print("rendered", path)

if a.glb:
    master = next(o for o in bpy.data.objects if o.name.startswith("HATCHBACK"))
    bpy.ops.object.select_all(action="DESELECT")
    for o in [master, *master.children_recursive]:
        o.hide_set(False)
        o.select_set(True)
    glb = os.path.join(os.path.dirname(blend), f"{stem}.glb")
    bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_format="GLB")
    print("exported", glb)
