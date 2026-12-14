"""Data Check fixes: turn a row's problems into script runs, and write the hand-kept files the Edit window changes.
No UI here (server.py runs these in a thread; the app window shows the output).

A step is a tuple the checker puts on a row:
  ('sync',)               copy the game files (art, SP art) from the game data folder        sync_dlc.py JP
  ('sprite',) ('sp',)     rebuild sprite_manifest.json / sp_manifest.json
  ('voice', base)         extract that unit's voices, rewrite voices.json, add subtitles + romaji
  ('subs',)               voice_subs_extra.py only (after subtitle English was added)
  ('en_units',) ('en_equips',)   rebuild the JP English overlays
  ('upgrade', region)     unit_upgrade.json
  ('detail', region) ('eqdetail', region) ('qdetail', region)   unitsv2_detail / equipsv2_detail (bakes release dates) / quests_detail
  ('hero', ((id, type), ...))   add the protagonist card to HERO_UNITS in WEB-DEV/js/modal.js
"""
import datetime, json, os, re, sys

APP = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(APP)
REPO = os.path.dirname(TOOLS)
GH = os.path.dirname(REPO)
MODAL = os.path.join(GH, 'WEB-DEV', 'js', 'modal.js')
INDEX = os.path.join(GH, 'WEB-DEV', 'index.html')
VOICE_REPO = os.path.join(GH, 'GS-voice')
BOSS_HAND = os.path.join(TOOLS, 'quest_boss_hand.json')    # boss placement + extra gimmicks (build_quests_detail.py)
BOSS_TEXT = os.path.join(TOOLS, 'boss_text_ja2en.json')    # boss gimmick JP -> EN
PY = os.path.join(os.path.dirname(sys.executable), 'python.exe')   # pythonw has no console output to read
if not os.path.exists(PY):
    PY = sys.executable
ORDER = ['sync', 'sprite', 'sp', 'upgrade', 'detail', 'eqdetail', 'qdetail', 'en_units', 'en_equips', 'voice', 'subs', 'hero']


def py(script, *args):
    return [PY, '-I', '-X', 'utf8', os.path.join(TOOLS, script)] + list(args)


def plan(steps):
    """steps (any order, repeats ok) -> [(title, argv list or callable, extra env)] in a safe run order"""
    got = {}
    for s in steps:
        got.setdefault(s[0], []).append(s[1:])
    out = []
    for k in ORDER:
        if k not in got:
            continue
        arg = got[k]
        if k == 'sync':
            out.append(('Copy game files (sync_dlc JP)', py('sync_dlc.py', 'JP'), {}))
        elif k == 'sprite':
            out.append(('Rebuild sprite_manifest.json', py('build_sprite_manifest.py'), {}))
        elif k == 'sp':
            out.append(('Rebuild sp_manifest.json', py('build_sp_manifest.py'), {}))
        elif k == 'upgrade':
            for reg in sorted({a[0] for a in arg}):
                out.append(('Rebuild unit_upgrade.json (%s)' % reg, py('build_unit_upgrade.py'), {'GS_REGION': reg}))
        elif k in ('detail', 'eqdetail', 'qdetail'):
            script = {'detail': 'build_unitsv2_detail.py', 'eqdetail': 'build_equipsv2_detail.py', 'qdetail': 'build_quests_detail.py'}[k]
            for reg in sorted({a[0] for a in arg}):   # Global before Japan: the JP build reads it
                out.append(('Rebuild %s (%s)' % (script[6:-3], reg), py(script), {'GS_REGION': reg}))
        elif k == 'en_units':
            out.append(('Rebuild unitsv2_en.json', py('build_unitsv2_en.py'), {}))
        elif k == 'en_equips':
            out.append(('Rebuild equipsv2_en.json', py('build_equipsv2_en.py'), {}))
        elif k == 'voice':
            bases = ','.join(sorted({a[0] for a in arg}, key=int))
            out.append(('Extract voices %s' % bases, py('build_all_voices.py', '--only', bases), {}))
            out.append(('Rewrite voices.json', py('build_all_voices.py', '--dry'), {}))
        elif k == 'hero':
            adds = dict(p for a in arg for p in a[0])
            out.append(('Add protagonist card to modal.js', lambda adds=adds: add_hero(adds), {}))
        if k in ('voice', 'subs') and not any(t.startswith('Subtitles') for t, _, _ in out):
            out.append(('Subtitles + romaji (voice_subs_extra)', py('voice_subs_extra.py', VOICE_REPO), {}))
    return out


