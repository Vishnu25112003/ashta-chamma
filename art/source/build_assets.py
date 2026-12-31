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


def build_tray():
    """Wooden tray for the six pawns that wait outside; lies on the border of the board.
    Bottom at z = 0, felt at z = 0.035 (TRAY_FLOOR in main.gd)."""
    new_scene()
    wood = mat("TrayWood", "#6b3d1e", 0.45)
    felt = mat("Felt", "#6b1f24", 0.95)
    socket = mat("Socket", "#30100f", 0.95)
    trim = mat("TrayTrim", "#d9aa45", 0.4, 0.5)
    x, y, w = 1.66, 0.34, 0.07  # half length, half width, thickness of the frame
    parts = [box("Felt", (2 * x - w, 2 * y - w, 0.035), (0, 0, 0.0175), felt, 0.0)]
    for s in (-1, 1):
        parts.append(box("Long", (2 * x, w, 0.085), (0, s * (y - w / 2), 0.0425), wood, 0.022))
        parts.append(box("Short", (w, 2 * y, 0.085), (s * (x - w / 2), 0, 0.0425), wood, 0.022))
        parts.append(box("TrimL", (2 * x - 2 * w, 0.014, 0.05), (0, s * (y - w - 0.006), 0.025), trim, 0.0))
        parts.append(box("TrimS", (0.014, 2 * y - 2 * w, 0.05), (s * (x - w - 0.006), 0, 0.025), trim, 0.0))
    for i in range(6):
        parts.append(cyl("Socket", 0.215, 0.004, ((i - 2.5) * 0.52, 0, 0.036), socket, 24))
    join(parts, "Tray")
    export("tray")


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


COWRIE_HALF = (0.15, 0.21)   # half width, half length
COWRIE_DOME = 0.085         # dome depth below the origin (face up rests on the dome)
COWRIE_TOP = 0.075          # height of the side with the mouth


def _shell_width(c):
    """Half width at c = -1..1 along the shell: an egg, fuller at one end."""
    import numpy as np
    return COWRIE_HALF[0] * (1 + 0.1 * c) * np.maximum(0, 1 - c * c) ** 0.425


def _mouth(x, c):
    """The curled, toothed mouth, for the mesh and the paint alike: how far a point is inside the
    opening (0-1), how deep in a groove between teeth (0-1), and its distance from the lip."""
    import numpy as np
    x = x - 0.010 * np.sin(c * 2.2)
    d = np.abs(x)
    ends = np.clip((0.94 - np.abs(c)) / 0.2, 0, 1) ** 0.5
    half = (0.017 + 0.011 * (0.5 + 0.5 * c)) * ends
    tooth = 0.5 + 0.5 * np.cos(2 * math.pi * c * 7 + np.where(x > 0, 0.9, 0))
    edge = half * (1 - 0.5 * tooth)
    inside = np.clip((edge - d) / 0.005 + 0.5, 0, 1) * (ends > 0)
    groove = (1 - tooth) ** 1.5 * np.exp(-(np.maximum(0, d - half) / 0.034) ** 2) * (1 - inside) * ends
    return inside, groove, d - half


