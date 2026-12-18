"""Fusion Equips (Fusion Craft compendium) -> dlc/<region>/_DATABASE/others/fusion_equips.json

A Fusion Equip is made at Fusion Craft from ten Mystika of the same grade. Each design has a fixed name, picture,
type, rarity and skill; its element, skill values and stats are rolled when it is made (the skill text keeps
{1} element / {2} {3} value placeholders), so the site shows those as "?".

Design id = picture id: <type 1-5><rarity 1-6><number 3 digits>000 (11001000 = Physical ★1 no.1).
Skill = skill_master 400000000 + design id; its effects = skill_effect_master rows of that skill.
Pictures: item/craft/thumbnail/item_thumbnail_<id>.png (Japan folder in the repo; same art on Global).

Special designs (type digit 6-10 = Physical..Support, ★5/★6): made only when a boss Unique Mystika (type 6 in
ci_unique_material_master: value1 type, value2 chance, value3 design id) is in the fusion and a ★5/★6 comes out.
Their name comes from that Mystika's text ("Necro Ripper"); the skill is the 5xxxxxxxx skill of that name.

Also out: brands (8, rolled; a Glyph raises one), Unique Mystika (with pictures), Mystika type weights
(each Mystika adds attack/magic/defense/recovery/buff values to a base weight of 30 per type), Talent EXP table.
Also out: Mystika grades (ci_generic_material_master: which ★ each grade crafts), the Talent level each grade
needs (ci_craft_cond_master) and total stat points per ★ (ci_rarity_status_val_master).

GS_REGION=Japan python tools/build_fusion_equips.py for the JP file.
"""
import json
import os
import re

GS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REGION = os.environ.get('GS_REGION', 'Global')
DB = os.path.join(GS, 'dlc', REGION, '_DATABASE', 'others')
OUT = os.path.join(DB, 'fusion_equips.json')
TYPES = {1: 'Physical', 2: 'Magical', 3: 'Defense', 4: 'Healing', 5: 'Support'}


def load(name):
    with open(os.path.join(DB, name + '.json'), encoding='utf-8') as f:
        return json.load(f)


def pic(i):
    for reg in (REGION, 'Japan', 'Global'):
        rel = f'{reg}/item/craft/thumbnail/item_thumbnail_{i}.png'
        if os.path.exists(os.path.join(GS, 'dlc', rel)):
            return rel
    return ''


def text(s):
    """skill text with the rolled parts as '?': {COLOR} font tags dropped, {1} element, {2} {3} values"""
    s = re.sub(r'</?Font[^>]*>', '', str(s or ''))
    s = re.sub(r' ?\{1\}(?= DMG)', '', s)   # {1} before DMG is the element (rolled): dropped; elsewhere a value
    s = re.sub(r'by \{1\}', 'by ?', s)
    return re.sub(r'\{\d\}', '?', s).strip()


def matpic(kind, i):
    for reg in (REGION, 'Japan', 'Global'):
        rel = f'{reg}/material/{kind}_{i}.png'
        if os.path.exists(os.path.join(GS, 'dlc', rel)):
            return rel
    return ''


def detail(i):
    for reg in (REGION, 'Japan', 'Global'):
        rel = f'{reg}/item/craft/detail/item_detail_{i}.png'
        if os.path.exists(os.path.join(GS, 'dlc', rel)):
            return rel
    return ''


BRAND_EN = {1: 'Astral', 2: 'Energy', 3: 'Buster', 4: 'Dominion', 5: 'Chronos', 6: 'Thanatos', 7: 'Sense', 8: 'Vital'}


