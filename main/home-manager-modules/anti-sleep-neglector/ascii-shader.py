"""Write the mpv ASCII wallpaper shader: ascii.glsl with its glyph sheet.

Renders the characters in the given font, sorts them by how much of the
cell they ink, keeps LEVELS of them evenly spaced from blank to densest,
and embeds them as an r8 texture in the shader, one cell per glyph, left
to right.
"""

import argparse
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

LEVELS = 32
FONT_SUFFIXES = {".ttf", ".otf"}


def find_font(font_dir, name):
    """Font file in font_dir whose family is name, Regular preferred."""
    matches = []
    for path in sorted(pathlib.Path(font_dir).rglob("*")):
        if path.suffix.lower() not in FONT_SUFFIXES:
            continue
        try:
            family, style = ImageFont.truetype(str(path), 16).getname()
        except OSError:
            continue
        if family.casefold() == name.casefold():
            matches.append((style.casefold() != "regular", str(path)))
    if not matches:
        sys.exit(f"ascii-shader: no font named {name!r} under {font_dir}")
    return min(matches)[1]


def render(font, char, width, height):
    image = Image.new("L", (width, height))
    ImageDraw.Draw(image).text((0, 0), char, font=font, fill=255)
    return image


def ink(image):
    data = image.tobytes()
    return sum(data) / (255 * len(data))


def pick_glyphs(glyphs):
    """LEVELS glyphs whose ink steps evenly from 0 to the densest one."""
    glyphs = sorted(glyphs, key=lambda g: g[0])
    densest = glyphs[-1][0]
    picked = []
    for level in range(LEVELS):
        target = densest * level / (LEVELS - 1)
        picked.append(min(glyphs, key=lambda g: abs(g[0] - target)))
    return picked


def rgb(hex_colour):
    hex_colour = hex_colour.lstrip("#")
    return [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def vec3(colour):
    return "vec3({:.4f}, {:.4f}, {:.4f})".format(*colour)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--template", required=True)
    parser.add_argument("--font-dir", required=True)
    parser.add_argument("--font-name", required=True)
    parser.add_argument("--size", type=int, required=True, help="font size in px")
    parser.add_argument("--chars", required=True)
    parser.add_argument("--foreground", required=True, help="#rrggbb")
    parser.add_argument("--background", required=True, help="#rrggbb")
    parser.add_argument("--colored", action="store_true")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    font = ImageFont.truetype(find_font(args.font_dir, args.font_name), args.size)
    ascent, descent = font.getmetrics()
    cell_w = max(1, round(font.getlength("M")))
    cell_h = ascent + descent

    chars = set(args.chars) | {" "}
    glyphs = []
    for char in sorted(chars):
        image = render(font, char, cell_w, cell_h)
        glyphs.append((ink(image), char, image))
    picked = pick_glyphs(glyphs)

    sheet = Image.new("L", (cell_w * LEVELS, cell_h))
    for level, (_, _, image) in enumerate(picked):
        sheet.paste(image, (level * cell_w, 0))

    shader = pathlib.Path(args.template).read_text()
    for key, value in {
        "@CELL_W@": str(cell_w),
        "@CELL_H@": str(cell_h),
        "@LEVELS@": str(LEVELS),
        "@ATLAS_W@": str(cell_w * LEVELS),
        "@COLORED@": "1" if args.colored else "0",
        "@FOREGROUND@": vec3(rgb(args.foreground)),
        "@BACKGROUND@": vec3(rgb(args.background)),
        "@RAMP@": "".join(char for _, char, _ in picked),
        "@GLYPHS_HEX@": sheet.tobytes().hex(),
    }.items():
        shader = shader.replace(key, value)
    pathlib.Path(args.out).write_text(shader)


if __name__ == "__main__":
    main()
