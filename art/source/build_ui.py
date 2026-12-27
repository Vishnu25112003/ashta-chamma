"""UI art for the menus and HUD: 9-slice panels / buttons / bars (painted with numpy) and
small 3D icons (rendered with Cycles, transparent background). Our own look: carved dark
wood, polished brass, red felt and cowries.

Run:  blender --background --factory-startup --python art/source/build_ui.py -- <project> [textures] [icons]
Writes PNGs to art/ui/.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

PROJECT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
ONLY = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
OUT = os.path.join(PROJECT, "art", "ui")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(5)


def save_png(rgba, name):
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.flipud(np.clip(rgba, 0, 1)).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    print("WROTE", name)


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def round_rect_sdf(w, h, x0, y0, x1, y1, r):
    """Signed distance (pixels) to a rounded rectangle; negative inside. Row 0 = top."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2 - r, (y1 - y0) / 2 - r
    qx, qy = np.abs(x - cx) - hx, np.abs(y - cy) - hy
    out = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    return out + np.minimum(np.maximum(qx, qy), 0) - r, x, y


def cov(d):
    """Anti-aliased coverage from a signed distance."""
    return np.clip(0.5 - d, 0, 1)


def blur(a, n=4):
    for _ in range(n):
        a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5
    return a


def wood(h, w, dark="#3b2416", light="#5a3720"):
    y, x = np.mgrid[0:h, 0:w]
    n = blur(rng.normal(0, 1, (h, w)), 3)
    grain = 0.5 + 0.5 * np.sin(y * 0.22 + 3.0 * np.sin(x * 0.013) + n * 1.5)
    t = (grain ** 3)[..., None]
    return hexc(dark) * (1 - t) + hexc(light) * t + 0.02 * n[..., None]


def brass(t):
    """Brass gradient; t = 0 top highlight .. 1 bottom shade."""
    t = np.clip(t, 0, 1)[..., None]
    hi, mid, lo = hexc("#ffe7a3"), hexc("#d8a446"), hexc("#7a4d16")
    return np.where(t < 0.45, hi * (1 - t / 0.45) + mid * (t / 0.45), mid * (1 - (t - 0.45) / 0.55) + lo * ((t - 0.45) / 0.55))


def panel(name, w=160, h=160, inset=8, r=30, border=7, fill="wood"):
    """Wood (or felt) panel with a brass frame and a soft drop shadow."""
    d, x, y = round_rect_sdf(w, h, inset, inset - 2, w - inset, h - inset - 2, r)
    ds, _, _ = round_rect_sdf(w, h, inset, inset + 3, w - inset, h - inset + 3, r)
    shadow = np.clip(1 - (ds + 2) / 8, 0, 1) * 0.45
    if fill == "wood":
        inner = wood(h, w)
    else:
        n = blur(rng.normal(0, 1, (h, w)), 1)
        inner = hexc("#7d1a15") + 0.035 * n[..., None]
    vert = (y - inset) / (h - 2 * inset)
    inner = inner * (1.08 - 0.25 * vert[..., None])                  # light from the top
    inner = inner * (1 - 0.35 * np.clip(1 + (d + border) / 10, 0, 1)[..., None] * 0)  # (kept flat)
    rim = brass(vert * 0.9 + 0.1 * np.clip(-d / border, 0, 1))
    in_rim = cov(d + border)
    col = rim * (1 - in_rim[..., None]) + inner * in_rim[..., None]
    dark_line = np.exp(-((d + border) / 1.1) ** 2)[..., None]       # groove between rim and inner
    col = col * (1 - 0.55 * dark_line)
    inner_shadow = np.clip(1 - (-(d + border)) / 9, 0, 1) * in_rim
    col = col * (1 - 0.35 * inner_shadow[..., None])
    a = cov(d)
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col
    rgba[..., 3] = a + shadow * (1 - a)
    rgba[..., :3] = rgba[..., :3] * (a / np.maximum(rgba[..., 3], 1e-4))[..., None]
    save_png(rgba, name)


def button(name, top, bottom, w=128, h=88, r=26, lip=7):
    """Glossy 3D pill: coloured face, darker lip under it, gloss band on the upper half."""
    d, x, y = round_rect_sdf(w, h, 4, 3, w - 4, h - 4, r)
    face_d, _, _ = round_rect_sdf(w, h, 4, 3, w - 4, h - 4 - lip, r)
    t = np.clip((y - 3) / (h - 7 - lip), 0, 1)[..., None]
    face = hexc(top) * (1 - t) + hexc(bottom) * t
    lipc = hexc(bottom) * 0.55
    col = np.where((face_d < 0)[..., None], face, lipc)
    gd, _, _ = round_rect_sdf(w, h, 12, 7, w - 12, (h - lip) * 0.5, r * 0.7)
    gloss = cov(gd) * 0.28 * np.clip(1 - (y - 7) / ((h - lip) * 0.45), 0, 1)
    col = col + gloss[..., None]
    edge = np.exp(-((d + 1.5) / 1.4) ** 2)[..., None]
    col = col * (1 - 0.45 * edge)                                     # dark outline
    rim_hi = np.exp(-((face_d + 3.0) / 1.2) ** 2) * (y < h * 0.4)
    col = col + 0.18 * rim_hi[..., None]                              # top inner highlight
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col
    rgba[..., 3] = cov(d)
    save_png(rgba, name)


