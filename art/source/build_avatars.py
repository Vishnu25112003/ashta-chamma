"""Head-and-shoulders portraits of the 4 table characters, for avatars in the menus and HUD.

Run (once per person):
  blender --background art/source/person_N.blend --python art/source/build_avatars.py -- <project> N
Writes art/ui/avatar_N.png (256 px, transparent background; Godot crops it to a circle).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

PROJECT = sys.argv[sys.argv.index("--") + 1]
N = sys.argv[sys.argv.index("--") + 2]
sc = bpy.context.scene

for o in list(sc.objects):  # keep only the person: drop any cameras / lights saved in the file
    if o.type in ("CAMERA", "LIGHT"):
        bpy.data.objects.remove(o)

arm = next(o for o in sc.objects if o.type == "ARMATURE")
# The table pose leans over the board; lift the chin so the portrait looks at the viewer.
TILT = float(os.environ.get("AV_TILT", "-0.32"))
for bn, k in (("neck_01", 0.5), ("head", 0.5), ("spine_03", 0.3)):
    b = arm.pose.bones[bn]
    b.rotation_mode = "XYZ"
    b.rotation_euler.x += TILT * k
bpy.context.view_layer.update()
SHIRTS = ["#2a8c8c", "#9c2f4a", "#c78a1e", "#5b4bb5"]  # per person, so avatars differ from seat colours
for m in bpy.data.materials:
    if m.name.startswith("Cloth") and m.use_nodes:
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        src = b.inputs["Base Color"].links[0].from_socket if b and b.inputs["Base Color"].is_linked else None
        if src:
            mix = m.node_tree.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            h = SHIRTS[int(N)].lstrip("#")
            mix.inputs["B"].default_value = (*[(int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)], 1)
            m.node_tree.links.new(src, mix.inputs["A"])
            m.node_tree.links.new(mix.outputs["Result"], b.inputs["Base Color"])
pb = arm.pose.bones["head"]
head = arm.matrix_world @ pb.head
tail = arm.matrix_world @ pb.tail
centre = (head + tail) / 2 + Vector((0, 0, -0.05 * (tail - head).length))
size = (tail - head).length

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 85
cam = bpy.data.objects.new("Cam", cam_data)
# Characters face Blender +Y; look back at the face, slightly from above.
fwd = Vector((0, 1, 0))
cam.location = centre + fwd * size * 11 + Vector((0, 0, size * 0.6))
look = centre + Vector((0, 0, -size * 0.3))
cam.rotation_euler = (look - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(cam)
sc.camera = cam
cam_data.sensor_width = 36
dist = (look - cam.location).length
cam_data.lens = 36 * dist / (size * 2.3)  # frame about 2.3 head-lengths: head and shoulders


def light(name, offset, energy, sz):
    L = bpy.data.lights.new(name, "AREA")
    L.energy = energy * size * size * 20
    L.size = sz * size * 6
    o = bpy.data.objects.new(name, L)
    o.location = centre + offset * size * 8
    o.rotation_euler = (centre - o.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)


light("Key", Vector((-0.8, 1.0, 0.7)), 60, 1.0)
light("Fill", Vector((0.9, 0.9, 0.1)), 20, 1.5)
light("Rim", Vector((0.2, -1.0, 0.8)), 40, 1.0)

world = bpy.data.worlds.new("W")
sc.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.5, 0.45, 0.4, 1)
bg.inputs["Strength"].default_value = 0.5

sc.render.engine = "CYCLES"
sc.cycles.samples = 64
sc.cycles.device = "CPU"
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 256
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.render.filepath = os.path.join(PROJECT, "art", "ui", "avatar_%s.png" % N)
bpy.ops.render.render(write_still=True)
print("AVATAR", N)
