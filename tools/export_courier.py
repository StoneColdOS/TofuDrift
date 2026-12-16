"""Export the rigged courier for Godot.

python3 tools/export_courier.py   (reads assets/monkey/courier.blend, writes assets/monkey/courier.glb)
The source .blend is not modified. For the export only:
  - the head/fur materials are simplified to texture -> Base Color (glTF can't carry the colour-ramp mix),
  - their self-glow is removed (the face would glow at night),
  - cameras, lights, the studio floor and the embedded reference sheet are left out.
"""
import os
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets", "monkey", "courier.blend"), load_ui=False, use_scripts=False)

for name in ("Head • original concept sheet painted pixel texture", "Head • chestnut fur painted pixel texture"):
    m = bpy.data.materials.get(name)
    if not m:
        continue
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    img = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
    for sock in ("Base Color", "Emission Color"):
        for l in list(bsdf.inputs[sock].links):
            nt.links.remove(l)
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.0

skip = set()
for r in [o for o in bpy.data.objects if o.name.startswith("Original character model sheet")]:
    skip |= {r, *r.children_recursive}
bpy.ops.object.select_all(action="DESELECT")
for o in bpy.data.objects:
    if o.type in {"CAMERA", "LIGHT"} or o in skip or o.name == "Studio floor" or not o.visible_get():
        continue
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets", "monkey", "courier.glb"),
                          use_selection=True, export_format="GLB", export_animations=True)
print("exported courier.glb")