def bar(name, top, bottom, w=64, h=28, r=13, inset_shadow=False):
    d, x, y = round_rect_sdf(w, h, 1, 1, w - 1, h - 1, r)
    t = np.clip(y / h, 0, 1)[..., None]
    col = hexc(top) * (1 - t) + hexc(bottom) * t
    if inset_shadow:
        col = col * (0.75 + 0.25 * t)
    else:
        col = col + 0.22 * np.clip(1 - y / (h * 0.45), 0, 1)[..., None]
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col
    rgba[..., 3] = cov(d)
    save_png(rgba, name)


def ring(name, n=256, width=14):
    """Brass ring for round avatars (centre transparent)."""
    y, x = np.mgrid[0:n, 0:n] + 0.5
    rr = np.hypot(x - n / 2, y - n / 2)
    outer, inner = n / 2 - 3, n / 2 - 3 - width
    a = cov(rr - outer) * cov(inner - rr + 0) * 0 + cov(rr - outer) * (1 - cov(rr - inner))
    t = (y / n) * 0.8 + 0.2 * np.abs((rr - (outer + inner) / 2) / (width / 2))
    col = brass(t)
    col = col * (1 - 0.4 * np.exp(-((rr - inner) / 1.2) ** 2))[..., None]
    rgba = np.zeros((n, n, 4))
    rgba[..., :3] = col
    rgba[..., 3] = a
    save_png(rgba, name)


def textures():
    panel("panel_wood")
    panel("panel_felt", fill="felt", border=5)
    button("btn_gold", "#ffd76a", "#d98d1c")
    button("btn_green", "#62d26f", "#1f8a3a")
    button("btn_red", "#ff6f5e", "#b5231d")
    button("btn_blue", "#5fb0ff", "#2361c4")
    button("btn_wood", "#8a5a34", "#4b2d18")
    button("btn_grey", "#9a948c", "#5d5852")
    bar("bar_bg", "#1c120b", "#3a281a", inset_shadow=True)
    bar("bar_xp", "#ffe28a", "#e09a1e")
    bar("bar_green", "#8cf08f", "#2f9e4f")
    ring("avatar_ring")


# ------------------------------------------------------------------ 3D icons

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.device = "CPU"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 192
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.55, 0.5, 0.45, 1)
    bg.inputs["Strength"].default_value = 0.7
    for nm, loc, e, size in (("Key", (-3, -3, 5), 700, 3), ("Fill", (3, -2, 2), 200, 4), ("Rim", (0, 4, 3), 300, 3)):
        L = bpy.data.lights.new(nm, "AREA")
        L.energy = e
        L.size = size
        o = bpy.data.objects.new(nm, L)
        o.location = loc
        o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.6
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = (0, -6, 4.2)
    cam.rotation_euler = (Vector((0, 6, -4.2))).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc


def M(name, hexcol, rough=0.35, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    c = hexc(hexcol) ** 2.2
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def obj(o, mat, smooth=True, bevel=0.0, subsurf=0):
    o.data.materials.append(mat)
    if bevel:
        b = o.modifiers.new("B", "BEVEL")
        b.width = bevel
        b.segments = 3
    if subsurf:
        s = o.modifiers.new("S", "SUBSURF")
        s.levels = s.render_levels = subsurf
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    return o


def active():
    return bpy.context.active_object


def lathe(profile, mat, segs=48, loc=(0, 0, 0)):
    """Revolves (r, z) points around Z."""
    verts, faces = [], []
    n = len(profile)
    for i in range(segs):
        a = 2 * math.pi * i / segs
        for r, z in profile:
            verts.append((r * math.cos(a) + loc[0], r * math.sin(a) + loc[1], z + loc[2]))
    for i in range(segs):
        j = (i + 1) % segs
        for k in range(n - 1):
            faces.append((i * n + k, j * n + k, j * n + k + 1, i * n + k + 1))
    me = bpy.data.meshes.new("Lathe")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("Lathe", me)
    bpy.context.collection.objects.link(o)
    return obj(o, mat)


def extrude_shape(pts, depth, mat, bevel=0.06):
    """Flat 2D outline (x, y) extruded along Y-depth; stands upright facing the camera (-Y)."""
    n = len(pts)
    verts = [(x, -depth / 2, y) for x, y in pts] + [(x, depth / 2, y) for x, y in pts]
    faces = [list(range(n))[::-1], [i + n for i in range(n)]]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    me = bpy.data.meshes.new("Shape")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("Shape", me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    obj(o, mat, smooth=False, bevel=bevel)
    o.modifiers["B"].segments = 4
    o.modifiers["B"].limit_method = "ANGLE"
    return o


def render(name):
    sc = bpy.context.scene
    sc.render.filepath = os.path.join(OUT, "icon_" + name + ".png")
    bpy.ops.render.render(write_still=True)
    print("ICON", name)


def coin_shape(mat, emboss):
    lathe([(0, 0.12), (0.88, 0.12), (0.96, 0.08), (0.96, -0.08), (0.88, -0.12), (0, -0.12)], mat, 64)
    lathe([(0.7, 0.12), (0.78, 0.16), (0.86, 0.12)], mat, 64)  # raised rim
    # embossed cowrie
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=32, ring_count=16, location=(0, 0, 0.12))
    s = active()
    s.scale = (0.3, 0.45, 0.09)
    obj(s, emboss)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.2))
    c = active()
    c.scale = (0.05, 0.6, 0.02)
    obj(c, M("Slit", "#6b4210", 0.5, 1.0), smooth=False)