def paint_cowrie_texture(w=1024, h=512, skin=None):
    """Texture in (angle around the long axis, position along it) space. Mouth side: warm ivory
    porcelain with brown grooves between the teeth. Back: honey with a soft gold ring, so face up
    and face down read apart at a glance. skin = a pattern for the back and flanks."""
    import numpy as np
    noise_rng = np.random.default_rng(11)
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    phi, vv = np.meshgrid(u * 2 * math.pi, v)
    c = -np.cos(math.pi * vv)                            # -1..1 along the shell (matches the mesh rings)
    a, b = np.cos(phi), np.sin(phi)                      # b > 0: the side with the mouth
    blur = noise_rng.normal(0, 1, (h, w))
    for _ in range(14):  # cheap blur -> soft mottling
        blur = (blur + np.roll(blur, 1, 0) + np.roll(blur, -1, 0) + np.roll(blur, 1, 1) + np.roll(blur, -1, 1)) / 5
    blur = (blur / (blur.std() + 1e-6))[..., None]
    crown = np.clip(-b, 0, 1)[..., None]
    if skin is not None:
        back = skin[np.minimum((vv * 0.62 * skin.shape[0]).astype(int), skin.shape[0] - 1),
                    np.minimum((u * skin.shape[1]).astype(int), skin.shape[1] - 1)[None, :]]
    else:
        ring = (np.exp(-((-b - 0.5) / 0.09) ** 2) * (np.abs(c) < 0.85))[..., None]
        back = np.array([0.84, 0.66, 0.42]) + np.array([0.09, 0.14, 0.2]) * crown ** 2 + 0.022 * blur
        back = back * (1 - 0.5 * ring) + np.array([0.8, 0.45, 0.13]) * 0.5 * ring
    inside, groove, lip = (q[..., None] for q in _mouth(a * _shell_width(c), c))
    edge = np.clip(np.abs(a), 0, 1)[..., None]
    front = np.array([0.97, 0.91, 0.80]) - np.array([0.10, 0.17, 0.27]) * edge ** 3 + 0.010 * blur
    front = front * (1 - np.array([0.10, 0.17, 0.25]) * np.exp(-(np.maximum(0, lip) / 0.028) ** 2))  # stained lips
    front = front * (1 - np.array([0.42, 0.56, 0.68]) * np.clip(groove, 0, 1))
    front = front * (1 - inside) + np.array([0.11, 0.045, 0.025]) * inside
    t = np.clip((b - (0.32 if skin is not None else 0.0)) / 0.3 + 0.5, 0, 1)[..., None]
    return np.clip(back * (1 - t) + front * t, 0, 1)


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

    import numpy as np
    rings = 80
    top = [1 - 2 * k / 60 for k in range(60)]            # columns crowd together round the mouth
    phis = [math.acos(math.copysign(0.35 * abs(q) + 0.65 * abs(q) ** 2.2, q)) for q in top]
    phis += [math.pi + math.pi * k / 20 for k in range(20)]
    segs = len(phis)
    us = [q / (2 * math.pi) for q in phis] + [1.0]
    bm = bmesh.new()
    grid = []
    for j in range(rings + 1):  # along the shell, pole to pole
        c = -math.cos(math.pi * j / rings)
        s = max(0.0, 1 - c * c) ** 0.425
        width = float(_shell_width(np.array(c)))
        row = []
        for phi in phis:
            x, b = math.cos(phi) * width, math.sin(phi)
            if b > 1e-9:
                inside, groove, lip = (float(q) for q in _mouth(np.array(x), np.array(c)))
                roll = math.exp(-((lip - 0.016) / 0.018) ** 2) * min(1.0, s * 1.2)  # the lips curl up beside the opening
                z = COWRIE_TOP * (b * s) ** 0.8 + 0.007 * roll - 0.008 * groove * s
                z -= inside * 0.062 * s
            else:
                z = b * s * COWRIE_DOME
            row.append(bm.verts.new((x, c * COWRIE_HALF[1], z)))
        grid.append(row)
    uv = bm.loops.layers.uv.new("UVMap")
    for j in range(rings):
        for i in range(segs):
            i2 = (i + 1) % segs
            if j == 0:
                quad = [grid[j][i], grid[j + 1][i], grid[j + 1][i2]]
                uvs = [(i, j), (i, j + 1), (i + 1, j + 1)]
            elif j == rings - 1:
                quad = [grid[j][i], grid[j + 1][i], grid[j][i2]]
                uvs = [(i, j), (i, j + 1), (i + 1, j)]
            else:
                quad = [grid[j][i], grid[j + 1][i], grid[j + 1][i2], grid[j][i2]]
                uvs = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            try:
                f = bm.faces.new(quad)
            except ValueError:
                continue
            for loop, (x, y) in zip(f.loops, uvs):
                loop[uv].uv = (us[x], y / rings)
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

    return _draw_grid(img)


def _draw_grid(img, ink_color=(0.33, 0.07, 0.07)):
    """The 7 x 7 grid and the X squares over a square cloth picture."""
    import numpy as np
    n = img.shape[0]
    c = (np.arange(n) + 0.5) / n * BOARD_CLOTH - BOARD_CLOTH / 2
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
    return np.clip(img * (1 - ink) + np.array(ink_color) * ink, 0, 1)


