"""Builds the lore-friendly 80s hatch in Blender and renders GT-style showroom shots.

Run: python3 tools/car_textures.py && python3 tools/build_car.py
Outputs (assets/car/): hatch.blend, hatch.glb, renders/*.png
"""
import math
import os
import sys

import bpy  # must be imported before bmesh
import bmesh
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CAR = os.path.join(ROOT, "assets", "car")
TEX = os.path.join(CAR, "textures")
RENDERS = os.path.join(CAR, "renders")
os.makedirs(RENDERS, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def lin(c):
    """sRGB 0-255 -> linear 0-1 RGBA."""
    def f(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]), 1.0)


# ------------------------------------------------------------------ materials
def mat_plain(name, rgb, rough=0.5, metal=0.0, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(rgb)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = lin(emit[0])
        b.inputs["Emission Strength"].default_value = emit[1]
    return m


def mat_tex(name, file, rough=0.45, clear=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(TEX, file))
    img.interpolation = "Closest"  # crisp PS1-style texels
    nt.links.new(img.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = clear
    return m


PAINT = (47, 138, 92)
M = {
    "paint": mat_plain("Paint", PAINT, 0.42),
    "side": mat_tex("BodySide", "side.png", 0.32, 0.3),
    "gside": mat_tex("GlassSide", "glass_side.png", 0.2, 0.4),
    "glass": mat_plain("Glass", (34, 54, 58), 0.08),
    "trim": mat_plain("Trim", (20, 22, 24), 0.6),
    "silver": mat_plain("Silver", (196, 199, 203), 0.3, 0.3),
    "tire": mat_plain("Tire", (22, 22, 24), 0.85),
    "front": mat_tex("Front", "front.png", 0.3),
    "rear": mat_tex("Rear", "rear.png", 0.3),
    "hub": mat_tex("Hubcap", "hubcap.png", 0.3),
    "plate": mat_tex("Plate", "plate.png", 0.5),
    "amber": mat_plain("Amber", (234, 150, 44), 0.3),
    "chrome": mat_plain("Exhaust", (130, 134, 138), 0.25, 0.8),
}

car = bpy.data.objects.new("Hatch", None)
scene.collection.objects.link(car)


def link(obj):
    scene.collection.objects.link(obj)
    obj.parent = car
    return obj


def bevel_sharp(bm, width, angle_deg=30, segs=2):
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle_deg)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True)


def soften(bm, sharp_deg=45):
    """Smooth shading across bevels so panels roll off softly, like the reference."""
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2:
            e.smooth = e.calc_face_angle(0) < math.radians(sharp_deg)


def planar_uv(bm, x0, x1, z0, z1):
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = ((co.x - x0) / (x1 - x0), (co.z - z0) / (z1 - z0))


