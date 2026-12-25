"""Which units / equips / materials exist on only one server (dlc/v2_servers.json).

The site reads this small index so the EN | JP server switch knows, before it switches, whether the
open unit or equip exists on the other server (no need to download the other server's detail JSON).

    {"units":  {"jpOnly": [base, ...], "glOnly": [base, ...]},
     "equips": {"jpOnly": [base, ...], "glOnly": [base, ...], "pairs": [[jp base, gl base], ...]},
     "mats": {...}, "mystika": {...}}   item ids of the Items tab's Materials and Mystika

Bases are the family / base ids the V2 tabs use (unitsv2_detail keys, equipsv2_detail equips[].b).
Run after build_unitsv2_detail.py / build_equipsv2_detail.py and build_items_detail.py (they call it at the end).
"""
import json
import os
import re

GS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GS, 'dlc', 'v2_servers.json')


def _load(region, name):
    path = os.path.join(GS, 'dlc', region, '_DATABASE', 'others', name)
    if not os.path.exists(path):
        return None
    with open(path, encoding='utf-8') as f:
        return json.load(f)


# The same equip under two ids, JP base -> GL base. Global gave 5231-5234 to its Slime EV equips (not on JP), so the
# Fate/kaleid gear JP has there got new ids. build_equipsv2_en.py says when a new pair turns up (same picture).
GL_EQUIP = {5231: 5259, 5232: 5260, 5233: 5261, 5234: 5262}


def gl_equip(base):
    """JP equip base id -> the same equip's Global base id"""
    return GL_EQUIP.get(int(base), int(base))


def gl_skill(sid):
    """JP skill id -> Global skill id: an equip's own skills are 30<base id><nnn>"""
    m = re.fullmatch(r'30(\d{4})(\d{3})', str(sid))
    return int(f'30{gl_equip(m[1]):04d}{m[2]}') if m else sid


JA = re.compile(r'[\u3040-\u30ff\u4e00-\u9fff]')


# Items tab categories whose ids mean the same item on both servers (event items, tickets ... reuse theirs)
ITEM_K = {'mats': 'mat', 'mystika': 'crest'}
# the same material under two ids: the Slime crossover gem (same picture, both raise a Slime unit's LUCK by 1)
GL_MAT = {500012: 500011}


def _bases(kind, region):
    if kind in ITEM_K:
        d = _load(region, 'items_detail.json')
        return None if d is None else {int(x['id']) for x in d['items'] if x['k'] == ITEM_K[kind]}
    if kind == 'units':
        d = _load(region, 'unitsv2_detail.json')
        if d is None:
            return None
        # Global's DB ships some units before release, still with their Japanese name: not out on Global yet
        # (105... ids are story NPCs, never released: left as they are)
        return {int(k) for k, u in d.items()
                if region != 'Global' or '_105' in str(u.get('Unit ID', '')) or not JA.search(str(u.get('Name', '')))}
    d = _load(region, 'equipsv2_detail.json')
    return None if d is None else {int(e['b']) for e in d.get('equips', [])}


def main():
    out = {}
    for kind in ('units', 'equips', *ITEM_K):
        gl, jp = _bases(kind, 'Global'), _bases(kind, 'Japan')
        if gl is None or jp is None:
            print(f'v2_servers: {kind} detail missing for a server, skipped')
            return
        same = {'equips': GL_EQUIP, 'mats': GL_MAT}.get(kind, {})
        pairs = {j: g for j, g in same.items() if j in jp and g in gl}
        only = {j for j in jp if pairs.get(j, j) not in gl}
        if kind in ITEM_K:   # leftovers in JP's data (no drop, shop or use anywhere) are not "on JP" either
            only &= {int(x['id']) for x in _load('Japan', 'items_detail.json')['items']
                     if x['k'] == ITEM_K[kind] and (x['src'] or x['use'])}
        out[kind] = {'jpOnly': sorted(only),
                     'glOnly': sorted(gl - {pairs.get(j, j) for j in jp})}
        if pairs:
            out[kind]['pairs'] = [[j, g] for j, g in pairs.items()]
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(out, f, separators=(',', ':'))
    print('v2_servers: ' + ', '.join(f"{k} {len(v['jpOnly'])} JP-only / {len(v['glOnly'])} GL-only" for k, v in out.items())
          + f' -> {OUT}')


if __name__ == '__main__':
    main()
