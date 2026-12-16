"""Low-poly PS1 monkey (the player) built to match the hatch: blocky parts, grainy nearest-filtered textures.

python3 tools/build_monkey.py
  -> assets/monkey/monkey.glb (game), monkey.blend, textures/, renders/ (showroom shots next to the car)
Placeholder: every part is a named object, so it is easy to replace or tweak in Blender.
"""
import math
import os
import random

import bpy  # before bmesh
import bmesh
from mathutils import Vector
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "monkey")
TEX = os.path.join(OUT, "textures")
REN = os.path.join(OUT, "renders")
for d in (TEX, REN):
    os.makedirs(d, exist_ok=True)
random.seed(3)

bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets", "car", "midnight_hatchback_refined.blend"), load_ui=False, use_scripts=False)
scene = bpy.context.scene

root = bpy.data.objects.new("MONKEY", None)
scene.collection.objects.link(root)


def lin(c):
    f = lambda v: (v / 255) / 12.92 if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]), 1.0)


_mats = {}


def mat(name, rgb, rough=0.7, grain=10, emit=0.0):
    """Material with a tiny noisy texture (nearest filtered) so surfaces get the same grain as the car."""
    if name in _mats:
        return _mats[name]
    path = os.path.join(TEX, f"{name}.png")
    img = Image.new("RGB", (16, 16))
    px = img.load()
    for y in range(16):
        for x in range(16):
            d = random.randint(-grain, grain)
            px[x, y] = tuple(max(0, min(255, c + d)) for c in rgb)
    img.save(path)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path)
    t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = lin(rgb)
        b.inputs["Emission Strength"].default_value = emit
    _mats[name] = m
    return m


def obj(name, bm, loc, m, rot=(0, 0, 0), scale=(1, 1, 1)):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    o.parent = root
    o.location = loc
    o.rotation_euler = rot
    o.scale = scale
    o.data.materials.append(m)
    return o


def box(name, size, loc, m, rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, calc_uvs=True)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    return obj(name, bm, loc, m, rot)


def ball(name, r, loc, m, scale=(1, 1, 1), segs=(8, 6)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs[0], v_segments=segs[1], radius=r, calc_uvs=True)
    return obj(name, bm, loc, m, scale=scale)


def tube(name, r, depth, loc, m, rot=(0, 0, 0), segs=8, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=depth, calc_uvs=True)
    return obj(name, bm, loc, m, rot)


# ------------------------------------------------------------------ palette (from the colour concept)
FUR, FACE = mat("fur", (78, 56, 42), grain=12), mat("face", (214, 186, 156), grain=8)
SUIT, SUIT_D = mat("suit", (94, 100, 108)), mat("suit_dark", (74, 78, 86))
OLIVE, POUCH = mat("harness", (72, 72, 54)), mat("pouch", (94, 96, 72))
SCARF, BOOT = mat("scarf", (132, 122, 106), grain=14), mat("boots", (40, 40, 42), 0.5)
GLOVE, METAL = mat("glove", (30, 30, 32), 0.5), mat("metal", (150, 158, 166), 0.35, 6)
JOINT, ORANGE = mat("joint", (70, 74, 82), 0.4), mat("shoulder", (196, 122, 72), 0.5)
INK, PINK = mat("ink", (16, 14, 16), 0.6, 2), mat("pink", (196, 132, 150), 0.6, 4)
BLUSH, PAPER = mat("blush", (226, 168, 176), 0.8, 4), mat("cigarette", (236, 230, 218), 0.8, 4)
EMBER, LEATHER = mat("ember", (255, 120, 40), 0.5, 2, emit=6.0), mat("satchel", (106, 76, 54), 0.6)

# ------------------------------------------------------------------ legs
for s in (-1, 1):
    box("Boot", (0.13, 0.21, 0.09), (s * 0.085, -0.025, 0.045), BOOT, bevel=0.015)
    box("Shin", (0.085, 0.085, 0.24), (s * 0.085, 0, 0.21), SUIT)
    box("KneePad", (0.1, 0.035, 0.1), (s * 0.085, -0.05, 0.34), BOOT, bevel=0.01)
    box("Thigh", (0.1, 0.1, 0.22), (s * 0.085, 0, 0.44), SUIT)

