"""Draws app.ico (needs Pillow): a summon crystal inside two gold update arrows. usage: python make_icon.py"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

S = 1024


def grad(top, bottom):
    g = Image.new('RGBA', (1, S))
    for y in range(S):
        t = y / (S - 1)
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)) + (255,))
    return g.resize((S, S))


def draw(small):
    """small: fewer details and a bigger crystal, for 16-32 px."""
    im = Image.new('RGBA', (S, S))
    plate = Image.new('L', (S, S))
    ImageDraw.Draw(plate).rounded_rectangle((24, 24, S - 24, S - 24), 220, fill=255)
    im.paste(grad((14, 104, 100), (6, 30, 50)), (0, 0), plate)

    cx, top, bot, w = (512, 230, 800, 200) if small else (512, 270, 760, 165)
    girdle, table = top + (bot - top) * 0.34, w * 0.42
    outline = [(cx, top), (cx + w, girdle), (cx, bot), (cx - w, girdle)]

    glow = Image.new('RGBA', (S, S))
    ImageDraw.Draw(glow).polygon(outline, fill=(90, 220, 255, 230))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    im.paste(Image.alpha_composite(im, glow), (0, 0), plate)
    d = ImageDraw.Draw(im)

    # two arrows around the crystal
    gold = (255, 205, 92)
    r0, t = (372, 96) if small else (366, 64)
    for turn in (0, 180):
        d.arc((512 - r0 - t // 2, 512 - r0 - t // 2, 512 + r0 + t // 2, 512 + r0 + t // 2), 200 + turn, 318 + turn, fill=gold, width=t)
        a = math.radians(318 + turn)
        x, y, h = 512 + r0 * math.cos(a), 512 + r0 * math.sin(a), t * 1.25
        out, on = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        d.polygon([(x + out[0] * h, y + out[1] * h), (x - out[0] * h, y - out[1] * h), (x + on[0] * h * 1.5, y + on[1] * h * 1.5)], fill=gold)

    # facets: light from the upper left
    l, r = (cx - table, girdle), (cx + table, girdle)
    for pts, c in (([outline[0], outline[3], l], (150, 240, 255)), ([outline[0], l, r], (226, 252, 255)),
                   ([outline[0], r, outline[1]], (92, 200, 250)), ([outline[3], l, outline[2]], (64, 170, 245)),
                   ([l, r, outline[2]], (112, 214, 255)), ([r, outline[1], outline[2]], (40, 104, 214))):
        d.polygon(pts, fill=c)
    return im


if __name__ == '__main__':
    big, small = draw(False), draw(True)
    sizes = [16, 20, 24, 32, 48, 64, 128, 256]
    frames = [(small if n <= 32 else big).resize((n, n), Image.LANCZOS) for n in sizes]
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'app.ico')
    frames[-1].save(out, sizes=[(n, n) for n in sizes], append_images=frames[:-1])
