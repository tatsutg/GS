"""Fusion Equips (Fusion Craft compendium) -> dlc/<region>/_DATABASE/others/fusion_equips.json

A Fusion Equip is made at Fusion Craft from ten Mystika of the same grade. Each design has a fixed name, picture,
type, rarity and skill; its element, skill values and stats are rolled when it is made (the skill text keeps
{1} element / {2} {3} value placeholders), so the site shows those as "?".

Design id = picture id: <type 1-5><rarity 1-6><number 3 digits>000 (11001000 = Physical ★1 no.1).
Skill = skill_master 400000000 + design id; its effects = skill_effect_master rows of that skill.
Pictures: item/craft/thumbnail/item_thumbnail_<id>.png (Japan folder in the repo; same art on Global).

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
        rec = {'id': i, 'n': s['name'], 't': t, 'r': r, 'img': img, 'fx': [x for x in effects if x]}
        if not rec['fx'] and s.get('summary'):
            rec['fx'] = [text(x) for x in str(s['summary']).split('\n') if text(x)]
        if s.get('break_value'):
            rec['brk'] = s['break_value']
        out.append(rec)
    need = {c['material_rarity']: c['need_level'] for c in load('ci_craft_cond_master')}
    grades = []
    for m in load('ci_generic_material_master'):
        rng = re.search(r'★(\d)-(\d)', m['description'] or '')
        grades.append({'id': m['id'], 'n': m['name'], 'g': m['material_rarity'], 'kind': m['type'],
                       'lo': int(rng.group(1)) if rng else 0, 'hi': int(rng.group(2)) if rng else 0,
                       'lv': need.get(m['material_rarity'], 0),
                       'd': re.sub(r'\s*\n\s*', ' · ', (m['description'] or '').split('\nCrafts')[0]).strip()})
    stats = {s['rarity']: s['total_status_value'] for s in load('ci_rarity_status_val_master')}
    data = {'types': TYPES, 'equips': out, 'mystika': grades, 'stats': stats}
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(out)} fusion equips, {len(grades)} Mystika -> {OUT}')


if __name__ == '__main__':
    main()
