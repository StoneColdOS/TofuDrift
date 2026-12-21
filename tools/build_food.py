"""Build the two delivery orders as small, textured 3D models for the in-car food inset.

python3 tools/build_food.py  -> assets/food/{bento,ramen,tofu,takoyaki,gyoza,drinks,dessert}.glb

Units are centimetres (Blender Z up, +Y = car forward). Naming convention the game reads:
  static_*  : container (box / bowl), gets a trimesh collider
  item_*    : loose food, becomes a rigid body with a convex collider
  broth, noodles : ramen only, move with the slosh instead of physics
Any model with the same names (e.g. made in another tool) can replace these files.
Textures are generated here (numpy + PIL) at PS1 sizes and filtered nearest.
"""
import math
import os
import random

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "food")
TEX = os.path.join(OUT, "tex")
os.makedirs(TEX, exist_ok=True)
R = np.random.default_rng(7)
random.seed(7)


# ---------------------------------------------------------------- textures

def noise(w, h, cells, seed):
    g = np.random.default_rng(seed).random((cells, cells))
    im = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(im).astype(np.float32) / 255.0


def mix(a, b, t):
    a = np.array(a, np.float32)
    b = np.array(b, np.float32)
    return a + (b - a) * t[..., None]


def save(name, arr_or_img):
    im = arr_or_img if isinstance(arr_or_img, Image.Image) else Image.fromarray(np.clip(arr_or_img, 0, 255).astype(np.uint8))
    path = os.path.join(TEX, name + ".png")
    im.convert("RGB").save(path)
    return path


def tex_rice():
    im = Image.new("RGB", (128, 128), (214, 210, 198))
    d = ImageDraw.Draw(im)
    for _ in range(420):
        x, y = random.uniform(0, 128), random.uniform(0, 128)
        a = random.uniform(0, math.pi)
        dx, dy = math.cos(a) * 3.2, math.sin(a) * 3.2
        d.line([(x - dx, y - dy + 0.8), (x + dx, y + dy + 0.8)], fill=(178, 172, 160), width=3)
        d.line([(x - dx, y - dy), (x + dx, y + dy)], fill=(246, 244, 236), width=3)
        d.point((x - dx * 0.3, y - dy * 0.3 - 0.6), fill=(255, 255, 252))
    for _ in range(14):  # black sesame
        x, y = random.uniform(0, 128), random.uniform(0, 128)
        d.ellipse([x, y, x + 2.5, y + 1.6], fill=(24, 20, 18))
    return save("rice", im)


def tex_fried_tofu():
    n = noise(64, 64, 9, 1) * 0.6 + noise(64, 64, 24, 2) * 0.4
    a = mix((236, 186, 104), (152, 86, 32), np.clip((n - 0.35) * 2.2, 0, 1))
    spots = noise(64, 64, 40, 3) > 0.8
    a[spots] = a[spots] * 0.72
    return save("tofu", a)


def tex_tamago_face():
    im = Image.new("RGB", (64, 64), (244, 196, 58))
    d = ImageDraw.Draw(im)
    # rolled omelette: nested rounded layers, alternating light / browned
    for k in range(7):
        m = 3 + k * 4
        col = (252, 218, 96) if k % 2 == 0 else (226, 168, 44)
        d.rounded_rectangle([m, m * 0.7 + 2, 63 - m, 63 - m * 0.7 - 2], radius=10 - k, outline=col, width=2)
    arr = np.asarray(im).astype(np.float32)
    arr *= (0.9 + 0.1 * noise(64, 64, 12, 4))[..., None]
    return save("tamago_face", arr)


def tex_tamago_side():
    n = noise(32, 32, 6, 5)
    return save("tamago_side", mix((246, 200, 64), (196, 130, 40), np.clip(n - 0.45, 0, 1) * 2))


def tex_takuan():
    y, x = np.mgrid[0:32, 0:32] / 31.0 * 2 - 1
    r = np.sqrt(x * x + y * y)
    ang = np.arctan2(y, x)
    lines = (np.sin(ang * 18) > 0.85) * 0.15
    a = mix((250, 226, 70), (230, 186, 20), np.clip(r, 0, 1))
    a *= (1.0 - lines)[..., None]
    return save("takuan", a)


def tex_shibazuke():
    n = noise(32, 32, 7, 6)
    return save("shibazuke", mix((182, 52, 128), (96, 18, 72), n))


def tex_broccoli():
    n = noise(64, 64, 30, 7) * 0.7 + noise(64, 64, 8, 8) * 0.3
    a = mix((104, 156, 62), (28, 78, 30), n)
    return save("broccoli", a)


def tex_stem():
    n = noise(16, 16, 4, 9)
    return save("stem", mix((196, 216, 140), (150, 186, 96), n))


def tex_sausage():
    n = noise(32, 32, 6, 10)
    a = mix((228, 70, 48), (160, 28, 24), n)
    a[:5] = (240, 170, 150)  # cut end band at the top of the map
    return save("sausage", a)


def tex_umeboshi():
    n = noise(32, 32, 14, 11)
    return save("umeboshi", mix((200, 44, 60), (110, 10, 28), n))


def tex_lacquer(name, base, seed):
    n = noise(32, 32, 16, seed)
    a = np.ones((32, 32, 3), np.float32) * np.array(base, np.float32) * (0.85 + 0.3 * n[..., None])
    return save(name, a)


def tex_bowl():
    w, h = 256, 128
    a = np.zeros((h, w, 3), np.float32)
    v = np.linspace(0, 1, h)[:, None] * np.ones((1, w))
    u = np.linspace(0, 1, w)[None, :] * np.ones((h, 1))
    sp = noise(w, h, 80, 12)
    outside = v < 0.46
    a[outside] = (np.array((30, 42, 86)) * (0.8 + 0.5 * sp[..., None]))[outside]
    rim = (v >= 0.46) & (v < 0.52)
    a[rim] = (238, 230, 212)
    inside = v >= 0.52
    a[inside] = (240, 234, 216)
    band = (v >= 0.55) & (v < 0.63)
    # raimon (square spiral) band, the classic ramen bowl border
    cell = ((u * 32) % 1.0, ((v - 0.55) / 0.08))
    cx, cy = cell
    meander = ((np.abs(cx - 0.5) > 0.38) | (cy < 0.15) | ((cy > 0.45) & (cy < 0.6) & (cx > 0.3)) |
               ((cx > 0.3) & (cx < 0.45) & (cy > 0.45)))
    a[band & meander] = (196, 34, 36)
    a[inside & (v > 0.85)] *= 0.93
    return save("bowl", a)