def main():
    skills = {s['id']: s for s in load('skill_master')}
    fx = {}
    for e in load('skill_effect_master'):
        fx.setdefault(e.get('skill_id'), []).append(e)
    out = []
    for sid in sorted(skills):
        i = sid - 400000000
        t, r = i // 10000000, i // 1000000 % 10
        if not (10000000 <= i < 60000000 and i % 1000 == 0 and t in TYPES and 1 <= r <= 6):
            continue
        img = pic(i)
        if not img:
            continue
        s = skills[sid]
        effects = [text(e['name']) for e in sorted(fx.get(sid, []), key=lambda e: e['id']) if e.get('name')]
        rec = {'id': i, 'n': s['name'], 't': t, 'r': r, 'img': img, 'det': detail(i), 'fx': [x for x in effects if x]}
        if not rec['fx'] and s.get('summary'):
            rec['fx'] = [text(x) for x in str(s['summary']).split('\n') if text(x)]
        if s.get('break_value'):
            rec['brk'] = s['break_value']
        out.append(rec)
    # special designs: from the boss Unique Mystika that make them
    uniq = load('ci_unique_material_master')
    by_name = {}
    for sid, sk in skills.items():
        if 500000000 < sid < 600000000 and sid % 1000 == 0:
            by_name.setdefault(sk['name'], sid)
    for u in uniq:
        if u['type'] != 6:
            continue
        i = u['value3']
        t, r = i // 10000000 - 5, i // 1000000 % 10
        m = re.search(r'[「"“]([^」"”]+)[」"”]', u['description'] or '')
        sid = m and by_name.get(m.group(1))
        img = pic(i)
        if not (sid and img and t in TYPES):
            continue
        sk = skills[sid]
        effects = [text(e['name']) for e in sorted(fx.get(sid, []), key=lambda e: e['id']) if e.get('name')]
        rec = {'id': i, 'n': sk['name'], 't': t, 'r': r, 'img': img, 'det': detail(i), 'fx': [x for x in effects if x],
               'sp': [u['id'], u['name'], matpic('unique', u['id']), u['value2']]}
        if sk.get('break_value'):
            rec['brk'] = sk['break_value']
        out.append(rec)
    need = {c['material_rarity']: c['need_level'] for c in load('ci_craft_cond_master')}
    grades = []
    for m in load('ci_generic_material_master'):
        rng = re.search(r'★(\d)-(\d)', m['description'] or '')
        grades.append({'id': m['id'], 'n': m['name'], 'g': m['material_rarity'], 'kind': m['type'], 'img': matpic('generic', m['id']),
                       'w': [m['attack_value'], m['magic_value'], m['defense_value'], m['recovery_value'], m['buff_value']],
                       'lo': int(rng.group(1)) if rng else 0, 'hi': int(rng.group(2)) if rng else 0,
                       'lv': need.get(m['material_rarity'], 0),
                       'd': re.sub(r'\s*\n\s*', ' · ', (m['description'] or '').split('\nCrafts')[0]).strip()})
    stats = {s['rarity']: s['total_status_value'] for s in load('ci_rarity_status_val_master')}
    # the game's Fusion Compendium file (downloaded with the game): Glyph type (ci_brand_id), the Compendium's
    # base values (summary) and the value ranges when made (description). Missing file: skill text with '?'.
    album_path = os.path.join(GS, 'dlc', REGION, 'json', 'craft_item_album', 'craft_item_album_data.json')
    album = {a['craft_item_id']: a for a in json.load(open(album_path, encoding='utf-8'))['craft_item_album_data']} \
        if os.path.exists(album_path) else {}
    for rec in out:
        a = album.get(rec['id'])
        if a:
            rec['cv'] = [x.strip() for x in str(a['summary']).splitlines() if x.strip()]
            rec['fx'] = [text(x) for x in str(a['description']).splitlines() if text(x)]
            if a.get('ci_brand_id'):
                rec['br'] = a['ci_brand_id']
            # Specials have a fixed element: their art effect is effect_<1 Fire .. 5 Dark> (regular designs roll it)
            m = re.match(r'effect_(\d+)\.png', a.get('image_effect') or '')
            named = re.search(r'(?<!/)\b(Fire|Water|Earth|Light|Dark) DMG', ' '.join(rec['fx']))   # a few have no image_effect
            if rec.get('sp') and m and 1 <= int(m.group(1)) <= 6:
                rec['el'] = int(m.group(1)) - 1
            elif rec.get('sp') and named:
                rec['el'] = ['Fire', 'Water', 'Earth', 'Light', 'Dark'].index(named.group(1))
            # random extra skills by slot, as the game's Compendium shows them: the pattern with the most slots
            # (pattern 1 = one skill, pattern 2 = two; slot 1 is the same in both). Each [icon, text].
            pats = a.get('add_skill_pattern_list') or []
            big = max(pats, key=lambda p: len(p['group_list'])) if pats else {'group_list': []}
            slots = {g['group_no']: [[f"{REGION}/item/craft/randomskill/{e['tumbnail_name']}.png", text(e['name'])]
                                     for e in g['skill_effect_list']] for g in big['group_list']}
            if slots:
                rec['add'] = [slots[k] for k in sorted(slots)]
            if a.get('cool_time_rate_min'):
                rec['ct'] = [a['cool_time_rate_min'], a['cool_time_rate_max']]
    unique = [{'id': u['id'], 'k': u['type'], 'n': u['name'], 'd': u['description'], 'img': matpic('unique', u['id']),
               'v': [u[f'value{i}'] for i in range(1, 6)]} for u in uniq]
    brands = [{'id': b['id'], 'n': BRAND_EN.get(b['id'], b['brand_name']) if REGION == 'Global' else b['brand_name'],
               'img': next((f'{reg}/item/craft/effect/brand/{b["brand_icon"]}' for reg in (REGION, 'Japan', 'Global')
                            if os.path.exists(os.path.join(GS, 'dlc', reg, 'item', 'craft', 'effect', 'brand', b['brand_icon']))), '')}
              for b in load('ci_brand_master')]
    base = {t['type']: t['initial_weight'] for t in load('ci_type_init_master')}
    # Crests a Fusion Equip can get: crest levels (rune_master) with a craft_skill_id, whose skill_master text is the
    # Fusion version of the crest. [name, [[level, text], ...]] per crest family (rune_type_master), game order.
    def load_any(name):
        for sub in ('others', 'data1', 'data2', 'data3', 'data4', 'initial'):
            f = os.path.join(GS, 'dlc', REGION, '_DATABASE', sub, name + '.json')
            if os.path.exists(f):
                with open(f, encoding='utf-8') as fh:
                    return json.load(fh)
        return []
    rtype = {t['id']: text(t['name']) for t in load_any('rune_type_master')}
    sk = {x['id']: x for x in load('skill_master')}
    fam = {}
    for r in sorted(load_any('rune_master'), key=lambda r: (r['type_id'], r['level'], r['is_plus'])):
        d = sk.get(r.get('craft_skill_id') or 0)
        if not d:
            continue
        lv = f"Lv{r['level']}{'+' if r['is_plus'] else ''}"
        fam.setdefault(r['type_id'], [rtype.get(r['type_id']) or text(r['name']).rsplit(' Lv', 1)[0], []])[1].append([lv, text(d.get('description'))])
    crests = list(fam.values())
    data = {'types': TYPES, 'equips': out, 'mystika': grades, 'unique': unique, 'brands': brands, 'base': base, 'stats': stats, 'crests': crests}
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(out)} fusion equips, {len(grades)} Mystika -> {OUT}')


if __name__ == '__main__':
    main()
