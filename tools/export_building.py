"""Export a building for the game: one merged mesh (one draw per material, not per piece) plus
empties marking where real lights go, and its footprint for collision / placement.

python3 -I tools/export_building.py assets/buildings/timber_house.blend
  -> assets/buildings/timber_house.glb  (+ prints the footprint to paste into the game's table)
Lights are found by object name: "lamp cap" / "lantern" -> light_lamp_*,
a window with glow/warm/lit/lattice in its name -> light_window_*, "sign" -> light_sign_*.
"""
import os
import sys
import bpy
import mathutils

src = sys.argv[-1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
path = src if os.path.isabs(src) else os.path.join(ROOT, src)
bpy.ops.wm.open_mainfile(filepath=path, load_ui=False)


def kind_of(name):
    n = name.lower()
    if "lamp cap" in n or n == "tofu paper lantern" or "lantern" in n and "bracket" not in n and "wire" not in n:
        return "lamp"
    if "window" in n and (any(k in n for k in ("glow", "warm", "lit ", "lit-", "upstairs lit")) or n == "front lattice window") and "bar" not in n and "casing" not in n:
        return "window"
    if n.startswith("sign •"):
        return "sign"
    return None


markers = []
mins = [1e9] * 3
maxs = [-1e9] * 3
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    bb = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    for i in range(3):
        mins[i] = min(mins[i], min(v[i] for v in bb))
        maxs[i] = max(maxs[i], max(v[i] for v in bb))
    k = kind_of(o.name)
    if k:
        markers.append((k, sum(bb, mathutils.Vector()) / 8, o.name))
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o, do_unlink=True)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.make_single_user(object=True, obdata=True)
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
bpy.context.view_layer.objects.active.name = os.path.splitext(os.path.basename(path))[0]
seen = {}
for k, pos, srcname in markers:
    i = seen.get(k, 0)
    seen[k] = i + 1
    e = bpy.data.objects.new(f"light_{k}_{i}", None)
    e.location = pos
    bpy.context.scene.collection.objects.link(e)
    print("marker", e.name, "<-", srcname, tuple(round(v, 2) for v in pos))
out = os.path.splitext(path)[0] + ".glb"
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True)
# footprint in game terms: x across, front = distance from origin to the front face (-Y in Blender)
print(f"FOOTPRINT x=[{mins[0]:.2f},{maxs[0]:.2f}] front={-mins[1]:.2f} back={maxs[1]:.2f} height={maxs[2]:.2f}")
