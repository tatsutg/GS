"""
Build dlc/Global/_DATABASE/others/equipsv2_detail.json for the website's Equips V2 tab.

Reads the decrypted GL DB exports in dlc/Global/_DATABASE/{others,data1}/*.json and
writes one record per equip family (keyed by base_item_id). Each record has a
row shaped like the Equips sheet (so the site's Equip Info popup can show it
as-is) plus the extra data the sheet does not have:
  - every enhance stage (+0 .. +10): stats, skill, abilities, enhance cost
  - limit break: copies needed per LB and CT per LB
  - sell price (coin / orb)
  - where to get it (event drops, quest rewards, event shops, crafting)

Runs automatically: .github/workflows/build-equipsv2.yml (on push of the DB
files it reads). Manual run from the repo root:
    python tools/build_equipsv2_detail.py [output-path]
"""
import json
import os
import re
import sys
from datetime import date
from collections import defaultdict

from equip_fx import effects

HERE = os.path.dirname(os.path.abspath(__file__))
GS = os.path.dirname(HERE)
REGION = os.environ.get('GS_REGION', 'Global')  # 'Global' or 'Japan'
GL = os.path.join(GS, 'dlc', REGION, '_DATABASE')
SRC = os.path.join(GL, 'others')
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(SRC, 'equipsv2_detail.json')

RAW = 'https://raw.githubusercontent.com/tatsutg/GS/main/dlc/'
TYPE = {1: 'Physical', 2: 'Magical', 3: 'Defense', 4: 'Healing', 5: 'Support'}
# orb_shop_master.shop_type
SHOP = {1: 'Alch Shop', 2: 'Alchemist (True Equip exchange)', 3: 'Material exchange', 6: 'Exchange'}
JP = re.compile(r'[぀-ヿ一-鿿]') if REGION == 'Global' else re.compile(r'(?!)')  # on Japan, names ARE Japanese: never drop them


def load(name, folder='others'):
    with open(os.path.join(GL, folder, name + '.json'), encoding='utf-8') as f:
        return json.load(f)


def other_album():
    """base ids with an album number on the other server"""
    path = os.path.join(GS, 'dlc', 'Japan' if REGION == 'Global' else 'Global', '_DATABASE', 'others', 'item_master.json')
    if not os.path.exists(path):
        return set()
    with open(path, encoding='utf-8') as f:
        return {x['base_item_id'] for x in json.load(f) if x.get('album_id')}


def clean(text):
    """Sheet text is one line; the site re-breaks sentences itself."""
    if not text or text == 'None':
        return ''
    return re.sub(r'\s*\n\s*', ' ', str(text)).strip()


def release_map():
    """stage image id -> release date from release_dates.json (hand-kept, no Google Sheet):
    the 'gl' date on the Global build, the 'jp' date on the Japan build. A value may carry the time
    ('2026-11-06 15:00', the server's own clock): then 'rel' is an exact timestamp (see stamp()).
    True equips: the day their Alchemist exchange opened (true_shop_dates()) wins."""
    path = os.path.join(GS, 'release_dates.json')
    if not os.path.exists(path):
        return true_shop_dates()
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    section = data.get('equips', {})
    key = 'gl' if REGION == 'Global' else 'jp'
    out = {int(k): stamp(v[key], REGION) for k, v in section.items() if isinstance(v, dict) and v.get(key)}
    return {**{k: v for k, v in out.items() if v}, **true_shop_dates()}


def true_shop_dates():
    """True equips: stage image id -> exact start of their row in the Alchemist's True Equip exchange, which opens with
    their unit. The first banner can be a rerun a year later (True "Traumerei": Dec 17, 2025, banner Jan 1, 2027).
    Rows from 2016-01-01 are 'always open', not a date."""
    base = {i['id']: i['base_item_id'] for i in load('item_master') if i.get('limited_id') in (6, 7)}
    out = {}
    for o in load('orb_shop_master'):
        s = str(o.get('start_at') or '').replace(' ', 'T')
        if o.get('object_type') == 8 and o['object_id'] in base and s > '2016-01-02':
            k = int(f"1{base[o['object_id']]:04}1")   # item_thumbnail_<k>
            out[k] = min(s, out.get(k, s))
    return out