def tex_broth():
    s = 128
    y, x = np.mgrid[0:s, 0:s] / (s - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    n = noise(s, s, 10, 13)
    a = mix((232, 168, 82), (178, 102, 36), np.clip(r * 0.8 + n * 0.3, 0, 1))
    im = Image.fromarray(a.astype(np.uint8))
    d = ImageDraw.Draw(im)
    for _ in range(26):  # fat droplets, small and soft
        cx, cy = random.uniform(14, 114), random.uniform(14, 114)
        rr = random.choice((1, 1.5, 2))
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=(240, 186, 96))
        d.point((cx - rr * 0.4, cy - rr * 0.4), fill=(255, 236, 180))
    for _ in range(40):  # pepper / sesame
        cx, cy = random.uniform(0, 128), random.uniform(0, 128)
        d.point((cx, cy), fill=(70, 40, 20))
    return save("broth", im)


def tex_noodle():
    a = np.zeros((8, 8, 3), np.float32)
    a[:] = mix((250, 228, 150), (214, 180, 92), np.linspace(0, 1, 8)[:, None] * np.ones((1, 8)))
    return save("noodle", a)


def tex_chashu():
    s = 64
    y, x = np.mgrid[0:s, 0:s] / (s - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    ang = np.arctan2(y, x)
    wob = noise(s, s, 6, 19) * 2.0
    spiral = np.sin(r * 11 - ang + wob) > -0.35   # mostly meat, thin wavy fat lines
    a = np.where(spiral[..., None], np.array((172, 100, 78), np.float32), np.array((236, 214, 188), np.float32))
    n = noise(s, s, 16, 14)
    a = a * (0.85 + 0.25 * n[..., None])
    edge = r > 0.82
    a[edge] = mix((120, 60, 30), (70, 34, 18), n)[edge]
    return save("chashu", a)


def tex_seared():
    n = noise(32, 32, 10, 15)
    return save("seared", mix((140, 76, 40), (70, 34, 18), n))


def tex_egg_face():
    s = 64
    y, x = np.mgrid[0:s, 0:s] / (s - 1) * 2 - 1
    x = x / 0.78
    r = np.sqrt(x * x + (y * 1.15) ** 2)
    a = np.ones((s, s, 3), np.float32) * np.array((246, 240, 230), np.float32)
    a[r > 0.9] = (206, 156, 96)  # marinated rim
    ry = np.sqrt((x * 1.6) ** 2 + ((y + 0.05) * 1.7) ** 2)
    yolk = ry < 0.62
    a[yolk] = mix((250, 176, 44), (218, 92, 18), np.clip(1 - ry / 0.62, 0, 1) ** 0.7)[yolk]
    shine = (np.abs(x * 1.6 + 0.25) < 0.08) & (np.abs(y + 0.2) < 0.1)
    a[shine] = (255, 222, 150)
    return save("egg_face", a)


def tex_egg_skin():
    n = noise(32, 32, 6, 16)
    return save("egg_skin", mix((222, 176, 116), (178, 118, 62), n))


def tex_nori():
    n = noise(64, 64, 40, 17)
    a = mix((12, 18, 14), (34, 50, 32), (n > 0.62).astype(np.float32) * n)
    return save("nori", a)


def tex_naruto():
    s = 64
    y, x = np.mgrid[0:s, 0:s] / (s - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    ang = np.arctan2(y, x)
    sp = (np.sin(r * 14 - ang) > 0.55) & (r < 0.75)
    a = np.ones((s, s, 3), np.float32) * np.array((246, 242, 238), np.float32)
    a[sp] = (232, 76, 132)
    return save("naruto", a)


def tex_menma():
    x = np.linspace(0, 1, 32)[None, :] * np.ones((32, 1))
    fib = (np.sin(x * 60) > 0.6) * 0.2
    a = mix((206, 166, 92), (160, 118, 52), fib + noise(32, 32, 6, 18) * 0.4)
    return save("menma", a)


def tex_negi():
    s = 32
    y, x = np.mgrid[0:s, 0:s] / (s - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    a = np.ones((s, s, 3), np.float32) * np.array((214, 236, 170), np.float32)
    a[r > 0.7] = (84, 168, 58)
    a[r < 0.3] = (236, 246, 206)
    return save("negi", a)


def tex_flat(name, rgb):
    return save(name, np.ones((8, 8, 3), np.float32) * np.array(rgb, np.float32))


# ---------------------------------------------------------------- materials + meshes

_mats = {}


def material(name, tex, rough=0.6, spec=0.3):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(tex)
    img.interpolation = "Closest"
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    _mats[name] = m
    return m


def obj_from_bm(name, bm, mats, loc=(0, 0, 0), rot=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    return ob


def uv_map(bm, top_fit=None, side_scale=0.25, top_scale=0.12, top_mat=0, side_mat=1, bottom_mat=None):
    """Top faces (normal up) get planar UVs (fit to a rect, or tiled), others a simple wrap."""
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        nz = f.normal.z
        if nz > 0.6:
            f.material_index = top_mat
            for l in f.loops:
                p = l.vert.co
                if top_fit:
                    x0, y0, x1, y1 = top_fit
                    l[uv].uv = ((p.x - x0) / (x1 - x0), (p.y - y0) / (y1 - y0))
                else:
                    l[uv].uv = (p.x * top_scale, p.y * top_scale)
        else:
            f.material_index = side_mat if (nz > -0.6 or bottom_mat is None) else bottom_mat
            n = f.normal
            for l in f.loops:
                p = l.vert.co
                h = p.x if abs(n.x) < abs(n.y) else p.y
                l[uv].uv = (h * side_scale + 0.5, p.z * side_scale + 0.5)


def cube(bm, size, center=(0, 0, 0)):
    m = Matrix.Translation(center) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def cyl(bm, r, depth, segs=16, center=(0, 0, 0), r2=None):
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r if r2 is None else r2,
                          depth=depth, matrix=Matrix.Translation(center))


def bevel_all(bm, amt, segs=2):
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=amt, segments=segs, affect="EDGES", profile=0.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def export(name):
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True)
    print("wrote", path, len(bpy.data.objects), "objects")


# ---------------------------------------------------------------- bento

def build_bento():
    clear_scene()
    lac_out = material("lacquer_black", tex_lacquer("lacquer_black", (26, 20, 20), 20), 0.25)
    lac_in = material("lacquer_red", tex_lacquer("lacquer_red", (112, 18, 16), 21), 0.35)
    # box: floor, walls, dividers. One object per part so each gets a solid box collider.
    parts = [((20, 14, 0.5), (0, 0, 0.25)), ((20, 0.5, 4.5), (0, 6.75, 2.25)), ((20, 0.5, 4.5), (0, -6.75, 2.25)),
             ((0.5, 14, 4.5), (9.75, 0, 2.25)), ((0.5, 14, 4.5), (-9.75, 0, 2.25)),
             ((0.4, 13, 3.2), (-1.0, 0, 2.1)), ((10.3, 0.4, 3.2), (4.35, 0, 2.1)), ((0.4, 6.3, 3.2), (4.25, -3.35, 2.1))]
    for k, (sz, c) in enumerate(parts):
        bm = bmesh.new()
        cube(bm, sz)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            w = f.calc_center_median() + Vector(c)
            outer = abs(w.x) > 9.9 or abs(w.y) > 6.9 or f.normal.z < -0.6
            f.material_index = 0 if outer else 1
            for l in f.loops:
                p = l.vert.co + Vector(c)
                l[uv].uv = (p.x * 0.1, (p.y + p.z) * 0.1)
        obj_from_bm(f"static_box_{k}", bm, [lac_out, lac_in], loc=c)

    # rice: a domed slab of packed rice
    rice = material("rice", tex_rice(), 0.8)
    bm = bmesh.new()
    cube(bm, (8.0, 12.6, 2.0), (0, 0, 0))
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=7, use_grid_fill=True)
    nn = noise(64, 64, 10, 30)
    for v in bm.verts:
        t = (v.co.z + 1.0) / 2.0  # 0 bottom .. 1 top
        dome = (1 - (abs(v.co.x) / 4.0) ** 4) * (1 - (abs(v.co.y) / 6.3) ** 4)
        bump = nn[int((v.co.y / 12.6 + 0.5) * 63), int((v.co.x / 8.0 + 0.5) * 63)]
        v.co.z = -1.4 + t * (2.4 + 1.2 * max(dome, 0) + 0.35 * bump)
        v.co.x *= 1.0 - 0.06 * t
        v.co.y *= 1.0 - 0.04 * t
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_map(bm, top_scale=0.13, side_scale=0.13, top_mat=0, side_mat=0)
    obj_from_bm("item_rice", bm, [rice], loc=(-5.3, 0, 0.5 + 1.4))

    ume = material("umeboshi", tex_umeboshi(), 0.35)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        v.co *= 1.0 + 0.08 * math.sin(v.co.x * 9) * math.cos(v.co.y * 7)
        v.co.z *= 0.75
    uv_map(bm, top_scale=0.5, side_scale=0.5, top_mat=0, side_mat=0)
    obj_from_bm("item_umeboshi", bm, [ume], loc=(-5.3, 0.4, 5.1))

    tofu = material("tofu", tex_fried_tofu(), 0.55)
    for k in range(4):
        bm = bmesh.new()
        cube(bm, (2.4, 2.4, 2.2))
        bevel_all(bm, 0.25, 1)
        for v in bm.verts:
            v.co += Vector((R.normal(0, 0.05), R.normal(0, 0.05), R.normal(0, 0.05)))
        uv_map(bm, top_scale=0.4, side_scale=0.4, top_mat=0, side_mat=0)
        x = 0.7 + (k % 2) * 2.7
        y = 1.7 + (k // 2) * 2.8
        obj_from_bm(f"item_tofu_{k}", bm, [tofu], loc=(x, y, 0.5 + 1.15), rot=(0, 0, R.uniform(-0.2, 0.2)))

    tface = material("tamago_face", tex_tamago_face(), 0.5)
    tside = material("tamago_side", tex_tamago_side(), 0.5)
    for k in range(2):
        bm = bmesh.new()
        cube(bm, (3.4, 2.5, 1.4))
        bevel_all(bm, 0.45, 2)
        uv_map(bm, top_fit=(-1.7, -1.25, 1.7, 1.25), side_scale=0.3, top_mat=0, side_mat=1)
        obj_from_bm(f"item_tamago_{k}", bm, [tface, tside], loc=(7.4, 1.8 + k * 2.9, 0.5 + 0.75),
                    rot=(0, 0, R.uniform(-0.1, 0.1)))

    tak = material("takuan", tex_takuan(), 0.4)
    for k in range(3):
        bm = bmesh.new()
        cyl(bm, 1.5, 0.45, 14)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, 0),
                               plane_no=(0, 1, 0), clear_inner=True)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        uv_map(bm, top_fit=(-1.5, -1.5, 1.5, 1.5), side_scale=0.3, top_mat=0, side_mat=0)
        obj_from_bm(f"item_takuan_{k}", bm, [tak], loc=(0.6 + k * 1.1, -5.0, 0.5 + 0.25 + k * 0.3),
                    rot=(0, 0, 0.3))

    shi = material("shibazuke", tex_shibazuke(), 0.4)
    for k in range(6):
        bm = bmesh.new()
        cube(bm, (R.uniform(0.6, 1.0), R.uniform(1.2, 1.8), 0.5))
        bevel_all(bm, 0.12, 1)
        uv_map(bm, top_scale=0.6, side_scale=0.6, top_mat=0, side_mat=0)
        obj_from_bm(f"item_pickle_{k}", bm, [shi], loc=(0.4 + (k % 3) * 1.2, -2.2 - (k // 3) * 1.3, 0.8 + k * 0.1),
                    rot=(0, 0, R.uniform(-0.6, 0.6)))

    head = material("broccoli", tex_broccoli(), 0.8)
    stem = material("stem", tex_stem(), 0.6)
    for k in range(2):
        bm = bmesh.new()
        cyl(bm, 0.45, 1.6, 8, center=(0, 0, -0.6), r2=0.6)
        for i in range(5):
            a = i / 5 * math.tau
            c = Vector((math.cos(a) * 0.75, math.sin(a) * 0.75, 0.45))
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.75, matrix=Matrix.Translation(c))
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.85, matrix=Matrix.Translation((0, 0, 0.75)))
        for v in bm.verts:
            if v.co.z > -0.1:
                v.co += v.co.normalized() * 0.08 * math.sin(v.co.x * 11 + v.co.y * 13)
        for f in bm.faces:
            f.material_index = 0 if f.calc_center_median().z > -0.05 else 1
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.5, l.vert.co.y * 0.5 + l.vert.co.z * 0.3)
        obj_from_bm(f"item_broccoli_{k}", bm, [head, stem], loc=(6.0 + k * 2.2, -2.2 - k * 0.6, 2.2),
                    rot=(0.4, -0.2 + k * 0.5, 0))

    saus = material("sausage", tex_sausage(), 0.3)
    for k in range(2):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.85,
                                  matrix=Matrix.Translation((0, 0, 0.35)))
        for v in bm.verts:   # body: stretch the upper half into a capsule
            if v.co.z > 0.35:
                v.co.z += 0.4
        for i in range(6):   # little octopus legs, flared
            a = i / 6 * math.tau
            m = Matrix.Translation((math.cos(a) * 0.5, math.sin(a) * 0.5, -0.45)) @ \
                Matrix.Rotation(0.6, 4, Vector((-math.sin(a), math.cos(a), 0)))
            bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.12, radius2=0.28, depth=0.9, matrix=m)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (math.atan2(l.vert.co.y, l.vert.co.x) / math.tau + 0.5, 0.9 - (l.vert.co.z + 1.0) / 3.0)
        obj_from_bm(f"item_sausage_{k}", bm, [saus], loc=(6.4 + k * 2.0, -5.0, 1.6), rot=(0, 0, k))
    export("bento")


