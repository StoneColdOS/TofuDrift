import bpy, bmesh, math, random, sys, argparse
from pathlib import Path
from mathutils import Vector, Matrix
from math import sin, cos, pi, sqrt
import numpy as np  # bundled with Blender 4.x

# Run: blender -b -t 8 --python build_food.py -- --sheet IMG_5275.webp --out food
# The script replaces the current scene. Use a fresh Blender session.
args = argparse.ArgumentParser()
args.add_argument("--sheet", default="IMG_5275.webp")
args.add_argument("--out", default="food")
opt = args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
OUT = Path(opt.out).expanduser().resolve()
OUT.mkdir(parents=True, exist_ok=True)
TEX = OUT / "textures"
TEX.mkdir(exist_ok=True)
rng = random.Random(5275)
NAMES = [
    "rice","tofu","tamagoyaki","takuan",
    "pickle","broccoli","sausage","umeboshi",
    "broth","chashu","egg","nori",
    "naruto","menma","black_lacquer","red_lacquer"
]
M = {}

def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    s = bpy.context.scene
    s.unit_settings.system = 'METRIC'
    s.unit_settings.scale_length = .01  # raw coordinates are centimeters
    s.unit_settings.length_unit = 'CENTIMETERS'

def material(name, color=(1,1,1,1), image=None, rough=.75):
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = color
    p.inputs["Roughness"].default_value = rough
    p.inputs["Specular IOR Level"].default_value = .25
    if image:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = image
        t.interpolation = 'Closest'
        t.extension = 'EXTEND'
        m.node_tree.links.new(t.outputs["Color"], p.inputs["Base Color"])
    return m

def png(name, pixels):
    # Input RGBA floats, bottom-up (Blender image convention).
    h,w,_ = pixels.shape
    a = bpy.data.images.new(name, width=w, height=h, alpha=True)
    a.colorspace_settings.name = 'sRGB'
    a.pixels.foreach_set(np.ascontiguousarray(pixels, dtype=np.float32).ravel())
    a.update()
    a.filepath_raw = str(TEX / (name + ".png"))
    a.file_format = 'PNG'
    a.save()
    # Reload the actual PNG, not a generated image, for glTF export.
    f = bpy.data.images.load(a.filepath_raw, check_existing=False)
    f.pack()
    bpy.data.images.remove(a)
    return f

def textures():
    src = bpy.data.images.load(str(Path(opt.sheet).expanduser().resolve()))
    w,h = src.size
    px = np.empty(w*h*4, dtype=np.float32)
    src.pixels.foreach_get(px)
    px = px.reshape(h,w,4)
    # Exact swatch bounds on the supplied 1024x1024 sheet, scaled if resized.
    # Coordinates are top-left image pixels; exclude the white separators.
    bounds = [(12,250),(266,504),(520,758),(774,1012)]
    for k,name in enumerate(NAMES):
        r,c = divmod(k,4)
        x0,x1 = [round(v*w/1024) for v in bounds[c]]
        y0,y1 = [round(v*h/1024) for v in bounds[r]]
        xs = np.minimum(x1-1, x0+((np.arange(128)+.5)*(x1-x0)/128).astype(int))
        ys = np.minimum(y1-1, y0+((np.arange(128)+.5)*(y1-y0)/128).astype(int))
        tile = px[(h-1-ys)[::-1,None],xs[None,:],:].copy()
        tile[:,:,3] = 1
        M[name] = material(name, image=png(name,tile),
                           rough=.32 if "lacquer" in name else .8)
    # No noodle, scallion, navy or cream swatch exists in the provided sheet.
    M["noodle"] = material("noodle", (.78,.56,.24,1), rough=.65)
    M["negi"] = material("negi", (.14,.36,.075,1))
    M["negi_cut"] = material("negi_cut", (.68,.80,.39,1))
    M["navy"] = material("navy_glaze", (.018,.037,.095,1), rough=.28)
    M["cream"] = material("cream_glaze", (.87,.80,.64,1), rough=.34)
    M["egg_white"] = material("egg_white", (.92,.84,.68,1))
    M["naruto_side"] = material("naruto_side", (.89,.81,.66,1))
    # Repeating red Greek-key motif, one 128px-wide repeat tile.
    a = np.ones((128,128,4),np.float32)
    a[:,:,:3] = (.94,.89,.78)
    red = (.67,.085,.075)
    a[5:12,:,:3] = red; a[116:123,:,:3] = red
    for x0,x1,y0,y1 in [(0,104,20,29),(95,104,20,105),
                         (24,104,96,105),(24,33,52,105),
                         (24,72,52,61),(63,72,52,82),
                         (0,12,20,118),(116,128,9,105)]:
        a[y0:y1,x0:x1,:3] = red
    M["raimon"] = material("raimon", image=png("raimon",a),rough=.4)
    # Repeat is important for the band sampler; cropped swatches remain clamped.
    next(n for n in M["raimon"].node_tree.nodes if n.type=="TEX_IMAGE").extension='REPEAT'