# ------------------------------------------------------------------ torso, harness, pouches, satchel, scarf
box("Belt", (0.3, 0.19, 0.07), (0, 0, 0.56), OLIVE, bevel=0.01)
box("Torso", (0.28, 0.18, 0.34), (0, 0, 0.76), SUIT, bevel=0.025)
for x in (-0.085, 0.0, 0.085):
    box("Pouch", (0.065, 0.04, 0.085), (x, -0.105, 0.56), POUCH, bevel=0.008)
    box("PouchFlap", (0.068, 0.045, 0.02), (x, -0.106, 0.595), OLIVE)
for s in (-1, 1):
    box("Strap", (0.035, 0.012, 0.36), (s * 0.06, -0.093, 0.76), OLIVE, rot=(0, s * 0.26, 0))
box("Satchel", (0.22, 0.09, 0.2), (0, 0.135, 0.76), LEATHER, bevel=0.02)
box("SatchelFlap", (0.225, 0.095, 0.07), (0, 0.137, 0.84), mat("satchel_dark", (84, 58, 42), 0.6))
tube("Scarf", 0.13, 0.09, (0, -0.005, 0.95), SCARF, segs=8)
box("ScarfTail", (0.11, 0.03, 0.13), (-0.04, -0.12, 0.87), SCARF, rot=(0.2, 0.35, 0))

# ------------------------------------------------------------------ arms: glove (his left, +X) and robot (his right, -X)
box("ArmL_Upper", (0.075, 0.075, 0.22), (0.18, 0, 0.8), SUIT_D)
box("ArmL_Lower", (0.07, 0.07, 0.2), (0.19, 0, 0.6), SUIT_D)
box("GloveL", (0.085, 0.065, 0.11), (0.195, -0.01, 0.45), GLOVE, bevel=0.012)
ball("RobotShoulder", 0.05, (-0.17, 0, 0.91), ORANGE, segs=(8, 5))
tube("RobotUpper", 0.03, 0.22, (-0.18, 0, 0.79), METAL)
ball("RobotElbow", 0.036, (-0.185, 0, 0.67), JOINT, segs=(8, 5))
tube("RobotLower", 0.028, 0.2, (-0.19, 0, 0.56), METAL)
for z in (0.6, 0.56, 0.52):
    tube("RobotRing", 0.033, 0.012, (-0.19, 0, z), JOINT)
box("RobotWrist", (0.07, 0.05, 0.04), (-0.19, 0, 0.45), JOINT)
for s in (-1, 1):
    box("Claw", (0.02, 0.02, 0.085), (-0.19 + s * 0.022, 0, 0.395), METAL, rot=(0, s * 0.25, 0))

# ------------------------------------------------------------------ head
HZ = 1.12
ball("Head", 0.17, (0, 0.0, HZ), FUR, scale=(1.0, 0.92, 1.0), segs=(10, 7))
FCY, FRX, FRY, FRZ, FCZ = -0.105, 0.13, 0.06, 0.12, 1.1
ball("FacePlate", 1.0, (0, FCY, FCZ), FACE, scale=(FRX, FRY, FRZ), segs=(10, 7))
for s, r in ((1, 0.062), (-1, 0.05)):   # his right ear (-X) is smaller: chewed
    tube("Ear", r, 0.03, (s * 0.175, 0.01, HZ + 0.02), FUR, rot=(0, math.pi / 2, 0))
    tube("EarInner", r * 0.6, 0.01, (s * 0.19, 0.01, HZ + 0.02), FACE, rot=(0, math.pi / 2, 0))