# ---------------------------------------------------------------- ramen

BOWL_PROFILE = [  # (radius, height) from the foot, round the outside, over the rim, down the inside
    (3.6, 0.0), (4.0, 0.0), (4.1, 0.7), (4.6, 0.9), (6.4, 2.6), (8.0, 5.0), (9.1, 7.0), (9.2, 7.35),
    (8.8, 7.45), (8.5, 7.1), (7.6, 4.8), (6.0, 2.6), (3.8, 1.25), (0.01, 1.15),
]
BROTH_Z = 5.6


def bowl_radius_at(z):
    inner = BOWL_PROFILE[9:]
    for (r0, z0), (r1, z1) in zip(inner, inner[1:]):
        if z1 <= z <= z0:
            return r1 + (r0 - r1) * (z - z1) / (z0 - z1)
    return 3.8


def build_ramen():
    clear_scene()
    bowl = material("bowl", tex_bowl(), 0.2)
    segs = 32
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    rings = []
    for (r, z) in BOWL_PROFILE:
        rings.append([bm.verts.new((math.cos(i / segs * math.tau) * r, math.sin(i / segs * math.tau) * r, z))
                      for i in range(segs)])
    n = len(BOWL_PROFILE) - 1
    vs = [0.0, 0.08, 0.14, 0.2, 0.3, 0.38, 0.45, 0.48, 0.5, 0.53, 0.62, 0.75, 0.88, 1.0]
    for j in range(n):
        for i in range(segs):
            a, b = rings[j][i], rings[j][(i + 1) % segs]
            c, d = rings[j + 1][(i + 1) % segs], rings[j + 1][i]
            f = bm.faces.new((a, b, c, d))
            for l, (uu, vv) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                l[uv].uv = (uu / segs, 1.0 - vs[vv])
    bm.faces.new(list(reversed(rings[0])))   # foot underside
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.02)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj_from_bm("static_bowl", bm, [bowl])

    broth = material("broth", tex_broth(), 0.15)
    rb = bowl_radius_at(BROTH_Z) - 0.05
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, cap_tris=True, segments=32, radius=rb)
    uv_map(bm, top_fit=(-rb, -rb, rb, rb), top_mat=0, side_mat=0)
    obj_from_bm("broth", bm, [broth], loc=(0, 0, BROTH_Z))

    nood = material("noodle", tex_noodle(), 0.45)
    bm = bmesh.new()
    for s in range(18):
        a0 = R.uniform(0, math.tau)
        rad = R.uniform(1.0, 5.0)
        pts = []
        for k in range(12):
            t = k / 11
            a = a0 + t * R.uniform(1.4, 2.4)
            rr = rad + math.sin(t * 9 + s) * 0.6
            pts.append(Vector((math.cos(a) * rr, math.sin(a) * rr, BROTH_Z + 0.05 + 0.3 * math.sin(t * 7 + s))))
        prev = None
        for k, p in enumerate(pts):
            tng = (pts[min(k + 1, 11)] - pts[max(k - 1, 0)]).normalized()
            side = tng.cross(Vector((0, 0, 1))).normalized()
            up = side.cross(tng)
            ring = [bm.verts.new(p + (side * math.cos(q * math.pi / 2) + up * math.sin(q * math.pi / 2)) * 0.16)
                    for q in range(4)]
            if prev:
                for q in range(4):
                    bm.faces.new((prev[q], prev[(q + 1) % 4], ring[(q + 1) % 4], ring[q]))
            prev = ring
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for i, l in enumerate(f.loops):
            l[uvl].uv = (0.5, (i % 4) / 3.0)
    obj_from_bm("noodles", bm, [nood])

    top_z = BROTH_Z + 0.2
    chf = material("chashu", tex_chashu(), 0.4)
    sear = material("seared", tex_seared(), 0.5)
    for k, (x, y) in enumerate(((-3.0, 2.2), (-3.6, -1.4))):
        bm = bmesh.new()
        cyl(bm, 2.6, 0.5, 18)
        for v in bm.verts:
            v.co.x *= 1.0 + 0.06 * math.sin(math.atan2(v.co.y, v.co.x) * 3 + k)
        uv_map(bm, top_fit=(-2.6, -2.6, 2.6, 2.6), side_scale=0.3, top_mat=0, side_mat=1)
        obj_from_bm(f"item_chashu_{k}", bm, [chf, sear], loc=(x, y, top_z + 0.25 + k * 0.3), rot=(0.08, -0.1, k))

    ef = material("egg_face", tex_egg_face(), 0.25)
    es = material("egg_skin", tex_egg_skin(), 0.35)
    for k, (x, y) in enumerate(((3.4, 2.4), (4.0, -1.4))):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=1.0)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, 0),
                               plane_no=(0, 0, -1), clear_inner=True)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        for v in bm.verts:
            v.co.x *= 2.3
            v.co.y *= 1.7
            v.co.z *= 1.5
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:   # flip so the cut face is up
            pass
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi, 3, "X"))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        uv_map(bm, top_fit=(-2.3, -1.7, 2.3, 1.7), side_scale=0.3, top_mat=0, side_mat=1)
        obj_from_bm(f"item_egg_{k}", bm, [ef, es], loc=(x, y, top_z + 1.0), rot=(0, 0, 1.2 - k * 0.6))

    nori = material("nori", tex_nori(), 0.95)
    bm = bmesh.new()
    cube(bm, (5.0, 0.22, 5.4))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x * 0.2 + 0.5, l.vert.co.z * 0.2 + 0.5)
    obj_from_bm("item_nori", bm, [nori], loc=(0.4, 6.3, BROTH_Z + 1.7), rot=(-0.38, 0, 0))

    nar = material("naruto", tex_naruto(), 0.4)
    nside = material("naruto_side", tex_flat("naruto_side", (244, 238, 232)), 0.5)
    for k, (x, y) in enumerate(((0.9, -3.6), (-0.6, -4.9))):
        bm = bmesh.new()
        cyl(bm, 1.35, 0.35, 20)
        for v in bm.verts:   # ridged edge
            a = math.atan2(v.co.y, v.co.x)
            if v.co.xy.length > 0.5:
                v.co.xy *= 1.0 + 0.08 * (1 if round(a / math.tau * 20) % 2 else -1)
        uv_map(bm, top_fit=(-1.35, -1.35, 1.35, 1.35), side_scale=0.4, top_mat=0, side_mat=1)
        obj_from_bm(f"item_naruto_{k}", bm, [nar, nside], loc=(x, y, top_z + 0.2 + k * 0.25), rot=(0.1, 0, k))

    men = material("menma", tex_menma(), 0.5)
    for k in range(4):
        bm = bmesh.new()
        cube(bm, (0.5, 2.6, 0.45))
        uv_map(bm, top_scale=0.38, side_scale=0.38, top_mat=0, side_mat=0)
        obj_from_bm(f"item_menma_{k}", bm, [men], loc=(-0.6 + k * 0.55, 1.4 + (k % 2) * 0.3, top_z + 0.25 + k * 0.1),
                    rot=(0, 0, 0.3 + k * 0.08))

    neg = material("negi", tex_negi(), 0.4)
    for k in range(12):
        bm = bmesh.new()
        cyl(bm, 0.33, 0.18, 8)
        uv_map(bm, top_fit=(-0.33, -0.33, 0.33, 0.33), side_scale=1.0, top_mat=0, side_mat=0)
        obj_from_bm(f"item_negi_{k}", bm, [neg],
                    loc=(R.uniform(-1.6, 2.2), R.uniform(-1.8, 0.8), top_z + 0.5 + k * 0.05))
    export("ramen")


