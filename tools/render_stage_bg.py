"""Compose the game's battlefield backgrounds from their LWF layout files.

dlc/stage/bg_battle_<id>.png in the game is a texture atlas (the scene's pieces packed together); the matching
bg_battle_<id>.lwf (GREE LWF, a Flash-like format) says where each piece goes. This renders frame 0 of the root
movie, so the site can show the real scene instead of the raw atlas.

Format: https://github.com/gree/lwf (coffee/core/lwf_loader.coffee, lwf_format.coffee), version 0x141211.

  python tools/render_stage_bg.py <src stage dir with .lwf + .png> <out dir> [id ...]

Writes <out>/bg_battle_<id>.webp (the scene, cropped to its filled rows), <out>/thumb/ (256 px wide) and
<out>/bg_list.json. Effect-only layers (snow, petals ... with no full scene) are skipped.
"""
import json
import os
import struct
import sys

from PIL import Image, ImageChops

MATRIX_FLAG = 1 << 31
# object types
BUTTON, GRAPHIC, MOVIE, BITMAP, BITMAPEX, TEXT, PARTICLE, PROGRAMOBJECT, ATTACHEDMOVIE = range(9)
# control types
MOVE, MOVEM, MOVEC, MOVEMC, ANIMATION, MOVEMCB = range(6)
# blend modes
BLEND_ADD, BLEND_MULTIPLY, BLEND_SCREEN = 1, 5, 6

SECTIONS = ['stringBytes', 'animationBytes', 'translate', 'matrix', 'color', 'alphaTransform', 'colorTransform',
            'objectData', 'texture', 'textureFragment', 'bitmap', 'bitmapEx', 'font', 'textProperty', 'text',
            'particleData', 'particle', 'programObject', 'graphicObject', 'graphic', 'animation', 'buttonCondition',
            'button', 'label', 'instanceName', 'eventData', 'place', 'controlMoveM', 'controlMoveC', 'controlMoveMC',
            'controlMoveMCB', 'control', 'frame', 'movieClipEvent', 'movie', 'movieLinkage', 'stringData']
# record layout per section: i = int32, f = float32 (order as in lwf_loader.coffee)
REC = {'translate': 'ff', 'matrix': 'ffffff', 'color': 'ffff', 'alphaTransform': 'f', 'colorTransform': 'ffffffff',
       'objectData': 'ii', 'texture': 'iiiif', 'textureFragment': 'iiiiiiiiiii', 'bitmap': 'ii',
       'bitmapEx': 'iiiffff', 'font': 'if', 'textProperty': 'iiiiiifiiiiiii', 'text': 'iiiiiii', 'particleData': 'i',
       'particle': 'iii', 'programObject': 'iiiii', 'graphicObject': 'ii', 'graphic': 'ii', 'animation': 'ii',
       'buttonCondition': 'iii', 'button': 'iiiiii', 'label': 'ii', 'instanceName': 'i', 'eventData': 'i',
       'place': 'iiii', 'controlMoveM': 'ii', 'controlMoveC': 'ii', 'controlMoveMC': 'iii', 'controlMoveMCB': 'iiii',
       'control': 'ii', 'frame': 'ii', 'movieClipEvent': 'ii', 'movie': 'iiiiiii', 'movieLinkage': 'ii',
       'stringData': 'ii'}


# as the game's engine blends them (libcocos2dcpp.so 0x2c6a904): 1 add, 5 multiply, 6 screen, 7 subtract
BLEND_OP = {
    BLEND_ADD: lambda base, rgb, _a: ImageChops.add(base, rgb),
    5: lambda base, rgb, a: ImageChops.add(ImageChops.multiply(base, rgb), ImageChops.multiply(base, Image.merge('RGB', [ImageChops.invert(a)] * 3))),
    6: lambda base, rgb, _a: ImageChops.screen(base, rgb),
    7: lambda base, rgb, _a: ImageChops.subtract(base, rgb),
}


def load(path):
    b = open(path, 'rb').read()
    if b[:3] != b'LWF':
        raise ValueError('not an LWF file')
    ver = (b[4] << 16) | (b[5] << 8) | b[6]
    if ver != 0x141211:
        raise ValueError(f'LWF version {ver:06x} not supported')
    if b[7] & 4:
        raise ValueError('compressed LWF not supported')
    w, h, fps, root, name_id, bgc = struct.unpack_from('<6i', b, 8)
    off = 32
    sec = {}
    for s in SECTIONS:
        sec[s] = struct.unpack_from('<2i', b, off)
        off += 8
    off += 4   # lwfLength
    d = {'w': w, 'h': h, 'root': root}
    off += sec['stringBytes'][1]
    str_bytes = b[off - sec['stringBytes'][1]:off]
    off += sec['animationBytes'][1]
    for s in SECTIONS[2:]:
        fmt = '<' + REC[s]
        size = struct.calcsize(fmt)
        d[s] = [struct.unpack_from(fmt, b, off + i * size) for i in range(sec[s][1])]
        off += size * sec[s][1]
    d['strings'] = [str_bytes[o:o + n].decode('utf-8', 'replace') for o, n in d['stringData']]
    return d