box("EarNick", (0.02, 0.03, 0.025), (-0.19, 0.01, HZ + 0.065), INK)
tube("Tuft", 0.045, 0.12, (-0.03, 0.0, HZ + 0.19), FUR, rot=(0, -0.35, 0), segs=5, r2=0.0)
tube("Tuft", 0.035, 0.09, (0.03, 0.01, HZ + 0.18), FUR, rot=(0, 0.3, 0), segs=5, r2=0.0)


def face_y(x, z, lift=0.004):
    """Surface of the face plate at (x, z) so painted-on features sit flush."""
    k = 1.0 - (x / FRX) ** 2 - ((z - FCZ) / FRZ) ** 2
    return FCY - FRY * math.sqrt(max(k, 0.05)) - lift


box("EyeOpen", (0.024, 0.01, 0.036), (-0.048, face_y(-0.048, 1.125), 1.125), INK)
for s in (-1, 1):   # the wink ">"
    box("EyeWink", (0.04, 0.01, 0.009), (0.05, face_y(0.05, 1.125 + s * 0.009), 1.125 + s * 0.009), INK, rot=(0, s * 0.5, 0))
box("Nose", (0.018, 0.01, 0.015), (0, face_y(0, 1.088), 1.088), INK)
box("Mouth", (0.05, 0.01, 0.008), (0.005, face_y(0.005, 1.045), 1.045), INK)
box("Scar", (0.006, 0.01, 0.11), (0.014, face_y(0.014, 1.1, 0.005), 1.1), PINK)
for s in (-1, 1):
    box("Blush", (0.035, 0.008, 0.016), (s * 0.082, face_y(s * 0.082, 1.072), 1.072), BLUSH)
cig = tube("Cigarette", 0.008, 0.11, (-0.06, face_y(-0.02, 1.042) - 0.02, 1.025), PAPER, rot=(math.radians(10), math.radians(68), math.radians(-18)))
box("Ember", (0.018, 0.018, 0.018), (-0.108, face_y(-0.02, 1.042) - 0.036, 1.004), EMBER)

# ------------------------------------------------------------------ place next to the car, facing the front camera
root.location = (1.65, -1.25, 0.0)
root.rotation_euler = (0, 0, 0.54)

tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children)
print("monkey parts", len(root.children), "tris", tris)

# ------------------------------------------------------------------ renders (same GT showroom as the car)
s = scene
s.view_settings.view_transform = "Standard"
s.render.engine = "CYCLES"
s.cycles.device = "CPU"
s.cycles.samples = int(os.environ.get("SAMPLES", 48))
s.cycles.use_denoising = True
s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = 400, 300, 100
s.render.filter_size = 0.6


def shoot(name, cam):
    s.camera = cam
    p = os.path.join(REN, name + ".png")
    s.render.filepath = p
    bpy.ops.render.render(write_still=True)
    im = Image.open(p)
    im.resize((im.width * 3, im.height * 3), Image.NEAREST).save(p.replace(".png", "_3x.png"))


for cam in [o for o in bpy.data.objects if o.type == "CAMERA"]:
    shoot("with_car_" + cam.name.split("•")[-1].strip().replace(" ", "_"), cam)
cd = bpy.data.cameras.new("MonkeyCam")
cd.lens = 55
close = bpy.data.objects.new("Camera • monkey close", cd)
scene.collection.objects.link(close)
target = root.matrix_world @ Vector((0, 0, 0.75))
close.location = root.matrix_world @ Vector((0.9, -2.6, 1.0))
close.rotation_euler = (target - close.location).to_track_quat("-Z", "Y").to_euler()
shoot("monkey_close", close)

# ------------------------------------------------------------------ game export + monkey-only blend
bpy.ops.object.select_all(action="DESELECT")
root.location = (0, 0, 0)
root.rotation_euler = (0, 0, 0)
for o in [root, *root.children]:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "monkey.glb"), use_selection=True, export_format="GLB")
for o in list(bpy.data.objects):
    if o is not root and o.parent is not root and o.type != "CAMERA" and o.type != "LIGHT" and o.name != "Studio checker floor":
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "monkey.blend"))
print("done")