def stamp(v, region):
    """A release_dates.json value -> what the site gets in 'rel':
    'YYYY-MM-DD' stays a day; 'YYYY-MM-DD HH:MM' becomes 'YYYY-MM-DDTHH:MM:00+09:00' (jp: JST) or the Pacific
    offset of that day (gl: -08:00 PST / -07:00 PDT, US rule: 2nd Sunday of March to 1st Sunday of November)."""
    v = str(v or '').strip()
    m = re.match(r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{1,2}):(\d{2}))?$', v)
    if not m:
        return ''
    y, mo, d = int(m[1]), int(m[2]), int(m[3])
    if m[4] is None:
        return f'{y:04d}-{mo:02d}-{d:02d}'
    h, mi = int(m[4]), int(m[5])
    if region == 'Japan':
        off = '+09:00'
    else:
        def sunday(month, nth):   # day of the nth Sunday of that month
            first = date(y, month, 1)
            return 1 + (6 - first.weekday()) % 7 + 7 * (nth - 1)
        start, end = (3, sunday(3, 2), 2), (11, sunday(11, 1), 2)
        off = '-07:00' if start <= (mo, d, h) < end else '-08:00'
    return f'{y:04d}-{mo:02d}-{d:02d}T{h:02d}:{mi:02d}:00{off}'