# ---------------------------------------------------------------- shared tray

def tray(w, d, wall_h, thick, mat_out, mat_in, pockets=()):
    """Open box: static_box_0 is the floor (the game puts a thick slab under it), then 4 walls and
    any extra divider walls given as ((sx, sy, sz), (cx, cy, cz))."""
    parts = [((w, d, thick), (0, 0, thick / 2)),
             ((w, thick, wall_h), (0, d / 2 - thick / 2, wall_h / 2)), ((w, thick, wall_h), (0, -d / 2 + thick / 2, wall_h / 2)),
             ((thick, d, wall_h), (w / 2 - thick / 2, 0, wall_h / 2)), ((thick, d, wall_h), (-w / 2 + thick / 2, 0, wall_h / 2))]
    parts += list(pockets)
    for k, (sz, c) in enumerate(parts):
        bm = bmesh.new()
        cube(bm, sz)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            wc = f.calc_center_median() + Vector(c)
            outer = abs(wc.x) > w / 2 - thick * 0.6 or abs(wc.y) > d / 2 - thick * 0.6 or f.normal.z < -0.6
            f.material_index = 0 if outer else 1
            for l in f.loops:
                q = l.vert.co + Vector(c)
                l[uv].uv = (q.x * 0.08, (q.y + q.z) * 0.08)
        obj_from_bm(f"static_box_{k}", bm, [mat_out, mat_in], loc=c)