# ------------------------------------------------------------------------------------------------ file writes
def load_json(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def save_json(path, data, sort=False):
    """write back in the file's own style (indent, line ends, last newline) so the git diff is only the change"""
    with open(path, 'rb') as f:
        raw = f.read().decode('utf-8')
    nl = '\r\n' if '\r\n' in raw else '\n'
    m = re.match(r'\{\r?\n( *)', raw)
    txt = json.dumps(data, ensure_ascii=False, indent=len(m.group(1)) if m else 1, sort_keys=sort)
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(txt.replace('\n', nl) + (nl if raw.endswith('\n') else ''))


DATE = re.compile(r'^\d{4}-\d{2}-\d{2}( \d{2}:\d{2})?$')


def set_date(kind, key, rk, value):
    """release_dates.json[kind][key][rk] = 'YYYY-MM-DD' or 'YYYY-MM-DD HH:MM' (server clock)"""
    if not DATE.match(value):
        raise ValueError('date must be YYYY-MM-DD or YYYY-MM-DD HH:MM: %r' % value)
    datetime.datetime.strptime(value[:10], '%Y-%m-%d')   # rejects 2026-13-40
    p = os.path.join(REPO, 'release_dates.json')
    d = load_json(p)
    d[kind].setdefault(key, {})[rk] = value
    save_json(p, d)


def set_gloss(kind, pairs, lore=()):
    """hand English: pairs [(JP text as the builder sees it, English)], lore [(JP lore, English)]"""
    p = os.path.join(TOOLS, 'unitsv2_en_glossary.json' if kind == 'units' else 'equipsv2_en_glossary.json')
    d = load_json(p)
    for jp, en in pairs:
        d[jp] = en
    if lore:
        sys.path.insert(0, TOOLS)
        from build_unitsv2_en import canon   # the builder looks lore up by canon(JP)
        d.setdefault('_lore', {}).update({canon(jp): en for jp, en in lore})
    save_json(p, d)


def set_subs(menu=(), battle=()):
    """menu: [(JP lines, EN lines)] -> voice_subs_en.json; battle: [(heard JP, fixed JP, EN)] -> voice_subs_battle_en.json"""
    if menu:
        p = os.path.join(TOOLS, 'voice_subs_en.json')
        d = load_json(p)
        for jp, en in menu:
            d['\n'.join(jp)] = list(en)
        save_json(p, d)
    if battle:
        p = os.path.join(TOOLS, 'voice_subs_battle_en.json')
        d = load_json(p)
        for heard, fixed, en in battle:
            d[heard] = [fixed, en] if fixed and fixed != heard else en
        save_json(p, d)


def set_boss(texts=(), mech_add=None, boss_fix=None, notes=None, region=None):
    """texts [(JP gimmick line, English)] -> boss_text_ja2en.json; mech_add {enemy id: [[en, jp], ...]} and
    boss_fix {quest id: [enemy id, ...]} -> quest_boss_hand.json (build_quests_detail.py reads both).
    notes {quest id: [exact match?, text]}: how the boss was checked against a source (Altema). Exact -> 'confirmed',
    else -> 'pending' (Data Check shows it as needs confirmation).
    boss_fix and notes are per server (region 'Global' / 'Japan'); mech_add is shared."""
    if (boss_fix or notes) and region not in ('Global', 'Japan'):
        raise ValueError('boss placement needs a server: %r' % region)
    if texts:
        d = load_json(BOSS_TEXT)
        for jp, en in texts:
            d[jp] = en
        save_json(BOSS_TEXT, d)
    if mech_add or boss_fix or notes:
        d = load_json(BOSS_HAND)
        for eid, rows in (mech_add or {}).items():
            if not str(eid).isdigit():
                raise ValueError('enemy id must be a number: %r' % eid)
            d.setdefault('mech_add', {}).setdefault(str(eid), []).extend([[en, 0, [], jp] for en, jp in rows if en.strip()])
        for qid, ids in (boss_fix or {}).items():
            ids = [int(i) for i in ids]   # ValueError on a typo
            bf = d.setdefault(region, {}).setdefault('boss_fix', {})
            if ids:
                bf[str(int(qid))] = ids
            else:   # every boss removed in the editor
                bf.pop(str(int(qid)), None)
        for qid, (ok, text) in (notes or {}).items():
            qid = str(int(qid))
            r = d.setdefault(region, {})
            for k in ('confirmed', 'pending'):
                r.setdefault(k, {}).pop(qid, None)
            if text.strip():
                r['confirmed' if ok else 'pending'][qid] = text.strip()
        save_json(BOSS_HAND, d)


def add_hero(adds):
    """adds {unit id: protagonist type}: put them in HERO_UNITS and bump modal.js?v= in index.html"""
    with open(MODAL, encoding='utf-8', newline='') as f:
        s = f.read()
    m = re.search(r'(const HERO_UNITS = \{.*?)(\r?\n\};)', s, re.S)
    if not m:
        raise RuntimeError('HERO_UNITS not found in modal.js')
    have = dict(re.findall(r'(\d{9}):\s*(\d+)', m.group(1)))
    body = m.group(1)
    for uid, t in adds.items():
        if uid in have:   # wrong type: replace in place
            body = re.sub(r'\b%s:\s*\d+' % uid, '%s: %s' % (uid, t), body)
    new = ', '.join('%s: %s' % (u, t) for u, t in adds.items() if u not in have)
    if new:
        nl = '\r\n' if '\r\n' in s else '\n'
        body = body.rstrip() + ',' + nl + '    ' + new
    s = s[:m.start()] + body + m.group(2) + s[m.end():]
    with open(MODAL, 'w', encoding='utf-8', newline='') as f:
        f.write(s)
    with open(INDEX, encoding='utf-8', newline='') as f:
        h = f.read()
    today = datetime.date.today().strftime('%Y%m%d')
    v = re.search(r'modal\.js\?v=(\d{8})([a-z]?)', h)
    nv = today + (chr(ord(v.group(2) or 'a') + 1) if v and v.group(1) == today else 'a')
    h = re.sub(r'modal\.js\?v=\w+', 'modal.js?v=' + nv, h, count=1)
    with open(INDEX, 'w', encoding='utf-8', newline='') as f:
        f.write(h)
    return 'HERO_UNITS: %s · modal.js?v=%s (WEB-DEV: add a changelog line, then commit)' % (
        ', '.join('%s: %s' % kv for kv in adds.items()), nv)


if __name__ == '__main__':   # self-check: plan order and merging
    p = plan([('voice', '442'), ('sprite',), ('voice', '441'), ('hero', (('1', '4'),)), ('subs',), ('upgrade', 'Japan')])
    t = [x[0] for x in p]
    assert t[0] == 'Rebuild sprite_manifest.json' and 'Extract voices 441,442' in t, t
    assert sum(x.startswith('Subtitles') for x in t) == 1 and t[-1] == 'Add protagonist card to modal.js', t
    assert [x[2] for x in plan([('detail', 'Japan'), ('detail', 'Global')])] == [{'GS_REGION': 'Global'}, {'GS_REGION': 'Japan'}]
    assert DATE.match('2026-12-13') and DATE.match('2026-12-13 15:00') and not DATE.match('13/12/2026')
    print('ok', t)