# Turned pawns, white; Godot colours them (see item_looks.gd). Outline points: (radius, height, trim),
# foot radius 0.2. Slots: Body = the player's colour, Trim = the item's own metal or stone, Gem.
FOOT = [(0.0, 0.0, 1), (0.2, 0.0, 1), (0.205, 0.02, 1), (0.2, 0.05, 1), (0.175, 0.07, 1), (0.165, 0.085, 0)]
NECK = [(0.13, 0.11, 0), (0.095, 0.17, 0), (0.075, 0.25, 0), (0.07, 0.3, 0)]


def _ball(r, z, a0=-50, a1=90, n=11, trim=0):
    return [(max(0.0, r * math.cos(math.radians(a0 + (a1 - a0) * i / (n - 1)))), z + r * math.sin(math.radians(a0 + (a1 - a0) * i / (n - 1))), trim)
            for i in range(n)]


def _collar(r, z):
    return [(r * 0.75, z - 0.01, 1), (r, z, 1), (r * 1.03, z + 0.012, 1), (r, z + 0.024, 1), (r * 0.7, z + 0.034, 1), (r * 0.66, z + 0.038, 0)]


PAWNS = {
    "classic": FOOT + NECK + _collar(0.115, 0.315) + _ball(0.125, 0.45),
    "beads": FOOT + NECK + _collar(0.1, 0.32) + _ball(0.13, 0.46),                                # pearl necklace
    "temple": FOOT + [(0.09, 0.115, 0), (0.08, 0.145, 0)] + _ball(0.16, 0.27, -55, 55) + _collar(0.125, 0.42)     # kalash
              + [(0.088, 0.485, 0), (0.095, 0.51, 0), (0.08, 0.545, 0), (0.05, 0.585, 0), (0.0, 0.625, 0)],
    "spire": FOOT + [q for k in range(5) for q in ((0.150 - 0.022 * k, 0.095 + 0.075 * k, 0), (0.165 - 0.022 * k, 0.115 + 0.075 * k, k % 2),  # toy rings
                     (0.165 - 0.022 * k, 0.140 + 0.075 * k, k % 2), (0.140 - 0.022 * k, 0.160 + 0.075 * k, 0))] + _ball(0.062, 0.52),
    "gem": FOOT + NECK + _collar(0.12, 0.31),
    "lamp": FOOT + [(0.08, 0.12, 0), (0.05, 0.19, 0), (0.075, 0.225, 0), (0.05, 0.26, 0), (0.055, 0.31, 0), (0.14, 0.355, 0),   # diya
                    (0.18, 0.4, 0), (0.185, 0.415, 1), (0.165, 0.418, 1), (0.16, 0.41, 0), (0.13, 0.385, 0), (0.0, 0.37, 0)],
    "dome": FOOT + [(0.15, 0.09, 0), (0.15, 0.12, 1), (0.105, 0.125, 0), (0.105, 0.29, 0), (0.155, 0.3, 1), (0.16, 0.315, 1), (0.12, 0.325, 0),
                    (0.135, 0.36, 0), (0.14, 0.4, 0), (0.125, 0.45, 0), (0.085, 0.495, 0), (0.035, 0.53, 0), (0.022, 0.55, 1), (0.034, 0.565, 1),
                    (0.022, 0.58, 1), (0.01, 0.6, 1), (0.0, 0.64, 1)],
    "fluted": FOOT + [(0.14, 0.1, 0), (0.115, 0.14, 0), (0.1, 0.22, 0), (0.092, 0.33, 0)] + _collar(0.13, 0.35) + _ball(0.11, 0.47),
    "gopuram": [(0.0, 0.0, 1), (0.24, 0.0, 1), (0.24, 0.05, 1), (0.2, 0.052, 0)]                                    # temple tower, square
               + [q for k in range(5) for q in ((0.195 - 0.032 * k, 0.055 + 0.088 * k, 0), (0.18 - 0.032 * k, 0.118 + 0.088 * k, 0),
                  (0.2 - 0.032 * k, 0.122 + 0.088 * k, 1), (0.198 - 0.032 * k, 0.138 + 0.088 * k, 1))] + [(0.05, 0.5, 0), (0.05, 0.53, 0), (0.0, 0.56, 1)],
    "lotus": FOOT + [(0.1, 0.11, 0), (0.07, 0.18, 0), (0.065, 0.25, 0), (0.09, 0.28, 0), (0.0, 0.3, 0)],
    "bell": FOOT + [(0.165, 0.09, 0), (0.17, 0.12, 0), (0.15, 0.16, 0), (0.135, 0.24, 0), (0.125, 0.33, 0), (0.1, 0.39, 0), (0.06, 0.42, 0)]
            + _collar(0.075, 0.435) + _ball(0.062, 0.515),
    "crown": FOOT + NECK + _collar(0.12, 0.31) + [(0.1, 0.36, 1), (0.125, 0.41, 1), (0.14, 0.45, 1), (0.105, 0.452, 0)] + _ball(0.1, 0.46, 0, 90),
    "peacock": FOOT + [(0.12, 0.11, 0), (0.09, 0.16, 0), (0.11, 0.21, 0), (0.125, 0.27, 0), (0.1, 0.34, 0), (0.05, 0.4, 0), (0.042, 0.46, 0)]
               + _ball(0.062, 0.51, -40),
    "imperial": FOOT + [(0.14, 0.1, 0), (0.12, 0.15, 1), (0.105, 0.155, 0), (0.09, 0.25, 0), (0.08, 0.3, 0)] + _collar(0.13, 0.31)
                + [(0.115, 0.36, 1), (0.14, 0.4, 1), (0.145, 0.44, 1), (0.115, 0.442, 0)] + _ball(0.112, 0.45, 0, 90),
}


