"""UI art for the menus and HUD: 9-slice panels / buttons / bars (painted with numpy) and
small 3D icons (rendered with Cycles, transparent background). Our own look: carved dark
wood, polished brass, red felt and cowries.

Run:  blender --background --factory-startup --python art/source/build_ui.py -- <project> [textures] [icons] [room] [logo]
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




# ------------------------------------------------------------------ room look (matches the logo)
# Dark carved wood, maroon and polished gold. The room backdrops, icons and arena pictures are
# ChatGPT images kept in art/source/chatgpt/ (see sheets()).

GOLD_LINE = "#e6b85a"


def gold_button(name, top, bottom, w=128, h=88, r=26, rim=5):
    """Glossy button with a polished gold rim. r = h / 2 gives a pill."""
    d, x, y = round_rect_sdf(w, h, 4, 3, w - 4, h - 7, r)
    ds, _, _ = round_rect_sdf(w, h, 4, 7, w - 4, h - 3, r)
    v = np.clip((y - 3) / (h - 10), 0, 1)
    t = v[..., None]
    face = hexc(top) * (1 - t) + hexc(bottom) * t
    gd, _, _ = round_rect_sdf(w, h, 6 + rim * 2, 5 + rim * 2, w - 6 - rim * 2, h * 0.47, r * 0.6)
    face = face + (cov(gd) * 0.16 * np.clip(1 - v * 1.7, 0, 1))[..., None]
    face = face + (0.12 * np.exp(-((d + rim + 3) / 1.5) ** 2) * (v > 0.5))[..., None]  # light from below
    inner = cov(d + rim)[..., None]
    col = brass(v * 0.85 + 0.12 * np.clip(-d / rim, 0, 1)) * (1 - inner) + face * inner
    col = col * (1 - 0.55 * np.exp(-((d + rim) / 1.1) ** 2))[..., None]
    col = col * (1 - 0.35 * np.exp(-((d + 0.6) / 0.9) ** 2))[..., None]
    a = cov(d)
    sh = np.clip(1 - (ds + 1) / 4, 0, 1) * 0.45
    rgba = np.zeros((h, w, 4))
    rgba[..., 3] = a + sh * (1 - a)
    rgba[..., :3] = np.clip(col, 0, 1) * (a / np.maximum(rgba[..., 3], 1e-4))[..., None]
    save_png(rgba, name)


def royal_panel(name, w=200, h=200, inset=8, r=34, border=8, fill="royal"):
    d, x, y = round_rect_sdf(w, h, inset, inset - 2, w - inset, h - inset - 2, r)
    ds, _, _ = round_rect_sdf(w, h, inset, inset + 4, w - inset, h - inset + 4, r)
    shadow = np.clip(1 - (ds + 2) / 10, 0, 1) * 0.5
    if fill == "royal":
        inner = wood(h, w, "#2c140b", "#381a0d")
    elif fill == "plum":
        n = blur(rng.normal(0, 1, (h, w)), 2)
        t = (y / h)[..., None]
        inner = hexc("#7d1a2a") * (1 - t) + hexc("#430c16") * t + 0.03 * n[..., None]
    else:  # inset: dark well
        n = blur(rng.normal(0, 1, (h, w)), 2)
        inner = hexc("#1d0d07") + 0.02 * n[..., None]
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


def bar_strip(name, flip=False, w=64, h=110):
    """Top / bottom bar: dark wood with a gold trim edge (stretches horizontally)."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    yy = h - y if flip else y
    t = (yy / h)[..., None]
    grain = 0.5 + 0.5 * np.sin(y * 0.55 + 1.7 * np.sin(y * 0.13))  # same in every column: it stretches sideways
    col = (hexc("#4a2413") * (1 - t) + hexc("#2a130a") * t) * (0.86 + 0.14 * grain[..., None])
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
    rgba[tail, :3] = hexc("#6a1220")
    rgba[tail, 3] = 1
    fold = (y > h - 34) & (y < h - 8) & (((x > 46) & (x < 70) & (y - (h - 34) < (x - 46) * 1.1)) |
                                         ((x < w - 46) & (x > w - 70) & (y - (h - 34) < (w - 46 - x) * 1.1)))
    rgba[fold, :3] = hexc("#37080f")
    rgba[fold, 3] = 1
    d, _, _ = round_rect_sdf(w, h, 46, 8, w - 46, h - 30, 8)
    t = np.clip((y - 8) / (h - 38), 0, 1)[..., None]
    band = hexc("#b52a3c") * (1 - t) + hexc("#6d1220") * t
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
    rgba[..., :3] = col * a[..., None] + hexc("#241008") * (1 - a[..., None])
    rgba[..., 3] = np.maximum(a, np.maximum(outline, shadow))
    if extra is not None:
        ea, ec = extra(x, y, n)
        ea = np.clip(ea, 0, 1)
        eo = np.clip(blur(ea, 2) * 3, 0, 1) * (1 - ea)
        rgba[..., :3] = rgba[..., :3] * (1 - eo[..., None]) + hexc("#241008") * eo[..., None]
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
    """Logo for Home and the loading screen, and the app icons, from art/ui/logo_src.png."""
    global OUT

    def load(path):
        im = bpy.data.images.load(path)
        w, h = im.size
        return np.flipud(np.array(im.pixels[:]).reshape(h, w, 4))

    def scaled(arr, w, h):
        im = bpy.data.images.new("tmp", arr.shape[1], arr.shape[0], alpha=True)
        im.pixels.foreach_set(np.flipud(np.clip(arr, 0, 1)).astype(np.float32).ravel())
        im.scale(w, h)
        out = np.flipud(np.array(im.pixels[:]).reshape(h, w, 4))
        bpy.data.images.remove(im)
        return out

    def backdrop(n):
        """Warm dark glow behind the emblem where it cannot be transparent."""
        y, x = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
        k = np.clip(1 - np.hypot(x, y) / 1.35, 0, 1)[..., None]
        out = np.ones((n, n, 4))
        out[..., :3] = hexc("#1c0d12") * (1 - k) + hexc("#7a3a22") * k
        return out

    def over(top, base):
        k = top[..., 3:]
        out = base.copy()
        out[..., :3] = top[..., :3] * k + base[..., :3] * (1 - k)
        return out

    px = load(os.path.join(OUT, "logo_src.png"))
    n = px.shape[0]
    save_png(scaled(px, 768, 768), "logo")
    full = over(px, backdrop(n))
    # app icons (project root); the adaptive foreground stays inside Android's safe circle
    keep = OUT
    OUT = PROJECT
    save_png(scaled(full, 512, 512), "icon")
    fg = np.zeros((432, 432, 4))
    s = 280
    o = (432 - s) // 2
    fg[o:o + s, o:o + s] = scaled(px, s, s)
    save_png(fg, "icon_foreground")
    save_png(backdrop(432), "icon_background")
    OUT = keep


