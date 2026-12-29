"""Export the moving parts of the game's battlefields (clouds, crowds, water, lights ...) for the website.

render_stage_bg.py saves frame 0 of each stage as a picture. This writes what is needed to play the stage:
  <out>/anim/bg_battle_<id>.webp   the texture atlas
  <out>/anim/bg_battle_<id>.json   {fps, w, h (the scene, as cropped in the picture), top (rows cropped above it),
     tex: [w, h], frag: [[u, v, w, h, rotated, x, y], ...],
     obj: [[0, fragment, a, b, c, d, tx, ty] picture | [1, movie], ...], graphics are split into one-frame movies
     mov: [[frames, tracks, actions], ...], root: movie}
  track  = [depth, obj, blend, first frame, last frame, channels]; channels = a b c d tx ty alpha, colour multiply r g b,
           colour add r g b; each a number or [frame, value, frame, value ...] (linear in between); trailing defaults left out;
           blend: 0 = like the parent, 1 add, 5 multiply, 6 screen, 7 subtract
  actions = {frame: [["stop"] | ["play"] | ["goto", frame] | ["rand", range, from], ...]}
and adds "anim": [ids] and "same" to <out>/bg_list.json. Played by js/stagebg.js on the website.

  python tools/export_stage_anim.py <src stage dir with .lwf + .png + .lua> <out scene dir> [id ...]
"""
import hashlib
import json
import os
import re
import struct
import sys
from multiprocessing import Pool

from PIL import Image

import render_stage_bg as R

DEFAULT = [1, 0, 0, 1, 0, 0, 1, 1, 1, 1, 0, 0, 0]
TOL = [0.0015, 0.0015, 0.0015, 0.0015, 0.2, 0.2, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01]


def num(v, tol):
    v = round(v, 1 if tol > 0.1 else 4 if tol < 0.005 else 3)
    return int(v) if v == int(v) else v


def fit(vals, f0, tol):
    """The per-frame values as few straight lines: a number, or [frame, value, ...]."""
    if max(vals) - min(vals) <= tol / 2:
        return num(vals[0], tol)
    out, i, n = [f0, num(vals[0], tol)], 0, len(vals)
    while i < n - 1:
        # widest slope range that keeps every value so far within tol
        lo, hi, j, best = -1e18, 1e18, i + 1, i + 1
        while j < n:
            s = (vals[j] - vals[i]) / (j - i)
            if lo <= s <= hi:
                best = j
            lo, hi = max(lo, (vals[j] - tol - vals[i]) / (j - i)), min(hi, (vals[j] + tol - vals[i]) / (j - i))
            if lo > hi:
                break
            j += 1
        out += [f0 + best, num(vals[best], tol)]
        i = best
    return out


def colour(d, cid):
    if cid is None:
        return DEFAULT[6:]
    if not cid & R.MATRIX_FLAG:
        return [d['alphaTransform'][cid][0]] + DEFAULT[7:]
    mr, mg, mb, ma, ar, ag, ab, _aa = d['colorTransform'][cid & 0x7fffffff]
    return [ma, mr, mg, mb, ar, ag, ab]


def convert(d, code, fps, lua):
    objs, okey, movies, mkey = [], {}, [], {}

    def add_obj(o):
        k = tuple(o)
        if k not in okey:
            okey[k] = len(objs)
            objs.append(o)
        return okey[k]

    def bitmap(mid, frag):   # None: fragment -1 = no picture
        return None if frag < 0 else add_obj([0, frag] + [num(v, 0.0015) for v in R.mat_of(d, mid)])

    def obj_of(obj_id):
        t, oid = d['objectData'][obj_id]
        if t in (R.BITMAP, R.BITMAPEX):
            return bitmap(*d['bitmap' if t == R.BITMAP else 'bitmapEx'][oid][:2])
        if t == R.GRAPHIC:
            k = ('g', oid)
            if k not in mkey:
                mkey[k] = len(movies)
                off, n = d['graphic'][oid]
                movies.append([1, [[i, bitmap(*d['bitmap' if g[0] == 0 else 'bitmapEx'][g[1]][:2]), 0, 0, 0, []]
                                   for i, g in enumerate(d['graphicObject'][off:off + n])
                                   if g[0] in (0, 1) and d['bitmap' if g[0] == 0 else 'bitmapEx'][g[1]][1] >= 0], {}])
            return add_obj([1, mkey[k]])
        if t in (R.MOVIE, R.ATTACHEDMOVIE):
            return add_obj([1, movie(oid)])
        return None

    def action(aid, labels):
        o, n = d['animation'][aid]
        b, i, out = code[o:o + n], 0, []
        while i < len(b):
            op = b[i]
            i += 1
            arg = struct.unpack_from('<i', b, i)[0] if op in (5, 6, 8, 9) else None
            i += 4 if arg is not None else 0
            if op == 7:   # set target: not used by the stages
                i += 4 + 4 * struct.unpack_from('<i', b, i)[0]
            if op in (1, 2):
                out.append(['play' if op == 1 else 'stop'])
            elif op == 5:
                out.append(['goto', arg])
            elif op == 6 and arg in labels:
                out.append(['goto', labels[arg]])
            elif op == 9 and d['strings'][arg] in lua:   # a script: jump to a random frame
                out.append(['rand', *lua[d['strings'][arg]]])
        return out

    def movie(mid):
        if mid in mkey:
            return mkey[mid]
        me = mkey[mid] = len(movies)
        movies.append(None)
        _dep, loff, ln, foff, frames, _ce, _cn = d['movie'][mid]
        labels = {s: f for s, f in d['label'][loff:loff + ln]}
        tracks, live, acts = [], {}, {}
        for f in range(frames):
            coff, n = d['frame'][foff + f]
            now = {}
            for ct, cid in d['control'][coff:coff + n]:
                pmat = col = pblend = None
                if ct == R.MOVE:
                    pid = cid
                elif ct == R.MOVEM:
                    pid, pmat = d['controlMoveM'][cid]
                elif ct == R.MOVEC:
                    pid, col = d['controlMoveC'][cid]
                elif ct == R.MOVEMC:
                    pid, pmat, col = d['controlMoveMC'][cid]
                elif ct == R.MOVEMCB:
                    pid, pmat, col, pblend = d['controlMoveMCB'][cid]
                else:
                    a = action(cid, labels)
                    if a:
                        acts.setdefault(str(f), []).extend(a)
                    continue
                v0, obj, _i, m0 = d['place'][pid]
                now[v0 & 0xffffff] = (obj, v0 >> 24 if pblend is None else pblend,
                                      list(R.mat_of(d, m0 if pmat is None else pmat)) + list(colour(d, col)))
            for dep in list(live):
                if dep not in now or now[dep][:2] != tuple(live[dep][1:3]):
                    tracks.append(live.pop(dep))
            for dep, (obj, bl, vals) in now.items():
                live.setdefault(dep, [dep, obj, bl, f, []])[4].append(vals)
        tracks += live.values()
        out = []
        for dep, obj, bl, f0, rows in sorted(tracks, key=lambda t: (t[0], t[3])):
            o = obj_of(obj)
            if o is None or not any(r[6] > 0.004 for r in rows):
                continue
            ch = [fit([r[c] for r in rows], f0, TOL[c]) for c in range(13)]
            while ch and ch[-1] == DEFAULT[len(ch) - 1]:
                ch.pop()
            out.append([dep, o, bl, f0, f0 + len(rows) - 1, ch])
        movies[me] = [frames, out, acts]
        return me

    root = movie(d['root'])
    moving = any(m[0] > 1 and (len({t[3] for t in m[1]}) > 1 or any(isinstance(c, list) for t in m[1] for c in t[5])) for m in movies)
    return {'fps': fps, 'obj': objs, 'mov': movies, 'root': root}, moving