def _gem(r, z, m, n=8):
    """Cut stone: point down, table on top."""
    a = cyl("Pavilion", 0.02, r * 1.15, (0, 0, z - r * 0.575), m, n, r)
    b = cyl("Crown", r, r * 0.5, (0, 0, z + r * 0.25), m, n, r * 0.58)
    for o in (a, b):
        for f in o.data.polygons:
            f.use_smooth = False
    return [a, b]


def _petals(count, r, z, length, tilt, m, width=0.07):
    out = []
    for k in range(count):
        a = math.tau * (k + 0.5 * (tilt > 30)) / count
        o = sphere("Petal", 1.0, (0, 0, 0), m, (0.02, width, length / 2), 12, 8)
        o.rotation_euler = (0, math.radians(tilt), a)
        lean = math.radians(tilt)
        d = r + math.sin(lean) * length / 2
        o.location = (d * math.cos(a), d * math.sin(a), z + math.cos(lean) * length / 2)
        out.append(o)
    return out


def _pawn_parts(shape, body, trim, gem):
    def round_(n, r, z, size, m):
        return [sphere("Bead", size, (r * math.cos(math.tau * k / n), r * math.sin(math.tau * k / n), z), m, segs=10, rings=7) for k in range(n)]
    if shape == "beads":
        return round_(16, 0.118, 0.336, 0.022, trim) + round_(20, 0.19, 0.068, 0.018, trim) + round_(1, 0, 0.592, 0.026, trim)
    if shape == "gem":
        claws = [limb("Claw", (0.08 * math.cos(a), 0.08 * math.sin(a), 0.33), (0.135 * math.cos(a), 0.135 * math.sin(a), 0.5), 0.012, trim, 0.008, 6)
                 for a in (math.tau * k / 4 for k in range(4))]
        return _gem(0.145, 0.5, gem) + claws
    if shape == "lamp":
        flame = sphere("Flame", 0.05, (0, 0, 0.47), gem, (0.8, 0.8, 1.9), 12, 10)
        return [flame] + round_(8, 0.175, 0.418, 0.016, trim)
    if shape == "lotus":
        return _petals(8, 0.05, 0.27, 0.19, 52, trim) + _petals(8, 0.045, 0.28, 0.25, 26, body, 0.068) + _petals(6, 0.02, 0.29, 0.29, 10, body, 0.065) + round_(1, 0, 0.56, 0.03, gem)
    if shape == "bell":
        return round_(12, 0.17, 0.122, 0.016, trim)
    if shape == "gopuram":
        return round_(1, 0, 0.565, 0.034, trim) + [cyl("Tip", 0.018, 0.07, (0, 0, 0.62), trim, 8, 0.002)]
    if shape in ("crown", "imperial"):
        n = 8
        r = 0.128 if shape == "crown" else 0.135
        out = []
        for k in range(n):
            a = math.tau * k / n
            x, y = r * math.cos(a), r * math.sin(a)
            out.append(cyl("Point", 0.032, 0.1, (x, y, 0.485), trim, 8, 0.004))
            out.append(sphere("Pearl", 0.017, (x * 1.04, y * 1.04, 0.54), gem if shape == "crown" else trim, segs=8, rings=6))
        out += round_(n, r + 0.006, 0.42, 0.018, gem)
        if shape == "imperial":
            for k in range(4):                                                   # arches meeting under the orb
                a = math.tau * k / 4
                pts = [(math.cos(q) * 0.135, 0.44 + math.sin(q) * 0.17) for q in (math.pi / 2 * i / 5 for i in range(6))]
                out += [limb("Arch", (p * math.cos(a), p * math.sin(a), z), (q * math.cos(a), q * math.sin(a), w), 0.013, trim, None, 6)
                        for (p, z), (q, w) in zip(pts, pts[1:])]
            out += round_(1, 0, 0.635, 0.032, gem) + [cyl("Tip", 0.014, 0.05, (0, 0, 0.685), trim, 8, 0.002)]
        return out
    if shape == "peacock":
        out = []
        for ring, (n, length) in enumerate(((11, 0.43), (10, 0.33))):                # the open tail
            for k in range(n):
                a = math.radians(-80 + 160 * k / (n - 1))
                o = sphere("Feather", 1.0, (0, 0, 0), trim, (0.046, 0.012, length / 2), 10, 8)
                o.rotation_euler = (0, a, 0)
                o.location = (math.sin(a) * length / 2, 0.07 - 0.022 * ring, 0.27 + math.cos(a) * length / 2)
                out += [o, sphere("Eye", 0.021, (math.sin(a) * length * 0.86, 0.06 - 0.022 * ring, 0.27 + math.cos(a) * length * 0.86), gem, (1, 0.6, 1), 8, 6)]
        out.append(cyl("Beak", 0.016, 0.05, (0, -0.075, 0.505), trim, 8, 0.002, (math.pi / 2, 0, 0)))
        out += [sphere("Crest", 0.011, (dx, 0, 0.576 - abs(dx) * 0.4), gem, segs=8, rings=6) for dx in (-0.03, 0, 0.03)]
        return out
    return []