def tex_noise_col(name, a, b, cells, seed, size=64):
    return save(name, mix(a, b, noise(size, size, cells, seed)))


# ---------------------------------------------------------------- tofu: silky blocks in a cedar tray

def build_tofu():
    clear_scene()
    cedar = material("cedar", tex_noise_col("cedar", (176, 122, 72), (128, 82, 44), 10, 40), 0.7)
    cedar_in = material("cedar_in", tex_noise_col("cedar_in", (204, 160, 108), (170, 122, 76), 8, 41), 0.7)
    tray(18, 12, 3.0, 0.5, cedar, cedar_in)
    silk = material("silken", tex_noise_col("silken", (246, 242, 226), (226, 220, 198), 6, 42), 0.35)
    for k in range(6):
        bm = bmesh.new()
        cube(bm, (4.8, 4.8, 3.0))
        bevel_all(bm, 0.2, 1)
        uv_map(bm, top_scale=0.2, side_scale=0.2, top_mat=0, side_mat=0)
        x = -5.4 + (k % 3) * 5.4
        y = -2.6 + (k // 3) * 5.2
        obj_from_bm(f"item_tofu_{k}", bm, [silk], loc=(x, y, 0.5 + 1.55), rot=(0, 0, R.uniform(-0.05, 0.05)))
    export("tofu")


# ---------------------------------------------------------------- takoyaki: balls that roll

def build_takoyaki():
    clear_scene()
    paper = material("boat", tex_noise_col("boat", (228, 214, 180), (200, 184, 146), 5, 50), 0.8)
    paper_in = material("boat_in", tex_noise_col("boat_in", (240, 230, 204), (214, 200, 168), 5, 51), 0.8)
    tray(17, 9, 1.6, 0.4, paper, paper_in)
    s = 64
    y, x = np.mgrid[0:s, 0:s] / (s - 1)
    n = noise(s, s, 12, 52)
    a = mix((214, 150, 70), (160, 92, 36), n)                          # golden batter
    top = y < 0.45
    a[top] = mix((92, 46, 22), (60, 28, 12), n)[top]                   # sauce on top
    zig = top & (np.abs(np.sin(x * 26) * 0.12 + 0.22 - y) < 0.035)     # mayo zigzag
    a[zig] = (246, 240, 220)
    nori_spk = top & (noise(s, s, 40, 53) > 0.78)
    a[nori_spk] = (40, 70, 30)
    ball = material("takoyaki", save("takoyaki", a), 0.4)
    for k in range(8):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.3)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                c = l.vert.co
                l[uv].uv = (math.atan2(c.y, c.x) / math.tau + 0.5, 0.5 - c.z / 2.6)
        obj_from_bm(f"item_ball_{k}", bm, [ball], loc=(-5.6 + (k % 4) * 3.7, -1.9 + (k // 4) * 3.8, 0.4 + 1.32))
    flake = material("katsuobushi", tex_noise_col("katsuobushi", (214, 158, 120), (168, 108, 74), 6, 54), 0.8)
    for k in range(6):
        bm = bmesh.new()
        cube(bm, (R.uniform(0.9, 1.4), R.uniform(0.7, 1.1), 0.08))
        uv_map(bm, top_scale=0.6, side_scale=0.6, top_mat=0, side_mat=0)
        obj_from_bm(f"item_flake_{k}", bm, [flake], loc=(R.uniform(-5, 5), R.uniform(-2, 2), 3.2 + k * 0.1),
                    rot=(R.uniform(-0.3, 0.3), R.uniform(-0.3, 0.3), R.uniform(0, 3)))
    export("takoyaki")


# ---------------------------------------------------------------- gyoza: a neat row and a soy dish

def build_gyoza():
    clear_scene()
    plast = material("gyoza_tray", tex_flat("gyoza_tray", (24, 24, 26)), 0.3)
    plast_in = material("gyoza_tray_in", tex_flat("gyoza_tray_in", (40, 38, 40)), 0.3)
    tray(19, 11, 2.2, 0.4, plast, plast_in)
    dough = material("dough", tex_noise_col("dough", (238, 228, 200), (214, 200, 168), 6, 60), 0.5)
    sear = material("gyoza_sear", tex_noise_col("gyoza_sear", (196, 128, 52), (138, 78, 26), 8, 61), 0.5)
    for k in range(6):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=1.0)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, -0.35),
                               plane_no=(0, 0, -1), clear_inner=True)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        for v in bm.verts:
            v.co.x *= 1.25
            v.co.y *= 2.4
            v.co.z *= 1.0
            if v.co.z > 0.4:   # pleats along the crimped top edge
                v.co.z += 0.12 * math.sin(v.co.y * 7.0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            f.material_index = 1 if f.normal.z < -0.6 else 0
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.3 + 0.5, l.vert.co.y * 0.2 + 0.5)
        obj_from_bm(f"item_gyoza_{k}", bm, [dough, sear], loc=(-6.6 + k * 2.65, 1.3, 0.4 + 0.36), rot=(0, 0.25, 0))
    dish = material("soy_dish", tex_flat("soy_dish", (236, 232, 226)), 0.2)
    soy = material("soy", tex_flat("soy", (46, 20, 10)), 0.1)
    bm = bmesh.new()
    cyl(bm, 1.9, 0.9, 16, center=(0, 0, 0))
    for f in bm.faces:
        f.material_index = 1 if f.normal.z > 0.6 else 0
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (0.5, 0.5)
    obj_from_bm("item_soy_dish", bm, [dish, soy], loc=(5.6, -3.0, 0.4 + 0.46))
    export("gyoza")


