"""Export a prop .blend to .glb: drop studio objects (cameras, lights, floor, reference), keep
the model, pack its textures. Prints the model's bounds so the game can scale/place it.
Usage: python3 -I tools/export_prop.py in.blend out.glb ["Name to drop" ...]
"""
import sys
import bpy
import mathutils

src, out = sys.argv[1], sys.argv[2]
drop = [s.lower() for s in sys.argv[3:]] + ["studio floor"]
bpy.ops.wm.open_mainfile(filepath=src)
for o in list(bpy.data.objects):
    if o.type != "MESH" or any(d in o.name.lower() for d in drop):
        bpy.data.objects.remove(o, do_unlink=True)
mn = mathutils.Vector((1e9, 1e9, 1e9))
mx = -mn
for o in bpy.data.objects:
    for c in o.bound_box:
        w = o.matrix_world @ mathutils.Vector(c)
        mn = mathutils.Vector(map(min, mn, w))
        mx = mathutils.Vector(map(max, mx, w))
print("bounds (blender x,y,z)", [round(v, 2) for v in mn], [round(v, 2) for v in mx])
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_yup=True)