def num(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return 0


def secs(ms):
    v = num(ms) / 100
    return int(v) if v == int(v) else round(v, 1)


def main():
    items = load('item_master')
    rel_by_id = release_map()  # stage image id -> sheet release date (GL on Global, JP on Japan)
    skills = {s['id']: s for s in load('skill_master')}
    fx = defaultdict(list)
    fx_row = {}
    for row in load('skill_effect_master'):
        if row.get('skill_id'):
            fx[row['skill_id']].append(row['id'])
            fx_row[row['id']] = row
    for v in fx.values():
        v.sort()
    rel = defaultdict(list)          # item id -> [relation rows]
    for r in load('skill_relation_master'):
        if r.get('relation_type') == 1:
            rel[r['relation_id']].append(r)
    mats = {m['id']: m for m in load('material_master')}
    evo = {e['base_item_id']: e for e in load('item_evolution_master')}
    lbexp = defaultdict(dict)
    for r in load('item_limitbreak_exp_master', 'data1'):
        lbexp[r['exp_id']][r['level']] = r['exp']
    tag_name = {t['id']: t['name'] for t in load('tag_master', 'data1')}

    # ---- sources ----
    dungeons = load('dungeon_master')
    dname = {d['id']: d['name'] for d in dungeons}
    ev_name = {}
    ev_start = {e['id']: str(e.get('start_at') or '') for e in load('event_master')}
    for d in sorted(dungeons, key=lambda d: d['id']):
        if d['event_id'] and d['name'] and not JP.search(d['name']):
            ev_name.setdefault(d['event_id'], d['name'])
    ev_items = {e['id']: e['name'] for e in load('event_item_master')}
    src = defaultdict(list)          # base_item_id -> [source]
    seen = set()

    def add(base, kind, name, detail='', dungeon=0):
        key = (base, kind, name, detail)
        if base and name and key not in seen:
            seen.add(key)
            row = {'t': kind, 'n': name, 'd': detail}
            if dungeon:
                row['q'] = dungeon      # dungeon id: the site shows its banner and opens its quest popup
            src[base].append(row)

    id2base = {x['id']: x['base_item_id'] for x in items}
    for d in dungeons:
        try:
            dd = json.loads(d['drop_up_item_dict'] or '{}')
        except (TypeError, ValueError):
            dd = {}
        for b in dd:
            add(num(b), 'drop', d['name'], 'Event quest drop', num(d['id']))
    for q in load('quest_master'):
        place = dname.get(num(q.get('dungeon_id')), '')
        for k in ('questmission1', 'questmission2', 'questmission3', 'complete'):
            if q.get(k + '_reward_type') in (7, 8):
                b = id2base.get(num(q.get(k + '_reward_id')))
                what = 'Clear reward' if k == 'complete' else 'Mission reward'
                add(b, 'quest', f"{place} > {q['name']}" if place and place != q['name'] else q['name'], what, num(q.get('dungeon_id')))
    raids = {r['event_id'] for r in load('raid_master', 'data4')}
    sold_at = defaultdict(set)   # base id -> events whose exchange has it
    for s in load('event_shop_master'):
        if s['object_type'] in (7, 8):
            b = id2base.get(s['object_id'])
            sold_at[b].add(s['event_id'])
            cur = ev_items.get(s['need_item_id'], '')
            where = ev_name.get(s['event_id']) or ('Raid exchange' if s['event_id'] in raids else 'Event shop')
            add(b, 'shop', where, f"{s['need_count']:,} × {cur}" if cur else f"{s['need_count']:,} event items")
    for s in load('orb_shop_master'):
        if s['object_type'] in (7, 8):
            b = id2base.get(s['object_id'])
            shop = SHOP.get(s['shop_type'], 'Shop')
            cost = ''
            if s['need_type1'] == 18:
                cost = f"{s['need_value1']:,} Alch"
            elif s['need_type1'] == 25:
                cost = f"{s['need_value1']:,} Rainbow Gems"
            add(b, 'craft' if s['shop_type'] == 2 else 'shop', shop, cost)

    # ---- families ----
    fam = defaultdict(list)
    for x in items:
        if x['is_material'] == 0 and x['type'] in TYPE and x['evolution_stage'] != 99:
            fam[x['base_item_id']].append(x)

    # Shared tables keep the file small: many equips use the same abilities / materials.
    S = {}     # skill id -> [name, text, break, fx ids]
    M = {}     # material id -> name

    def skill_ref(sid):
        if sid and sid not in S:
            s = skills.get(sid) or {}
            S[sid] = [clean(s.get('name')), clean(s.get('description')), num(s.get('break_value')), fx.get(sid, [])]
        return sid

    def passives_of(iid):
        """Abilities of one stage's item row: one per name (highest Lv), in the game's order."""
        best = {}
        for r in sorted(rel.get(iid, []), key=lambda r: r['id']):
            s = skills.get(r['skill_id'])
            if not s or not s.get('name'):
                continue
            key = re.sub(r'\s*Lv\.?\s*\d+$', '', s['name'])
            if key not in best or r['skill_id'] > best[key]:
                best[key] = r['skill_id']
        return [skill_ref(v) for v in best.values()]

    rand_pool = defaultdict(list)   # base id -> the 6 abilities a crafted equip can roll, in the game's order
    for r in sorted(load('skill_rand_relation_master', 'data2'), key=lambda r: r['id']):
        if r['relation_type'] == 1 and r['skill_id'] in skills:
            rand_pool[r['relation_id']].append(r['skill_id'])

    # crafted equips (EV ...): item_recipe_master rows whose first ingredient is an equip (type 8, the precursor at
    # max level and max limit break). The crafted item is already max, so it has no enhance / limit break of its own.
    base_of = {x['id']: x['base_item_id'] for x in items}
    craft = {}
    for r in load('item_recipe_master', 'data2'):
        if num(r.get('material_1_type')) != 8:
            continue
        ing = []
        for i in range(1, 6):
            t, mid, val = num(r.get(f'material_{i}_type')), num(r.get(f'material_{i}_item_id')), num(r.get(f'material_{i}_item_value'))
            if not (mid and val):
                continue
            if t == 8:
                ing.append(['e', base_of.get(mid, mid), val])
            else:
                M[mid] = clean(mats.get(mid, {}).get('name')) or str(mid)
                ing.append(['m', mid, val])
        craft[r['created_item_id']] = [num(r.get('need_coin')), ing]

    there = other_album()
    out = []
    for base, xs in fam.items():
        xs.sort(key=lambda r: (r['evolution_stage'], r['id']))
        by_stage = {}
        for x in xs:
            by_stage.setdefault(x['evolution_stage'], x)
        top = by_stage[max(by_stage)]
        first = by_stage[min(by_stage)]
        name = clean(top['name'])
        if not name or JP.search(name) or max(by_stage) < 5:
            continue   # enemy-only / test items
        # The other server's equip, only a leftover row here: no album number, no source and no release date on this
        # server (JP 5166 / 5167 Miku, marked "overseas" in JP's data; Global 1056 Soaring Z)
        if base in there and not any(x['album_id'] for x in xs) and not src.get(base) \
                and not any(x['image_id'] in rel_by_id for x in xs):
            print(f'not on {REGION}: {base} {name}')
            continue
        # stage row: [stage, item id, image id, HP, ATK, DEF, skill id, [ability ids], sell coin, sell orb, enhance cost]
        # enhance cost (to reach the next stage): [coin, [[material id, count], ...]] or 0 at max
        stages = []
        for s, x in sorted(by_stage.items()):
            e = evo.get(x['id'])
            cost = 0
            if e and e.get('next_item_id'):
                m = []
                for i in range(1, 6):
                    mid, val = num(e.get(f'material_{i}_item_id')), num(e.get(f'material_{i}_item_value'))
                    if mid and val:
                        M[mid] = clean(mats.get(mid, {}).get('name')) or str(mid)
                        m.append([mid, val])
                cost = [num(e.get('need_coin')), m]
            stages.append([s, x['id'], x['image_id'], num(x['hitpoint']), num(x['offence']), num(x['defence']),
                           skill_ref(x['item_skill_id']), passives_of(x['id']), num(x['coin']), num(x['orb']), cost])
        exp = lbexp.get(top['limit_break_exp_id'], {})
        per = max(1, num(top['for_limit_break_exp']))
        copies = [-(-exp[l] // per) for l in sorted(exp)] if len(exp) > 1 else []
        ct_max, ct_min = num(top['max_limitbreak_cooltime']), num(top['min_limitbreak_cooltime'])
        n = max(1, len(copies) - 1)
        cts = [secs(ct_max - (ct_max - ct_min) * i / n) for i in range(len(copies))] if copies else [secs(ct_min or ct_max)]
        try:
            tags = json.loads(top['tags'] or '[]')
        except (TypeError, ValueError):
            tags = []
        try:
            true_units = json.loads(top['true_unit_ids'] or '[]')
        except (TypeError, ValueError):
            true_units = []
        rec = {
            'b': base, 'n': name, 'r': top['rarity'], 't': TYPE[top['type']],
            'lore': clean(first['description']) or clean(top['description']),
            'tags': tags, 'true': true_units,
            'st': stages,
            'lb': [copies, cts],
            # True equips never drop: drop_up_item_dict lists them as drop-rate boosters for the event
            # (the free normal version is the one that drops), so keep only their exchange sources
            'src': [x for x in src.get(base, []) if not (true_units and x['t'] == 'drop')],
        }
        # release date from the sheet: earliest dated stage of the family (GL date on Global, JP on Japan).
        # The sheet's Equip ID is the stage IMAGE id (stages row index 2), not the item id.
        # craft: [Gren, [['e', precursor equip base id, count] | ['m', material id, count], ...]]
        cr = next((craft[x[1]] for x in stages if x[1] in craft), None)
        if cr:
            rec['craft'] = cr
        if base in rand_pool:   # crafting rolls one of these as a 2nd ability (same ids as in the stage rows)
            rec['rand'] = [skill_ref(k) for k in rand_pool[base]]
        top_skill = stages[-1][6]   # what the skill does, for Similar (js/equipsim.js)
        rec['fx'] = effects([fx_row[i] for i in fx.get(top_skill, [])], num((skills.get(top_skill) or {}).get('element')))
        # how: where it comes from, by item_master.limited_id. 1 / 4 = equip summons (standard or seasonal / crossover),
        # 6 / 7 = True equips, the rest is farmed or exchanged; the game's sell price agrees (5 star: 300 vs 10).
        # std / sea / col = gacha, fsea / fcol = free seasonal / crossover, true; left out = plain free.
        lim = top['limited_id']
        season = any(12801 <= t <= 12804 for t in tags)  # tag_master: Valentine, Summer, Halloween, Holiday
        if lim in (6, 7):
            rec['how'] = 'true'
        elif lim in (1, 4):
            rec['how'] = 'col' if lim == 4 else 'sea' if season else 'std'
        elif lim == 5 or base >= 5000:  # 5000+ = crossover equips (their crafted EV ones have limited_id 0)
            rec['how'] = 'fcol'
        elif season:
            rec['how'] = 'fsea'
        rels = [rel_by_id[st[2]] for st in stages if st[2] in rel_by_id]
        if rels:
            rec['rel'] = min(rels)
        elif REGION == 'Japan' and sold_at[base] and sold_at[base] <= raids and all(x['n'] == 'Raid exchange' for x in rec['src']):
            # only ever sold in raids: out when the first of them opened. Not on Global: its raids bring back older
            # equips. Keep the date in release_dates.json too, so it stays when the game drops an old raid's rows
            at = min((ev_start[e] for e in sold_at[base] if ev_start.get(e)), default='')
            if at:
                rec['rel'] = at.replace(' ', 'T')
        out.append(rec)
    out.sort(key=lambda r: r['b'])
    # ability icon per ability id (stage row index 7 lists them): skill_master.tumbnail_name1, a file in
    # dlc/<region>/ability/thumbnail. By id, so JP names and abilities sharing a name still get the right icon.
    ab_icons = {}
    for rec in out:
        for st in rec['st']:
            for pid in (st[7] or []) + rec.get('rand', []):
                pic = (skills.get(pid) or {}).get('tumbnail_name1')
                if pic and pic != 'None':
                    ab_icons[str(pid)] = pic
    # Ultra Relic abilities: the text has {v1:.1f} / {t2:.1f} slots, filled per ability level from
    # skill_effect_master sacred_item_effect_formula (value) / _time_formula (seconds), x = level - 1
    # (x = 0 gives the in-game Lv1 numbers; effect_value is not always right). Per effect, in fx order.
    sacred = {}
    for sid, row in S.items():
        if '{' not in row[1]:
            continue
        f = []
        for eid in row[3]:
            e = fx_row.get(eid) or {}
            vf, tf = e.get('sacred_item_effect_formula'), e.get('sacred_item_effect_time_formula')
            f.append([vf if vf not in (None, 'None') else str(e.get('effect_value', 0)),
                      tf if tf not in (None, 'None') else str(e.get('effect_time', 0))])
        sacred[str(sid)] = f
    data = {
        'raw': RAW, 'types': TYPE,
        'sacred': sacred,
        'skills': {str(k): v for k, v in S.items()},
        'mats': {str(k): v for k, v in M.items()},
        'tagNames': {str(k): v for k, v in tag_name.items()},
        'abIcons': dict(sorted(ab_icons.items())),
        'equips': out,
    }
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(out)} equips, {len(S)} skills -> {OUT} ({os.path.getsize(OUT) // 1024} KB)')

    # Equip ability icons for every equip popup (sheet and V2): ability name -> file in dlc/ability/thumbnail
    # (skill_master.tumbnail_name1 of every ability that an equip item has). Small, so the site loads it at start.
    icons = {}
    item_ids = {x['id'] for x in items}
    for iid, rows in rel.items():
        if iid not in item_ids:
            continue
        for r in rows:
            s = skills.get(r['skill_id']) or {}
            name, pic = clean(s.get('name')), s.get('tumbnail_name1')
            if name and pic and pic != 'None':
                icons.setdefault(name, pic)
    icon_out = os.path.join(os.path.dirname(OUT), 'ability_icons.json')
    with open(icon_out, 'w', encoding='utf-8') as f:
        json.dump(dict(sorted(icons.items())), f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(icons)} ability icons -> {icon_out}')

    # The GL/JP art-split manifest (gl_items.json) is a Global-only artifact; the site reads it to resolve
    # equip art per file. Building for Japan reuses it, so skip it here.
    if REGION != 'Global':
        return
    # Equip art is split by server: dlc/Japan/item has all JP art, dlc/Global/item only the GL art
    # that is missing or different in JP. The site reads this list to know which files are in Global.
    #   gl  = every file in Global/item ("detail/item_detail_152601.png", ...)
    #   jp  = those of them that also exist in Japan/item with other art (same name, different picture)
    gdir, jdir = os.path.join(GS, 'dlc', 'Global', 'item'), os.path.join(GS, 'dlc', 'Japan', 'item')
    gl, both = [], []
    for root, _, files in os.walk(gdir):
        for fn in files:
            rel = os.path.relpath(os.path.join(root, fn), gdir).replace(os.sep, '/')
            if rel.endswith('.png') and '/' in rel:
                gl.append(rel)
                if os.path.exists(os.path.join(jdir, rel)):
                    both.append(rel)
    files_out = os.path.join(gdir, 'gl_items.json')
    with open(files_out, 'w', encoding='utf-8') as f:
        json.dump({'gl': sorted(gl), 'jp': sorted(both)}, f, separators=(',', ':'))
    print(f'{len(gl)} GL item images ({len(both)} also in JP) -> {files_out}')


if __name__ == '__main__':
    main()
    # which bases exist on only one server (the site's EN | JP switch reads it)
    import build_v2_servers
    build_v2_servers.main()
