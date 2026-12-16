"""Pose a driver in a driving position and export a static, rig-free mesh for the car.

python3 tools/export_courier_seated.py  -> assets/monkey/courier_seated.glb   (the monkey)
SRC=assets/driver/civilian.blend RIG="Civilian • rig" OUT=assets/driver/civilian_seated.glb \
    python3 tools/export_courier_seated.py                                  (any rig with the same bone names)
Thighs forward, shins down, both arms out to the wheel, slight recline. The pose is baked into the
meshes (no skeleton in the export: cheap, and it never needs to move while driving).
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.environ.get("SRC", "assets/monkey/courier.blend")
RIG = os.environ.get("RIG", "Courier • pose rig")
OUT = os.environ.get("OUT", "assets/monkey/courier_seated.glb")
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, SRC), load_ui=False, use_scripts=False)
arm = bpy.data.objects[RIG]
arm.animation_data_clear()
pose = arm.pose

# target directions in armature space (Blender: -Y is forward, Z up)
TARGETS = [
    ("spine", Vector((0, 0.18, 1))),            # lean back into the seat
    ("thigh.L", Vector((0.08, -1, 0.05))),
    ("thigh.R", Vector((-0.08, -1, 0.05))),
    ("shin.L", Vector((0, -0.35, -1))),
    ("shin.R", Vector((0, -0.35, -1))),
    ("upper_arm.L", Vector((0.15, -0.75, -0.55))),
    ("upper_arm.R", Vector((-0.15, -0.75, -0.55))),
    ("forearm.L", Vector((-0.25, -1, 0.15))),
    ("forearm.R", Vector((0.25, -1, 0.15))),
]


def direction(pb):
    return (pb.tail - pb.head).normalized()


for name, target in TARGETS:
    pb = pose.bones[name]
    pb.rotation_mode = "XYZ"
    target = target.normalized()
    best, best_err = (0.0, 0.0, 0.0), 9.0
    # coarse search over local X and Z rotations, then refine
    for step, span in ((math.radians(10), math.pi), (math.radians(2), math.radians(12))):
        cx, cz = best[0], best[2]
        n = int(span / step)
        for i in range(-n, n + 1):
            for k in range(-n, n + 1):
                pb.rotation_euler = (cx + i * step, 0.0, cz + k * step)
                bpy.context.view_layer.update()
                err = direction(pb).angle(target)
                # small penalty for big rotations: the direction alone can't tell a
                # plain bend from one that also spins the bone 180 deg (that turned his head backwards)
                x, _, z = pb.rotation_euler
                err += 0.05 * (abs(x) + abs(z))
                if err < best_err:
                    best, best_err = tuple(pb.rotation_euler), err
    pb.rotation_euler = best
    bpy.context.view_layer.update()
    print(f"{name:12s} error {math.degrees(best_err):5.1f} deg")

# bake: evaluated (posed) mesh into each object, keep world placement, drop the rig
dg = bpy.context.evaluated_depsgraph_get()
skip = set()
for r in [o for o in bpy.data.objects if o.name.startswith("Original character model sheet")]:
    skip |= {r, *r.children_recursive}
def is_pack(o):   # he takes the backpack off to drive
    names = [o.name] + [c.name for c in o.users_collection]
    return any(k in n.lower() for n in names for k in ("satchel", "backpack", "pack"))


meshes = [o for o in bpy.data.objects if o.type == "MESH" and o not in skip and o.name not in ("Studio floor", "Preview floor")
          and o.visible_get() and not is_pack(o)]
baked = []
print("baking", len(meshes), "meshes")
for o in meshes:
    ev = o.evaluated_get(dg)
    m = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    baked.append((o, m, ev.matrix_world.copy()))
for o, m, mw in baked:
    o.data = m
    for mod in list(o.modifiers):
        o.modifiers.remove(mod)
    o.parent = None
    o.matrix_world = mw
bpy.data.objects.remove(arm, do_unlink=True)

for name in ("Head • original concept sheet painted pixel texture", "Head • chestnut fur painted pixel texture"):
    mat = bpy.data.materials.get(name)
    if mat:
        nt = mat.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        img = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
        for sock in ("Base Color", "Emission Color"):
            for l in list(bsdf.inputs[sock].links):
                nt.links.remove(l)
        nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.0

bpy.ops.object.select_all(action="DESELECT")
for o, _, _ in baked:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, OUT),
                          use_selection=True, export_format="GLB", export_animations=False)

# quick side-view check render
cam = bpy.data.objects.get("Camera • left profile")
if cam is None:   # any rig: a plain side camera from the left
    cam = bpy.data.objects.new("side_cam", bpy.data.cameras.new("side_cam"))
    bpy.context.scene.collection.objects.link(cam)
    cam.location = (-4.0, -0.3, 1.0)
    cam.rotation_euler = (1.5708, 0, -1.5708)
    cam.data.lens = 50
if cam:
    s = bpy.context.scene
    s.camera = cam
    s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.samples = 12
    s.render.resolution_x, s.render.resolution_y = 480, 360
    s.render.filepath = "/tmp/seated_side.png"
    bpy.ops.render.render(write_still=True)
print("exported", OUT)