def profile_solid(name, pts, width, bevel, uvbox, assign):
    """Extrude a side-profile polygon (x,z) across the car width (y)."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, -width / 2, z)) for x, z in pts]
    f = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    bmesh.ops.translate(bm, verts=[e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)], vec=(0, width, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bevel_sharp(bm, bevel)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    soften(bm)
    planar_uv(bm, *uvbox)
    for f in bm.faces:
        f.material_index = assign(f.normal)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def arc(cx, cz, r, n=10):
    return [(cx - r * math.cos(math.pi * i / n), cz + r * math.sin(math.pi * i / n)) for i in range(n + 1)]


# ------------------------------------------------------------------ body
# side profile, going round: front-bottom, up the nose, hood, roofline base, tail, underside with arches
WB = 1.19  # half wheelbase
body_pts = [(1.86, 0.3), (1.88, 0.62), (1.8, 0.68), (0.82, 0.785), (-1.76, 0.81), (-1.82, 0.79), (-1.84, 0.3)]
body_pts += arc(-WB, 0.33, 0.4)
body_pts += arc(WB, 0.33, 0.4)
# arc() runs left->right over the top; underside must go rear->front
body = profile_solid(
    "Body", body_pts, 1.6, 0.035, (-1.95, 1.95, 0.25, 0.95),
    lambda n: 0 if abs(n.y) > 0.8 else 1,
)
body.data.materials.append(M["side"])
body.data.materials.append(M["paint"])

# fender flares: a raised lip around each arch
for cx in (WB, -WB):
    outer = [(cx - 0.47 * math.cos(math.pi * i / 10), 0.33 + 0.47 * math.sin(math.pi * i / 10)) for i in range(11)]
    inner = [(cx - 0.405 * math.cos(math.pi * i / 10), 0.33 + 0.405 * math.sin(math.pi * i / 10)) for i in range(11)][::-1]
    for side in (-1, 1):
        fl = profile_solid("Flare", outer + inner, 0.06, 0.018, (-1.95, 1.95, 0.25, 0.95), lambda n: 0)
        fl.location.y = side * 0.815
        fl.data.materials.append(M["side"])

# greenhouse (glass + pillars), narrower than the body for tumblehome
gh_pts = [(0.82, 0.79), (0.02, 1.27), (-1.3, 1.29), (-1.77, 0.83)]


def gh_assign(n):
    if abs(n.y) > 0.8:
        return 0  # side windows + pillars texture
    if n.z > 0.95 or (n.z > 0.5 and abs(n.y) > 0.4):
        return 2  # roof panel
    return 1  # windshield / hatch glass


gh = profile_solid("Greenhouse", gh_pts, 1.38, 0.03, (-1.95, 1.95, 0.78, 1.36), gh_assign)
for k in ("gside", "glass", "paint"):
    gh.data.materials.append(M[k])


# ------------------------------------------------------------------ simple parts
def cube(name, size, loc, mat, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = link(bpy.data.objects.new(name, me))
    o.location = loc
    o.data.materials.append(mat)
    return o


def quad(name, w, h, loc, mat, facing):
    """Flat textured card; facing='+x' or '-x' or '+y' or '-y'."""
    bm = bmesh.new()
    pts = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
    vs = [bm.verts.new((0, a, b)) for a, b in pts]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.verify()
    for l, (a, b) in zip(f.loops, pts):
        l[uv].uv = (a / w + 0.5, b / h + 0.5)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = link(bpy.data.objects.new(name, me))
    o.location = loc
    rot = {"+x": 0, "-x": math.pi, "+y": math.pi / 2, "-y": -math.pi / 2}[facing]
    o.rotation_euler = (0, 0, rot)
    o.data.materials.append(mat)
    return o


# fascia cards (front lights/grille, rear lights)
quad("FrontFascia", 1.52, 0.22, (1.893, 0, 0.56), M["front"], "+x")
quad("RearPanel", 1.5, 0.32, (-1.852, 0, 0.63), M["rear"], "-x")

# bumpers: silver with black rub strip, like the reference
for sx, nm in ((1.92, "Front"), (-1.9, "Rear")):
    cube(nm + "Bumper", (0.2, 1.7, 0.18), (sx, 0, 0.37), M["silver"], 0.03)
    cube(nm + "Strip", (0.21, 1.71, 0.035), (sx, 0, 0.425), M["trim"])
cube("FrontValance", (0.12, 1.45, 0.07), (1.87, 0, 0.255), M["trim"])
quad("FrontPlate", 0.34, 0.11, (2.022, 0, 0.35), M["plate"], "+x")
quad("RearPlate", 0.34, 0.11, (-2.002, 0.22, 0.35), M["plate"], "-x")
for s in (-1, 1):
    cube("FrontSignal", (0.02, 0.2, 0.05), (2.02, s * 0.6, 0.36), M["amber"])
    cube("Mirror", (0.15, 0.07, 0.1), (0.68, s * 0.8, 0.87), M["trim"], 0.015)
    cube("MirrorArm", (0.05, 0.06, 0.05), (0.72, s * 0.75, 0.83), M["trim"])
# wheel wells so you don't see through the arches
cube("WellF", (0.78, 1.3, 0.28), (WB, 0, 0.56), M["trim"])
cube("WellR", (0.78, 1.3, 0.28), (-WB, 0, 0.56), M["trim"])

# exhaust
bm = bmesh.new()
bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.035, radius2=0.035, depth=0.2)
me = bpy.data.meshes.new("Exhaust")
bm.to_mesh(me)
bm.free()
ex = link(bpy.data.objects.new("Exhaust", me))
ex.location = (-1.98, -0.5, 0.26)
ex.rotation_euler = (0, math.pi / 2, 0)
ex.data.materials.append(M["chrome"])


# ------------------------------------------------------------------ wheels
def wheel(x, s):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.3, radius2=0.3, depth=0.2)
    bevel_sharp(bm, 0.03, 30, 1)
    me = bpy.data.meshes.new("Tire")
    bm.to_mesh(me)
    bm.free()
    t = link(bpy.data.objects.new("Tire", me))
    t.location = (x, s * 0.7, 0.3)
    t.rotation_euler = (math.pi / 2, 0, 0)
    t.data.materials.append(M["tire"])
    # hubcap disc
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=16, radius=0.245)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x / 0.49 + 0.5, l.vert.co.y / 0.49 + 0.5)
    me = bpy.data.meshes.new("Hubcap")
    bm.to_mesh(me)
    bm.free()
    h = link(bpy.data.objects.new("Hubcap", me))
    h.location = (x, s * 0.802, 0.3)
    h.rotation_euler = (-s * math.pi / 2, 0, 0)
    h.data.materials.append(M["hub"])


for x in (WB, -WB):
    for s in (-1, 1):
        wheel(x, s)

# ------------------------------------------------------------------ showroom
def floor():
    me = bpy.data.meshes.new("Floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=20)
    bm.loops.layers.uv.verify()
    uv = bm.loops.layers.uv.active
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x / 40 + 0.5, l.vert.co.y / 40 + 0.5)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("Floor", me)
    scene.collection.objects.link(o)
    m = bpy.data.materials.new("Floor")
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.35
    tc = N.new("ShaderNodeTexCoord")
    mp = N.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (30, 30, 1)
    img = N.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(TEX, "checker.png"))
    img.interpolation = "Closest"
    L.new(tc.outputs["UV"], mp.inputs["Vector"])
    L.new(mp.outputs["Vector"], img.inputs["Vector"])
    # radial fade to black + turntable ring
    ln = N.new("ShaderNodeVectorMath"); ln.operation = "LENGTH"
    L.new(tc.outputs["Object"], ln.inputs[0])
    fade = N.new("ShaderNodeMapRange")
    fade.inputs["From Min"].default_value = 3.5
    fade.inputs["From Max"].default_value = 9.0
    L.new(ln.outputs["Value"], fade.inputs["Value"])
    mix = N.new("ShaderNodeMix"); mix.data_type = "RGBA"
    mix.inputs[7].default_value = (0, 0, 0, 1)
    L.new(fade.outputs["Result"], mix.inputs["Factor"])
    L.new(img.outputs["Color"], mix.inputs[6])
    sub = N.new("ShaderNodeMath"); sub.operation = "SUBTRACT"; sub.inputs[1].default_value = 4.6
    L.new(ln.outputs["Value"], sub.inputs[0])
    ab = N.new("ShaderNodeMath"); ab.operation = "ABSOLUTE"
    L.new(sub.outputs[0], ab.inputs[0])
    lt = N.new("ShaderNodeMath"); lt.operation = "LESS_THAN"; lt.inputs[1].default_value = 0.025
    L.new(ab.outputs[0], lt.inputs[0])
    ring = N.new("ShaderNodeMix"); ring.data_type = "RGBA"
    ring.inputs[7].default_value = lin((40, 40, 40))
    L.new(lt.outputs[0], ring.inputs["Factor"])
    L.new(mix.outputs[2], ring.inputs[6])
    L.new(ring.outputs[2], b.inputs["Base Color"])
    o.data.materials.append(m)


floor()

# world: grey-to-black studio gradient for the camera, dim fill for lighting
w = bpy.data.worlds.new("Studio")
scene.world = w
w.use_nodes = True
nt = w.node_tree
N, L = nt.nodes, nt.links
for n in list(N):
    N.remove(n)
out = N.new("ShaderNodeOutputWorld")
tc = N.new("ShaderNodeTexCoord")
sep = N.new("ShaderNodeSeparateXYZ")
L.new(tc.outputs["Generated"], sep.inputs[0])
mr = N.new("ShaderNodeMapRange")
mr.inputs["From Min"].default_value = 0.0
mr.inputs["From Max"].default_value = 0.55
L.new(sep.outputs["Z"], mr.inputs["Value"])
ramp = N.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (0.002, 0.002, 0.002, 1)
ramp.color_ramp.elements[1].color = lin((78, 78, 78))
L.new(mr.outputs["Result"], ramp.inputs["Fac"])
bg_cam = N.new("ShaderNodeBackground")
L.new(ramp.outputs["Color"], bg_cam.inputs["Color"])
bg_lit = N.new("ShaderNodeBackground")
bg_lit.inputs["Color"].default_value = lin((200, 205, 212))
bg_lit.inputs["Strength"].default_value = 0.25
lp = N.new("ShaderNodeLightPath")
ms = N.new("ShaderNodeMixShader")
L.new(lp.outputs["Is Camera Ray"], ms.inputs["Fac"])
L.new(bg_lit.outputs[0], ms.inputs[1])
L.new(bg_cam.outputs[0], ms.inputs[2])
L.new(ms.outputs[0], out.inputs["Surface"])


def light(name, kind, loc, energy, size=1.0, target=(0, 0, 0.5), spot=None, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, kind)
    d.energy = energy
    d.color = color
    if kind == "AREA":
        d.size = size
    if kind == "SPOT":
        d.spot_size = spot
        d.spot_blend = 0.6
        d.shadow_soft_size = size
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = loc
    dvec = Vector(target) - Vector(loc)
    o.rotation_euler = dvec.to_track_quat("-Z", "Y").to_euler()
    return o


light("Key", "AREA", (3.0, -3.0, 6.0), 520, 9.0)
top = light("Top", "SPOT", (0, 0, 9), 450, 2.0, (0, 0, 0), math.radians(55))
top.visible_glossy = False  # keep the overhead pool off the paint
rim = light("Rim", "AREA", (-4.0, 3.5, 3.5), 350, 3.0, color=(0.85, 0.9, 1.0))
rim.visible_glossy = False  # its mirror image was bleaching the roof

# ------------------------------------------------------------------ render setup
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = 480
scene.render.resolution_y = 360
scene.render.filter_size = 0.7
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.view_settings.exposure = -0.35

cam_d = bpy.data.cameras.new("Cam")
cam_d.lens = 45
cam = bpy.data.objects.new("Cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(name, loc, target=(0, 0, 0.55)):
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(RENDERS, name + ".png")
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.save_as_mainfile(filepath=os.path.join(CAR, "hatch.blend"))

shots = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["front", "rear"]
if "front" in shots:
    shoot("showroom_front", (4.9, -4.5, 1.55), (0.15, 0, 0.6))
if "side" in shots:
    shoot("inspect_side", (0.2, -7.5, 0.9), (0, 0, 0.7))
if "top" in shots:
    shoot("inspect_top", (4.0, -3.0, 3.2), (0, 0, 0.6))
if "rear" in shots:
    shoot("showroom_rear", (-4.8, -4.6, 1.6), (-0.15, 0, 0.6))

# game-ready export (car only)
bpy.ops.object.select_all(action="DESELECT")
for o in car.children:
    o.select_set(True)
car.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(CAR, "hatch.glb"), use_selection=True, export_format="GLB")
print("done")
