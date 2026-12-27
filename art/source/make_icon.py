"""App icon: an ivory cowrie (mouth up) on a terracotta tile.
Run: blender --background --factory-startup --python art/source/make_icon.py -- <project dir>
Writes res://icon.png (512x512) and res://icon_foreground.png (adaptive icon layer, transparent)."""
import os
import sys

import bpy
import numpy as np

PROJECT = sys.argv[sys.argv.index("--") + 1]
N = 512


def save(rgba, name):
    img = bpy.data.images.new(name, N, N, alpha=True)
    img.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())  # image rows are bottom-up
    img.filepath_raw = os.path.join(PROJECT, name + ".png")
    img.file_format = "PNG"
    img.save()


def cowrie_layer(scale):
    """RGBA of the shell alone, centred, `scale` = fraction of the icon it spans."""
    c = (np.arange(N) + 0.5) / N * 2 - 1
    x, y = np.meshgrid(c, c)
    u, v = x / scale, y / scale  # shell drawn upright: long axis vertical
    rgba = np.zeros((N, N, 4))
    e = (u / 0.62) ** 2 + (v / 0.9) ** 2
    body = e < 1.0
    shade = np.clip(1.0 - 0.35 * e, 0, 1)
    rgba[body, :3] = (np.array([0.97, 0.93, 0.83])[None, :] * shade[body][:, None])
    rgba[body, 3] = 1.0
    rim = (e > 0.86) & (e < 1.0)
    rgba[rim, :3] = [0.80, 0.66, 0.42]
    mouth = (np.abs(u) < 0.03 + 0.03 * (1 - (v / 0.72) ** 2)) & (np.abs(v) < 0.72)
    rgba[mouth, :3] = [0.22, 0.14, 0.09]
    for t in np.linspace(-0.6, 0.6, 9):
        tooth = (np.abs(v - t) < 0.016) & (np.abs(u) > 0.04) & (np.abs(u) < 0.12) & body
        rgba[tooth, :3] = [0.55, 0.42, 0.28]
    return rgba


def main():
    c = (np.arange(N) + 0.5) / N * 2 - 1
    x, y = np.meshgrid(c, c)
    bg = np.zeros((N, N, 4))
    radial = np.clip(1.0 - 0.35 * np.sqrt(x ** 2 + y ** 2), 0, 1)
    bg[..., :3] = np.array([0.72, 0.30, 0.18])[None, None, :] * radial[..., None]
    bg[..., 3] = 1.0
    ring = np.abs(np.maximum(np.abs(x), np.abs(y)) - 0.86) < 0.025
    bg[ring, :3] = [0.93, 0.75, 0.35]
    shell = cowrie_layer(0.78)
    a = shell[..., 3:4]
    icon = bg * (1 - a) + shell * a
    icon[..., 3] = 1.0
    save(icon, "icon")
    save(cowrie_layer(0.55), "icon_foreground")  # adaptive icons crop the outer third


main()
print("ICON DONE")
