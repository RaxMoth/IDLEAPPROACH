#!/usr/bin/env python3
"""Draws the app icon and the launch image from the game's own art: the Squire
in front of an enemy base, on a burst of light.

Pure Python 3 (uses generate_art.py and doodle.py next to this file):

    python3 Assets/Art/Source/app_icon.py

Output, under Assets/AppIcon/:
    ios_icon_1024.png   App Store and home screen. No transparency and no
                        rounded corners: iOS cuts them itself and Apple
                        rejects icons with an alpha channel.
    icon_256.png        the same picture for the window and the other exports
    splash.png          launch image: the Squire alone on a transparent square
"""

import math
import multiprocessing
import struct
import sys
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from doodle import Canvas, muted, rgb, smoothstep  # noqa: E402
from generate_art import HEROES, SUPERSAMPLE, base_enemy  # noqa: E402

OUTPUT_DIR = Path(__file__).resolve().parents[2] / "AppIcon"
ICON_SIZE = 1024
WINDOW_ICON_SIZE = 256
SPLASH_SIZE = 1080
# Drawn at this size, then scaled up: pure Python is slow and the painted look stays soft.
FIGURE_SIZE = 512

LIGHT = rgb("#ffd88a")
GLOW = rgb("#ec9c3e")
EDGE = rgb("#a8452c")


def render_squire():
    canvas = Canvas(FIGURE_SIZE, FIGURE_SIZE, seed="squire", outline_px=9.0, wobble_px=1.0, palette=muted, paint=True, supersample=SUPERSAMPLE)
    HEROES["squire"](canvas)
    canvas.finish(grain=0.03)
    return FIGURE_SIZE, FIGURE_SIZE, canvas.output_pixels()


def render_base():
    width, height = 320, 512
    canvas = Canvas(width, height, design_width=160.0, seed="enemy_base", outline_px=6.0, wobble_px=0.8, palette=muted, paint=True, supersample=SUPERSAMPLE)
    base_enemy(canvas)
    canvas.finish(grain=0.03)
    return width, height, canvas.output_pixels()


def render(name):
    return {"squire": render_squire, "base": render_base}[name]()


def sample(image, x, y):
    """Bilinear, premultiplied RGBA at a pixel position; transparent outside."""
    width, height, pixels = image
    x -= 0.5
    y -= 0.5
    left, top = math.floor(x), math.floor(y)
    fx, fy = x - left, y - top
    red = green = blue = alpha = 0.0
    for px, py, weight in ((left, top, (1 - fx) * (1 - fy)), (left + 1, top, fx * (1 - fy)), (left, top + 1, (1 - fx) * fy), (left + 1, top + 1, fx * fy)):
        if 0 <= px < width and 0 <= py < height and weight > 0.0:
            index = (py * width + px) * 4
            covered = pixels[index + 3] * weight
            red += pixels[index] * covered
            green += pixels[index + 1] * covered
            blue += pixels[index + 2] * covered
            alpha += covered
    return red, green, blue, alpha


def background(size):
    """A warm burst of rays, darker toward the corners."""
    center_x, center_y = size * 0.5, size * 0.44
    picture = []
    for py in range(size):
        for px in range(size):
            dx, dy = px + 0.5 - center_x, py + 0.5 - center_y
            distance = math.hypot(dx, dy) / size
            near = 1.0 - smoothstep(0.0, 0.42, distance)
            far = smoothstep(0.3, 0.78, distance)
            ray = smoothstep(-0.12, 0.12, math.sin(math.atan2(dy, dx) * 9.0 + 0.5)) * smoothstep(0.08, 0.3, distance)
            color = []
            for channel in range(3):
                value = GLOW[channel] + (LIGHT[channel] - GLOW[channel]) * near
                value += (EDGE[channel] - value) * far
                color.append(value * (1.0 - 0.13 * ray))
            picture.append(color + [1.0])
    return picture


def paste(picture, size, image, left, top, scale):
    """Draws [image], enlarged by [scale], onto the premultiplied [picture]."""
    for py in range(max(0, int(top)), min(size, int(top + image[1] * scale) + 1)):
        for px in range(max(0, int(left)), min(size, int(left + image[0] * scale) + 1)):
            source = sample(image, (px + 0.5 - left) / scale, (py + 0.5 - top) / scale)
            if source[3] <= 0.0:
                continue
            pixel = picture[py * size + px]
            for channel in range(4):
                pixel[channel] = source[channel] + pixel[channel] * (1.0 - source[3])


def shrink(picture, size, new_size):
    factor = size // new_size
    samples = factor * factor
    return [[sum(picture[(py * factor + sy) * size + px * factor + sx][channel] for sy in range(factor) for sx in range(factor)) / samples for channel in range(4)]
            for py in range(new_size) for px in range(new_size)]


def save(path, picture, size, with_alpha):
    rows = bytearray()
    for py in range(size):
        rows.append(0)
        for red, green, blue, alpha in picture[py * size:(py + 1) * size]:
            unmultiply = 1.0 / alpha if alpha > 0.0 else 0.0
            channels = (red * unmultiply, green * unmultiply, blue * unmultiply) + ((alpha,) if with_alpha else ())
            rows.extend(max(0, min(255, int(value * 255.0 + 0.5))) for value in channels)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    header = struct.pack(">IIBBBBB", size, size, 8, 6 if with_alpha else 2, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))
    print(path.name, size)


def main():
    with multiprocessing.Pool(2) as pool:
        squire, base = pool.map(render, ("squire", "base"))
    icon = background(ICON_SIZE)
    paste(icon, ICON_SIZE, base, 400.0, 30.0, 1.9)
    paste(icon, ICON_SIZE, squire, -85.0, 85.0, 1.95)
    save(OUTPUT_DIR / "ios_icon_1024.png", icon, ICON_SIZE, False)
    save(OUTPUT_DIR / "icon_256.png", shrink(icon, ICON_SIZE, WINDOW_ICON_SIZE), WINDOW_ICON_SIZE, False)
    splash = [[0.0, 0.0, 0.0, 0.0] for _ in range(SPLASH_SIZE * SPLASH_SIZE)]
    paste(splash, SPLASH_SIZE, squire, SPLASH_SIZE * 0.5 - FIGURE_SIZE * 0.5, SPLASH_SIZE * 0.5 - FIGURE_SIZE * 0.5, 1.0)
    save(OUTPUT_DIR / "splash.png", splash, SPLASH_SIZE, True)


if __name__ == "__main__":
    main()