def mesh(name, verts, faces, mats, indices=None, uvfn=None):
    # Vertices supplied in world cm. The local origin is the bounding-box center.
    v = [Vector(p) for p in verts]
    ctr = Vector([(min(p[i] for p in v)+max(p[i] for p in v))/2 for i in range(3)])
    me = bpy.data.meshes.new(name)
    me.from_pydata([p-ctr for p in v], [], faces)
    me.update()
    ob = bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob)
    ob.location = ctr
    for m in mats: me.materials.append(M[m])
    for p in me.polygons:
        p.material_index = indices[p.index] if indices else 0
        p.use_smooth = False
    # Orient normals with bmesh while preserving per-face material indices.
    bm=bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(me); bm.free(); me.update()
    uv=me.uv_layers.new(name="UVMap")
    ext=[max(p[i] for p in v)-min(p[i] for p in v) for i in range(3)]
    lo=[min(p[i] for p in v) for i in range(3)]
    for p in me.polygons:
        # Top and bottom use planar XY; sides use the larger horizontal axis and Z.
        k=2 if abs(p.normal.z)>.5 else (0 if abs(p.normal.x)>abs(p.normal.y) else 1)
        axes=[i for i in range(3) if i!=k]
        for li in p.loop_indices:
            co=me.vertices[me.loops[li].vertex_index].co+ctr
            q=uvfn(co,p) if uvfn else None
            if q is None: q=tuple((co[i]-lo[i])/max(ext[i],1e-8) for i in axes)
            uv.data[li].uv=q
    return ob

def box(name,x,y,z,dx,dy,dz,mat,inside=None):
    # z is bottom; inside denotes the inward face normal for outer walls.
    v=[(x+sx*dx/2,y+sy*dy/2,z+sz*dz)
       for sz in (0,1) for sy in (-1,1) for sx in (-1,1)]
    f=[(0,2,3,1),(4,5,7,6),(0,1,5,4),
       (2,6,7,3),(0,4,6,2),(1,3,7,5)]
    # face order: bottom, top, -Y, +Y, -X, +X
    if inside is None: return mesh(name,v,f,[mat])
    mi=[0,1,0,0,0,0]; mi[inside]=1
    return mesh(name,v,f,[mat,"red_lacquer"],mi)

def loft(name, x,y,z, rings, mat, sides=16, power=1,
         phase=0, jitter=0, ridge=0, topmat=None, uvfn=None):
    # Rings: (height above base, X radius, Y radius).
    # Closed n-gon caps; no coincident poles. All geometry is one shell.
    v=[]; f=[]; ids=[]
    factors=[1+rng.uniform(-jitter,jitter) for _ in range(sides)]
    for zz,rx,ry in rings:
        for i in range(sides):
            a=2*pi*i/sides
            c,s=cos(a),sin(a)
            fx=math.copysign(abs(c)**power,c)*rx
            fy=math.copysign(abs(s)**power,s)*ry
            q=factors[i]*(1+ridge*(1 if i%2==0 else -1))
            v.append((x+q*(fx*cos(phase)-fy*sin(phase)),
                      y+q*(fx*sin(phase)+fy*cos(phase)),z+zz))
    f.append(tuple(range(sides-1,-1,-1))); ids.append(0)
    for j in range(len(rings)-1):
        for i in range(sides):
            a=j*sides+i; b=j*sides+(i+1)%sides
            f.append((a,b,b+sides,a+sides)); ids.append(0)
    f.append(tuple(range((len(rings)-1)*sides,len(rings)*sides)))
    ids.append(1 if topmat else 0)
    return mesh(name,v,f,[mat,topmat] if topmat else [mat],ids,uvfn)

