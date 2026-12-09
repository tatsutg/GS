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


if __name__ == '__main__':
    for n, f in ((1, world), (2, sky)):
        im = f().convert('RGB')
        im = im.resize((round(im.width * SCALE), round(im.height * SCALE)), Image.LANCZOS)
        p = OUT / f'story_map_{n}.webp'
        im.save(p, 'WEBP', quality=82, method=6)
        print(p.relative_to(ROOT), im.size, p.stat().st_size // 1024, 'KB')