def mat_of(d, mid):
    """LWF matrix id -> (a, b, c, e, tx, ty) as x' = a*x + c*y + tx, y' = b*x + e*y + ty."""
    # flag clear = translate-only, flag set = full matrix (lwf_utility.coffee calcMatrixId)
    if not mid & MATRIX_FLAG:
        tx, ty = d['translate'][mid]
        return (1.0, 0.0, 0.0, 1.0, tx, ty)
    sx, sy, sk0, sk1, tx, ty = d['matrix'][mid & 0x7fffffff]
    return (sx, sk1, sk0, sy, tx, ty)


def mul(p, q):
    """p after q (apply q first)."""
    a1, b1, c1, e1, x1, y1 = p
    a2, b2, c2, e2, x2, y2 = q
    return (a1 * a2 + c1 * b2, b1 * a2 + e1 * b2, a1 * c2 + c1 * e2, b1 * c2 + e1 * e2,
            a1 * x2 + c1 * y2 + x1, b1 * x2 + e1 * y2 + y1)


def alpha_of(d, cid):
    """colour transform id -> alpha multiplier (colour tint is ignored)."""
    if cid is None:
        return 1.0
    if not cid & MATRIX_FLAG:
        return d['alphaTransform'][cid][0]
    return d['colorTransform'][cid & 0x7fffffff][3]


def frame0_places(d, movie_id):
    """[(depth, objectId, matrixId, colorId, blend)] shown on frame 0 of a movie."""
    depths, _lo, _ln, foff, nframes, _ce, _cn = d['movie'][movie_id]
    if not nframes:
        return []
    coff, ncont = d['frame'][foff]
    out = {}
    for ctype, cid in d['control'][coff:coff + ncont]:
        if ctype == MOVE:
            pid, mid, col, blend = cid, None, None, None
        elif ctype == MOVEM:
            pid, mid = d['controlMoveM'][cid]; col = blend = None
        elif ctype == MOVEC:
            pid, col = d['controlMoveC'][cid]; mid = blend = None
        elif ctype == MOVEMC:
            pid, mid, col = d['controlMoveMC'][cid]; blend = None
        elif ctype == MOVEMCB:
            pid, mid, col, blend = d['controlMoveMCB'][cid]
        else:
            continue
        v0, obj, _inst, pmid = d['place'][pid]
        depth, pblend = v0 & 0xffffff, v0 >> 24
        out[depth] = (depth, obj, pmid if mid is None else mid, col, pblend if blend is None else blend)
    return [out[k] for k in sorted(out)]


