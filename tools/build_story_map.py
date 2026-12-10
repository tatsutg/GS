"""Story world-map backgrounds for the site's Story > Map view.

Composites the game's two world maps from the LWF texture atlases in dlc/Japan/worldmap/lwf
(same art on both servers) into one picture per world, at the game's stage size:
  1 = Altohelm  (worldmap.lwf, stage 2350x2048): worldmap_sea fill, sea_texture at (-195,-122),
      worldmap_ground at (100,233)   -- place/translate tables of movie 'worldmap'
  2 = Raktehelm (worldmapSky2024.lwf, stage 2750x2032): img_bgSky scaled to the stage,
      img_ground (2342x1667) centred (-1172,-833) inside symbol_ground, placed by the root at
      scale 0.9003 / (1350,1100)
Chapter pins come from map_master icon_position (see build_quests_detail.py 'cxy').
Run: python tools/build_story_map.py   (writes dlc/Japan/worldmap/story_map_<1|2>.webp)
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
LWF = ROOT / 'dlc/Japan/worldmap/lwf'
OUT = ROOT / 'dlc/Japan/worldmap'
SCALE = 0.75  # output size vs stage: plenty for the site, keeps the files small


def world():
    t = Image.open(LWF / 'worldmap2023.png').convert('RGBA')
    im = Image.new('RGBA', (2350, 2048), t.getpixel((2894 + 66, 2538 + 50)))
    sea = t.crop((2, 2, 2 + 2625, 2 + 2032))
    im.alpha_composite(sea, (0, 0), (195, 122))   # sea_texture at (-195,-122)
    g = t.crop((2, 2036, 2 + 2173, 2036 + 1564))
    im.alpha_composite(g, (100, 233))
    return im


def sky():
    t = Image.open(LWF / 'worldmapSky2024.png').convert('RGBA')
    im = t.crop((2, 1671, 2 + 1375, 1671 + 1016)).resize((2750, 2032), Image.LANCZOS)
    g = t.crop((2, 2, 2 + 2342, 2 + 1667))
    s = 0.90033
    g = g.resize((round(2342 * s), round(1667 * s)), Image.LANCZOS)
    im.alpha_composite(g, (round(1350 - 1172 * s), round(1100 - 833 * s)))
    return im


# ---------------------------------------------------------------- animation export
# The site plays the game's own LWF timelines (js/storymap-anim.js in WEB-DEV): the tables below are the
# LWF binary's sections as JSON, and every texture fragment is repacked into a smaller atlas.
import json
import struct

ANIM_SCALE = 0.75   # atlas pixels per original texture pixel (drawn back at full stage size)


def lwf_tables(path):
    b = path.read_bytes()
    w, h, fps, root = struct.unpack_from('<4i', b, 8)
    sec = [struct.unpack_from('<2i', b, 32 + 8 * i) for i in range(37)]

    def arr(i, fmt):
        o, c = sec[i]
        n = struct.calcsize(fmt)
        return [list(struct.unpack_from(fmt, b, o + n * k)) for k in range(c)]
    sb = b[sec[0][0]:sec[0][0] + sec[0][1]]
    strs = [sb[o:o + n].decode('utf-8') for o, n in arr(36, '<2i')]
    anim_bytes = b[sec[1][0]:sec[1][0] + sec[1][1]]
    return {
        'w': w, 'h': h, 'fps': fps, 'root': root, 'strs': strs,
        'tr': [[round(x, 3), round(y, 3)] for x, y in arr(2, '<2f')],
        'mx': [[round(v, 5) for v in m] for m in arr(3, '<6f')],
        'at': [round(a[0], 4) for a in arr(5, '<f')],
        'obj': arr(7, '<2i'), 'frag': arr(9, '<11i'), 'bmp': arr(10, '<2i'),
        'anim': [list(anim_bytes[o:o + n]) for o, n in arr(20, '<2i')],
        'label': arr(23, '<2i'), 'iname': [x[0] for x in arr(24, '<i')],
        'place': arr(26, '<4i'), 'mvM': arr(27, '<2i'), 'mvC': arr(28, '<2i'), 'mvMC': arr(29, '<3i'),
        'ctrl': arr(31, '<2i'), 'frame': arr(32, '<2i'), 'movie': arr(34, '<7i'), 'link': arr(35, '<2i'),
    }


def repack(tex, frags, name, out=None):
    """Shelf-pack every fragment of tex at ANIM_SCALE; returns the atlas and [x, y, w, h] per fragment."""
    t = Image.open(tex).convert('RGBA')
    cuts = []
    for f in frags:
        u, v, fw, fh = f[5], f[6], f[7], f[8]
        c = t.crop((u, v, u + fw, v + fh))
        cuts.append(c.resize((max(1, round(fw * ANIM_SCALE)), max(1, round(fh * ANIM_SCALE))), Image.LANCZOS))
    width = max(2048, max(c.width for c in cuts))
    x = y = row = 0
    pos = [None] * len(cuts)
    for i in sorted(range(len(cuts)), key=lambda i: -cuts[i].height):
        c = cuts[i]
        if x + c.width > width:
            x, y, row = 0, y + row + 2, 0
        pos[i] = [x, y, c.width, c.height]
        x += c.width + 2
        row = max(row, c.height)
    atlas = Image.new('RGBA', (width, y + row))
    for c, p in zip(cuts, pos):
        atlas.paste(c, (p[0], p[1]))
    atlas.save((out or OUT) / f'{name}.webp', 'WEBP', quality=80, method=6)
    return pos


def export_anim(lwf_name, out_name, src=None, out=None):
    src, out = src or LWF, out or OUT
    d = lwf_tables(src / f'{lwf_name}.lwf')
    b = (src / f'{lwf_name}.lwf').read_bytes()
    tex_name = d['strs'][struct.unpack_from('<i', b, struct.unpack_from('<i', b, 32 + 8 * 8)[0])[0]]   # texture[0].stringId
    for k in ('mx', 'tr'):   # 3 decimals is far below a pixel; full floats tripled the file size
        d[k] = [[round(v, 3) for v in r] for r in d[k]]
    d['atlas'] = repack(src / tex_name, d['frag'], out_name, out)
    d['img'] = f'{out_name}.webp'
    (out / f'{out_name}.json').write_text(json.dumps(d, separators=(',', ':')), encoding='utf-8')
    print(out_name, (out / f'{out_name}.json').stat().st_size // 1024, 'KB json,', (out / f'{out_name}.webp').stat().st_size // 1024, 'KB atlas')
    return d


if __name__ == '__main__':
    for n, f in ((1, world), (2, sky)):
        im = f().convert('RGB')
        im = im.resize((round(im.width * SCALE), round(im.height * SCALE)), Image.LANCZOS)
        p = OUT / f'story_map_{n}.webp'
        im.save(p, 'WEBP', quality=82, method=6)
        print(p.relative_to(ROOT), im.size, p.stat().st_size // 1024, 'KB')
    for lwf_name, out_name in (('worldmap', 'story_anim_1'), ('worldmapSky2024', 'story_anim_2'), ('map_cloud', 'story_anim_cloud')):
        export_anim(lwf_name, out_name)