def icons():
    gold = lambda: M("Gold", "#f2c14e", 0.22, 1.0)

    # coin (front-facing, slight tilt)
    reset()
    coin_shape(gold(), gold())
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.rotation_euler = (math.radians(62), 0, math.radians(-12))
    render("coin")

    # star (XP)
    reset()
    pts = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        r = 1.0 if i % 2 == 0 else 0.45
        pts.append((r * math.cos(a), r * math.sin(a)))
    extrude_shape(pts, 0.3, M("Star", "#ffb02e", 0.25, 1.0), 0.08)
    render("star")

    # heart (lives)
    reset()
    pts = []
    for i in range(64):
        t = 2 * math.pi * i / 64
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17, y / 17 + 0.1))
    extrude_shape(pts[::-1], 0.35, M("Heart", "#e8303a", 0.18), 0.12)
    render("heart")

    # trophy
    reset()
    g = gold()
    lathe([(0, 1.0), (0.62, 1.0), (0.6, 0.7), (0.45, 0.35), (0.18, 0.1), (0.1, -0.15), (0.1, -0.45),
           (0.35, -0.55), (0.38, -0.65), (0, -0.65)], g, 48)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.26, minor_radius=0.05, location=(0.62 * sx, 0, 0.62),
                                         rotation=(math.pi / 2, 0, 0))
        obj(active(), g)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.78))
    b = active()
    b.scale = (0.9, 0.55, 0.26)
    obj(b, M("WoodB", "#4b2a16", 0.5), smooth=False, bevel=0.04)
    render("trophy")

    # gift box
    reset()
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.25))
    box = active()
    box.scale = (1.3, 1.3, 1.0)
    obj(box, M("Box", "#c8262f", 0.4), smooth=False, bevel=0.05)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.35))
    lid = active()
    lid.scale = (1.45, 1.45, 0.3)
    obj(lid, M("Lid", "#d9333b", 0.4), smooth=False, bevel=0.05)
    rib = gold()
    for sx, sy in ((0.24, 1.5), (1.5, 0.24)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.05))
        r = active()
        r.scale = (sx, sy, 1.62)
        obj(r, rib, smooth=False)
    for a in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.25, minor_radius=0.07, location=(0.22 * a, 0, 0.72),
                                         rotation=(math.pi / 2, math.radians(25 * a), 0))
        obj(active(), rib)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.rotation_euler.z += math.radians(20)
            o.location = Vector(o.location)
    render("gift")

    # shop bag
    reset()
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.3))
    bag = active()
    bag.scale = (1.3, 0.7, 1.35)
    obj(bag, M("Bag", "#2f9e4f", 0.5), smooth=False, bevel=0.06)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.36, minor_radius=0.06, location=(0, 0, 0.38),
                                     rotation=(math.pi / 2, 0, 0))
    obj(active(), gold())
    render("bag")

    # pawn (collection)
    reset()
    lathe([(0, -0.95), (0.62, -0.95), (0.66, -0.85), (0.55, -0.7), (0.3, -0.55), (0.2, -0.1), (0.3, 0.05),
           (0.2, 0.15), (0, 0.15)], M("PawnB", "#3b7dd8", 0.2), 48)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.38, location=(0, 0, 0.48))
    obj(active(), M("PawnH", "#3b7dd8", 0.2))
    render("pawn")
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.materials[0] = M("PawnW", "#f4f1ea", 0.2)
    render("pawn_white")

    # home
    reset()
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.35))
    h = active()
    h.scale = (1.3, 1.1, 1.0)
    obj(h, M("Wall", "#f2e6cf", 0.6), smooth=False, bevel=0.03)
    extrude_shape([(-0.9, 0.15), (0.9, 0.15), (0, 0.95)], 1.3, M("Roof", "#c0462c", 0.5), 0.04)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.56, -0.5))
    d = active()
    d.scale = (0.36, 0.05, 0.6)
    obj(d, M("Door", "#5a3720", 0.5), smooth=False)
    render("home")

    # profile (bust)
    reset()
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.45, location=(0, 0, 0.35))
    obj(active(), M("Head", "#e9b38a", 0.5))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.85, location=(0, 0, -0.75))
    sh = active()
    sh.scale = (1, 0.7, 0.75)
    obj(sh, M("Shirt", "#3b7dd8", 0.6))
    render("profile")

    # gear (settings)
    reset()
    steel = M("Steel", "#c9c4bb", 0.3, 1.0)
    pts = []
    teeth = 10
    for i in range(teeth * 4):
        a = 2 * math.pi * i / (teeth * 4)
        r = 1.0 if (i % 4) in (1, 2) else 0.78
        pts.append((r * math.cos(a), r * math.sin(a)))
    extrude_shape(pts, 0.32, steel, 0.04)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.32, depth=0.5, rotation=(math.pi / 2, 0, 0))
    obj(active(), M("Hole", "#3a2a1c", 0.6))
    render("gear")

    # lock
    reset()
    br = gold()
    steel = M("Steel", "#c9c4bb", 0.3, 1.0)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.35))
    lb = active()
    lb.scale = (1.2, 0.5, 0.95)
    obj(lb, br, smooth=False, bevel=0.1)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.38, minor_radius=0.1, location=(0, 0, 0.2),
                                     rotation=(math.pi / 2, 0, 0))
    obj(active(), steel)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.1, depth=0.2, location=(0, -0.26, -0.3), rotation=(math.pi / 2, 0, 0))
    obj(active(), M("KeyHole", "#2a1a0c", 0.6))
    render("lock")

    # medals
    for nm, col in (("gold", "#f2c14e"), ("silver", "#d9dde2"), ("bronze", "#c7773a")):
        reset()
        m = M(nm, col, 0.2, 1.0)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.72, depth=0.16, vertices=64, location=(0, 0, -0.25),
                                            rotation=(math.pi / 2, 0, 0))
        obj(active(), m, bevel=0.04)
        for sx in (-1, 1):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0.25 * sx, 0.05, 0.62),
                                            rotation=(0, math.radians(-20 * sx), 0))
            rb = active()
            rb.scale = (0.32, 0.04, 1.0)
            obj(rb, M("Rib", "#b52a2a" if sx < 0 else "#2a59b5", 0.6), smooth=False)
        render("medal_" + nm)

    # chat bubble
    reset()
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=48, ring_count=24, location=(0, 0, 0.1))
    bb = active()
    bb.scale = (1.0, 0.35, 0.72)
    white = M("Bubble", "#fbf6ea", 0.3)
    obj(bb, white)
    extrude_shape([(-0.55, -0.35), (-0.15, -0.45), (-0.7, -0.95)], 0.3, white, 0.03)
    for i in range(3):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, location=(-0.4 + i * 0.4, -0.36, 0.12))
        obj(active(), M("Dot", "#5a3720", 0.4))
    render("chat")

    # pause
    reset()
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.3 * sx, 0, 0))
        p = active()
        p.scale = (0.32, 0.3, 1.4)
        obj(p, M("Pause", "#f2e6cf", 0.4), smooth=False, bevel=0.1)
    render("pause")