def one(job):
    src, out, i = job
    try:
        p = os.path.join(src, f'bg_battle_{i}')
        b, d = open(p + '.lwf', 'rb').read(), R.load(p + '.lwf')
        if len(d['texture']) > 1:
            return i, 'more than one atlas'
        if max(m[4] for m in d['movie']) < 2:
            return i, 'still'
        fps = struct.unpack_from('<6i', b, 8)[2]
        s0, s1 = (struct.unpack_from('<2i', b, 32 + 8 * k)[1] for k in (0, 1))
        base = 32 + 8 * len(R.SECTIONS) + 4 + s0
        lua = {}
        if os.path.exists(p + '.lua'):
            t = open(p + '.lua', encoding='utf-8', errors='replace').read()
            for n, r, f in re.findall(r'\.(\w+) = function\(self\)(?:(?!\nend).)*?gotoAndPlay\(math\.floor\(\(math\.random\(\)\*(\d+)\)\+(\d+)\)\)', t, re.S):
                lua[n] = [int(r), int(f)]
        atlas = Image.open(p + '.png').convert('RGBA')
        data, moving = convert(d, b[base:base + s1], fps, lua)
        if not moving:
            return i, 'still'
        rows = R.scene_rows(R.render(d, atlas))
        if rows is None:
            return i, 'effect only'
        data.update(w=d['w'], h=rows[1] - rows[0], top=rows[0], tex=list(atlas.size),
                    frag=[[u, v, w, h, rot, x, y] for _s, _t, rot, x, y, u, v, w, h, _ow, _oh in d['textureFragment']])
        o = os.path.join(out, 'anim', f'bg_battle_{i}')
        if not os.path.exists(o + '.webp') or not os.path.getsize(o + '.webp') or os.path.getmtime(o + '.webp') < os.path.getmtime(p + '.png'):
            atlas.save(o + '.webp', quality=82, method=6)
        json.dump(data, open(o + '.json', 'w'), separators=(',', ':'))
        return i, os.path.getsize(o + '.webp'), os.path.getsize(o + '.json')
    except Exception as e:   # one broken stage must not stop the rest
        return i, f'failed: {e!r}'


def main():
    src, out, ids = sys.argv[1], sys.argv[2], sys.argv[3:]
    lst = os.path.join(out, 'bg_list.json')
    meta = json.load(open(lst))
    os.makedirs(os.path.join(out, 'anim'), exist_ok=True)
    with Pool(4) as pool:
        res = pool.map(one, [(src, out, i) for i in ids or meta['ids']], chunksize=1)
    ok = [r for r in res if len(r) == 3]
    for r in res:
        if len(r) == 2 and r[1] not in ('still',):
            print(*r)
    if not ids:
        # stages that are exact copies of an earlier one: its files are used for them ("same": {id: earlier id})
        meta['anim'], meta['same'], first = [r[0] for r in ok], {}, {}
        for i in meta['anim']:
            fs = [os.path.join(out, 'anim', f'bg_battle_{i}.{x}') for x in ('webp', 'json')]
            j = first.setdefault(tuple(hashlib.md5(open(f, 'rb').read()).hexdigest() for f in fs), i)
            if j != i:
                meta['same'][i] = j
                for f in fs:
                    os.remove(f)
        json.dump(meta, open(lst, 'w'), separators=(',', ':'))
    print(f'moving {len(ok)} of {len(res)}; atlases {sum(r[1] for r in ok) / 1e6:.1f} MB, data {sum(r[2] for r in ok) / 1e6:.1f} MB')
    print('biggest data:', sorted(((r[2] // 1024, r[0]) for r in ok), reverse=True)[:6])


if __name__ == '__main__':
    main()
