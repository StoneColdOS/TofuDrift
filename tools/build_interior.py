"""Build the car interior kit (grey fabric bucket seats, rear bench, dash with gauge cluster,
steering wheel, centre console) as one .glb of separate pieces the game places per car.

Low-poly with bevelled edges and tiny pixel textures, to sit with the pixel-art cars.
Each piece's origin is on the cabin floor; like the cars, it faces -Y in Blender (+Z in the model).
Usage: python3 -I tools/build_interior.py assets/car/interior_kit.glb
"""
import sys
import math
import bpy
import numpy as np

out = sys.argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)


def pixel_tex(name, size, fn):
    img = bpy.data.images.new(name, size, size)
    px = np.zeros((size, size, 4), np.float32)
    rng = np.random.default_rng(len(name))
    for y in range(size):
        for x in range(size):
            px[y, x, :3] = fn(x, y, rng)
            px[y, x, 3] = 1
    img.pixels = px.ravel()
    img.pack()
    return img


def material(name, img=None, color=(0.5, 0.5, 0.5), rough=0.9, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    if img:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = img
        t.interpolation = "Closest"
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (*color, 1)
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 2.0
    return m


# grey woven fabric with a darker centre panel stripe, dark plastic, gauge faces
fabric_img = pixel_tex("seat_fabric", 16, lambda x, y, r: np.array([0.97, 1.0, 1.06]) * (0.36 + (0.04 if (x + y) % 2 else 0) + r.uniform(-0.02, 0.02)))
panel_img = pixel_tex("seat_panel", 16, lambda x, y, r: np.array([0.97, 1.0, 1.06]) * (0.24 + (0.05 if y % 3 == 0 else 0) + r.uniform(-0.02, 0.02)))
plastic_img = pixel_tex("dash_plastic", 16, lambda x, y, r: np.full(3, 0.07 + r.uniform(-0.01, 0.015)))
FABRIC = material("seat fabric", fabric_img)
PANEL = material("seat insert", panel_img)
PLASTIC = material("trim plastic", plastic_img, rough=0.7)
RUBBER = material("wheel rubber", color=(0.03, 0.03, 0.035), rough=0.8)
GAUGE = material("gauge glow", color=(0.02, 0.05, 0.03), emit=(0.35, 1.0, 0.55))
METAL = material("shift metal", color=(0.5, 0.5, 0.55), rough=0.3)


def box(name, size, loc, mat, bevel=0.02, rot=(0, 0, 0), parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        md = o.modifiers.new("bevel", "BEVEL")
        md.width = bevel
        md.segments = 2
        md.limit_method = "ANGLE"
    o.data.materials.append(mat)
    if parent:
        o.parent = parent
    return o


def join(name, objs):
    for o in objs:
        bpy.context.view_layer.objects.active = o
        for md in o.modifiers:
            bpy.ops.object.modifier_apply(modifier=md.name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
    return o


def bucket_seat(name, x):
    tilt = math.radians(-14)   # back leans rearwards (towards -Y)
    parts = [
        box("cushion", (0.46, 0.5, 0.12), (x, 0.02, 0.24), FABRIC, 0.035),
        box("cushion insert", (0.28, 0.42, 0.02), (x, 0.03, 0.305), PANEL, 0.008),
        box("bolster L", (0.08, 0.48, 0.1), (x - 0.21, 0.02, 0.33), FABRIC, 0.03),
        box("bolster R", (0.08, 0.48, 0.1), (x + 0.21, 0.02, 0.33), FABRIC, 0.03),
        box("base", (0.36, 0.42, 0.18), (x, 0.0, 0.09), PLASTIC, 0.01),
        box("back", (0.46, 0.12, 0.62), (x, -0.27, 0.62), FABRIC, 0.04, (tilt, 0, 0)),
        box("back insert", (0.28, 0.02, 0.5), (x, -0.205, 0.62), PANEL, 0.008, (tilt, 0, 0)),
        box("back bolster L", (0.09, 0.14, 0.5), (x - 0.22, -0.24, 0.6), FABRIC, 0.035, (tilt, 0, 0)),
        box("back bolster R", (0.09, 0.14, 0.5), (x + 0.22, -0.24, 0.6), FABRIC, 0.035, (tilt, 0, 0)),
        box("headrest", (0.26, 0.11, 0.17), (x, -0.39, 1.04), FABRIC, 0.045, (tilt, 0, 0)),
        box("headrest post", (0.12, 0.03, 0.1), (x, -0.37, 0.93), METAL, 0.0, (tilt, 0, 0)),
    ]
    return join(name, parts)


bucket_seat("Seat", 0.0)

bench = [
    box("rear cushion", (1.22, 0.48, 0.14), (0, 0.0, 0.25), FABRIC, 0.04),
    box("rear back", (1.22, 0.12, 0.55), (0, -0.25, 0.58), FABRIC, 0.045, (math.radians(-18), 0, 0)),
    box("rear insert L", (0.34, 0.02, 0.4), (-0.34, -0.185, 0.58), PANEL, 0.008, (math.radians(-18), 0, 0)),
    box("rear insert R", (0.34, 0.02, 0.4), (0.34, -0.185, 0.58), PANEL, 0.008, (math.radians(-18), 0, 0)),
    box("rear headrest L", (0.24, 0.1, 0.14), (-0.36, -0.36, 0.93), FABRIC, 0.04, (math.radians(-18), 0, 0)),
    box("rear headrest R", (0.24, 0.1, 0.14), (0.36, -0.36, 0.93), FABRIC, 0.04, (math.radians(-18), 0, 0)),
]
join("RearBench", bench)

dash = [
    box("dash top", (1.38, 0.42, 0.12), (0, 0.0, 0.74), PLASTIC, 0.04),
    box("dash face", (1.38, 0.08, 0.3), (0, -0.2, 0.56), PLASTIC, 0.03),
    box("cluster hood", (0.42, 0.18, 0.12), (-0.36, -0.12, 0.84), PLASTIC, 0.04),
    box("gauges", (0.34, 0.01, 0.1), (-0.36, -0.215, 0.76), GAUGE, 0.0),
    box("centre stack", (0.26, 0.1, 0.34), (0, -0.22, 0.46), PLASTIC, 0.02),
    box("vent L", (0.12, 0.01, 0.05), (-0.62, -0.245, 0.66), RUBBER, 0.0),
    box("vent R", (0.12, 0.01, 0.05), (0.62, -0.245, 0.66), RUBBER, 0.0),
]
join("Dash", dash)

bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.018, major_segments=16, minor_segments=6, location=(0, 0, 0))
rim = bpy.context.active_object
rim.data.materials.append(RUBBER)
hub = box("hub", (0.08, 0.05, 0.08), (0, 0, 0), PLASTIC, 0.015, (math.radians(90), 0, 0))
spokes = [box("spoke", (0.3, 0.02, 0.03), (0, 0, -0.04), PLASTIC, 0.0, (math.radians(90), 0, 0))]
wheel = join("Wheel", [rim, hub] + spokes)
wheel.rotation_euler = (math.radians(90 - 25), 0, 0)   # stands up, raked back towards the driver
bpy.ops.object.transform_apply(rotation=True)

console = [
    box("console", (0.2, 0.62, 0.2), (0, 0.0, 0.1), PLASTIC, 0.025),
    box("shift boot", (0.1, 0.1, 0.06), (0, 0.14, 0.23), RUBBER, 0.02),
    box("shifter", (0.02, 0.02, 0.16), (0, 0.14, 0.32), METAL, 0.0),
    box("shift knob", (0.05, 0.05, 0.05), (0, 0.14, 0.41), PLASTIC, 0.02),
    box("handbrake", (0.04, 0.22, 0.04), (0, -0.14, 0.23), PLASTIC, 0.015, (math.radians(-12), 0, 0)),
]
join("Console", console)

# The cars are modelled with their front towards -Y; built above facing +Y, so mirror front to
# back (keeping left/right, so the gauges stay on the driver's side) and fix the normals.
for o in bpy.data.objects:
    o.scale = (1, -1, 1)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
print("pieces:", [o.name for o in bpy.data.objects])
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_yup=True)