def build_pawn():
    for shape, outline in PAWNS.items():
        if os.environ.get("SHAPE", shape) != shape:
            continue
        new_scene()
        segs = 4 if shape == "gopuram" else 32
        verts = []
        for r, z, t in outline:
            for k in range(segs):
                a = math.tau * (k + (0.5 if segs == 4 else 0)) / segs
                flute = 0.07 * math.cos(8 * a) if shape == "fluted" and 0.12 < z < 0.34 else 0
                verts.append((r * (1 + flute) * math.cos(a), r * (1 + flute) * math.sin(a), z))
        faces = [(i * segs + k, i * segs + (k + 1) % segs, (i + 1) * segs + (k + 1) % segs, (i + 1) * segs + k)
                 for i in range(len(outline) - 1) for k in range(segs)]
        me = bpy.data.meshes.new("Pawn")
        me.from_pydata(verts, [], faces)
        o = bpy.data.objects.new("Pawn", me)
        bpy.context.collection.objects.link(o)
        for i, f in enumerate(me.polygons):
            row = i // segs
            f.material_index = 1 if outline[row][2] and outline[row + 1][2] else 0
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        body, trim, gem = mat("Body", "#ffffff", 0.25), mat("Trim", "#ffffff", 0.25), mat("Gem", "#ffffff", 0.1)
        finish(o, body, segs > 4)
        o.data.materials.append(trim)
        parts = _pawn_parts(shape, body, trim, gem)
        if parts:
            join([o] + parts, "Pawn")
        export("pawn_" + shape)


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


# Collection surfaces, cut from the ChatGPT sheets. Cloth: outer corner x, y, end x, y, start of the plain field x, y.
CLOTHS = {"cloths_sheet_1.png": {"ajrakh": (10, 125, 383, 508, 122, 243), "kalamkari": (388, 120, 764, 508, 512, 252),
                                 "bandhani": (770, 118, 1533, 508, 915, 254), "warli": (8, 522, 493, 904, 133, 648),
                                 "kanchi": (500, 520, 982, 904, 628, 660), "phulkari": (990, 518, 1533, 904, 1130, 648)},
          "cloths_sheet_2.png": {"ikat": (8, 14, 511, 510, 158, 160), "madhubani": (522, 12, 1020, 510, 657, 154),
                                 "mughal": (1028, 8, 1535, 510, 1174, 160), "royal": (8, 520, 511, 1021, 172, 682),
                                 "night": (522, 522, 1020, 1021, 665, 688), "brocade": (1028, 520, 1535, 1021, 1192, 684)}}