# ------------------------------------------------------------------ royal look (matches the logo)
# Deep indigo-to-plum velvet, gold mandala line-work and sparkles, gold frames.

GOLD_LINE = "#e6b85a"


def mandala(h, w, cx, cy, R, n=12, px=1.3):
    """Gold line mandala intensity (0..1) centred at (cx, cy), radius R pixels."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    r = np.hypot(x - cx, y - cy) / R
    th = np.arctan2(y - cy, x - cx)
    lw = px / R

    def line(dist, k=1.0):
        return np.exp(-(dist / (k * lw)) ** 2)

    v = np.zeros((h, w))
    for rr in (0.1, 0.2, 0.43, 0.64, 0.97, 1.0):
        v = np.maximum(v, line(r - rr))
    band = lambda a, b: ((r > a) & (r < b)).astype(float)
    p0 = 0.02 + 0.08 * np.abs(np.cos(4 * th))                         # lotus centre
    v = np.maximum(v, line(r - p0) * band(0.0, 0.1))
    p1 = 0.2 + 0.23 * np.abs(np.cos(n * th / 2))                      # round petals
    v = np.maximum(v, line(r - p1) * band(0.2, 0.43))
    p1b = 0.2 + 0.16 * np.abs(np.cos(n * th / 2))
    v = np.maximum(v, 0.7 * line(r - p1b) * band(0.2, 0.43))
    p2 = 0.43 + 0.21 * np.abs(np.cos(n * th + np.pi / 2)) ** 0.7      # scallops
    v = np.maximum(v, line(r - p2) * band(0.43, 0.64))
    p3 = 0.64 + 0.33 * (1 - np.abs(np.sin(n * th / 2))) ** 2.2        # pointed outer petals
    v = np.maximum(v, line(r - p3) * band(0.64, 0.97))
    p3b = 0.64 + 0.2 * (1 - np.abs(np.sin(n * th / 2))) ** 2.2
    v = np.maximum(v, 0.6 * line(r - p3b) * band(0.64, 0.97))
    dots_a = np.round(th / (np.pi / n)) * (np.pi / n)                 # dot ring between petals
    dd = np.hypot(r * np.cos(th) - 0.86 * np.cos(dots_a), r * np.sin(th) - 0.86 * np.sin(dots_a))
    v = np.maximum(v, np.clip(1 - (dd - 0.012) / lw, 0, 1) * band(0.8, 0.92))
    return v * (r < 1.03)


def sparkle(rgba, cx, cy, size, strength):
    """4-point star with a soft halo, added onto an RGB(A) array in place."""
    h, w = rgba.shape[:2]
    s = int(size * 3) + 2
    x0, x1, y0, y1 = max(0, int(cx) - s), min(w, int(cx) + s), max(0, int(cy) - s), min(h, int(cy) + s)
    if x0 >= x1 or y0 >= y1:
        return
    y, x = np.mgrid[y0:y1, x0:x1] + 0.5
    dx, dy = np.abs(x - cx), np.abs(y - cy)
    star = np.exp(-(dx / (size * 0.09)) ** 2 - (dy / size) ** 2) + np.exp(-(dy / (size * 0.09)) ** 2 - (dx / size) ** 2)
    halo = np.exp(-(dx ** 2 + dy ** 2) / (2 * (size * 0.35) ** 2)) * 0.5
    a = np.clip((star + halo) * strength, 0, 1)[..., None]
    rgba[y0:y1, x0:x1, :3] = rgba[y0:y1, x0:x1, :3] * (1 - a) + hexc("#fff1c4") * a


def royal_bg(name="bg_royal", w=1600, h=900):
    y, x = np.mgrid[0:h, 0:w] + 0.5
    u = np.clip(x / w * 0.75 + y / h * 0.25, 0, 1)[..., None]
    col = hexc("#16206a") * (1 - u) + hexc("#521552") * u
    glow = np.exp(-(((x - w * 0.5) / (w * 0.42)) ** 2 + ((y - h * 0.42) / (h * 0.5)) ** 2))[..., None]
    col = col + hexc("#3b3ab8") * 0.38 * glow
    vig = np.clip(np.hypot((x - w / 2) / (w * 0.62), (y - h / 2) / (h * 0.62)), 0, 1.4)[..., None]
    col = col * (1 - 0.45 * vig ** 2.2)
    m = np.zeros((h, w))
    for cx, cy, R, k in ((0, 0, h * 0.5, 0.38), (w, 0, h * 0.5, 0.38), (0, h, h * 0.5, 0.32),
                         (w, h, h * 0.5, 0.32), (w * 0.5, h * 0.46, h * 0.56, 0.09)):
        m = np.maximum(m, mandala(h, w, cx, cy, R, px=1.6) * k)
    col = col * (1 - m[..., None]) + hexc(GOLD_LINE) * m[..., None]
    col = col + 0.012 * blur(rng.normal(0, 1, (h, w)), 1)[..., None]
    rgba = np.ones((h, w, 4))
    rgba[..., :3] = col
    for _ in range(70):                                               # sparkles + dust
        sx, sy = rng.uniform(0, w), rng.uniform(0, h)
        big = rng.random() < 0.25
        sparkle(rgba, sx, sy, rng.uniform(9, 18) if big else rng.uniform(2.5, 5), rng.uniform(0.5, 0.9))
    save_png(rgba, name)


def royal_fill(h, w):
    y, x = np.mgrid[0:h, 0:w]
    n = blur(rng.normal(0, 1, (h, w)), 2)
    t = (y / h)[..., None]
    return hexc("#283394") * (1 - t) + hexc("#151b5a") * t + 0.03 * n[..., None]


def royal_panel(name, w=200, h=200, inset=8, r=34, border=8, fill="royal"):
    d, x, y = round_rect_sdf(w, h, inset, inset - 2, w - inset, h - inset - 2, r)
    ds, _, _ = round_rect_sdf(w, h, inset, inset + 4, w - inset, h - inset + 4, r)
    shadow = np.clip(1 - (ds + 2) / 10, 0, 1) * 0.5
    if fill == "royal":
        inner = royal_fill(h, w)
    elif fill == "plum":
        n = blur(rng.normal(0, 1, (h, w)), 2)
        t = (y / h)[..., None]
        inner = hexc("#5c1c66") * (1 - t) + hexc("#33103f") * t + 0.03 * n[..., None]
    else:  # inset: dark well
        n = blur(rng.normal(0, 1, (h, w)), 2)
        inner = hexc("#0e1240") + 0.02 * n[..., None]
    vert = (y - inset) / (h - 2 * inset)
    rim = brass(vert * 0.9 + 0.1 * np.clip(-d / border, 0, 1))
    in_rim = cov(d + border)
    col = rim * (1 - in_rim[..., None]) + inner * in_rim[..., None]
    col = col * (1 - 0.6 * np.exp(-((d + border) / 1.2) ** 2)[..., None])         # groove
    col = col + 0.25 * np.exp(-((d + 1.6) / 1.0) ** 2)[..., None] * (vert < 0.5)[..., None]  # rim highlight
    inner_shadow = np.clip(1 - (-(d + border)) / 12, 0, 1) * in_rim
    col = col * (1 - 0.45 * inner_shadow[..., None])
    gl = np.exp(-((-(d + border) - 5) / 1.0) ** 2) * in_rim                     # thin inner gold pinstripe
    col = col * (1 - 0.6 * gl[..., None]) + hexc(GOLD_LINE) * 0.6 * gl[..., None]
    for cx, cy in ((inset + 22, inset + 20), (w - inset - 22, inset + 20), (inset + 22, h - inset - 24), (w - inset - 22, h - inset - 24)):
        dd = np.abs(x - cx) + np.abs(y - cy)                                    # gold diamond studs
        stud = cov(dd - 6)
        col = col * (1 - stud[..., None]) + brass((y - cy + 6) / 12)[..., :] * stud[..., None]
    a = cov(d)
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col
    rgba[..., 3] = a + shadow * (1 - a)
    rgba[..., :3] = rgba[..., :3] * (a / np.maximum(rgba[..., 3], 1e-4))[..., None]
    save_png(rgba, name)


def card(name, top, bottom, w=240, h=160, r=34, lip=12):
    """Chunky glossy mode card: light stroke, thick lip, diagonal sheen."""
    d, x, y = round_rect_sdf(w, h, 5, 4, w - 5, h - 5, r)
    face_d, _, _ = round_rect_sdf(w, h, 5, 4, w - 5, h - 5 - lip, r)
    t = np.clip((y - 4) / (h - 9 - lip), 0, 1)[..., None]
    face = hexc(top) * (1 - t) + hexc(bottom) * t
    stripes = (np.sin((x + y) * 0.09) > 0.6) * 0.05
    face = face + stripes[..., None]
    col = np.where((face_d < 0)[..., None], face, hexc(bottom) * 0.5)
    gd, _, _ = round_rect_sdf(w, h, 14, 9, w - 14, (h - lip) * 0.48, r * 0.7)
    col = col + (cov(gd) * 0.22 * np.clip(1 - (y - 9) / ((h - lip) * 0.45), 0, 1))[..., None]
    col = col * (1 - 0.55 * np.exp(-((d + 1.5) / 1.4) ** 2))[..., None]
    stroke = np.exp(-((face_d + 4.0) / 1.3) ** 2)
    col = col * (1 - 0.5 * stroke[..., None]) + hexc("#fff4d0") * 0.5 * stroke[..., None]
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col
    rgba[..., 3] = cov(d)
    save_png(rgba, name)


def bar_strip(name, flip=False, w=64, h=110):
    """Top / bottom bar: indigo velvet with a gold trim edge (stretches horizontally)."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    yy = h - y if flip else y
    t = (yy / h)[..., None]
    col = hexc("#1d2470") * (1 - t) + hexc("#0f1445") * t
    col = col + 0.02 * blur(rng.normal(0, 1, (h, w)), 1)[..., None]
    edge = h - 10
    trim = ((yy > edge) & (yy < edge + 6))
    tv = np.clip((yy - edge) / 6, 0, 1)
    col = np.where(trim[..., None], brass(tv), col)
    col = col * (1 - 0.6 * np.exp(-((yy - edge) / 0.9) ** 2))[..., None]
    a = np.where(yy < edge + 6, 1.0, np.clip(1 - (yy - edge - 6) / 4, 0, 1) * 0.45)
    rgba = np.zeros((h, w, 4))
    rgba[..., :3] = col * (a > 0.5)[..., None] + 0.0
    rgba[..., 3] = a
    save_png(rgba, name)