def sheets():
    """Cuts the ChatGPT sheets in art/source/chatgpt/ into icons and arena pictures."""
    def load(name):
        im = bpy.data.images.load(os.path.join(PROJECT, "art", "source", "chatgpt", name))
        w, h = im.size
        return np.flipud(np.array(im.pixels[:]).reshape(h, w, 4))

    def fit(arr, w, h, name):
        im = bpy.data.images.new("tmp", arr.shape[1], arr.shape[0], alpha=True)
        im.pixels.foreach_set(np.flipud(arr).astype(np.float32).ravel())
        im.scale(w, h)
        save_png(np.flipud(np.array(im.pixels[:]).reshape(h, w, 4)), name)

    def keyed(name):
        px = load(name)
        r, g, b = px[..., 0], px[..., 1], px[..., 2]
        px[..., 3] = np.clip(1 - (g - np.maximum(r, b) - 0.06) / 0.4, 0, 1)  # key out the green
        px[..., 1] = np.minimum(g, np.maximum(r, b))                        # and its spill
        px[..., 3] *= px[..., 3] > 0.08
        return px

    def cells(px, cols, rows):
        """Each cell cropped to its drawing, cut at the emptiest row and column near the grid lines."""
        H, W = px.shape[:2]
        rink = px[..., 3].sum(1)
        ycut = [0] + [H * k // rows - 70 + int(rink[H * k // rows - 70:H * k // rows + 70].argmin()) for k in range(1, rows)] + [H]
        for i in range(cols * rows):
            cy, cx = divmod(i, cols)
            band = px[ycut[cy]:ycut[cy + 1]]
            ink = band[..., 3].sum(0)
            x0, x1 = (0 if k == 0 else W if k == cols else W * k // cols - 45 + int(ink[W * k // cols - 45:W * k // cols + 45].argmin())
                      for k in (cx, cx + 1))
            c = band[:, x0:x1]
            ys, xs = np.where(c[..., 3] > 0.3)
            yield c[ys.min():ys.max() + 1, xs.min():xs.max() + 1]

    def square(c, pad=1.06):
        n = int(max(c.shape[:2]) * pad)
        sq = np.zeros((n, n, 4))
        oy, ox = (n - c.shape[0]) // 2, (n - c.shape[1]) // 2
        sq[oy:oy + c.shape[0], ox:ox + c.shape[1]] = c
        return sq

    for file, cols, rows, names in (("icons_sheet.png", 6, 3, ICON_SHEET), ("match_icons_sheet.png", 6, 2, MATCH_ICONS)):
        for name, c in zip(names, cells(keyed(file), cols, rows)):
            if name == "crest":                                             # wide ornament, not a square icon
                fit(c, c.shape[1], c.shape[0], name)
            else:
                fit(square(c), 224, 224, "icon_" + name)
    for name, c in zip(FRAMES, cells(keyed("frames_sheet.png"), 3, 2)):
        if name in ("ring_ornate", "throw_button", "vs"):
            fit(square(c, 1.0), 400, 400, name)
        else:                                                               # card frame: smaller, for 9-slice use
            k = 0.72 if name == "frame_card" else 1.0
            fit(c, int(c.shape[1] * k), int(c.shape[0] * k), name)
    px = keyed("avatars_sheet.png")
    n = px.shape[0] // 3
    for i in range(12):
        cy, cx = divmod(i, 4)
        fit(px[n * cy + 2:n * (cy + 1) - 2, n * cx + 2:n * (cx + 1) - 2], 360, 360, "avatar_%d" % i)
    px = load("arenas_sheet.png")
    H, W = px.shape[:2]
    for i in range(5):                                                      # same order as Profile.ARENAS
        cy, cx = divmod(i, 3)
        c = px[H * cy // 2 + 4:H * (cy + 1) // 2 - 4, W * cx // 3 + 4:W * (cx + 1) // 3 - 4]
        fit(c, c.shape[1], c.shape[0], "arena_%d" % i)


ICON_SHEET = ["gift", "shell", "coins", "globe", "pawn", "people",
              "wifi", "pawns", "bag", "home", "trophy", "profile",
              "gear", "coin", "star", "laurel", "lock", "back"]
FRAMES = ["frame_card", "ring_ornate", "throw_button", "plaque", "plaque_laurel", "vs"]
MATCH_ICONS = ["medal_gold", "medal_silver", "medal_bronze", "xp", "heart", "chat",
               "pause", "clock", "crown", "crest", "coin_pile", "pawn_white"]


def room():
    royal_panel("panel_royal")
    royal_panel("panel_plum", fill="plum")
    royal_panel("panel_inset", fill="inset", border=5, r=24)
    for name, top, bottom in (("royal", "#a3263a", "#560d1a"),
                              ("red", "#ec4a3f", "#9a1414"), ("green", "#56c23a", "#176b12"),
                              ("blue", "#2f8df2", "#0a3f9e"), ("orange", "#f79a2b", "#b04c05"),
                              ("gold", "#ffdf85", "#d9982a"), ("grey", "#8d8177", "#4d433b")):
        gold_button("btn_" + name, top, bottom)
    for name, heights, top, bottom in (("maroon", (64, 84, 100, 112, 136), "#a3263a", "#4f0b17"), ("red", (84, 100), "#d3333f", "#7d0f1c"),
                                       ("green", (64, 84, 100), "#3fa82a", "#0f5a0c"), ("blue", (84, 100), "#2380ec", "#07378f"),
                                       ("orange", (64, 84, 100), "#ef8a1d", "#a34403")):
        for h in heights:                                                   # one per height, so the ends stay round
            gold_button("pill_%s_%d" % (name, h), top, bottom, h + 40, h, (h - 10) / 2, 5 if h < 110 else 6)
    bar_strip("bar_top")
    bar_strip("bar_bottom", flip=True)
    ribbon("ribbon")
    round_btn("round_maroon", "#a3263a", "#4f0b17")
    round_btn("round_wood", "#5e2f19", "#2a120a")
    round_btn("round_green", "#56c23a", "#176b12")
    round_btn("round_red", "#ff5a4a", "#a01414")
    flat_icon("wifi_off", _wifi, "#e9dcc4", "#a08a68", extra=_slash)
    flat_icon("cloud_off", _cloud, "#f3e8d2", "#b8a283", extra=_cloud_x)
    flat_icon("search", _magnifier)
    sheets()
    logo_assets()


if not ONLY or "textures" in ONLY:
    textures()
if not ONLY or "icons" in ONLY:
    icons()
if not ONLY or "room" in ONLY:
    room()
elif "logo" in ONLY:
    logo_assets()
print("UI DONE")