def render(d, atlas):
    W, H = d['w'], d['h']
    canvas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    tex_scale = {i: t[4] or 1.0 for i, t in enumerate(d['texture'])}

    def draw_bitmap(bm_mid, frag_id, m, alpha, blend):
        if frag_id < 0:   # -1 = no picture
            return
        _sid, tid, rot, x, y, u, v, w, h, _ow, _oh = d['textureFragment'][frag_id]
        if w <= 0 or h <= 0:
            return
        sc = tex_scale.get(tid, 1.0)
        piece = atlas.crop((u, v, u + (h if rot else w), v + (w if rot else h)))
        if rot:
            piece = piece.transpose(Image.Transpose.ROTATE_90)
        # piece pixel (px, py) sits at (x + px, y + py) / scale in the bitmap's space
        local = (1 / sc, 0.0, 0.0, 1 / sc, x / sc, y / sc)
        full = mul(m, mul(mat_of(d, bm_mid), local))
        a, b, c, e, tx, ty = full
        det = a * e - b * c
        if abs(det) < 1e-9:
            return
        # PIL wants the inverse map: output (X, Y) -> source (px, py)
        ia, ib, ic, ie = e / det, -b / det, -c / det, a / det
        itx, ity = -(ia * tx + ic * ty), -(ib * tx + ie * ty)
        layer = piece.transform((W, H), Image.Transform.AFFINE, (ia, ic, itx, ib, ie, ity),
                                resample=Image.Resampling.BILINEAR)
        if alpha < 1.0:
            al = layer.getchannel('A').point(lambda p: int(p * max(0.0, alpha)))
            layer.putalpha(al)
        nonlocal canvas
        if blend in BLEND_OP:
            rgb = Image.composite(layer, Image.new('RGBA', (W, H), (0, 0, 0, 0)), layer).convert('RGB')
            rgb = ImageChops.multiply(rgb, Image.merge('RGB', [layer.getchannel('A')] * 3))
            base = canvas.convert('RGB')
            out = BLEND_OP[blend](base, rgb, layer.getchannel('A'))
            out.putalpha(canvas.getchannel('A'))
            canvas = out
        else:
            canvas = Image.alpha_composite(canvas, layer)

    def draw_obj(obj_id, m, alpha, blend, depth_guard=0):
        if depth_guard > 32:
            return
        otype, oid = d['objectData'][obj_id]
        if otype == BITMAP:
            mid, frag = d['bitmap'][oid]
            draw_bitmap(mid, frag, m, alpha, blend)
        elif otype == BITMAPEX:
            mid, frag = d['bitmapEx'][oid][:2]
            draw_bitmap(mid, frag, m, alpha, blend)
        elif otype == GRAPHIC:
            goff, gn = d['graphic'][oid]
            for gtype, gid in d['graphicObject'][goff:goff + gn]:
                if gtype == 0:
                    mid, frag = d['bitmap'][gid]
                    draw_bitmap(mid, frag, m, alpha, blend)
                elif gtype == 1:
                    mid, frag = d['bitmapEx'][gid][:2]
                    draw_bitmap(mid, frag, m, alpha, blend)
        elif otype in (MOVIE, ATTACHEDMOVIE):
            draw_movie(oid, m, alpha, blend, depth_guard + 1)

    def draw_movie(movie_id, m, alpha, blend, depth_guard=0):
        for _depth, obj, mid, col, b in frame0_places(d, movie_id):
            draw_obj(obj, mul(m, mat_of(d, mid)), alpha * alpha_of(d, col), b or blend, depth_guard)

    draw_movie(d['root'], (1.0, 0.0, 0.0, 1.0, 0.0, 0.0), 1.0, 0)
    return canvas


def scene_rows(img, fill=0.9, min_rows=240):
    """(first, last + 1) of the longest run of rows that are >= fill opaque: the scene itself, without layers parked below it.
    None when there is no such run (an effect-only layer such as falling snow)."""
    a = img.getchannel('A')
    W, H = img.size
    px = a.load()
    best = (0, 0)
    start = None
    for y in range(H + 1):
        full = y < H and sum(1 for x in range(0, W, 4) if px[x, y] > 200) >= fill * len(range(0, W, 4))
        if full and start is None:
            start = y
        elif not full and start is not None:
            if y - start > best[1] - best[0]:
                best = (start, y)
            start = None
    if best[1] - best[0] < min_rows:
        return None
    return best


def crop_scene(img):
    rows = scene_rows(img)
    return rows and img.crop((0, rows[0], img.width, rows[1]))


def main():
    src, out = sys.argv[1], sys.argv[2]
    ids = sys.argv[3:]
    os.makedirs(out, exist_ok=True)
    if not ids:
        ids = sorted(f[len('bg_battle_'):-4] for f in os.listdir(src) if f.startswith('bg_battle_') and f.endswith('.lwf'))
    ok = bad = skipped = 0
    done = []
    os.makedirs(os.path.join(out, 'thumb'), exist_ok=True)
    for i in ids:
        lwf, png = os.path.join(src, f'bg_battle_{i}.lwf'), os.path.join(src, f'bg_battle_{i}.png')
        if not (os.path.exists(lwf) and os.path.exists(png)):
            continue
        try:
            d = load(lwf)
            img = crop_scene(render(d, Image.open(png).convert('RGBA')))
            if img is None:
                skipped += 1
                continue
            img = img.convert('RGB')
            img.save(os.path.join(out, f'bg_battle_{i}.webp'), quality=85, method=6)
            img.resize((256, round(256 * img.height / img.width)), Image.Resampling.LANCZOS).save(
                os.path.join(out, 'thumb', f'bg_battle_{i}.webp'), quality=80, method=6)
            done.append(i)
            ok += 1
        except Exception as e:   # one broken stage must not stop the rest
            print(f'{i}: {e}')
            bad += 1
    if len(sys.argv) <= 3:   # full run: the picker's list
        json.dump({'ids': done}, open(os.path.join(out, 'bg_list.json'), 'w'), separators=(',', ':'))
    print(f'rendered {ok}, effect-only skipped {skipped}, failed {bad}')


if __name__ == '__main__':
    main()