SKINS = ["rosewood", "marble", "hammered", "filigree", "tiger", "pearl", "crackle", "peacock", "lotus", "jade", "lapis", "zebra"]
SHELLS = {"tiger": "tiger", "zebra": "zebra", "pearl": "pearl", "marble": "marble", "jade": "jade", "silver": "hammered",
          "lapis": "lapis", "lotus": "lotus", "peacock": "peacock", "filigree": "filigree", "gold24": "hammered"}


def build_items():
    import numpy as np
    out = os.path.join(PROJECT, "art", "items")
    os.makedirs(out, exist_ok=True)

    def load(name):
        im = bpy.data.images.load(os.path.join(PROJECT, "art", "source", "chatgpt", name))
        w, h = im.size
        return np.flipud(np.array(im.pixels[:]).reshape(h, w, 4))[..., :3]  # row 0 = top

    def save(rgb, name):
        h, w = rgb.shape[:2]
        im = bpy.data.images.new(name, w, h)
        im.pixels.foreach_set(np.dstack([np.flipud(rgb), np.ones((h, w))]).astype(np.float32).ravel())
        im.filepath_raw = os.path.join(out, name + ".webp")
        im.file_format = "WEBP"
        im.save(quality=92)

    n = 1024
    edge = BOARD_CLOTH / 2 - np.abs((np.arange(n) + 0.5) / n * BOARD_CLOTH - BOARD_CLOTH / 2)  # distance from the hem
    rim = BOARD_CLOTH / 2 - 3.56
    for file, boxes in CLOTHS.items():
        px = load(file)
        for name, (x0, y0, x1, y1, fx, fy) in boxes.items():
            def along(b, end, border, skip=0):  # past the end of the picture the pattern runs back again
                p = edge / rim * border
                span = end - b - border - 2 * skip
                q = np.abs((p - border + span) % (2 * span) - span)
                return (b + np.where(p < border, p, border + skip + q)).astype(int)
            u, v = along(x0, x1, fx - x0), along(y0, y1, fy - y0)
            img = px[np.minimum(v, y1 - 1)][:, np.minimum(u, x1 - 1)]
            uf, vf = along(x0, x1, fx - x0, 24), along(y0, y1, fy - y0, 24)  # plain field without the border's shadow
            inside = ((edge >= rim)[:, None] & (edge >= rim)[None, :])[..., None]
            img = np.where(inside, px[vf][:, uf], img)
            dark = px[fy + 20:y1 - 5, fx + 20:x1 - 5].mean() < 0.35
            save(_draw_grid(img, (0.86, 0.66, 0.3) if dark else (0.33, 0.07, 0.07)), "cloth_" + name)
    px = load("skins_sheet.png")
    H, W = px.shape[:2]
    for i, name in enumerate(SKINS):
        cy, cx = divmod(i, 4)
        skin = px[H * cy // 3 + 6:H * (cy + 1) // 3 - 6, W * cx // 4 + 6:W * (cx + 1) // 4 - 6]
        if name not in ("tiger", "lotus", "zebra"):                         # those are only for shells
            tile = skin if name in ("peacock", "lapis") else np.repeat(skin.mean(2, keepdims=True), 3, 2)
            if name not in ("peacock", "lapis"):                             # grey and light: the player's colour shows through
                tile = np.clip(tile / tile.mean() * 0.8, 0.12, 1)
            save(np.vstack([np.hstack([tile, tile[:, ::-1]]), np.hstack([tile[::-1], tile[::-1, ::-1]])]), name)  # mirrored: no seams
        for shell, source in SHELLS.items():
            if source == name:
                save(np.flipud(paint_cowrie_texture(skin=skin)), "cowrie_" + shell)


def build_studio():
    """A small panorama of a warm room with soft lights: what gold, glass and shells reflect."""
    import numpy as np
    y, x = np.mgrid[0:128, 0:256] / np.array([128, 256])[:, None, None]
    rgb = np.array([0.34, 0.24, 0.17]) * (1.15 - y)[..., None] + np.array([0.10, 0.04, 0.02]) * (y > 0.5)[..., None]
    for cx, cy, rx, ry, power in ((0.2, 0.2, 0.11, 0.13, 1.0), (0.62, 0.24, 0.07, 0.17, 0.85), (0.88, 0.3, 0.035, 0.1, 0.6), (0.42, 0.08, 0.1, 0.05, 0.9)):
        d = np.maximum(np.abs(x - cx) / rx, np.abs(y - cy) / ry)
        rgb = rgb + np.array([1.0, 0.93, 0.8]) * (power * np.clip((1.12 - d) / 0.24, 0, 1))[..., None]
    im = bpy.data.images.new("studio", 256, 128)
    im.pixels.foreach_set(np.dstack([np.flipud(np.clip(rgb, 0, 1)), np.ones((128, 256))]).astype(np.float32).ravel())
    im.filepath_raw = os.path.join(PROJECT, "art", "items", "studio.webp")
    im.file_format = "WEBP"
    im.save(quality=95)


def build_photos():
    """The card picture of every collection item: a Cycles photo of the same model and look the match
    uses. The looks come from tests/dump_looks.gd (art/source/looks.json)."""
    import json
    looks = json.load(open(os.path.join(OUT_BLEND, "looks.json")))
    only = os.environ.get("PHOTOS", "")
    items = os.path.join(PROJECT, "art", "items")
    out = os.path.join(PROJECT, "art", "ui", "items")
    os.makedirs(out, exist_ok=True)

    def surface(name, color, tex=None, scale=2.0, metal=0.0, rough=0.35, glass=0.0, uv=False, glow=0.0):
        m = bpy.data.materials.new(name)
        try:
            m.use_nodes = True
        except Exception:
            pass
        nt = m.node_tree
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in color[:3]] + [1]
        b.inputs["Base Color"].default_value = lin
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        b.inputs["Coat Weight"].default_value = 0.0 if metal > 0.5 or rough > 0.8 else 0.5
        if rough > 0.8:                                                          # cloth does not shine
            b.inputs["Specular IOR Level"].default_value = 0.1
        b.inputs["Coat Roughness"].default_value = 0.08
        b.inputs["Transmission Weight"].default_value = glass
        if glow:
            b.inputs["Emission Color"].default_value = lin
            b.inputs["Emission Strength"].default_value = glow
        if tex:
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load(tex, check_existing=True)
            if not uv:
                t.projection = "BOX"
                t.projection_blend = 0.3
                co = nt.nodes.new("ShaderNodeTexCoord")
                mp = nt.nodes.new("ShaderNodeMapping")
                mp.inputs["Scale"].default_value = (scale,) * 3
                nt.links.new(co.outputs["Object"], mp.inputs["Vector"])
                nt.links.new(mp.outputs["Vector"], t.inputs["Vector"])
            mul = nt.nodes.new("ShaderNodeVectorMath")
            mul.operation = "MULTIPLY"
            mul.inputs[1].default_value = lin[:3]
            nt.links.new(t.outputs["Color"], mul.inputs[0])
            nt.links.new(mul.outputs["Vector"], b.inputs["Base Color"])
        return m

    def model(file):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(OUT_GLB, file + ".glb"))
        new = [o for o in bpy.data.objects if o not in before]
        return next(o for o in new if o.type == "MESH")

    def light(loc, energy, size, color=(1, 0.95, 0.88)):
        d = bpy.data.lights.new("L", "AREA")
        d.energy, d.size, d.color = energy, size, color
        o = bpy.data.objects.new("L", d)
        o.location = loc
        o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(o)

    for id_, l in looks.items():
        if only and not any(q in id_ for q in only.split(",")):
            continue
        new_scene()
        sc = bpy.context.scene
        kind = id_.split("_")[0]
        k = {"pawn": 1.0, "cowrie": 0.62, "cloth": 14.0}[kind]                  # the set grows with the object
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.angle = math.radians(24)
        if kind == "pawn":
            o = model("pawn_" + l.get("shape", "classic"))
            tex = lambda key: os.path.join(items, l[key] + ".webp") if key in l else None
            body = surface("B", l["show"], tex("tex"), l.get("scale", 2.0), l.get("metal", 0), l.get("rough", 0.3), 0.9 if "alpha" in l else 0)
            trim = surface("T", l.get("trim", [1, 1, 1]) if "trim" in l or "trim_tex" in l else l["show"], tex("trim_tex"), l.get("scale", 2.0),
                           l.get("trim_metal", 0), 0.2)
            gem = surface("G", l.get("gem", l["show"]), None, 1, 0, 0.03, 0.0 if l.get("glow") else 0.55, glow=l.get("glow", 0) * 3)
            for i, slot in enumerate(o.material_slots):
                slot.material = {"T": trim, "G": gem}.get(slot.material.name[0], body)
            o.rotation_mode = "XYZ"
            o.rotation_euler = (0, 0, math.radians(18))
            eye, look = Vector((0, -1.95, 0.72)), Vector((0, 0, 0.325))
        elif kind == "cowrie":
            tex = os.path.join(items, id_ + ".webp") if l.get("skin") else os.path.join(PROJECT, "art", "textures", "cowrie_shell.png")
            m = surface("S", l.get("tint", [1, 1, 1]), tex, 1, l.get("metal", 0), l.get("rough", 0.18), uv=True)
            for turn, at, spin in ((math.pi, (-0.13, 0.13, 0.0), 35), (0, (0.07, -0.05, 0.05), -24)):
                o = model("cowrie")
                o.material_slots[0].material = m
                o.rotation_mode = "XYZ"
                o.rotation_euler = (turn + (0.0 if turn else 0.25), 0, math.radians(spin))
                o.location = at
            eye, look = Vector((0, -0.85, 1.25)), Vector((-0.02, 0.02, 0))
        else:
            o = model("board")
            own = os.path.join(items, id_ + ".webp")
            tex = own if os.path.exists(own) else os.path.join(PROJECT, "art", "textures", "board_cloth.png")
            o.material_slots[0].material = surface("C", l.get("tint", [1, 1, 1]), tex, 1, 0, 0.85, uv=True)
            for v in o.data.vertices:                                            # lies like cloth, not like a tile
                v.co.z += 0.16 * math.sin(v.co.x * 1.1 + 0.6) * math.sin(v.co.y * 0.9) * (max(abs(v.co.x), abs(v.co.y)) / 4.3) ** 3
            o.rotation_mode = "XYZ"
            o.rotation_euler = (0, 0, math.radians(20))
            eye, look = Vector((0, -17, 23.5)), Vector((0, 0.1, 0))
        cam.location = eye
        cam.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
        e = k * k * (0.62 if kind == "cloth" else 1.0)
        light((-1.6 * k, -1.5 * k, 2.2 * k), 62 * e, 1.1 * k)
        light((1.9 * k, -0.6 * k, 1.1 * k), 22 * e, 0.9 * k, (1, 0.85, 0.7))
        light((0.3 * k, 1.8 * k, 1.8 * k), 46 * e, 0.8 * k)
        light((0.2 * k, -2.6 * k, 0.7 * k), 16 * e, 1.4 * k)
        world = bpy.data.worlds.new("W")
        sc.world = world
        try:
            world.use_nodes = True
        except Exception:
            pass
        bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
        env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
        env.image = bpy.data.images.load(os.path.join(items, "studio.webp"), check_existing=True)
        world.node_tree.links.new(env.outputs["Color"], bg.inputs["Color"])
        bg.inputs["Strength"].default_value = 0.8
        sc.render.engine = "CYCLES"
        sc.cycles.device = "CPU"
        sc.cycles.samples = 40
        sc.cycles.use_denoising = True
        sc.view_settings.view_transform = "Standard"
        sc.render.film_transparent = True
        sc.render.resolution_x = sc.render.resolution_y = 320
        sc.render.image_settings.file_format = "WEBP"
        sc.render.image_settings.color_mode = "RGBA"
        sc.render.image_settings.quality = 92
        sc.render.filepath = os.path.join(out, id_ + ".webp")
        bpy.ops.render.render(write_still=True)


# The old stylised build_character() people are replaced by build_people.py (MakeHuman).
BUILDS = {"chair": build_chair, "table": build_table, "pad": build_pad, "tray": build_tray, "room": build_room,
          "cowrie": build_cowrie, "board": build_board, "pawn": build_pawn, "items": build_items, "studio": build_studio,
          "photos": build_photos}
ONLY = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []  # e.g. "-- <project> cowrie"
for key, fn in BUILDS.items():
    if not ONLY or key in ONLY:
        fn()
print("ALL DONE")
