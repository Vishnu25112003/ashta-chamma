"""Builds the Ashta Chamma 3D assets procedurally and exports them as .glb.

Run:  blender --background --factory-startup --python art/source/build_assets.py -- <project dir>

Coordinate frame (shared by character, chair and table so they line up in Godot):
  Blender Z = Godot Y (up). z = 0 is the table-top level, z = -3 is the floor.
  Characters face Blender +Y, which the glTF exporter turns into Godot -Z (forward).
  1 unit = one board square.
Materials named "Cloth" and "Skin" are recoloured per player in Godot.
Low poly on purpose: the game targets low-end laptops (Compatibility renderer).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

PROJECT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
OUT_GLB = os.path.join(PROJECT, "art", "models")
OUT_BLEND = os.path.join(PROJECT, "art", "source")
os.makedirs(OUT_GLB, exist_ok=True)


# ------------------------------------------------------------------ helpers

def srgb(hex_color):
    h = hex_color.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def mat(name, hex_color, rough=0.7, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = srgb(hex_color)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = srgb(hex_color)
        bsdf.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = srgb(hex_color)
    return m


def finish(o, material, smooth, bevel=0.0):
    o.data.materials.append(material)
    if smooth:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        try:
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
        except Exception:
            bpy.ops.object.shade_smooth()
    if bevel > 0:
        mod = o.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return o


def box(name, size, loc, material, bevel=0.02, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, material, False, bevel)


def sphere(name, radius, loc, material, scale=(1, 1, 1), segs=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=loc, segments=segs, ring_count=rings)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, material, True)


def cyl(name, r, depth, loc, material, verts=12, r2=None, rot=(0, 0, 0)):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, vertices=verts, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=loc, vertices=verts, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    return finish(o, material, True)


def limb(name, p1, p2, r, material, r2=None, verts=10):
    """Tapered cylinder from p1 to p2 with ball joints at both ends."""
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
    parts = [cyl(name, r, d.length, (p1 + p2) / 2, material, verts, r2 if r2 is not None else r, rot)]
    parts.append(sphere(name + "_j1", r, p1, material, segs=verts, rings=6))
    parts.append(sphere(name + "_j2", r2 if r2 is not None else r, p2, material, segs=verts, rings=6))
    return join(parts, name)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    # Bake rotation/scale into the mesh so the exported node rests at identity rotation
    # (the joined object would otherwise inherit the first part's tilt).
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


def set_origin(o, point):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.context.scene.cursor.location = point
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")


def cut_verts(o, cond):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if cond(v.co)], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def new_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, name + ".blend"))
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT_GLB, name + ".glb"),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
    )
    tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print("EXPORTED %s (%d faces)" % (name, tris))


# ------------------------------------------------------------------ assets

def build_character(variant):
    """Seated person in a kurta. variant "a": short hair; "b": hair in a bun with a bindi."""
    new_scene()
    skin = mat("Skin", "#b07a52", 0.65)
    cloth = mat("Cloth", "#3b7dd8", 0.8)       # tinted per player in Godot
    trim = mat("Trim", "#d9a93f", 0.4, 0.6)
    pants = mat("Pants", "#ebe4d2", 0.85)
    hair = mat("Hair", "#1b1411", 0.55)
    dark = mat("Eye", "#120d0b", 0.3)
    sandal = mat("Sandal", "#5a3a22", 0.8)
    accent = mat("Bindi", "#c4202a", 0.4)

    body = []
    # Legs: thighs forward under the table, shins down to the floor.
    for sx in (-1, 1):
        x = 0.27 * sx
        body.append(limb("Thigh", (x, -0.05, -0.82), (x, 0.85, -0.85), 0.22, pants, 0.19))
        body.append(limb("Shin", (x, 0.85, -0.85), (x, 0.95, -2.75), 0.17, pants, 0.13))
        body.append(box("Foot", (0.26, 0.5, 0.16), (x, 1.08, -2.9), sandal, 0.05))
    body.append(sphere("Hips", 1.0, (0, 0, -0.78), pants, (0.56, 0.46, 0.3)))
    # Kurta: tapered torso, round shoulders, gold placket.
    torso = cyl("Torso", 0.6, 1.35, (0, 0, -0.2), cloth, 16, 0.5)
    torso.scale = (1.0, 0.74, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    body.append(torso)
    body.append(sphere("Shoulders", 1.0, (0, 0, 0.42), cloth, (0.64, 0.42, 0.24)))
    body.append(box("Placket", (0.08, 0.04, 0.55), (0, 0.375, 0.18), trim, 0.01, rot=(math.radians(-5), 0, 0)))
    body.append(cyl("Hem", 0.62, 0.08, (0, 0, -0.86), trim, 16))
    body[-1].scale = (1.0, 0.75, 1.0)
    # Head.
    body.append(cyl("Neck", 0.15, 0.3, (0, 0.02, 0.62), skin, 10))
    body.append(sphere("Head", 0.5, (0, 0.03, 1.13), skin, (0.94, 1.0, 1.06), 20, 14))
    body.append(cyl("Nose", 0.07, 0.14, (0, 0.53, 1.08), skin, 8, 0.03, rot=(math.radians(-90), 0, 0)))
    for sx in (-1, 1):
        body.append(sphere("Ear", 0.1, (0.47 * sx, 0.02, 1.12), skin, (0.6, 1.0, 1.3), 8, 6))
        body.append(sphere("Eye", 0.06, (0.17 * sx, 0.45, 1.2), dark, (1.0, 0.6, 1.25), 8, 6))
        body.append(box("Brow", (0.15, 0.03, 0.035), (0.17 * sx, 0.46, 1.31), hair, 0.008, rot=(0, math.radians(-8 * sx), 0)))
    body.append(box("Mouth", (0.14, 0.02, 0.025), (0, 0.48, 0.94), mat("Lip", "#7a3b2c", 0.6), 0.008))
    # Hair: a sphere cap trimmed above the face and ears.
    cap = sphere("Hair", 0.535, (0, -0.02, 1.16), hair, (0.96, 1.02, 1.06), 20, 14)
    cut_verts(cap, lambda c: c.z < 1.03 or (c.y > 0.2 and c.z < 1.33) or (abs(c.x) > 0.42 and c.z < 1.2 and c.y > -0.15))
    body.append(cap)
    if variant == "b":
        body.append(sphere("Bun", 0.22, (0, -0.42, 1.38), hair, (1, 1, 1), 12, 8))
        body.append(limb("Braid", (0, -0.45, 1.15), (0, -0.4, 0.45), 0.09, hair, 0.06, 8))
        body.append(sphere("Bindi", 0.035, (0, 0.51, 1.3), accent, (1, 0.5, 1), 8, 6))
        body.append(sphere("Earring", 0.05, (0.48, 0.03, 1.0), trim, (1, 1, 1), 8, 6))
        body.append(sphere("Earring2", 0.05, (-0.48, 0.03, 1.0), trim, (1, 1, 1), 8, 6))
    body_obj = join(body, "Body")
    set_origin(body_obj, (0, 0, -0.8))  # pivot at the hips, so Godot can lean and slump the body

    # Arms reach forward so the hands rest on the table edge. Separate objects with the
    # origin at the shoulder, so Godot can rotate them (throwing the cowries).
    for side, sx in (("ArmR", 1), ("ArmL", -1)):
        sh = (0.6 * sx, 0.0, 0.32)
        el = (0.7 * sx, 0.55, -0.12)
        wr = (0.46 * sx, 1.28, 0.1)
        parts = [
            limb(side + "_upper", sh, el, 0.16, cloth, 0.14),
            limb(side + "_fore", el, wr, 0.14, cloth, 0.12),
            sphere(side + "_cuff", 0.13, wr, trim, (1, 1, 1), 10, 6),
            sphere(side + "_hand", 0.15, (0.44 * sx, 1.43, 0.1), skin, (0.9, 1.2, 0.6), 10, 8),
        ]
        arm = join(parts, side)
        set_origin(arm, sh)
    export("character_" + variant)


def build_chair():
    new_scene()
    wood = mat("Wood", "#6b4226", 0.6)
    weave = mat("Weave", "#c9a46a", 0.9)
    parts = [box("Seat", (1.3, 1.25, 0.1), (0, -0.05, -1.05), wood, 0.03)]
    parts.append(box("Cane", (1.1, 1.05, 0.02), (0, -0.05, -0.995), weave, 0.005))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(cyl("Leg", 0.065, 1.95, (0.56 * sx, 0.5 * sy - 0.05, -2.07), wood, 8))
        parts.append(cyl("Post", 0.07, 1.95, (0.56 * sx, -0.62, -0.1), wood, 8))
        parts.append(sphere("Finial", 0.09, (0.56 * sx, -0.62, 0.9), wood, (1, 1, 1), 8, 6))
    parts.append(box("TopRail", (1.2, 0.09, 0.22), (0, -0.62, 0.72), wood, 0.03))
    parts.append(box("MidRail", (1.2, 0.07, 0.1), (0, -0.62, 0.05), wood, 0.02))
    for x in (-0.3, 0.0, 0.3):
        parts.append(box("Slat", (0.1, 0.05, 0.62), (x, -0.62, 0.36), wood, 0.015))
    parts.append(box("Stretcher", (1.12, 0.06, 0.06), (0, 0.45, -2.5), wood, 0.01))
    parts.append(box("Stretcher2", (1.12, 0.06, 0.06), (0, -0.55, -2.5), wood, 0.01))
    join(parts, "Chair")
    export("chair")


def build_table():
    new_scene()
    top_wood = mat("TableTop", "#6e4428", 0.5)
    wood = mat("TableWood", "#553119", 0.6)
    parts = [box("Top", (9.4, 9.4, 0.3), (0, 0, -0.15), top_wood, 0.06)]
    for sx, sy, sxz, syz in ((0, 1, 8.6, 0.16), (0, -1, 8.6, 0.16), (1, 0, 0.16, 8.6), (-1, 0, 0.16, 8.6)):
        parts.append(box("Apron", (sxz, syz, 0.4), (4.3 * sx, 4.3 * sy, -0.5), wood, 0.03))
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = 4.25 * sx, 4.25 * sy
            parts.append(box("LegTop", (0.42, 0.42, 0.5), (x, y, -0.55), wood, 0.04))
            parts.append(cyl("LegA", 0.2, 0.9, (x, y, -1.25), wood, 12, 0.14))
            parts.append(sphere("LegBall", 0.21, (x, y, -1.8), wood, (1, 1, 0.8), 12, 8))
            parts.append(cyl("LegB", 0.14, 0.9, (x, y, -2.35), wood, 12, 0.18))
            parts.append(cyl("Foot", 0.2, 0.15, (x, y, -2.92), wood, 12))
    join(parts, "Table")
    export("table")


def build_room():
    new_scene()
    floor = mat("Floor", "#4d3627", 0.85)
    rug = mat("Rug", "#7a2b22", 0.95)
    border = mat("RugBorder", "#c9a04a", 0.9)
    inner = mat("RugInner", "#5a1f1a", 0.95)
    parts = [box("Floor", (60, 60, 0.2), (0, 0, -3.1), floor, 0.0)]
    parts.append(box("Rug", (15, 15, 0.03), (0, 0, -2.985), rug, 0.0))
    parts.append(box("Border", (13.6, 13.6, 0.03), (0, 0, -2.975), border, 0.0))
    parts.append(box("Inner", (13.0, 13.0, 0.03), (0, 0, -2.965), rug, 0.0))
    parts.append(box("Medallion", (5.0, 5.0, 0.03), (0, 0, -2.955), inner, 0.0, rot=(0, 0, math.radians(45))))
    join(parts, "Room")
    export("room")


def build_cowrie():
    """Flat side (slit + teeth) faces +Z = "up" in the game; the dome faces down."""
    new_scene()
    base = mat("ShellBase", "#f4ecdb", 0.25)
    back = mat("ShellBack", "#dcc08c", 0.2)
    slit = mat("Slit", "#3a2618", 0.6)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=16, ring_count=10)
    shell = bpy.context.active_object
    shell.name = "Shell"
    bm = bmesh.new()
    bm.from_mesh(shell.data)
    for v in bm.verts:
        if v.co.z > 0.35:
            v.co.z = 0.35
    bm.to_mesh(shell.data)
    bm.free()
    shell.scale = (0.14, 0.21, 0.1)
    bpy.ops.object.transform_apply(scale=True)
    shell.data.materials.append(back)
    shell.data.materials.append(base)
    for p in shell.data.polygons:
        p.material_index = 1 if p.normal.z > 0.9 else 0
        p.use_smooth = p.normal.z <= 0.9
    parts = [shell]
    parts.append(box("Mouth", (0.035, 0.3, 0.02), (0, 0, 0.036), slit, 0.006))
    for i in range(7):
        y = -0.12 + i * 0.04
        for sx in (-1, 1):
            parts.append(box("Tooth", (0.03, 0.012, 0.014), (0.03 * sx, y, 0.04), base, 0.003))
    join(parts, "Cowrie")
    export("cowrie")


# Board layout (must match BoardPath in Godot): 7x7 squares of 1 unit, centred.
BOARD_CLOTH = 8.6   # cloth size; the grid itself is 7 x 7
SAFE = [(3, 6), (6, 3), (3, 0), (0, 3), (1, 1), (5, 1), (1, 5), (5, 5), (3, 3)]


def paint_board_texture(n=2048):
    """Draws the printed cloth: woven canvas, ink grid, X squares, dotted border, cowrie corners.
    Returns an RGB array in sRGB, row 0 = bottom (Blender image order)."""
    import numpy as np
    rng = np.random.default_rng(7)
    px = n / BOARD_CLOTH
    c = (np.arange(n) + 0.5) / px - BOARD_CLOTH / 2
    x, y = np.meshgrid(c, c)  # x: columns, y: rows (bottom-up)
    canvas = np.array([0.91, 0.87, 0.78])
    weave = 0.018 * np.sin(x * px * 1.6) * np.sin(y * px * 1.6) + rng.normal(0, 0.012, (n, n))
    img = canvas[None, None, :] + weave[..., None]
    ink = np.array([0.14, 0.12, 0.11])
    terracotta = np.array([0.62, 0.28, 0.18])
    mask = np.zeros((n, n), bool)
    w = 0.045
    inside = (np.abs(x) <= 3.5 + w / 2) & (np.abs(y) <= 3.5 + w / 2)
    for k in range(8):
        o = k - 3.5
        mask |= inside & ((np.abs(x - o) < w / 2) | (np.abs(y - o) < w / 2))
    for col, row in SAFE:
        cx, cy = col - 3, 3 - row  # board row 0 is the far side (+y in Blender)
        dx, dy = x - cx, y - cy
        cell = (np.abs(dx) < 0.5) & (np.abs(dy) < 0.5)
        mask |= cell & ((np.abs(dx - dy) < w * 0.72) | (np.abs(dx + dy) < w * 0.72))
    # Double frame and a dotted border band.
    for r in (3.74, 4.18):
        frame = (np.maximum(np.abs(x), np.abs(y)) > r - 0.02) & (np.maximum(np.abs(x), np.abs(y)) < r + 0.02)
        mask |= frame
    band_r = 3.96
    on_band = np.abs(np.maximum(np.abs(x), np.abs(y)) - band_r) < 0.05
    along = np.where(np.abs(x) > np.abs(y), y, x)
    dots = on_band & (np.abs(((along + 0.15) % 0.3) - 0.15) < 0.04)
    dot_mask = dots & (np.abs(along) < 3.5)
    # Cowrie drawings in the four corners of the border band.
    shell_fill = np.zeros((n, n), bool)
    shell_line = np.zeros((n, n), bool)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = band_r * sx, band_r * sy
            a = math.radians(45 if sx == sy else -45)
            u = (x - cx) * math.cos(a) + (y - cy) * math.sin(a)
            v = -(x - cx) * math.sin(a) + (y - cy) * math.cos(a)
            e = (u / 0.19) ** 2 + (v / 0.125) ** 2
            shell_fill |= e < 1.0
            shell_line |= (e > 0.78) & (e < 1.0)
            shell_line |= (np.abs(v) < 0.012) & (np.abs(u) < 0.13)
            for t in (-0.08, -0.04, 0.0, 0.04, 0.08):
                shell_line |= (np.abs(u - t) < 0.008) & (np.abs(v) < 0.035)
    img[dot_mask] = terracotta
    img[shell_fill] = np.array([0.96, 0.92, 0.84])
    ink_noise = rng.uniform(0.85, 1.0, (n, n))[..., None]
    mask &= ~shell_fill  # frame lines stop at the shells
    img = np.where((mask | shell_line)[..., None], ink[None, None, :] * (2.0 - ink_noise), img)
    return np.clip(img, 0, 1)


def build_board():
    """A printed cloth mat that lies flat on the table, with a softly rippled hem."""
    import numpy as np
    new_scene()
    n = 2048
    rgb = paint_board_texture(n)
    image = bpy.data.images.new("BoardCloth", n, n, alpha=False)
    rgba = np.concatenate([rgb, np.ones((n, n, 1))], axis=2).astype(np.float32)
    image.pixels.foreach_set(rgba.ravel())
    tex_dir = os.path.join(PROJECT, "art", "textures")
    os.makedirs(tex_dir, exist_ok=True)
    image.filepath_raw = os.path.join(tex_dir, "board_cloth.png")
    image.file_format = "PNG"
    image.save()

    m = bpy.data.materials.new("BoardCloth")
    try:
        m.use_nodes = True
    except Exception:
        pass
    nodes = m.node_tree.nodes
    bsdf = next(x for x in nodes if x.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.95
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    bpy.ops.mesh.primitive_grid_add(x_subdivisions=44, y_subdivisions=44, size=BOARD_CLOTH, location=(0, 0, 0))
    cloth = bpy.context.active_object
    cloth.name = "BoardCloth"
    top = 0.025
    for v in cloth.data.vertices:
        edge = max(abs(v.co.x), abs(v.co.y))
        z = top
        if edge > 3.7:  # loose hem: gentle ripples that settle onto the table
            t = (edge - 3.7) / (BOARD_CLOTH / 2 - 3.7)
            z = top - 0.012 * t + 0.01 * t * math.sin(v.co.x * 5.1 + v.co.y * 3.7)
        v.co.z = z
    cloth.data.materials.append(m)
    sol = cloth.modifiers.new("Thickness", "SOLIDIFY")
    sol.thickness = 0.012
    sol.offset = -1.0
    bpy.ops.object.shade_smooth()
    export("board")


build_character("a")
build_character("b")
build_chair()
build_table()
build_room()
build_cowrie()
build_board()
print("ALL DONE")