# ---------------------------------------------------------------- drinks: two tall teas in a carrier

def build_drinks():
    clear_scene()
    card = material("carrier", tex_noise_col("carrier", (150, 118, 82), (122, 92, 60), 8, 70), 0.9)
    card_in = material("carrier_in", tex_noise_col("carrier_in", (168, 134, 96), (140, 108, 72), 8, 71), 0.9)
    tray(18, 9.5, 2.4, 0.45, card, card_in, pockets=[((0.45, 9.5, 2.4), (0, 0, 1.2))])
    for k, (col, col2) in enumerate((((94, 142, 64), (70, 110, 44)), ((150, 84, 40), (116, 60, 26)))):
        side = material(f"cup_{k}", tex_noise_col(f"cup_{k}", (236, 234, 228), (216, 212, 204), 4, 72 + k), 0.4)
        band = material(f"cup_band_{k}", tex_flat(f"cup_band_{k}", col), 0.4)
        lid = material(f"lid_{k}", tex_flat(f"lid_{k}", (246, 246, 246)), 0.3)
        bm = bmesh.new()
        cyl(bm, 2.4, 10.5, 16, center=(0, 0, 0), r2=3.0)          # tapered cup, wider at the top
        cyl(bm, 3.25, 0.8, 16, center=(0, 0, 5.6))                  # snap-on lid
        cyl(bm, 0.35, 1.2, 8, center=(1.4, 0, 6.4))                 # sip spout / straw stub
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            z = f.calc_center_median().z
            f.material_index = 2 if z > 5.1 else (1 if -1.2 < z < 2.2 else 0)
            for l in f.loops:
                l[uv].uv = (math.atan2(l.vert.co.y, l.vert.co.x) / math.tau + 0.5, l.vert.co.z * 0.05 + 0.5)
        obj_from_bm(f"item_cup_{k}", bm, [side, band, lid], loc=(-4.4 + k * 8.8, 0, 0.45 + 5.25))
    export("drinks")


# ---------------------------------------------------------------- dessert: strawberry shortcake

