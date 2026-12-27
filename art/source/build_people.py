"""Builds the four realistic seated players with MPFB (MakeHuman for Blender, CC0 assets).

Needs the MPFB extension and the "makehuman_system_assets" pack installed in Blender.
Run (no --factory-startup, so the extension loads):
  blender --background --python art/source/build_people.py -- <project dir>

Output: art/models/person_0..3.glb in the same half-size frame as build_assets.py
(z = 0 table top, z = -1 seat, z = -3 floor; Godot scales people x2). 1 unit = 25 cm, so
people are life size relative to the chair and table. The seated pose is baked in as the
rest pose, so Godot only adds small bone rotations on top (leaning, throwing, cheering).
Materials: "Skin", "Cloth" (the top; white texture, tinted per player in Godot), "Pants",
"Shoes", "Hair", "Brows", "Lashes", "Eyes".
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from bl_ext.blender_org.mpfb.services import HumanService

PROJECT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
OUT_GLB = os.path.join(PROJECT, "art", "models")
OUT_BLEND = os.path.join(PROJECT, "art", "source")

UNITS_PER_M = 4.0          # 1 unit = 25 cm
HIP = Vector((0.0, -0.4, -0.64))   # midpoint of the hip joints when seated
FLOOR = -3.0
TABLE_TOP = 0.0
TEX = 1024

PEOPLE = [
    dict(name="person_0", gender=1.0, age=0.45, weight=0.55, muscle=0.6, height=0.55,
         race={"asian": 0.45, "african": 0.35, "caucasian": 0.2},
         skin="young_asian_male.mhmat", tone=(0.78, 0.62, 0.5), hair="short02.mhclo",
         brows="eyebrow001.mhclo", proxy="male_generic.proxy",
         top="male_casualsuit06.mhclo", shoes="shoes01.mhclo"),
    dict(name="person_1", gender=0.0, age=0.4, weight=0.45, muscle=0.45, height=0.45,
         race={"asian": 0.5, "african": 0.3, "caucasian": 0.2},
         skin="young_asian_female.mhmat", tone=(0.82, 0.66, 0.54), hair="braid01.mhclo",
         brows="eyebrow009.mhclo", proxy="female_generic.proxy",
         top="female_elegantsuit01.mhclo", shoes="shoes05.mhclo"),
    dict(name="person_2", gender=1.0, age=0.68, weight=0.65, muscle=0.5, height=0.5,
         race={"asian": 0.4, "african": 0.4, "caucasian": 0.2},
         skin="middleage_asian_male.mhmat", tone=(0.7, 0.55, 0.45), hair="short04.mhclo",
         brows="eyebrow004.mhclo", proxy="male_generic.proxy",
         top="male_casualsuit03.mhclo", shoes="shoes03.mhclo"),
    dict(name="person_3", gender=0.0, age=0.5, weight=0.5, muscle=0.4, height=0.5,
         race={"asian": 0.45, "african": 0.35, "caucasian": 0.2},
         skin="young_asian_female.mhmat", tone=(0.74, 0.58, 0.47), hair="ponytail01.mhclo",
         brows="eyebrow011.mhclo", proxy="female_generic.proxy",
         top="female_casualsuit01.mhclo", shoes="shoes06.mhclo"),
]


# ------------------------------------------------------------------ helpers

def update():
    bpy.context.view_layer.update()


def base_image(material):
    """Image of the texture node that feeds Base Color (or any image node as a fallback)."""
    if not material or not material.use_nodes:
        return None
    nodes = material.node_tree.nodes
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    found = []
    if bsdf:
        stack = [bsdf.inputs["Base Color"]]
        seen = set()
        while stack:
            sock = stack.pop()
            for link in sock.links:
                n = link.from_node
                if n.name in seen:
                    continue
                seen.add(n.name)
                if n.type == "TEX_IMAGE" and n.image:
                    found.append(n)
                stack.extend(i for i in n.inputs if i.is_linked)
    if not found:
        found = [n for n in nodes if n.type == "TEX_IMAGE" and n.image and "normal" not in n.image.name.lower()]
    # The colour map, not the ambient-occlusion map that is multiplied into it.
    found.sort(key=lambda n: ("_ao" in n.image.name.lower() or "occlusion" in n.image.name.lower(),
                              "diffuse" not in n.image.name.lower()))
    return found[0] if found else None


def pixels(img):
    return np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], img.channels)


def set_pixels(img, arr):
    img.pixels.foreach_set(arr.astype(np.float32).ravel())
    img.pack()


def shrink_images(material, size=TEX):
    for n in material.node_tree.nodes if material and material.use_nodes else []:
        if n.type == "TEX_IMAGE" and n.image and max(n.image.size) > size:
            n.image.scale(size, size)
            n.image.pack()


def own_image(node, suffix):
    """Gives a texture node its own copy of the image, so edits don't leak to other people."""
    img = node.image.copy()
    img.name = node.image.name + suffix
    node.image = img
    return img


