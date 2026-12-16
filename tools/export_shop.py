"""Export the tofu shop for the game: one merged mesh (one draw per material instead of one per
piece, which matters on the handheld), plus empties marking where real lights should go.

python3 -I tools/export_shop.py   -> assets/buildings/tofu_shop.glb
Empties: light_lantern*, light_vending*, light_sign* (the game puts an OmniLight at each).
"""
import os
import bpy
import mathutils

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets/buildings/tofu_shop.blend"), load_ui=False)
markers = []
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    n = o.name.lower()
    kind = ("lantern" if n == "tofu paper lantern" else "vending" if n.startswith("vending machine")
            else "sign" if n.startswith("sign •") else None)
    if kind:
        bb = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
        markers.append((kind, sum(bb, mathutils.Vector()) / 8, o.name))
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
shop = bpy.context.view_layer.objects.active
shop.name = "TofuShop"
seen = {}
for kind, pos, src in markers:
    k = seen.get(kind, 0)
    seen[kind] = k + 1
    e = bpy.data.objects.new(f"light_{kind}_{k}", None)
    e.location = pos
    bpy.context.scene.collection.objects.link(e)
    print("marker", e.name, "from", src, tuple(round(v, 2) for v in pos))
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets/buildings/tofu_shop.glb"), export_format="GLB", export_yup=True)
print("exported", len(shop.data.materials), "materials,", len(shop.data.polygons), "faces")
