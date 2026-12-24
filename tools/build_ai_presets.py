# Builds ai_presets.json for the site's Unit Info "AI" panel: each unit's preset AI (the in-game AUTO Settings list)
# with every step's action and conditions as finished sentences, plus the icons those use.
# Needs the game copy (preset files are not in the DB export): GS_GAME = its dlc folder, e.g.
#   GS_REGION=Global GS_GAME="G:/game data/GL GRAND SUMMONERS/dlc" python tools/build_ai_presets.py
#   GS_REGION=Japan  GS_GAME="G:/game data/JP GRAND SUMMONERS/dlc" python tools/build_ai_presets.py
# Out: dlc/<Region>/_DATABASE/others/ai_presets.json  {units: {base: [preset keys]}, presets: {key: [name, icon, steps]}}
#      step = [action icon, action text, [[condition icon, condition text], ...]]; .. = a value the player can change; icons copied to dlc/<Region>/ai_icons/
import csv, json, os, re, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
REGION = os.environ.get('GS_REGION', 'Global')
GAME = os.environ['GS_GAME']
DB = os.path.join(HERE, '..', 'dlc', REGION, '_DATABASE', 'others')
OUT = os.path.join(DB, 'ai_presets.json')
ICONS = os.path.join(HERE, '..', 'dlc', REGION, 'ai_icons')
JP = REGION == 'Japan'


def rows(n):
    with open(os.path.join(DB, n + '.csv'), encoding='utf-8') as f:
        return list(csv.DictReader(f))


acts = {int(r['id']): r for r in rows('ai_action_master')}
conds = {int(r['id']): r for r in rows('ai_cond_master')}
params = {int(r['id']): r for r in rows('ai_param_master')}
by_type = {}
for r in params.values():
    if r['param'].isdigit():
        by_type.setdefault(int(r['type']), {})[int(r['param'])] = r['title']
unknown = set()


def ptxt(v, t):
    if v in params:
        return params[v]['title']
    # multi-pick params (status ailments...) hold a bitmask of the picked values: bit n = value n + 1
    names = by_type.get(t, {})
    picks = [names.get(b + 1) for b in range(32) if v >> b & 1]
    if picks and all(picks):
        return ('・' if JP else ' or ').join(picks)
    unknown.add((t, v))
    return str(v)


def fill(desc, types, vals):
    parts = desc.split('{}')
    sep = '' if JP else ' '
    s = parts[0]
    for i, rest in enumerate(parts[1:]):
        v = vals[i] if i < len(vals) else None
        # ... marks a value the player can change in game (the site shows it as a highlighted chip)
        s += (sep + '' + ptxt(v, types[i] if i < len(types) else 0) + '' + sep if v is not None else sep) + rest
    return s.strip() if JP else re.sub(r'\s+', ' ', s).replace(" 's", "'s").strip()


def types(r):
    return json.loads(r['param_types']) if r['param_types'] else []


units = {}
for r in rows('ai_template_master'):
    units[int(r['base_unit_id'])] = [r['json_key%d' % i] for i in range(1, 11) if r.get('json_key%d' % i)]

presets, icons = {}, set()
for k in sorted({k for v in units.values() for k in v}):
    p = os.path.join(GAME, 'json', 'ai', k)
    if not os.path.exists(p):
        continue
    with open(p, encoding='utf-8') as f:
        a = json.load(f)['ai_preset']
    steps = []
    for c in a.get('config', []):
        ar = acts[c['act_id']]
        cs = []
        for x in c.get('cond', []):
            if not x.get('cond_id'):
                continue
            cr = conds[x['cond_id']]
            cs.append([cr['icon'], fill(cr['description'], types(cr), x['cond_params'])])
            icons.add(('ai_cond_icon', cr['icon']))
        icons.add(('ai_action_icon', ar['icon']))
        steps.append([ar['icon'], fill(ar['description'], types(ar), c.get('act_params', [])), cs])
    img = 'ai_icon_%s.png' % a.get('ai_image', '')
    icons.add(('ai_icon', img))
    presets[k] = [a.get('disp', k), img, steps]

data = {'units': {b: [k for k in v if k in presets] for b, v in sorted(units.items())}, 'presets': presets}
assert data['units'] and presets, 'no presets found: check GS_GAME'
with open(OUT, 'w', encoding='utf-8') as f:
    json.dump(data, f, ensure_ascii=False, separators=(',', ':'))

# ai_options.json: every action and condition the game offers with the choices for each value, for the site's AI editor
# (WEB-DEV js/crestclears.js). a / c rows = [icon, text with \x01{}\x02 per value, value types, unit base ids or 0, shrine or 0];
# p = {type: {v: [titles], d: default, m: 1 = pick several}} or, for a run of numbers, {n: [min, max], s: suffix, d: default};
# i = the icons a player can pick for an AI (ai_icon_<number>.png), in the game's order
def blank(r):
    ts = types(r)
    keep, globals()['ptxt'] = ptxt, lambda v, t: '{}'
    try:
        return fill(r['description'], ts, ts)
    finally:
        globals()['ptxt'] = keep


def param(rs):
    ts = [r['title'] for r in rs]
    d = next((i for i, r in enumerate(rs) if r['is_default'] == '1'), 0)
    m = [re.fullmatch(r'(\d+)(%?)', t) for t in ts]
    if len(ts) > 4 and all(m):
        n = [int(x[1]) for x in m]
        if n == list(range(n[0], n[0] + len(n))):
            return {'n': [n[0], n[-1]], 's': m[0][2], 'd': n[d]}
    return {'v': ts, 'd': d, **({'m': 1} if rs[0]['ui_type'] == '3' else {})}


shrine = {r['id']: int(r['link_id']) for r in rows('ai_cond_group_master')}
row = lambda r: [r['icon'], blank(r), types(r), json.loads(r['base_unit_ids'] or '0'), shrine.get(r.get('group_id'), 0)]
used = {t for r in [*acts.values(), *conds.values()] for t in types(r)}
opts = {'a': [row(r) for r in acts.values()], 'c': [row(r) for r in conds.values()],
        'i': [int(r['icon_file']) for r in sorted(rows('ai_icon_master'), key=lambda r: -int(r['priority']))],
        'p': {t: param([r for r in params.values() if int(r['type']) == t]) for t in sorted(used)}}
with open(os.path.join(DB, 'ai_options.json'), 'w', encoding='utf-8') as f:
    json.dump(opts, f, ensure_ascii=False, separators=(',', ':'))
icons |= {('ai_icon', 'ai_icon_%d.png' % i) for i in opts['i']}
icons |= {('ai_action_icon', r['icon']) for r in acts.values()} | {('ai_cond_icon', r['icon']) for r in conds.values()}
os.makedirs(ICONS, exist_ok=True)
miss = []
for d, fn in sorted(icons):
    s = os.path.join(GAME, d, fn)
    if os.path.exists(s):
        shutil.copy2(s, os.path.join(ICONS, fn))
    else:
        miss.append(fn)
print(REGION, 'units', len(data['units']), 'presets', len(presets), 'icons', len(icons) - len(miss),
      'missing icons', miss[:5], 'unknown params', sorted(unknown)[:10])
