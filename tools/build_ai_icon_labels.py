# Bakes the AI icons with their values printed on, as the game draws them ("300 ^ Self", "EQ1 CT 100%", "EQ1"...).
# The game stacks parts of CocoStudio/resources/ai_param_icon.plist on the plain icon; positions of the small parts
# (arrow, number, wave) were fitted to a Global 4.x screen recording and match it to about a pixel.
#   GS_REGION=Global GS_GAME="F:/game data/GL GRAND SUMMONERS/dlc" python tools/build_ai_icon_labels.py
# Out: dlc/<Region>/ai_icons/l/<name>.png, names are read by labelled() in WEB-DEV js/aipresets.js
import os, plistlib, re
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.environ['GS_GAME']
OUT = os.path.join(HERE, '..', 'dlc', os.environ.get('GS_REGION', 'Global'), 'ai_icons', 'l')
RES = os.path.join(GAME, 'CocoStudio', 'resources', 'ai_param_icon')
os.makedirs(OUT, exist_ok=True)
frames = plistlib.load(open(RES + '.plist', 'rb'))['frames']
atlas = Image.open(RES + '.png').convert('RGBA')


def part(name):
    f = frames['ai_param_icon_%s.png' % name]
    num = lambda s: [float(x) for x in re.findall(r'-?[\d.]+', s)]
    x, y, w, h = map(int, num(f.get('frame') or f['textureRect']))
    rot = f.get('rotated', f.get('textureRotated'))
    off, src = num(f.get('offset') or f['spriteOffset']), num(f.get('sourceSize') or f['spriteSourceSize'])
    c = atlas.crop((x, y, x + (h if rot else w), y + (w if rot else h)))
    if rot:
        c = c.rotate(90, expand=True)
    o = Image.new('RGBA', (int(src[0]), int(src[1])))
    o.paste(c, (round((src[0] - w) / 2 + off[0]), round((src[1] - h) / 2 - off[1])))
    return o


def font(name):
    p = os.path.join(GAME, 'CocoStudio', 'fonts', name)
    im, g = Image.open(p + '.png').convert('RGBA'), {}
    for l in open(p + '.fnt', encoding='utf-8', errors='ignore'):
        if l.startswith('char id'):
            v = {k: int(n) for k, n in re.findall(r'(\w+)=(-?\d+)', l)}
            g[chr(v['id'])] = (im.crop((v['x'], v['y'], v['x'] + v['width'], v['y'] + v['height'])), v['xoffset'], v['yoffset'], v['xadvance'])
    return g


def text(g, s):
    o, x = Image.new('RGBA', (sum(g[c][3] for c in s) + 4, 60)), 0
    for c in s:
        o.alpha_composite(g[c][0], (max(0, x + g[c][1]), max(0, g[c][2] + 2)))
        x += g[c][3]
    return o.crop(o.getbbox())


def put(im, p, s, x, y):   # part centred on x, y at scale s
    im.alpha_composite(p.transform((128, 128), Image.AFFINE, (1 / s, 0, p.width / 2 - x / s, 0, 1 / s, p.height / 2 - y / s), Image.BICUBIC))


def icon(kind, n, *full):   # plain icon + full-size parts
    im = Image.open(os.path.join(GAME, 'ai_%s_icon' % kind, 'ai_%s_icon_%s.png' % (kind, n))).convert('RGBA')
    for p in full:
        im.alpha_composite(part(p))
    return im


F1, F2, count = font('ai_cond_font_1'), font('ai_cond_font_2'), 0


def save(im, name):
    global count
    im.save(os.path.join(OUT, name + '.png'), optimize=True)
    count += 1


def gauge(im, value, cmp, name):
    put(im, part(cmp), .89, 109.75, 64.3)
    put(im, text(F1, value), *((.73, 51.5, 68) if '%' in value else (.85, 47.5, 65.3)))
    save(im, name)


for cmp in ('gte', 'lte'):
    for who in ('self', 'boss'):
        for v in (90, 99, 100, 150, 199, 200, 201, 300):
            gauge(icon('cond', 2, who), str(v), cmp, 'c2_%s_%d_%s' % (who, v, cmp))
    for v in (50, 100):
        gauge(icon('cond', 3, 'self'), '%d%%' % v, cmp, 'c3_self_%d_%s' % (v, cmp))
        for e in (1, 2, 3):
            gauge(icon('cond', 4, 'equip%d_ct' % e, 'self'), '%d%%' % v, cmp, 'c4_self_%d_%d_%s' % (e, v, cmp))
for cmp in ('after', 'before'):
    for w in range(1, 10):
        im = icon('cond', 7)
        put(im, part(cmp), 1.06, 104, 42.5)
        put(im, text(F2, str(w)), 1.7, 63.5, 40.6)
        save(im, 'c7_%d_%s' % (w, cmp))
save(icon('cond', 5, 'cond94', 'anyone'), 'c5_any_diseased')
save(icon('cond', 8, 'negative'), 'c8_not')
for n in (1, 2, 3):
    save(icon('action', 5, 'equip%d' % n), 'a5_%d' % n)
    save(icon('action', 10, 'tokusyuskill0%d' % n), 'a10_%d' % n)
    save(icon('action', 1, 'ether_recast0%d' % n), 'a1_%d' % n)
print(count, 'icons in', os.path.normpath(OUT))
