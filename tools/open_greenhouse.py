"""Open up a pixel-art car's cabin so its windows can be see-through.

The EK9 / sedan models are a solid greenhouse box with flat window panels laid on top. This keeps
only the box's roof (the window panels and gaskets make the glasshouse), then exports the .glb.
The game builds the interior behind the glass.
Usage: python3 -I tools/open_greenhouse.py in.blend out.glb
"""
import sys
import bpy
import bmesh
import mathutils

src, out = sys.argv[1], sys.argv[2]
bpy.ops.wm.open_mainfile(filepath=src)
for o in list(bpy.data.objects):
    if o.type != "MESH" or any(k in o.name.lower() for k in ("studio", "preview", "ground")):
        bpy.data.objects.remove(o, do_unlink=True)

# The cabin is a simple box: keep only its roof. The window panels and their gaskets form the
# glasshouse around it; everything else of the box would sit right behind the glass.
removed = 0
windows = []
for o in bpy.data.objects:
    if not o.name.startswith("Cabin"):
        continue
    bm = bmesh.new()
    bm.from_mesh(o.data)
    mw3 = o.matrix_world.to_3x3()
    kill = [f for f in bm.faces if (mw3 @ f.normal).normalized().z < 0.9]
    removed += len(kill)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
# ...and the body's flat deck at window height under the cabin (between the windscreen and the
# rear glass), so the seats below the beltline show through the side glass.
ws_max, rear_min = -0.4, 1.1
for o in bpy.data.objects:
    for m in o.data.materials:
        if not m:
            continue
        n = m.name.lower()
        ys = [(o.matrix_world @ v.co).y for v in o.data.vertices]
        if "windshield" in n and ys:
            ws_max = max(ys)
        if "rear glass" in n and ys:
            rear_min = min(ys)
for o in bpy.data.objects:
    if "body shell" not in o.name.lower():
        continue
    bm = bmesh.new()
    bm.from_mesh(o.data)
    mw = o.matrix_world
    kill = []
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        nz = (mw.to_3x3() @ f.normal).normalized().z
        if nz > 0.85 and c.z > 0.95 and ws_max - 0.02 < c.y < rear_min + 0.02 and abs(c.x) < 0.78:
            kill.append(f)
    removed += len(kill)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
print("cabin span (blender y):", round(ws_max, 2), round(rear_min, 2))
print("removed faces:", removed, "windows:", len(windows))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_yup=True)