def planar(x,y,rx,ry,angle=0):
    # Inverse rotation into the original cut-face image axes.
    def uv(p,face):
        if abs(face.normal.z)<.7: return None
        dx,dy=p.x-x,p.y-y
        a=dx*cos(angle)+dy*sin(angle)
        b=-dx*sin(angle)+dy*cos(angle)
        return (.5+a/(2*rx),.5+b/(2*ry))
    return uv

def rounded(name,x,y,z,dx,dy,dz,mat,angle=0):
    # 4 beveled, rounded-square rings. 60 triangles at 8 sides.
    return loft(name,x,y,z,[(0,dx*.44,dy*.44),
        (.12*dz,dx*.5,dy*.5),(.88*dz,dx*.5,dy*.5),
        (dz,dx*.44,dy*.44)],mat,sides=8,power=.48,phase=angle,
        uvfn=planar(x,y,dx/2,dy/2,angle))

def halfmoon(name,x,y,z,r,h):
    # Flat cut face uses the lower half of the full circular takuan texture.
    pts=[(x+r*cos(i*pi/12), y-r*sin(i*pi/12)) for i in range(13)]
    v=[(a,b,z+dz) for dz in (0,h) for a,b in pts]
    n=len(pts)
    f=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
    f += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return mesh(name,v,f,["takuan"],uvfn=planar(x,y,r,r))

def sausage(name,x,y,z):
    # Single connected shell: 8-sided body, four branched tentacles.
    # Each tentacle grows from one quad of the bottom cap.
    n=8; v=[]; f=[]
    for zz,r in [(0.82,.55),(1.05,.64),(1.95,.65),(2.30,.48),(2.50,.22)]:
        v.extend((x+r*cos(2*pi*i/n),y+r*sin(2*pi*i/n),z+zz)
                 for i in range(n))
    for j in range(4):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            f.append((a,b,b+n,a+n))
    f.append(tuple(range(4*n,5*n)))
    root=len(v);v.append((x,y,z+.82))
    for k in range(4):
        a=2*k; prev=[root,a,(a+1)%n,(a+2)%n]
        ang=(a+1)*2*pi/n
        cx=sum(v[i][0] for i in prev)/4
        cy=sum(v[i][1] for i in prev)/4
        base=[Vector(v[i]) for i in prev]
        for height,spread,scale in [(.40,.20,.86),(.02,.49,.54)]:
            ids=[]
            for p in base:
                ids.append(len(v))
                v.append((cx+(p.x-cx)*scale+spread*cos(ang),
                          cy+(p.y-cy)*scale+spread*sin(ang),z+height))
            for j in range(4):
                f.append((prev[j],prev[(j+1)%4],ids[(j+1)%4],ids[j]))
            prev=ids
        f.append(tuple(prev))
    return mesh(name,v,f,["sausage"])