def build_dessert():
    clear_scene()
    box = material("cake_box", tex_flat("cake_box", (246, 244, 240)), 0.6)
    box_in = material("cake_box_in", tex_noise_col("cake_box_in", (236, 232, 226), (220, 214, 206), 4, 80), 0.6)
    tray(17, 15, 2.2, 0.4, box, box_in)
    s = 64
    y, x = np.mgrid[0:s, 0:s] / (s - 1)
    side = np.ones((s, s, 3), np.float32) * np.array((246, 228, 178), np.float32)   # sponge
    side[(y > 0.42) & (y < 0.55)] = (250, 248, 240)                                # cream layer
    side[(y > 0.45) & (y < 0.52) & (np.sin(x * 40) > 0.3)] = (214, 52, 64)         # berry slices
    side[y < 0.12] = (252, 250, 244)                                               # frosting rim
    cake_side = material("cake_side", save("cake_side", side), 0.6)
    cream = material("cream", tex_noise_col("cream", (252, 250, 244), (236, 232, 222), 5, 81), 0.5)
    bm = bmesh.new()
    cyl(bm, 5.6, 4.6, 24)
    uv_map(bm, top_scale=0.1, side_scale=0.11, top_mat=0, side_mat=1)
    obj_from_bm("item_cake", bm, [cream, cake_side], loc=(0, 0, 0.4 + 2.3))
    berry = material("strawberry", tex_noise_col("strawberry", (214, 30, 46), (160, 14, 30), 10, 82), 0.3)
    leaf = material("berry_leaf", tex_flat("berry_leaf", (60, 140, 50)), 0.5)
    top_z = 0.4 + 4.6
    for k in range(6):
        a = k / 6 * math.tau
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.75, radius2=0.1, depth=1.5,
                              matrix=Matrix.Translation((0, 0, 0.75)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.55, radius2=0.55, depth=0.12,
                              matrix=Matrix.Translation((0, 0, 0.0)))
        for f in bm.faces:
            f.material_index = 1 if f.calc_center_median().z < 0.1 else 0
        uv_map(bm, top_scale=0.5, side_scale=0.5, top_mat=0, side_mat=0)
        for f in bm.faces:
            f.material_index = 1 if f.calc_center_median().z < 0.1 else 0
        obj_from_bm(f"item_berry_{k}", bm, [berry, leaf], loc=(math.cos(a) * 3.8, math.sin(a) * 3.8, top_z + 0.1))
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=7, radius1=0.7, radius2=0.05, depth=1.0,
                              matrix=Matrix.Translation((0, 0, 0.5)))
        for v in bm.verts:
            v.co.x *= 1.0 + 0.15 * math.sin(math.atan2(v.co.y, v.co.x) * 7)
        uv_map(bm, top_scale=0.6, side_scale=0.6, top_mat=0, side_mat=0)
        a2 = a + math.tau / 12
        obj_from_bm(f"item_cream_{k}", bm, [cream], loc=(math.cos(a2) * 3.8, math.sin(a2) * 3.8, top_z + 0.05))
    export("dessert")

# ---------------------------------------------------------------- onigiri: three rice triangles with nori

def lumpy_sphere(r, seed, amp=0.18, segs=(12, 8)):
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs[0], v_segments=segs[1], radius=r)
    off = [rnd.uniform(0, 6) for _ in range(3)]
    for v in bm.verts:
        n = math.sin(v.co.x * 2.1 + off[0]) + math.sin(v.co.y * 2.3 + off[1]) + math.sin(v.co.z * 1.9 + off[2])
        v.co *= 1.0 + amp * n / 3.0
    return bm


def build_onigiri():
    clear_scene()
    box = material("oni_box", tex_noise_col("oni_box", (196, 168, 118), (170, 140, 92), 8, 90), 0.9)
    box_in = material("oni_box_in", tex_noise_col("oni_box_in", (214, 190, 140), (186, 160, 112), 8, 91), 0.9)
    tray(18, 10, 2.0, 0.4, box, box_in)
    rice = material("oni_rice", tex_noise_col("oni_rice", (246, 244, 236), (222, 218, 206), 18, 92), 0.7)
    nori = material("oni_nori", tex_noise_col("oni_nori", (22, 34, 24), (10, 16, 12), 10, 93), 0.5)
    for k in range(3):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=10, radius=1.0)
        for v in bm.verts:
            a = math.atan2(v.co.z, v.co.x)
            # a rounded triangle seen from the front, thick front-to-back
            tri = 1.0 / max(math.cos(((a + math.pi / 2) % (math.tau / 3)) - math.pi / 3), 0.55)
            v.co.x *= 2.6 * min(tri, 1.45) * 0.78
            v.co.z *= 2.6 * min(tri, 1.45) * 0.78
            v.co.y *= 1.35
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            c = f.calc_center_median()
            f.material_index = 1 if (c.z < -0.9 and abs(c.x) < 1.2) else 0     # the nori wrap at the base
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.2 + 0.5, l.vert.co.z * 0.2 + 0.5)
        obj_from_bm(f"item_onigiri_{k}", bm, [rice, nori], loc=(-5.6 + k * 5.6, 0.4, 0.4 + 1.4), rot=(-math.pi / 2, 0, 0))   # lying flat, nori edge toward you
    plum = material("oni_plum", tex_flat("oni_plum", (150, 28, 40)), 0.3)
    bm = lumpy_sphere(0.8, 94)
    obj_from_bm("item_umeboshi", bm, [plum], loc=(6.6, -3.2, 0.4 + 0.75))
    export("onigiri")


# ---------------------------------------------------------------- sushi: nigiri on a wooden board, toppings loose

