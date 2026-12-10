"""
Story chapter area screens (chapters 1-5, the only ones the game ships area art for): the game's scrolling
3-page view with the dungeon icons on it.

Layout from the game's own UI file CocoStudio/Main/UIDungeonSelection/DungeonSelection.csb: a 640x1136 screen,
node 'Parallax' with Layer01..Layer10. Layer01 (sky) sits at (0, 766) anchor (0, 0); Layer02..10 at x 320,
anchor (0.5, 0), bottom y = LAYER_Y below (y counts up from the screen bottom). Each page has its own textures
dungeon/background/parallax_<map>_<page>_layer_NN.png, drawn centred on the node, bottom aligned (checked
against a BlueStacks recording of chapter 1). Animated parts are LWF files dungeon/lwf/parallax_<map>_<page>_NN.lwf
on layer NN, placed like that layer's texture (stage centred at x 320, bottom at the layer's y).
Dungeon icons: dungeon/icon/dungeon_icon<map 6 digits>.plist frames dungeon_icon<dungeon id 6 digits>.png,
centred on dungeon_master icon_position_x / icon_position_y (y up from the bottom) on page page_no.

Reads the GL game files (default F:/game data/GL GRAND SUMMONERS/dlc, env GS_GL_DLC) and writes
dlc/Japan/worldmap/area/: area_<map>.json, area_<map>_<page>_<group>.webp (the static layers, split where an
animated layer sits), area_<map>_<page>_<NN>.json/.webp (LWF data, see build_story_map.export_anim),
area_<map>_icons.webp + the chapter label quest_area_label.
Run: python tools/build_story_area.py
"""
import json
import os
import plistlib
import re
from pathlib import Path

from PIL import Image

from build_story_map import ROOT, export_anim

SRC = Path(os.environ.get('GS_GL_DLC', 'F:/game data/GL GRAND SUMMONERS/dlc'))
OUT = ROOT / 'dlc/Japan/worldmap/area'
MAPS = (10000, 20000, 30000, 40000, 50000)
LAYER_Y = {1: 766, 2: 766, 3: 677.96, 4: 629, 5: 565.96, 6: 565.96, 7: 432.02, 8: 93.04, 9: 0, 10: 0}
W, H = 640, 1136


def place(w, h, n):
    """Top-left of a w x h picture on layer n, in screen pixels from the top."""
    return (0 if n == 1 else round(320 - w / 2)), round(H - LAYER_Y[n] - h)


def rect(s):
    return [int(v) for v in re.findall(r'-?\d+', s)]


def icons(m):
    pl = SRC / f'dungeon/icon/dungeon_icon{m:06d}.plist'
    sheet = Image.open(pl.with_suffix('.png')).convert('RGBA')
    frames = plistlib.loads(pl.read_bytes())['frames']
    cuts = {}
    for k, f in frames.items():
        mm = re.match(r'dungeon_icon(\d+)\.png', k)
        if not mm:
            continue
        x, y, w, h = rect(f['frame'])
        c = sheet.crop((x, y, x + (h if f['rotated'] else w), y + (w if f['rotated'] else h)))
        if f['rotated']:
            c = c.rotate(90, expand=True)
        sx, sy, sw, sh = rect(f['sourceColorRect'])
        full = Image.new('RGBA', tuple(rect(f['sourceSize'])))
        full.paste(c, (sx, sy))
        cuts[int(mm.group(1))] = full
    out, pos, x = Image.new('RGBA', (sum(c.width + 2 for c in cuts.values()), max(c.height for c in cuts.values()))), {}, 0
    for i, c in sorted(cuts.items()):
        out.paste(c, (x, 0))
        pos[i] = [x, 0, c.width, c.height]
        x += c.width + 2
    out.save(OUT / f'area_{m}_icons.webp', 'WEBP', quality=85, method=6)
    return pos


def build(m, dungeons):
    pages = sorted({d['page_no'] for d in dungeons})
    data = {'w': W, 'h': H, 'pages': [], 'label': f'area_{m}_label.webp'}
    Image.open(SRC / f'dungeon/area/quest_area_label_{m:06d}.png').save(OUT / data['label'], 'WEBP', quality=90, method=6)
    pos = icons(m)
    for p in pages:
        anims = sorted(int(f.stem[-2:]) for f in (SRC / 'dungeon/lwf').glob(f'parallax_{m}_{p}_??.lwf'))
        layers, cut = [], 1
        for stop in anims + [10]:
            if stop < cut:
                continue
            c = Image.new('RGBA', (W, H))
            for n in range(cut, stop + 1):
                f = SRC / f'dungeon/background/parallax_{m}_{p}_layer_{n:02d}.png'
                if f.exists():
                    im = Image.open(f).convert('RGBA')
                    c.alpha_composite(im, place(im.width, im.height, n)) if min(place(im.width, im.height, n)) >= 0 else c.paste(im, place(im.width, im.height, n), im)
            name = f'area_{m}_{p}_{len(layers)}.webp'
            c.save(OUT / name, 'WEBP', lossless=True, quality=100, method=6)   # same pixels as the game's PNGs, ~1/3 the size
            layers.append({'img': name})
            if stop in anims:
                a = f'area_{m}_{p}_{stop:02d}'
                d = export_anim(f'parallax_{m}_{p}_{stop:02d}', a, SRC / 'dungeon/lwf', OUT)
                layers.append({'anim': a + '.json', 'xy': place(d['w'], d['h'], stop)})
            cut = stop + 1
        data['pages'].append({'layers': layers, 'dungeons': [
            {'id': d['id'], 'x': d['icon_position_x'], 'y': H - d['icon_position_y'], 'icon': pos.get(d['id'])}
            for d in dungeons if d['page_no'] == p]})
    data['icons'] = f'area_{m}_icons.webp'
    (OUT / f'area_{m}.json').write_text(json.dumps(data, separators=(',', ':')), encoding='utf-8')


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    dm = json.loads(next((ROOT / 'dlc/Global/_DATABASE').glob('*/dungeon_master.json')).read_text(encoding='utf-8'))
    for m in MAPS:
        build(m, [d for d in dm if d['map_id'] == m and d['dungeon_type'] == 0])
    total = sum(f.stat().st_size for f in OUT.iterdir())
    print(len(list(OUT.iterdir())), 'files,', total // 1024, 'KB')
