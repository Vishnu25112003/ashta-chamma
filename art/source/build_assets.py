"""Builds the Ashta Chamma 3D assets procedurally and exports them as .glb.

Run:  blender --background --factory-startup --python art/source/build_assets.py -- <project dir>

Coordinate frame (shared by character, chair and table so they line up in Godot):
  Blender Z = Godot Y (up). z = 0 is the table-top level, z = -3 is the floor for the
  character, chair and room, which Godot scales x2 (so the table is built down to -6).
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
    parts = [box("Seat", (1.9, 1.8, 0.1), (0, -0.25, -1.05), wood, 0.03)]
    parts.append(box("Cane", (1.7, 1.6, 0.02), (0, -0.25, -0.995), weave, 0.005))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(cyl("Leg", 0.08, 1.95, (0.84 * sx, 0.78 * sy - 0.25, -2.07), wood, 8))
        parts.append(cyl("Post", 0.085, 2.0, (0.84 * sx, -1.08, -0.05), wood, 8))
        parts.append(sphere("Finial", 0.11, (0.84 * sx, -1.08, 0.97), wood, (1, 1, 1), 8, 6))
    parts.append(box("TopRail", (1.7, 0.1, 0.26), (0, -1.08, 0.78), wood, 0.03))
    parts.append(box("MidRail", (1.7, 0.08, 0.12), (0, -1.08, 0.05), wood, 0.02))
    for x in (-0.45, 0.0, 0.45):
        parts.append(box("Slat", (0.12, 0.05, 0.62), (x, -1.08, 0.4), wood, 0.015))
    parts.append(box("Stretcher", (1.64, 0.07, 0.07), (0, 0.53, -2.5), wood, 0.01))
    parts.append(box("Stretcher2", (1.64, 0.07, 0.07), (0, -1.03, -2.5), wood, 0.01))
    join(parts, "Chair")
    export("chair")


TABLE_HALF = 6.2   # table top 12.4 wide: board (8.6) plus a strip for each player's cowrie pad
FLOOR = -6.0       # characters, chairs and room are scaled x2 in Godot, so the floor is at -6


def build_table():
    new_scene()
    top_wood = mat("TableTop", "#6e4428", 0.5)
    wood = mat("TableWood", "#553119", 0.6)
    h = TABLE_HALF
    parts = [box("Top", (2 * h, 2 * h, 0.4), (0, 0, -0.2), top_wood, 0.08)]
    a = h - 0.5
    for sx, sy, sxz, syz in ((0, 1, 2 * a, 0.2), (0, -1, 2 * a, 0.2), (1, 0, 0.2, 2 * a), (-1, 0, 0.2, 2 * a)):
        parts.append(box("Apron", (sxz, syz, 0.3), (a * sx, a * sy, -0.5), wood, 0.04))  # high, so seated knees fit under
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = (a - 0.05) * sx, (a - 0.05) * sy
            parts.append(box("LegTop", (0.7, 0.7, 0.9), (x, y, -0.8), wood, 0.06))
            parts.append(cyl("LegA", 0.36, 1.9, (x, y, -2.25), wood, 12, 0.26))
            parts.append(sphere("LegBall", 0.4, (x, y, -3.35), wood, (1, 1, 0.8), 12, 8))
            parts.append(cyl("LegB", 0.26, 2.2, (x, y, -4.6), wood, 12, 0.34))
            parts.append(cyl("Foot", 0.38, 0.3, (x, y, FLOOR + 0.15), wood, 12))
    join(parts, "Table")
    export("table")


def build_pad():
    """Round felt throwing pad with a turned wooden rim; the cowries land on it, not on the board.
    Bottom at z = 0 (table top); felt surface at z = 0.11."""
    new_scene()
    wood = mat("PadRim", "#4a2a16", 0.5)
    felt = mat("Felt", "#6b1f24", 0.95)
    trim = mat("PadTrim", "#c9a04a", 0.5, 0.5)
    parts = [cyl("Rim", 0.85, 0.1, (0, 0, 0.05), wood, 32, 0.8)]
    parts.append(cyl("Felt", 0.76, 0.02, (0, 0, 0.1), felt, 32))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.8, minor_radius=0.035, major_segments=32,
                                     minor_segments=6, location=(0, 0, 0.11))
    ring = bpy.context.active_object
    ring.data.materials.append(trim)
    parts.append(ring)
    join(parts, "Pad")
    export("pad")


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


COWRIE_HALF = (0.125, 0.21)  # half width, half length
COWRIE_DOME = 0.085         # dome depth below the origin (face up rests on the dome)
COWRIE_TOP = 0.04           # flat toothed side above the origin


def paint_cowrie_texture(w=512, h=256):
    """Texture in (angle around the long axis, position along it) space.
    Flat side: white porcelain with a dark toothed slit. Dome: glossy honey-cream with
    a soft gold ring and faint speckles, so face up and face down read apart at a glance."""
    import numpy as np
    rng = np.random.default_rng(11)
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    phi, vv = np.meshgrid(u * 2 * math.pi, v)
    c = -np.cos(math.pi * vv)                            # -1..1 along the shell (matches the mesh rings)
    a, b = np.cos(phi), np.sin(phi)                      # b > 0: flat side
    noise = rng.normal(0, 1, (h, w))
    blur = noise
    for _ in range(6):  # cheap blur -> soft mottling
        blur = (blur + np.roll(blur, 1, 0) + np.roll(blur, -1, 0) + np.roll(blur, 1, 1) + np.roll(blur, -1, 1)) / 5
    blur /= blur.std() + 1e-6
    dome = np.array([0.9, 0.76, 0.52]) + 0.03 * blur[..., None]
    dome = dome + np.array([0.05, 0.06, 0.1]) * np.clip(-b, 0, 1)[..., None] ** 2 * 0.6  # paler crown
    ring = np.exp(-((-b - 0.45) / 0.07) ** 2) * (np.abs(c) < 0.8)
    dome = dome * (1 - 0.6 * ring[..., None]) + np.array([0.86, 0.5, 0.16]) * 0.6 * ring[..., None]
    spots = (rng.random((h, w)) < 0.004).astype(float)
    for _ in range(2):
        spots = np.maximum(spots, (np.roll(spots, 1, 0) + np.roll(spots, 1, 1)) * 0.7)
    dome = dome * (1 - 0.18 * np.clip(spots, 0, 1)[..., None])
    base = np.array([0.96, 0.94, 0.89]) + 0.015 * blur[..., None]
    slit_w = 0.11
    da = np.abs(a)
    teeth_band = (da > slit_w) & (da < 0.38) & (np.abs(c) < 0.9)
    ridge = 0.5 + 0.5 * np.sin(c * math.pi * 12)
    base = base - teeth_band[..., None] * (ridge[..., None] ** 4) * np.array([0.3, 0.38, 0.45]) * np.clip(1.4 - da / 0.38, 0, 1)[..., None]
    lip = np.exp(-((da - slit_w) / 0.025) ** 2)[..., None]
    base = base * (1 - 0.25 * lip) + np.array([0.82, 0.6, 0.38]) * 0.25 * lip  # stained rim of the slit
    slit = (da < slit_w) & (np.abs(c) < 0.97)
    base = np.where(slit[..., None], np.array([0.2, 0.12, 0.07]) + 0.03 * blur[..., None], base)
    t = np.clip((b + 0.15) / 0.3, 0, 1)[..., None]  # blend at the margin
    img = dome * (1 - t) + base * t
    return np.clip(img, 0, 1)


def _image(name, rgb, path):
    import numpy as np
    h, w = rgb.shape[:2]
    image = bpy.data.images.new(name, w, h, alpha=False)
    rgba = np.concatenate([rgb, np.ones((h, w, 1))], axis=2).astype(np.float32)
    image.pixels.foreach_set(rgba.ravel())
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    return image


def make_cowrie(name="Cowrie"):
    """A money cowrie: oval glossy dome, flattened base with a long slit down the middle.
    Flat side faces +Z = "up" in the game. Returns the object (texture on its own UVs)."""
    rgb = paint_cowrie_texture()
    image = bpy.data.images.get("CowrieShell") or _image(
        "CowrieShell", rgb, os.path.join(PROJECT, "art", "textures", "cowrie_shell.png"))
    m = bpy.data.materials.get("Shell")
    if m is None:
        m = bpy.data.materials.new("Shell")
        try:
            m.use_nodes = True
        except Exception:
            pass
        nodes = m.node_tree.nodes
        bsdf = next(x for x in nodes if x.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Roughness"].default_value = 0.15  # porcelain gloss
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = image
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    segs, rings = 56, 28
    bm = bmesh.new()
    grid = []
    for j in range(rings + 1):  # along the shell, pole to pole
        c = -math.cos(math.pi * j / rings)
        row = []
        for i in range(segs):
            phi = 2 * math.pi * i / segs
            s = math.sqrt(max(0.0, 1 - c * c))
            s = s ** 0.85  # fuller, egg-like ends
            a, b = math.cos(phi) * s, math.sin(phi) * s
            if b > 0:  # flatten the underside into a soft, rounded base
                b = 0.45 * math.tanh(b / 0.45)
                b -= 0.3 * math.exp(-(a / 0.1) ** 2) * s  # the slit sinks in
                z = b / 0.45 * COWRIE_TOP
            else:
                z = b * COWRIE_DOME
            width = COWRIE_HALF[0] * (1 + 0.06 * c)
            row.append(bm.verts.new((a * width, c * COWRIE_HALF[1], z)))
        grid.append(row)
    uv = bm.loops.layers.uv.new("UVMap")
    for j in range(rings):
        for i in range(segs):
            i2 = (i + 1) % segs
            if j == 0:
                quad = [grid[j][i], grid[j + 1][i], grid[j + 1][i2]]
                uvs = [(i + 0.5, j), (i, j + 1), (i + 1, j + 1)]
            elif j == rings - 1:
                quad = [grid[j][i], grid[j + 1][i], grid[j][i2]]
                uvs = [(i, j), (i + 0.5, j + 1), (i + 1, j)]
            else:
                quad = [grid[j][i], grid[j + 1][i], grid[j + 1][i2], grid[j][i2]]
                uvs = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            try:
                f = bm.faces.new(quad)
            except ValueError:
                continue
            for loop, (x, y) in zip(f.loops, uvs):
                loop[uv].uv = (x / segs, y / rings)
    # collapse the duplicated pole vertices
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True
    return o


def build_cowrie():
    new_scene()
    make_cowrie()
    export("cowrie")
    build_throw_button()


def build_throw_button():
    """Renders the round throw button: four cowries on red felt inside a polished brass ring,
    seen from above. Saved as art/ui/throw_button.png (transparent corners)."""
    new_scene()
    sc = bpy.context.scene
    felt = mat("Felt", "#5e1310", 0.95)
    brass = mat("Brass", "#c9973f", 0.28, 1.0)
    dark = mat("Wood", "#3b2214", 0.5)
    cyl("Base", 1.0, 0.16, (0, 0, -0.08), dark, verts=96)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.9, minor_radius=0.1, major_segments=96, minor_segments=16)
    rim = bpy.context.active_object
    finish(rim, brass, True)
    cyl("Felt", 0.84, 0.04, (0, 0, -0.01), felt, verts=96)
    shell = make_cowrie()
    shell.data.materials.clear()
    shell.data.materials.append(bpy.data.materials["Shell"])
    poses = [((-0.3, 0.22), 20, False), ((0.3, 0.25), -30, True), ((-0.26, -0.3), -65, True), ((0.32, -0.24), 55, False)]
    for k, ((x, y), rot, up) in enumerate(poses):
        o = shell if k == 0 else shell.copy()
        if k:
            sc.collection.objects.link(o)
        o.scale = (1.2, 1.2, 1.2)
        o.rotation_euler = (0 if up else math.pi, 0, math.radians(rot))
        o.location = (x, y, 0.01 + 1.2 * (COWRIE_DOME if up else COWRIE_TOP))
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.12
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = (0, 0, 5)
    sc.collection.objects.link(cam)
    sc.camera = cam
    key = bpy.data.lights.new("Key", "AREA")
    key.energy = 450
    key.size = 3
    lo = bpy.data.objects.new("Key", key)
    lo.location = (-2.5, 2.5, 4)
    lo.rotation_euler = Vector((2.5, -2.5, -4)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(lo)
    fill = bpy.data.lights.new("Fill", "AREA")
    fill.energy = 120
    fill.size = 4
    fo = bpy.data.objects.new("Fill", fill)
    fo.location = (2.5, -1.5, 3)
    fo.rotation_euler = Vector((-2.5, 1.5, -3)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(fo)
    world = bpy.data.worlds.new("W")
    sc.world = world
    try:
        world.use_nodes = True
    except Exception:
        pass
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.5, 0.45, 0.4, 1)
    bg.inputs["Strength"].default_value = 0.6
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    sc.cycles.device = "CPU"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 320
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    out = os.path.join(PROJECT, "art", "ui", "throw_button.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, "throw_button.blend"))
    print("RENDERED", out)

    # Item previews for the shop: one shell (face up) and a corner of the board cloth.
    sc.render.resolution_x = sc.render.resolution_y = 192
    for o in sc.objects:
        if o.type == "MESH":
            o.hide_render = o is not shell
    shell.location = (0, 0, 0)
    shell.rotation_euler = (math.radians(-25), 0, math.radians(35))
    cam_data.ortho_scale = 0.7
    sc.render.filepath = os.path.join(PROJECT, "art", "ui", "cowrie_icon.png")
    bpy.ops.render.render(write_still=True)
    shell.hide_render = True
    cloth_img = bpy.data.images.load(os.path.join(PROJECT, "art", "textures", "board_cloth.png"))
    cm = bpy.data.materials.new("ClothIcon")
    cm.use_nodes = True
    cb = next(n for n in cm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    cb.inputs["Roughness"].default_value = 0.9
    ct = cm.node_tree.nodes.new("ShaderNodeTexImage")
    ct.image = cloth_img
    cm.node_tree.links.new(ct.outputs["Color"], cb.inputs["Base Color"])
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=24, y_subdivisions=24, size=1.0)
    cl = bpy.context.active_object
    for v in cl.data.vertices:  # a soft fold across one corner
        v.co.z = 0.05 * math.sin(v.co.x * 6 + v.co.y * 3) * max(0.0, v.co.x + v.co.y)
    uv = cl.data.uv_layers.active.data
    for loop in cl.data.loops:  # show the top-left corner of the printed board (border + X)
        x, y = uv[loop.index].uv
        uv[loop.index].uv = (x * 0.45, 0.55 + y * 0.45)
    cl.data.materials.append(cm)
    cl.rotation_euler = (math.radians(-35), 0, math.radians(20))
    cam_data.ortho_scale = 1.5
    sc.render.filepath = os.path.join(PROJECT, "art", "ui", "cloth_icon.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED item icons")


# Board layout (must match BoardPath in Godot): 7x7 squares of 1 unit, centred.
BOARD_CLOTH = 8.6   # cloth size; the grid itself is 7 x 7
CLOTH_IN = (121, 1132, 125, 1130)  # left, right, top, bottom of the plain inside in board_cloth.png (pixels)
SAFE = [(3, 6), (6, 3), (3, 0), (0, 3), (1, 1), (5, 1), (1, 5), (5, 5), (3, 3)]


def paint_board_texture(n=1536):
    """The embroidered cloth picture (art/source/chatgpt/board_cloth.png) with the grid and X
    squares drawn on it, so they line up with BoardPath. sRGB array, row 0 = bottom."""
    import numpy as np
    src = bpy.data.images.load(os.path.join(PROJECT, "art", "source", "chatgpt", "board_cloth.png"))
    w, h = src.size
    pic = np.array(src.pixels[:]).reshape(h, w, 4)[..., :3]
    c = (np.arange(n) + 0.5) / n * BOARD_CLOTH - BOARD_CLOTH / 2
    # Stretch the picture so its plain inside is exactly the 7 x 7 grid plus a thin margin.
    half = BOARD_CLOTH / 2
    knots = [-half, -3.56, 3.56, half]
    u = np.interp(c, knots, [0, CLOTH_IN[0], CLOTH_IN[1], w - 1])
    v = np.interp(c, knots, [0, h - 1 - CLOTH_IN[3], h - 1 - CLOTH_IN[2], h - 1])
    u0, v0 = np.minimum(u.astype(int), w - 2), np.minimum(v.astype(int), h - 2)
    fu, fv = (u - u0)[None, :, None], (v - v0)[:, None, None]
    top, low = pic[v0 + 1], pic[v0]
    img = (low[:, u0] * (1 - fu) + low[:, u0 + 1] * fu) * (1 - fv) + (top[:, u0] * (1 - fu) + top[:, u0 + 1] * fu) * fv

    x, y = np.meshgrid(c, c)  # x: columns, y: rows (bottom-up)
    d = np.full((n, n), 9.0)  # distance to the nearest line
    inside = (np.abs(x) <= 3.52) & (np.abs(y) <= 3.52)
    for k in range(8):
        d = np.minimum(d, np.where(inside, np.minimum(np.abs(x - k + 3.5), np.abs(y - k + 3.5)), 9.0))
    for col, row in SAFE:
        dx, dy = x - (col - 3), y - (3 - row)  # board row 0 is the far side (+y in Blender)
        cell = (np.abs(dx) < 0.5) & (np.abs(dy) < 0.5)
        d = np.minimum(d, np.where(cell, np.minimum(np.abs(dx - dy), np.abs(dx + dy)) / math.sqrt(2), 9.0))
    ink = np.clip((0.022 - d) * n / BOARD_CLOTH + 0.5, 0, 1)[..., None] * 0.92
    return np.clip(img * (1 - ink) + np.array([0.33, 0.07, 0.07]) * ink, 0, 1)


def build_pawn():
    """Classic turned pawn, white; Godot colours it per player. Base radius 0.2, standing on z = 0."""
    new_scene()
    outline = [(0.0, 0.0), (0.2, 0.0), (0.2, 0.05), (0.17, 0.085), (0.13, 0.11), (0.085, 0.2), (0.066, 0.29),
               (0.11, 0.315), (0.11, 0.335), (0.07, 0.352)]
    for i in range(9):                                      # round head
        a = math.radians(-50 + 140 * i / 8)
        outline.append((max(0.0, 0.125 * math.cos(a)), 0.45 + 0.125 * math.sin(a)))
    segs = 24
    verts = [(r * math.cos(math.tau * k / segs), r * math.sin(math.tau * k / segs), z) for r, z in outline for k in range(segs)]
    faces = [(i * segs + k, i * segs + (k + 1) % segs, (i + 1) * segs + (k + 1) % segs, (i + 1) * segs + k)
             for i in range(len(outline) - 1) for k in range(segs)]
    me = bpy.data.meshes.new("Pawn")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("Pawn", me)
    bpy.context.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    finish(o, mat("Pawn", "#ffffff", 0.25), True)
    export("pawn")


def build_board():
    """A printed cloth mat that lies flat on the table, with a softly rippled hem."""
    import numpy as np
    new_scene()
    n = 1536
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


# The old stylised build_character() people are replaced by build_people.py (MakeHuman).
BUILDS = {"chair": build_chair, "table": build_table, "pad": build_pad, "room": build_room,
          "cowrie": build_cowrie, "board": build_board, "pawn": build_pawn}
ONLY = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []  # e.g. "-- <project> cowrie"
for key, fn in BUILDS.items():
    if not ONLY or key in ONLY:
        fn()
print("ALL DONE")