def build_sushi():
    clear_scene()
    wood = material("geta", tex_noise_col("geta", (176, 132, 84), (146, 104, 62), 6, 100), 0.8)
    wood_in = material("geta_in", tex_noise_col("geta_in", (190, 146, 96), (160, 116, 72), 6, 101), 0.8)
    tray(19, 10, 1.0, 0.6, wood, wood_in)
    rice = material("sushi_rice", tex_noise_col("sushi_rice", (246, 244, 236), (220, 216, 204), 18, 102), 0.7)
    tops = [("salmon", (236, 120, 70), (250, 196, 160)), ("tuna", (170, 30, 40), (200, 60, 66)),
            ("tamago", (246, 206, 70), (226, 176, 40)), ("salmon2", (236, 120, 70), (250, 196, 160)),
            ("tuna2", (170, 30, 40), (200, 60, 66)), ("ebi", (246, 150, 110), (252, 236, 224))]
    for k, (nm, a, b) in enumerate(tops):
        x = -6.6 + (k % 3) * 6.6
        y = -2.2 if k < 3 else 2.2
        bm = bmesh.new()
        cube(bm, (3.4, 1.6, 1.3))
        bevel_all(bm, 0.45, 2)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.25 + 0.5, l.vert.co.y * 0.25 + 0.5)
        obj_from_bm(f"item_nigiri_rice_{k}", bm, [rice], loc=(x, y, 0.6 + 0.65))
        # stripes of fat across the fish
        size = 64
        yy, xx = np.mgrid[0:size, 0:size] / (size - 1)
        stripe = (np.sin((xx * 1.4 + yy * 0.6) * math.tau * 3) > 0.55).astype(np.float32)
        img = mix(a, b, stripe * (0.0 if "tamago" in nm else 0.8))
        top = material(f"fish_{nm}", save(f"fish_{nm}", img), 0.25)
        bm = bmesh.new()
        cube(bm, (4.0, 2.0, 0.5))
        bevel_all(bm, 0.2, 2)
        for v in bm.verts:                       # draped over the rice
            v.co.z -= 0.18 * (v.co.x / 2.0) ** 2
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.22 + 0.5, l.vert.co.y * 0.22 + 0.5)
        obj_from_bm(f"item_neta_{k}", bm, [top], loc=(x, y, 0.6 + 1.3 + 0.3))
    wasabi = material("wasabi", tex_noise_col("wasabi", (150, 186, 70), (120, 156, 50), 6, 103), 0.6)
    obj_from_bm("item_wasabi", lumpy_sphere(0.7, 104, 0.3), [wasabi], loc=(8.2, -3.4, 0.6 + 0.5))
    ginger = material("gari", tex_noise_col("gari", (246, 190, 180), (236, 160, 150), 6, 105), 0.4)
    bm = lumpy_sphere(1.0, 106, 0.35)
    for v in bm.verts:
        v.co.z *= 0.45
    obj_from_bm("item_gari", bm, [ginger], loc=(8.2, 3.2, 0.6 + 0.4))
    export("sushi")


# ---------------------------------------------------------------- karaage: fried chicken in a paper boat

def build_karaage():
    clear_scene()
    paper = material("kara_boat", tex_noise_col("kara_boat", (236, 228, 210), (214, 204, 182), 6, 110), 0.9)
    paper_in = material("kara_boat_in", tex_noise_col("kara_boat_in", (226, 212, 186), (200, 184, 156), 6, 111), 0.9)
    tray(16, 11, 2.4, 0.35, paper, paper_in)
    crust = material("kara_crust", tex_noise_col("kara_crust", (196, 120, 46), (140, 76, 24), 14, 112), 0.6)
    rnd = random.Random(7)
    spots = [(-4.6, -2.4), (-1.2, -2.8), (2.4, -2.2), (5.4, -2.6), (-3.2, 1.0), (0.4, 0.6), (3.8, 1.2), (-0.6, 3.6)]
    for k, (x, y) in enumerate(spots):
        bm = lumpy_sphere(1.4 + rnd.uniform(-0.2, 0.25), 113 + k, 0.32, (12, 8))
        for v in bm.verts:
            v.co.z *= 0.8
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.3 + 0.5, (l.vert.co.y + l.vert.co.z) * 0.3 + 0.5)
        obj_from_bm(f"item_karaage_{k}", bm, [crust], loc=(x, y, 0.35 + 1.2), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), 0))
    lemon = material("lemon", tex_flat("lemon", (246, 220, 70)), 0.4)
    peel = material("lemon_peel", tex_flat("lemon_peel", (230, 190, 30)), 0.4)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.3)
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, 0), plane_no=(0, 0, -1), clear_inner=True)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
    for v in bm.verts:
        v.co.y *= 0.5
    for f in bm.faces:
        f.material_index = 0 if f.normal.z < -0.6 else 1
    obj_from_bm("item_lemon", bm, [lemon, peel], loc=(5.6, 3.6, 0.35 + 0.1), rot=(math.pi, 0, 0.4))
    export("karaage")


# ---------------------------------------------------------------- dango: three skewers of sweet dumplings

def build_dango():
    clear_scene()
    box = material("dango_box", tex_flat("dango_box", (40, 30, 34)), 0.5)
    box_in = material("dango_box_in", tex_flat("dango_box_in", (150, 40, 44)), 0.5)
    tray(16, 9, 1.6, 0.35, box, box_in)
    cols = [material("dango_pink", tex_noise_col("dango_pink", (246, 176, 190), (236, 156, 172), 6, 120), 0.5),
            material("dango_white", tex_noise_col("dango_white", (246, 242, 230), (232, 226, 212), 6, 121), 0.5),
            material("dango_green", tex_noise_col("dango_green", (150, 196, 110), (128, 176, 92), 6, 122), 0.5)]
    stick = material("dango_stick", tex_flat("dango_stick", (206, 178, 126)), 0.8)
    for k in range(3):
        bm = bmesh.new()
        for j in range(3):
            bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.15,
                                      matrix=Matrix.Translation((-2.4 + j * 2.3, 0, 0)))
        n_balls = len(bm.faces)
        cyl(bm, 0.18, 12.0, 6, center=(0, 0, 0))
        for f in bm.faces:
            c = f.calc_center_median()
            f.material_index = 3 if f.index >= n_balls else int(min(2, max(0, (c.x + 3.6) // 2.3)))
        # the cylinder is along z: lay the stick along x
        stick_faces = [f for f in bm.faces if f.index >= n_balls]
        vs = {v for f in stick_faces for v in f.verts}
        for v in vs:
            v.co.x, v.co.z = v.co.z + 1.0, v.co.x
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 0.2 + 0.5, l.vert.co.y * 0.2 + 0.5)
        obj_from_bm(f"item_dango_{k}", bm, cols + [stick], loc=(-0.6, -2.8 + k * 2.8, 0.35 + 1.2))
    export("dango")


import sys
ONLY = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for name, fn in (("bento", build_bento), ("ramen", build_ramen), ("tofu", build_tofu), ("takoyaki", build_takoyaki),
                 ("gyoza", build_gyoza), ("drinks", build_drinks), ("dessert", build_dessert),
                 ("onigiri", build_onigiri), ("sushi", build_sushi), ("karaage", build_karaage), ("dango", build_dango)):
    if ONLY and name not in ONLY:
        continue
    _mats.clear()
    fn()