def bento():
    clear()
    box("static_box_0",0,0,0,20,14,.5,"black_lacquer",1)
    box("static_box_1",-9.75,0,0,.5,14,4.5,"black_lacquer",5)
    box("static_box_2",9.75,0,0,.5,14,4.5,"black_lacquer",4)
    box("static_box_3",0,-6.75,0,19,.5,4.5,"black_lacquer",3)
    box("static_box_4",0,6.75,0,19,.5,4.5,"black_lacquer",2)
    box("static_box_5",-1,0,.5,.4,13,3.2,"red_lacquer")
    box("static_box_6",4.35,0,.5,10.3,.4,3.2,"red_lacquer")
    box("static_box_7",4.25,3.35,.5,.4,6.3,3.2,"red_lacquer")
    for i in range(6):
        x=-7.3+4.0*(i%2); y=-4.25+4.25*(i//2)
        loft(f"item_rice_{i}",x,y,.5,[(0,1.85,2.04),
             (.35,2.02,2.12),(1.8,2.01,2.11),(2.7,1.82,1.94),
             (3.0,1.25,1.34)],"rice",sides=16,power=.48,jitter=.035)
    loft("item_umeboshi",-6.1,0,3.43,[(0,.65,.64),(.35,.93,.88),
         (.8,.89,.84),(1.15,.55,.52)],"umeboshi",sides=12,jitter=.07)
    for i in range(4):
        rounded(f"item_tofu_{i}",.65+2.65*(i%2),-4.95+2.65*(i//2),
                .5,2.4,2.4,2.4,"tofu",angle=.02*(-1)**i)
    for i,x in enumerate([5.72,8.22]):
        # Rotate 90 degrees: longest dimension runs front-back.
        rounded(f"item_tamagoyaki_{i}",x,-3.35,.5,3.4,2.5,1.4,
                "tamagoyaki",angle=pi/2)
    for i in range(6):
        x=.25+1.23*(i%3);y=.85+1.05*(i//3)
        loft(f"item_pickle_{i}",x,y,.5,[(0,.47,.31),(.22,.56,.38),
             (.55,.46,.30)],"pickle",sides=10,phase=rng.uniform(-.5,.5),jitter=.1)
    for i in range(3):
        halfmoon(f"item_takuan_{i}",1.65,4.0+.98*i,.5+i*.32,1.5,.45)
    for i,x in enumerate([5.75,8.17]):
        # Crown has a lobed radial silhouette, stem is part of the same mesh.
        loft(f"item_broccoli_{i}",x,1.82,.5,[(0,.32,.32),(.65,.38,.35),
             (1.1,.62,.62),(1.43,1.16,1.13),(1.98,1.24,1.21),
             (2.4,.92,.88),(2.55,.43,.40)],"broccoli",sides=16,
             ridge=.08,jitter=.035)
        sausage(f"item_sausage_{i}",x,4.94,.5)
    export("bento.glb")

def bowl():
    # A single closed lathed ceramic shell, outer base through inner base.
    profile=[(4,0),(4,.42),(4.45,.72),(5.5,1.45),(7.25,3.2),
             (8.60,5.35),(9.15,7.18),(9.2,7.4),(8.93,7.4),
             (8.75,7.13),(8.50,7.10),(8.26,6.64),
             (7.82,6.0),(7.68,5.6),(7.6,4.8),(5.2,2.1),(3.8,1.25)]
    n=64;v=[];f=[];mi=[]
    for r,z in profile:
        v.extend((r*cos(2*pi*i/n),r*sin(2*pi*i/n),z) for i in range(n))
    f.append(tuple(range(n-1,-1,-1)));mi.append(0)
    for j in range(len(profile)-1):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            f.append((a,b,b+n,a+n))
            mi.append(2 if j==10 else 1 if j>=7 else 0)
    f.append(tuple(range((len(profile)-1)*n,len(profile)*n)));mi.append(1)
    def uv(p,face):
        u=(math.atan2(p.y,p.x)/(2*pi))%1
        return (u*16,(p.z-6.64)/.46) if face.material_index==2 else (u,p.z/7.4)
    ob=mesh("static_bowl",v,f,["navy","cream","raimon"],mi,uv)
    # Unwrap U locally across the angular seam, preserving 16 motif repetitions.
    me=ob.data; layer=me.uv_layers.active
    for p in me.polygons:
        if p.material_index==2:
            ls=list(p.loop_indices)
            if max(layer.data[i].uv.x for i in ls)-min(layer.data[i].uv.x for i in ls)>8:
                for i in ls:
                    if layer.data[i].uv.x<8:layer.data[i].uv.x+=16

def noodles():
    # Independent, sealed wavy strands in one game object. 5-sided tubes.
    v=[];f=[];n=5
    for k in range(29):
        y=-6.65+k*13.3/28
        extent=sqrt(max(.1,6.95**2-y*y))
        pts=[]
        for i in range(23):
            t=i/22;x=-extent+2*extent*t
            yy=y+.16*sin(t*8*pi+k*1.7)
            pts.append(Vector((x,yy,5.75+.045*sin(t*6*pi+k))))
        start=len(v)
        for i,p in enumerate(pts):
            tangent=(pts[min(i+1,22)]-pts[max(i-1,0)]).normalized()
            a=tangent.cross(Vector((0,0,1))).normalized()
            b=tangent.cross(a).normalized()
            for j in range(n):
                v.append(tuple(p+.15*(a*cos(j*2*pi/n)+b*sin(j*2*pi/n))))
        f.append(tuple(start+i for i in range(n-1,-1,-1)))
        for i in range(22):
            for j in range(n):
                a=start+i*n+j;b=start+i*n+(j+1)%n
                f.append((a,b,b+n,a+n))
        f.append(tuple(start+22*n+j for j in range(n)))
    mesh("noodles",v,f,["noodle"])

def negi(name,x,y,z):
    # Hollow scallion ring (closed torus-like wall; cut ends capped annularly).
    n=10;v=[];f=[];mi=[]
    for r,h in [(.33,0),(.33,.16),(.22,.16),(.22,0)]:
        v.extend((x+r*cos(2*pi*i/n),y+r*sin(2*pi*i/n),z+h) for i in range(n))
    for k in range(4):
        for i in range(n):
            f.append((k*n+i,k*n+(i+1)%n,((k+1)%4)*n+(i+1)%n,((k+1)%4)*n+i))
            mi.append(1 if k in (1,3) else 0)
    mesh(name,v,f,["negi","negi_cut"],mi)

def ramen():
    clear();bowl()
    loft("broth",0,0,5.56,[(0,7.65,7.65),(.04,7.65,7.65)],
         "broth",sides=64,uvfn=planar(0,0,7.65,7.65))
    noodles()
    for i,(x,y,z) in enumerate([(-3.75,-2.2,5.76),(-4.1,1.3,6.23)]):
        loft(f"item_chashu_{i}",x,y,z,[(0,2.45,2.45),(.09,2.6,2.6),
             (.45,2.6,2.6),(.5,2.47,2.47)],"chashu",
             sides=20,jitter=.022,uvfn=planar(x,y,2.6,2.6))
    for i,(x,y,a) in enumerate([(2.9,-2.4,.24),(4.25,1.55,-.35)]):
        # Half egg, cut face up; separate white side material.
        loft(f"item_egg_{i}",x,y,5.71,[(0,.42,.32),(.30,1.23,.91),
             (.78,1.99,1.47),(1.32,2.3,1.7)],"egg_white",sides=20,
             phase=a, topmat="egg",uvfn=planar(x,y,2.3,1.7,a))
    # Nori: bake an X-axis tilt into vertices, origin at its own center.
    # 5 x 5.4 x .22 unrotated; bottom edge at broth, top leans toward back (-Y).
    ob=box("item_nori",0,0,0,5,5.4,.22,"nori")
    R=Matrix.Rotation(math.radians(-48),3,'X')
    # Local Y goes upward with opposite rotation sign; positive Y is the low end.
    for v in ob.data.vertices: v.co=R@v.co
    lo=min(v.co.z for v in ob.data.vertices)
    ob.location=Vector((.0,-8.87,5.6-lo))
    for i,(x,y) in enumerate([(-.75,3.85),(1.75,4.45)]):
        loft(f"item_naruto_{i}",x,y,5.83,[(0,1.28,1.28),(.07,1.35,1.35),
             (.43,1.35,1.35),(.5,1.28,1.28)],"naruto_side",sides=24,
             ridge=.065,topmat="naruto",uvfn=planar(x,y,1.35,1.35))
    for i in range(4):
        rounded(f"item_menma_{i}",-.9+.54*i,-.4+.09*(i%2),5.83,
                .5,2.6,.45,"menma",angle=-.17+i*.1)
    for i in range(12):
        a=2*pi*i/12+.12; r=1.4+.65*(i%3)
        negi(f"item_negi_{i}",r*cos(a),r*sin(a),6.02+.05*(i%2))
    export("ramen.glb")

def validate():
    # Strict naming, geometry, transforms, orientation and triangle cap.
    for ob in bpy.context.scene.objects:
        assert ob.type=="MESH",ob.name
        assert all(abs(v-1)<1e-6 for v in ob.scale),ob.name
        assert all(abs(v)<1e-6 for v in ob.rotation_euler),ob.name
        assert ob.name.startswith(("static_","item_")) or ob.name in ("broth","noodles"),ob.name
        bm=bmesh.new();bm.from_mesh(ob.data)
        assert all(e.is_manifold for e in bm.edges),f"Open edge: {ob.name}"
        assert all(v.is_manifold for v in bm.verts),f"Nonmanifold vertex: {ob.name}"
        if ob.name.startswith("item_"):
            seen=set(); stack=[next(iter(bm.verts))]
            while stack:
                v=stack.pop()
                if v in seen:continue
                seen.add(v);stack.extend(e.other_vert(v) for e in v.link_edges)
            assert len(seen)==len(bm.verts),f"Disconnected: {ob.name}"
            assert sum(len(f.verts)-2 for f in bm.faces)<300,f"Too many tris: {ob.name}"
        bm.free()

def export(filename):
    validate()
    bpy.ops.export_scene.gltf(filepath=str(OUT/filename),export_format='GLB',
        export_yup=True,export_materials='EXPORT',export_texcoords=True,
        export_normals=True,export_cameras=False,export_lights=False,
        export_apply=True,export_animations=False)
    print("Wrote",OUT/filename)

if __name__=="__main__":
    clear()
    textures()
    bento()
    ramen()