def uv_islands(me):
    """Face index -> island id, joining faces that share an edge with matching UVs."""
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    parent = list(range(len(bm.faces)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for e in bm.edges:
        if len(e.link_loops) != 2:
            continue
        l1, l2 = e.link_loops
        # l1 runs v0->v1; l2 (the other face) runs the other way.
        a1, b1 = l1[uv].uv, l1.link_loop_next[uv].uv
        a2, b2 = l2.link_loop_next[uv].uv, l2[uv].uv
        if (a1 - a2).length < 1e-4 and (b1 - b2).length < 1e-4:
            parent[find(l1.face.index)] = find(l2.face.index)
    out = [find(f.index) for f in bm.faces]
    bm.free()
    return out


def rotate_world(arm, name, axis, angle):
    pb = arm.pose.bones[name]
    update()
    m = pb.matrix.copy()
    head = m.translation.copy()
    r = Matrix.Rotation(angle, 4, Vector(axis))
    pb.matrix = Matrix.Translation(head) @ r @ Matrix.Translation(-head) @ m
    update()


def aim(arm, name, target):
    """Turns a bone about its head so it points at `target` (armature space)."""
    pb = arm.pose.bones[name]
    update()
    m = pb.matrix.copy()
    head = m.translation.copy()
    cur = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
    want = (Vector(target) - head).normalized()
    r = cur.rotation_difference(want).to_matrix().to_4x4()
    pb.matrix = Matrix.Translation(head) @ r @ Matrix.Translation(-head) @ m
    update()


def twist(arm, name, angle):
    pb = arm.pose.bones[name]
    update()
    rotate_world(arm, name, (pb.matrix.to_3x3() @ Vector((0, 1, 0))).normalized(), angle)


def head_of(arm, name):
    update()
    return arm.pose.bones[name].matrix.translation.copy()


def tail_of(arm, name):
    update()
    pb = arm.pose.bones[name]
    return pb.matrix.translation + pb.matrix.to_3x3() @ Vector((0, pb.length, 0))


def elbow_point(s, w, a, b, pole):
    d_vec = w - s
    d = min(d_vec.length, (a + b) * 0.999)
    u = d_vec.normalized()
    along = (a * a - b * b + d * d) / (2 * d)
    h = math.sqrt(max(a * a - along * along, 0.0))
    p = (pole - u * pole.dot(u)).normalized()
    return s + u * along + p * h


# ------------------------------------------------------------------ build

def build(spec):
    bpy.ops.wm.read_homefile(use_empty=True)
    info = HumanService._create_default_human_info_dict()
    info["phenotype"].update({k: spec[k] for k in ("gender", "age", "weight", "muscle", "height")})
    info["phenotype"]["race"] = spec["race"]
    info.update({
        "name": spec["name"], "rig": "game_engine", "proxy": spec["proxy"],
        "eyes": "low-poly.mhclo", "eyebrows": spec["brows"], "eyelashes": "eyelashes01.mhclo",
        "hair": spec["hair"], "clothes": [spec["top"], spec["shoes"]],
        "skin_mhmat": spec["skin"], "skin_material_type": "GAMEENGINE", "eyes_material_type": "MAKESKIN",
    })
    settings = HumanService.get_default_deserialization_settings()
    settings["subdiv_levels"] = 0
    basemesh = HumanService.deserialize_from_dict(info, settings)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bpy.data.objects.remove(basemesh)  # fully hidden behind the proxy body

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in meshes:  # shape keys block applying modifiers
        if o.data.shape_keys:
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
            o.select_set(False)

    # Into the game frame: face +Y, life size in 25 cm units, hips over the chair seat.
    arm.rotation_euler = (0, 0, math.pi)
    arm.scale = (UNITS_PER_M,) * 3
    update()
    hips = (arm.matrix_world @ arm.data.bones["thigh_l"].head_local + arm.matrix_world @ arm.data.bones["thigh_r"].head_local) / 2
    arm.location = HIP - hips
    update()
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Name roles and materials; split the outfit into the tintable top and the rest.
    roles = {}
    for o in meshes:
        n = o.name.lower()
        role = ("Skin" if "generic" in n else "Hair" if spec["hair"][:-6] in n else
                "Brows" if "eyebrow" in n else "Lashes" if "eyelash" in n else
                "Eyes" if "low-poly" in n else "Shoes" if spec["shoes"][:-6] in n else "Outfit")
        roles[o] = role
        o.name = role
    for o, role in roles.items():
        m = o.data.materials[0]
        m.name = role if role != "Outfit" else "Pants"
        node = base_image(m)
        if node is None:
            continue
        img = own_image(node, "." + spec["name"])
        shrink_images(m, 512 if role in ("Shoes", "Brows", "Lashes", "Eyes") else TEX)
        px = pixels(img)
        if role == "Skin":
            px[..., :3] *= np.array(spec["tone"], dtype=np.float32)
            set_pixels(img, px)
        elif role in ("Hair", "Brows"):
            px[..., :3] = px[..., :3] * 0.28 + 0.01  # black Indian hair
            set_pixels(img, px)
        elif role == "Outfit":
            split_top(o, m, node, px)

    # Lighter outfits: decimate clothes and shoes (the camera is far away).
    for o, role in roles.items():
        if role in ("Outfit", "Shoes"):
            dec = o.modifiers.new("Decimate", "DECIMATE")
            dec.ratio = 0.45 if role == "Outfit" else 0.3
            move_first_after_armature(o, dec)

    pose_seated(arm)
    bake_pose(arm, meshes)
    for o, role in roles.items():
        for m in o.data.materials:
            fix_alpha(m, cutout=role in ("Hair", "Brows", "Lashes"))

    for o in bpy.data.objects:
        o.select_set(True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, spec["name"] + ".blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT_GLB, spec["name"] + ".glb"), export_format="GLB",
                              export_yup=True, export_apply=True, export_animations=False, export_skins=True)
    polys = sum(len(o.data.polygons) for o in meshes)
    print("EXPORTED %s (%d faces, %d bones)" % (spec["name"], polys, len(arm.data.bones)))


def fix_alpha(m, cutout):
    """MPFB materials come out alpha-BLENDED and double-sided. Blended surfaces skip the depth
    buffer, so on phones eyeballs and the mouth interior drew over the face (and it is slow).
    Solid parts become opaque with back faces culled; hair, brows and lashes become alpha
    cut-out (glTF MASK, via a Round node, which the exporter reads as a 0.5 cutoff)."""
    if not m or not m.use_nodes:
        return
    tree = m.node_tree
    bsdf = next((n for n in tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return
    alpha_in = bsdf.inputs["Alpha"]
    src = alpha_in.links[0].from_socket if alpha_in.links else None
    for link in list(alpha_in.links):
        tree.links.remove(link)
    alpha_in.default_value = 1.0
    if cutout and src is not None:
        rnd = tree.nodes.new("ShaderNodeMath")
        rnd.operation = "ROUND"
        tree.links.new(src, rnd.inputs[0])
        tree.links.new(rnd.outputs[0], alpha_in)
    m.surface_render_method = "DITHERED"
    m.use_backface_culling = not cutout


def move_first_after_armature(o, mod):
    with bpy.context.temp_override(object=o):
        bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)


def split_top(o, mat, node, px):
    """Faces of UV islands above the waist get a "Cloth" material with a white copy of the texture."""
    me = o.data
    island = uv_islands(me)
    zsum, cnt = {}, {}
    for f in me.polygons:
        i = island[f.index]
        zsum[i] = zsum.get(i, 0.0) + f.center.z
        cnt[i] = cnt.get(i, 0) + 1
    top = {i for i in zsum if zsum[i] / cnt[i] > HIP.z + 0.55}
    cloth = mat.copy()
    cloth.name = "Cloth"
    me.materials.append(cloth)
    idx = len(me.materials) - 1
    uv = me.uv_layers.active.data
    h, w = px.shape[:2]
    lums = []
    for f in me.polygons:
        if island[f.index] in top:
            f.material_index = idx
            for li in f.loop_indices[:1]:
                u, v = uv[li].uv
                lums.append(px[min(h - 1, int(v * h)) % h, min(w - 1, int(u * w)) % w, :3].mean())
    cnode = base_image(cloth)
    img = own_image(cnode, ".cloth")
    lum = px[..., :3] @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    ref = max(float(np.percentile(lums, 85)) if lums else 0.5, 0.05)
    grey = np.clip(0.18 + 0.82 * lum / ref, 0.0, 1.0) * 0.92
    out = px.copy()
    out[..., 0] = out[..., 1] = out[..., 2] = grey
    set_pixels(img, out)


def pose_seated(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    # Lean in a little, head down towards the board.
    rotate_world(arm, "spine_01", (1, 0, 0), math.radians(-6))
    rotate_world(arm, "neck_01", (1, 0, 0), math.radians(-10))
    rotate_world(arm, "head", (1, 0, 0), math.radians(-12))
    for side, sx in (("l", 1), ("r", -1)):
        hip = head_of(arm, "thigh_" + side)
        thigh = arm.pose.bones["thigh_" + side].length
        calf = arm.pose.bones["calf_" + side].length
        ankle_rest = head_of(arm, "foot_" + side)
        foot_vec = tail_of(arm, "foot_" + side) - ankle_rest
        ankle_h = 0.3  # ankle height above the sole, in units (7.5 cm)
        knee = hip + Vector((hip.x * 0.35, thigh * 0.995, -thigh * 0.1))
        aim(arm, "thigh_" + side, knee)
        knee = tail_of(arm, "thigh_" + side)
        dz = max(knee.z - (FLOOR + ankle_h), 0.01)
        dy = math.sqrt(max(calf * calf - dz * dz, 0.0))
        aim(arm, "calf_" + side, knee + Vector((0, dy, -dz)))
        ankle = tail_of(arm, "calf_" + side)
        aim(arm, "foot_" + side, ankle + Vector((0, abs(foot_vec.y) + 0.2, -abs(foot_vec.z))))
    for side in ("l", "r"):
        s = head_of(arm, "upperarm_" + side)
        a = arm.pose.bones["upperarm_" + side].length
        b = arm.pose.bones["lowerarm_" + side].length
        out_x = 1.0 if s.x > 0 else -1.0
        wrist = Vector((s.x * 0.75, 0.85, TABLE_TOP + 0.22))
        elbow = elbow_point(s, wrist, a, b, Vector((out_x * 0.7, -0.4, -1.0)))
        aim(arm, "upperarm_" + side, elbow)
        aim(arm, "lowerarm_" + side, wrist)
        aim(arm, "hand_" + side, wrist + Vector((-out_x * 0.15, 0.75, -0.12)))
        palm_down(arm, side)
    bpy.ops.object.mode_set(mode="OBJECT")


def palm_down(arm, side):
    """Rolls the forearm/hand so the palm faces the table and the thumb points inward."""
    best, best_a = None, 0.0
    for step in range(0, 360, 10):
        a = math.radians(step)
        twist(arm, "lowerarm_" + side, a)
        i = head_of(arm, "index_01_" + side)
        p = head_of(arm, "pinky_01_" + side)
        score = abs(i.z - p.z) + (0.0 if abs(i.x) < abs(p.x) else 10.0)
        if best is None or score < best:
            best, best_a = score, a
        twist(arm, "lowerarm_" + side, -a)
    twist(arm, "lowerarm_" + side, best_a * 0.6)
    twist(arm, "hand_" + side, best_a * 0.4)


def bake_pose(arm, meshes):
    """Applies the pose to the meshes and makes it the new rest pose."""
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        for mod in list(o.modifiers):
            with bpy.context.temp_override(object=o):
                bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in meshes:
        mod = o.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        o.parent = arm


only = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
for spec in PEOPLE:
    if not only or spec["name"] in only:
        build(spec)
print("ALL DONE")