def ribbon(name, w=400, h=104):
    """Title ribbon: crimson band, gold edges, folded notched tails."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    rgba = np.zeros((h, w, 4))
    ymid, hh = (34 + h - 8) / 2, (h - 8 - 34) / 2
    tail = (y > 34) & (y < h - 8) & (((x > 4 + 22 * (1 - np.abs(y - ymid) / hh)) & (x < 70)) |
                                     ((x < w - 4 - 22 * (1 - np.abs(y - ymid) / hh)) & (x > w - 70)))
    rgba[tail, :3] = hexc("#8e1630")
    rgba[tail, 3] = 1
    fold = (y > h - 34) & (y < h - 8) & (((x > 46) & (x < 70) & (y - (h - 34) < (x - 46) * 1.1)) |
                                         ((x < w - 46) & (x > w - 70) & (y - (h - 34) < (w - 46 - x) * 1.1)))
    rgba[fold, :3] = hexc("#4d0a1a")
    rgba[fold, 3] = 1
    d, _, _ = round_rect_sdf(w, h, 46, 8, w - 46, h - 30, 8)
    t = np.clip((y - 8) / (h - 38), 0, 1)[..., None]
    band = hexc("#e2475f") * (1 - t) + hexc("#a01b35") * t
    band = band + 0.18 * np.clip(1 - (y - 8) / 22, 0, 1)[..., None]
    gold = np.exp(-((d + 4) / 1.6) ** 2)
    band = band * (1 - gold[..., None]) + brass(t[..., 0]) * gold[..., None]
    band = band * (1 - 0.5 * np.exp(-((d + 0.8) / 1.0) ** 2))[..., None]
    a = cov(d)
    rgba[..., :3] = rgba[..., :3] * (1 - a[..., None]) + band * a[..., None]
    rgba[..., 3] = np.maximum(rgba[..., 3], a)
    save_png(rgba, name)


def round_btn(name, top, bottom, n=160):
    y, x = np.mgrid[0:n, 0:n] + 0.5
    rr = np.hypot(x - n / 2, y - n / 2 + 2)
    R = n / 2 - 6
    rim = brass((y / n) * 0.9 + 0.1)
    t = np.clip(y / n, 0, 1)[..., None]
    face = hexc(top) * (1 - t) + hexc(bottom) * t
    face = face + (0.25 * cov(np.hypot((x - n / 2) / 1.0, (y - n * 0.32) / 0.55) - n * 0.3) * np.clip(1 - y / (n * 0.5), 0, 1))[..., None]
    inner = cov(rr - (R - 8))
    col = rim * (1 - inner[..., None]) + face * inner[..., None]
    col = col * (1 - 0.6 * np.exp(-((rr - (R - 8)) / 1.2) ** 2))[..., None]
    a = cov(rr - R)
    sh = np.clip(1 - (np.hypot(x - n / 2, y - n / 2 - 4) - R) / 6, 0, 1) * 0.45
    rgba = np.zeros((n, n, 4))
    rgba[..., :3] = col
    rgba[..., 3] = a + sh * (1 - a)
    rgba[..., :3] *= (a / np.maximum(rgba[..., 3], 1e-4))[..., None]
    save_png(rgba, name)


def rays(name="glow_rays", n=512):
    y, x = np.mgrid[0:n, 0:n] + 0.5
    r = np.hypot(x - n / 2, y - n / 2) / (n / 2)
    th = np.arctan2(y - n / 2, x - n / 2)
    beams = (0.5 + 0.5 * np.cos(14 * th)) ** 3
    a = (beams * 0.55 + 0.45) * np.clip(1 - r, 0, 1) ** 1.6
    a = a * 0.75 + 0.5 * np.exp(-(r / 0.28) ** 2)
    rgba = np.zeros((n, n, 4))
    rgba[..., :3] = hexc("#ffe7a0")
    rgba[..., 3] = np.clip(a, 0, 1)
    save_png(rgba, name)


def flat_icon(name, a_fn, top="#fff1c4", bottom="#e0a63c", n=192, extra=None):
    """Flat 2D icon: coverage from a_fn(x, y, n) -> 0..1, gold gradient, dark outline, shadow."""
    y, x = np.mgrid[0:n, 0:n] + 0.5
    a = np.clip(a_fn(x, y, n), 0, 1)
    t = np.clip(y / n, 0, 1)[..., None]
    col = hexc(top) * (1 - t) + hexc(bottom) * t
    grow = blur(a, 3)
    outline = np.clip(grow * 3, 0, 1) * (1 - a)
    shadow = np.roll(np.clip(blur(a, 4) * 2, 0, 1), 5, 0) * 0.5
    rgba = np.zeros((n, n, 4))
    rgba[..., :3] = col * a[..., None] + hexc("#1a1040") * (1 - a[..., None])
    rgba[..., 3] = np.maximum(a, np.maximum(outline, shadow))
    if extra is not None:
        ea, ec = extra(x, y, n)
        ea = np.clip(ea, 0, 1)
        eo = np.clip(blur(ea, 2) * 3, 0, 1) * (1 - ea)
        rgba[..., :3] = rgba[..., :3] * (1 - eo[..., None]) + hexc("#1a1040") * eo[..., None]
        rgba[..., :3] = rgba[..., :3] * (1 - ea[..., None]) + hexc(ec) * ea[..., None]
        rgba[..., 3] = np.maximum(rgba[..., 3], np.maximum(ea, eo))
    save_png(rgba, "icon_" + name)


def _wifi(x, y, n):
    cx, cy = n / 2, n * 0.78
    rr = np.hypot(x - cx, y - cy)
    ang = np.abs(np.arctan2(x - cx, cy - y))
    a = np.zeros_like(x)
    for r in (n * 0.24, n * 0.40, n * 0.56):
        a = np.maximum(a, cov(np.abs(rr - r) - n * 0.045) * cov((ang - 0.78) * r))
    return np.maximum(a, cov(rr - n * 0.075))


def _slash(x, y, n):
    d = np.abs((x - n / 2) + (y - n / 2)) / np.sqrt(2)
    return cov(d - n * 0.045) * cov(np.hypot(x - n / 2, y - n / 2) - n * 0.42), "#ff4a4a"


def _cloud(x, y, n):
    a = cov(np.hypot(x - n * 0.38, y - n * 0.55) - n * 0.17)
    a = np.maximum(a, cov(np.hypot(x - n * 0.56, y - n * 0.45) - n * 0.22))
    a = np.maximum(a, cov(np.hypot(x - n * 0.72, y - n * 0.6) - n * 0.14))
    d, _, _ = round_rect_sdf(n, n, n * 0.2, n * 0.55, n * 0.86, n * 0.74, n * 0.09)
    return np.maximum(a, cov(d))


def _cloud_x(x, y, n):
    cx, cy, s = n * 0.56, n * 0.56, n * 0.1
    d1 = np.abs((x - cx) - (y - cy)) / np.sqrt(2)
    d2 = np.abs((x - cx) + (y - cy)) / np.sqrt(2)
    box = (np.abs(x - cx) < s) & (np.abs(y - cy) < s)
    return np.maximum(cov(d1 - n * 0.03), cov(d2 - n * 0.03)) * box, "#ff4a4a"


def _magnifier(x, y, n):
    cx, cy, R = n * 0.42, n * 0.42, n * 0.24
    rr = np.hypot(x - cx, y - cy)
    ring_ = cov(np.abs(rr - R) - n * 0.05)
    hx, hy = (x - cx) / np.sqrt(2) + (y - cy) / np.sqrt(2), (x - cx) / np.sqrt(2) - (y - cy) / np.sqrt(2)
    handle = cov(np.abs(hy) - n * 0.06) * cov(np.abs(hx - n * 0.47) - n * 0.15)
    return np.maximum(ring_, handle)


def _q(x, y, n):
    cx, cy, R = n * 0.42, n * 0.42, n * 0.24
    return cov(np.hypot(x - cx, y - cy) - R + n * 0.07) * 0.0, "#ffffff"


def logo_assets():
    """Logo for the loading screen / app icon, plus crops: gold title and the board art."""
    global OUT
    src = bpy.data.images.load(os.path.join(OUT, "logo_src.png"))
    W, H = src.size
    px = np.flipud(np.array(src.pixels[:]).reshape(H, W, 4))

    def to_img(arr, nm):
        h, w = arr.shape[:2]
        im = bpy.data.images.new(nm, w, h, alpha=True)
        im.pixels.foreach_set(np.flipud(np.clip(arr, 0, 1)).astype(np.float32).ravel())
        return im

    def scaled(arr, w, h):
        im = to_img(arr, "tmp")
        im.scale(w, h)
        out = np.flipud(np.array(im.pixels[:]).reshape(h, w, 4))
        bpy.data.images.remove(im)
        return out

    save_png(scaled(px, 512, 512), "logo")
    # title: key the gold letters off the purple background
    t = px[int(H * 0.675):int(H * 0.945), int(W * 0.14):int(W * 0.87)].copy()
    key = (t[..., 1] - t[..., 2])
    t[..., 3] = np.clip((key - 0.1) / 0.12, 0, 1)
    top = int(t.shape[0] * 0.2)
    t[:top, :, 3] *= np.clip((t[:top, :, 1] - 0.62) / 0.08, 0, 1)
    t[-int(t.shape[0] * 0.05):, :, 3] = 0
    t[..., 3] = np.clip(blur(t[..., 3], 1) * 1.2, 0, 1)
    save_png(scaled(t, 640, int(640 * t.shape[0] / t.shape[1])), "logo_title")
    # board art for arena cards
    b = px[int(H * 0.17):int(H * 0.72), int(W * 0.02):int(W * 0.98)].copy()
    save_png(scaled(b, 640, int(640 * b.shape[0] / b.shape[1])), "logo_board")
    # app icons (project root): full logo, and an adaptive foreground with a soft round edge
    keep = OUT
    OUT = PROJECT
    save_png(scaled(px, 512, 512), "icon")
    fg = np.zeros((432, 432, 4))
    s = 268
    lg = scaled(px, s, s)
    yy, xx = np.mgrid[0:s, 0:s] + 0.5
    m = np.clip((s / 2 - np.hypot(xx - s / 2, yy - s / 2)) / 10, 0, 1)
    lg[..., 3] = m
    o = (432 - s) // 2
    fg[o:o + s, o:o + s] = lg
    save_png(fg, "icon_foreground")
    bgp = scaled(px[0:int(H * 0.3), 0:int(W * 0.3)], 432, 432)
    bgp[..., 3] = 1
    save_png(bgp, "icon_background")
    OUT = keep


def royal():
    royal_bg()
    royal_panel("panel_royal")
    royal_panel("panel_plum", fill="plum")
    royal_panel("panel_inset", fill="inset", border=5, r=24)
    button("btn_royal", "#8a63f0", "#4b25a6")
    button("btn_orange", "#ffbe4d", "#e2621b")
    button("btn_purple", "#c26bf0", "#7a2aa8")
    card("card_orange", "#ffc04f", "#e5621a")
    card("card_green", "#6fe07a", "#1f8a3a")
    card("card_red", "#ff6f6f", "#b41e36")
    card("card_blue", "#59b8ff", "#2357c9")
    card("card_purple", "#b97bff", "#5d2bb5")
    bar_strip("bar_top")
    bar_strip("bar_bottom", flip=True)
    ribbon("ribbon")
    round_btn("round_purple", "#8a63f0", "#3e1f93")
    round_btn("round_red", "#ff6f6f", "#9e1830")
    rays()
    flat_icon("wifi", _wifi)
    flat_icon("wifi_off", _wifi, "#c9c6e6", "#7d79a8", extra=_slash)
    flat_icon("cloud_off", _cloud, "#e9e6ff", "#9a96c8", extra=_cloud_x)
    flat_icon("search", _magnifier)
    logo_assets()


if not ONLY or "textures" in ONLY:
    textures()
if not ONLY or "icons" in ONLY:
    icons()
if not ONLY or "royal" in ONLY:
    royal()
print("UI DONE")
