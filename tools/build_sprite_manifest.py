"""List the units that have a battle sprite (Spine) for the site's Unit Info "Battle" stage.

Input : dlc/Japan/unit/animation/<unit id>.json/.atlas/.png   (Spine 3.0.12 / 3.6.53 exports, copied from the JP dlc)
Output: dlc/Japan/unit/animation/sprite_manifest.json
        {"v": 2, "units": {"<unit id>": ["idle", "attack1", ...]}, "ef": {"<unit id>": ["10001ef", "5"]},
         "trans": {"<unit id>": [["idle", "skill3", ...], "<unit id>transef", "5"]}}
        units: animation names in battle order; zero-length / helper animations are left out.
        ef: the unit's battle-effect skeleton 1<base>ef (fire, beams, rocks … drawn with the moves) and the
            prefix of its animations for this form: "<prefix>-skill2" plays with the unit's "skill2".
            prefix = unit_master.evolution_stage (Clyde 2★ 100012111 = 1 … Awoken 100016111 = 5; matches 1261
            of 1281 units); when that prefix is missing and the file has only one, that one (20 units, all
            evolution_stage 1 with only "2-" moves: NEEDS CONFIRMATION that the game does the same).
        trans: units that transform in battle (Awoken Rayas …): the transformed body <unit id>trans with its own
            moves (True Arts can live only there) and its effects <unit id>transef + prefix (same rule as ef).
        md: Magia Drive units (Knights of Blood …): {"<unit id>": ["MD_2", {"md2Start": "in"}]}. The unit's battle script
            (additional_lua/unit/<unit id>.lua) puts the aura skeleton MD_n on the unit when a move fires the Spine event
            "runScript_<event>": "in" = Magia Drive (MD_in, then MD_loop), "in2" = Magia Unlimited (MD_in2, then MD_loop2).
        link: Cross Arts units: {"<unit id>": ["link_298299", ["linkSkill_298", "linkSkill_299", "linkSkill_ef"], ["102986312", "102996112"], [3, 1]]}.
            The pair's own skeleton link_<baseA><baseB> holds both units, the effects, voices and sounds; the site plays
            these tracks together for the unit's "linkskill" button ("origin" / "all" = editor unions, "damage" = empty).
            Then the unit ids of the pair's cut-in arts (battle_cutin/link_cutin_<pair>_<id>.png), first base first, and
            their unit_master.element (1 Fire, 2 Water, 3 Earth, 4 Light, 5 Dark): the cut-in colours each half by it.
        orb: effects a unit's battle script spawns on a Spine event: {"<unit id>": {"Library_PB_back": ["PB_back"], "PB": ["PB_Hit_#"]}}.
            A move's "runScript_<event>" runs the script's `if event.spineEvent == "<event>"` block; each
            unit:addOrbitSystem("<anim>") in it plays <anim> of the unit's effect file at the target (Phantom Bullet bursts).
            "#" = a number the script works out (Vultee-Lr: bullets loaded); the site uses the move's own _<n>.
            Units whose script only inherits (class:inheritFromUnit) take their parent's.
        dro: {"<unit id>": {"b": {"<takeSkill event.index>" | "a" (takeAttack) | "*" (default): offset}, "o": {"<orbit anim>": offset}}}
            the share of a move's damage the unit's own hits / each script orbit carry (setDamageRateOffset), see rate_offsets.
        rng: {"<unit id>": range_max} from unit_master (how far from its target the unit attacks). The site's showcase
            target stands this far in front of the unit: effect layers with their own setPosition_Target / _TargetMain
            event land there, and a Phantom Bullet's setPosition_Target(N) puts the unit N from it.

The site plays the files straight from this folder with spine-ts 3.6 (js/unitsprite.js renames the 3.0-only
mesh types the same way js/battlesim.js does), so nothing is converted here.

Run: python -I tools/build_sprite_manifest.py
"""
import csv
import json
import re
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')
ROOT = Path(__file__).resolve().parent.parent
ANIM = ROOT / 'dlc' / 'Japan' / 'unit' / 'animation'
OUT = ANIM / 'sprite_manifest.json'
CUTIN = ROOT / 'dlc' / 'Japan' / 'unit' / 'battle_cutin'
LUA = [ROOT / 'dlc' / s / 'additional_lua' / 'unit' for s in ('Global', 'Japan')]
DBS = [ROOT / 'dlc' / s / '_DATABASE' / 'others' / 'unit_master.csv' for s in ('Japan', 'Global')]

# helper / clone / gallery animations nobody wants as a button
SKIP = re.compile(r'^(empty|enpty|none)$|^zclone|library|origin', re.I)


def order(name):
    """Battle order for the buttons: idle, attacks, skill1..5 (Skill, Arts, True Arts, ...), then the rest A-Z."""
    m = re.match(r'^(idle|attack|skill)(\d*)(.*)$', name)
    if not m:
        return (3, 0, name)
    rank = {'idle': 0, 'attack': 1, 'skill': 2}[m.group(1)]
    return (rank, int(m.group(2) or 0), m.group(3))


def duration(anim):
    """Last key time of an animation (0 = a single pose)."""
    t = 0.0

    def walk(x):
        nonlocal t
        if isinstance(x, dict):
            if isinstance(x.get('time'), (int, float)):
                t = max(t, x['time'])
            for v in x.values():
                walk(v)
        elif isinstance(x, list):
            for v in x:
                walk(v)
    walk(anim)
    return t


def stages():
    """unit id -> evolution_stage (JP DB first, Global for ids JP lacks)."""
    csv.field_size_limit(10 ** 8)
    out = {}
    for db in DBS:
        if db.exists():
            with db.open(encoding='utf-8') as fh:
                for r in csv.DictReader(fh):
                    out.setdefault(r['id'], r['evolution_stage'])
    return out


def effects(units):
    """unit id -> [effect skeleton name, animation prefix] for units whose 1<base>ef file has moves for them."""
    stage, cache, out = stages(), {}, {}
    for uid in units:
        name = f'1{uid[1:5]}ef'
        if name not in cache:
            f = ANIM / f'{name}.json'
            anims = json.loads(f.read_bytes().decode('utf-8', 'replace')).get('animations', {}) if f.exists() else {}
            cache[name] = sorted({m.group(1) for m in (re.match(r'^(\d+)-', n) for n in anims) if m})
        pre = cache[name]
        st = stage.get(uid)
        if st in pre:
            out[uid] = [name, st]
        elif len(pre) == 1:
            out[uid] = [name, pre[0]]
    return out


def anim_names(d):
    """Animation names in battle order; zero-length / helper animations are left out."""
    anims = d.get('animations') or {}
    names = [n for n, a in anims.items() if not SKIP.search(n) and (n.startswith('idle') or duration(a) > 0)]
    if 'idle' in anims and 'idle' not in names:
        names.append('idle')
    return sorted(names, key=order)


def trans_forms(units):
    """unit id -> [transformed body's moves, its effect file or None, effect prefix or None]."""
    stage, out = stages(), {}
    for uid in units:
        f = ANIM / f'{uid}trans.json'
        if not (f.exists() and (ANIM / f'{uid}trans.atlas').exists()):
            continue
        names = anim_names(json.loads(f.read_bytes().decode('utf-8', 'replace')))
        ef, pre = ANIM / f'{uid}transef.json', None
        if ef.exists():
            pres = sorted({m.group(1) for m in (re.match(r'^(\d+)-', n) for n in json.loads(ef.read_bytes().decode('utf-8', 'replace')).get('animations', {})) if m})
            pre = stage.get(uid) if stage.get(uid) in pres else (pres[0] if len(pres) == 1 else None)
        out[uid] = [names, ef.stem if pre else None, pre]
    return out


def magia(units):
    """unit id -> [aura file, {spine event: "in" | "in2"}] read from the unit's battle script."""
    out = {}
    for uid in units:
        src = next((d / f'{uid}.lua' for d in LUA if (d / f'{uid}.lua').exists()), None)
        if not src:
            continue
        lua = src.read_text(encoding='utf-8', errors='replace')
        f = re.search(r'addOrbitSystemWithFile\(\s*"(MD_\d+)"', lua)
        if not f:
            continue
        ev = {}
        # each `if event.spineEvent == "x" then ... end` block of run(): what it starts
        for m in re.finditer(r'spineEvent\s*==\s*"(\w+)"[^\n]*?\bthen(.*?)(?=\n\s*(?:if|elseif)\s+event\.spineEvent|\n\s*return|\nend)', lua, re.S):
            body = m.group(2)
            if re.search(r'setAura2|takeMD2|MD_in2', body):
                ev[m.group(1)] = 'in2'
            elif re.search(r'setAura\s*\(|"MD_in"', body):
                ev[m.group(1)] = 'in'
        # skill cut-in the script sets before / after Magia Drive (SURFACE_BOX_LIST): [voice slug, sound effect]
        cut = {}
        for m in re.finditer(r'\[self\.(beforeMD|afterMD)\]\s*=\s*\{(.*?)\}', lua, re.S):
            v, se = re.search(r'VOICE\s*=\s*"VOICE_(\w+)"', m.group(2)), re.search(r'\bSE\s*=\s*"(SE_\w+)"', m.group(2))
            cut[m.group(1)[:-2]] = [v.group(1).lower() if v else '', se.group(1).lower() if se else '']
        if ev:
            out[uid] = [f.group(1), ev, cut]
    return out


def orbits(units):
    """unit id -> {spine event: [orbit animations its battle script spawns]} (follows inheritFromUnit)."""
    def src(uid):
        return next((d / f'{uid}.lua' for d in reversed(LUA) if (d / f'{uid}.lua').exists()), None)

    def read(uid, seen=()):
        f = src(uid)
        if not f or uid in seen:
            return {}
        lua = f.read_text(encoding='utf-8', errors='replace')
        out = {}
        for m in re.finditer(r'spineEvent\s*==\s*"(\w+)"[^\n]*?\bthen(.*?)(?=\n\s*(?:if|elseif)\s+event\.spineEvent|\n\s*return|\nend)', lua, re.S):
            names = [a + ('#' if v else '') for a, v in re.findall(r'addOrbitSystem\(\s*"(\w+)"\s*(\.\.\s*\w[\w.]*)?', m.group(2))]
            if names:
                out.setdefault(m.group(1), []).extend(n for n in names if n not in out.get(m.group(1), []))
        par = re.search(r'inheritFromUnit\(\s*"(\d+)"', lua)
        if par:
            for k, v in read(par.group(1), seen + (uid,)).items():
                out.setdefault(k, v)
        return out

    res = {}
    for uid in units:
        o = read(uid)
        if o:
            res[uid] = o
    return res


def num_expr(x):
    """a Lua number or plain fraction ("0.25", "1/3", "2 * 0.5"); None for anything else (variables, calls)."""
    x = x.strip()
    if not re.fullmatch(r'[\d.\s/*]+', x):
        return None
    try:
        return round(eval(x, {'__builtins__': {}}), 6)  # noqa: S307 - digits and / * only, checked above
    except Exception:  # noqa: BLE001
        return None


def rate_offsets(units):
    """unit id -> {"b": {move index: offset}, "o": {orbit anim: offset}}: the share of a move's damage that the unit's own
    hits ("b", set in class:takeSkill per event.index, "a" = takeAttack, "*" = before any index check) and each orbit layer
    its script spawns ("o") carry (setDamageRateOffset). Hart-Xi Arts (index 2): body 0.25 over its 3 hits, each "shot"
    0.25 in one hit, checked in game. Offsets set from variables are left out (the site shows no number for those)."""
    def src(uid):
        return next((d / f'{uid}.lua' for d in reversed(LUA) if (d / f'{uid}.lua').exists()), None)

    def fn(lua, name):
        m = re.search(r'function\s+class:' + name + r'\s*\(.*?\n(.*?)\nend', lua, re.S)
        return m.group(1) if m else ''

    def read(uid, seen=()):
        f = src(uid)
        if not f or uid in seen:
            return {}
        lua = f.read_text(encoding='utf-8', errors='replace')
        body, orb = {}, {}
        sk = fn(lua, 'takeSkill')
        first = re.split(r'\n\s*if\s+event\.index', sk, maxsplit=1)[0]
        for v in re.findall(r'(?:event\.unit|self\.gameUnit|unit):setDamageRateOffset\(([^)]*)\)', first):
            if num_expr(v) is not None:
                body['*'] = num_expr(v)
        for m in re.finditer(r'if\s+event\.index\s*==\s*(\d)\s+then(.*?)\n\s*end', sk, re.S):
            for v in re.findall(r'(?:event\.unit|self\.gameUnit|unit):setDamageRateOffset\(([^)]*)\)', m.group(2)):
                if num_expr(v) is not None:
                    body[m.group(1)] = num_expr(v)
        for v in re.findall(r'(?:event\.unit|self\.gameUnit|unit):setDamageRateOffset\(([^)]*)\)', fn(lua, 'takeAttack')):
            if num_expr(v) is not None:
                body['a'] = num_expr(v)
        for m in re.finditer(r'local\s+(\w+)\s*=\s*[\w.:]*addOrbitSystem\(\s*"(\w+)"', lua):
            v = re.search(re.escape(m.group(1)) + r':setDamageRateOffset\(([^)]*)\)', lua[m.end():m.end() + 600])
            if v and num_expr(v.group(1)) is not None:
                orb.setdefault(m.group(2), num_expr(v.group(1)))
        out = {k: v for k, v in (('b', body), ('o', orb)) if v}
        par = re.search(r'inheritFromUnit\(\s*"(\d+)"', lua)
        if par:
            for k, v in read(par.group(1), seen + (uid,)).items():
                for kk, vv in v.items():
                    out.setdefault(k, {}).setdefault(kk, vv)
        return out

    res = {}
    for uid in units:
        o = read(uid)
        if o:
            res[uid] = o
    return res


def links(units):
    """unit id -> [pair skeleton, its animations to play together, cut-in art ids] for units with a "linkskill" move."""
    pairs, element = {}, {}
    csv.field_size_limit(10 ** 8)
    for db in DBS:
        if db.exists():
            with db.open(encoding='utf-8') as fh:
                for r in csv.DictReader(fh):
                    element.setdefault(r['id'], r['element'])
    for f in ANIM.glob('link_' + '[0-9]' * 6 + '.json'):
        if (ANIM / f'{f.stem}.atlas').exists():
            anims = json.loads(f.read_bytes().decode('utf-8', 'replace')).get('animations', {})
            play = sorted(n for n, a in anims.items() if n.startswith('linkSkill_') and not re.search(r'_(origin|all|damage)$', n) and duration(a) > 0)
            bases = (int(f.stem[5:8]), int(f.stem[8:11]))
            cut = {int(c.stem.split('_')[-1][1:5]): c.stem.split('_')[-1] for c in CUTIN.glob(f'{f.stem.replace("link_", "link_cutin_")}_*.png')}
            ids = [cut.get(b, '') for b in bases]
            for base in bases:
                pairs[base] = [f.stem, play, ids, [int(element.get(i, 0) or 0) for i in ids]]
    return {uid: pairs[int(uid[1:5])] for uid, names in units.items() if 'linkskill' in names and int(uid[1:5]) in pairs}


def ranges(units):
    """unit id -> unit_master.range_max (every unit with a sprite)."""
    rng = {}
    csv.field_size_limit(10 ** 8)
    for db in DBS:
        if db.exists():
            with db.open(encoding='utf-8') as fh:
                for r in csv.DictReader(fh):
                    if r['id'] in units and r['id'] not in rng:
                        rng[r['id']] = int(float(r['range_max'] or 0))
    return rng


def main():
    units, bad = {}, []
    for f in sorted(ANIM.glob('1' + '[0-9]' * 8 + '.json')):
        uid = f.stem
        if not (ANIM / f'{uid}.atlas').exists() or not (ANIM / f'{uid}.png').exists():
            bad.append(f'{uid} (missing atlas/png)')
            continue
        try:
            d = json.loads(f.read_bytes().decode('utf-8'))
        except Exception as e:  # noqa: BLE001 - report and skip a broken export
            bad.append(f'{uid} ({e.__class__.__name__})')
            continue
        names = anim_names(d)
        if names:
            units[uid] = names
    ef = effects(units)
    trans = trans_forms(units)
    md = magia(units)
    link = links(units)
    orb = orbits(units)
    rng = ranges(units)
    dro = rate_offsets(units)
    OUT.write_text(json.dumps({'v': 2, 'units': units, 'ef': ef, 'trans': trans, 'md': md, 'link': link, 'orb': orb, 'rng': rng, 'dro': dro}, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    print(f'{len(units)} units, {len(ef)} with effects, {len(trans)} transform, {len(md)} Magia Drive, {len(link)} Cross Arts, {len(orb)} script orbits, {len(rng)} ranges, {len(dro)} damage offsets -> {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)')
    for b in bad:
        print('  skipped', b)
    assert units.get('100016111', [None])[0] == 'idle', 'Clyde (100016111) should start with idle'
    assert 'skill3' in trans.get('101016411', [[]])[0] and trans['101016411'][1:] == ['101016411transef', '5'], 'Awoken Rayas trans'
    assert md.get('102676212', [])[:2] == ['MD_2', {'md2Start': 'in'}] and md['102676212'][2]['before'] == ['fullarts_cutin_b_01', 'se_battle_012_fullarts_shoot2'], 'Awoken Rosetta Magia Drive'
    assert md.get('103446312', [0, {}])[1] == {'mdStart': 'in', 'md2Start': 'in2'}, 'Foliage Carver Rosetta Magia Unlimited'
    assert rng.get('104307512') == 150 and rng.get('103286512') == 120, 'range_max (Simon, Hart-Xi)'
    assert ef.get('100016111') == ['10001ef', '5'] and ef.get('100012111') == ['10001ef', '1'], 'Clyde effect prefixes'
    assert orb.get('104306512', {}).get('Library_PB_back') == ['PB_back'], 'Awoken Simon PB_back (inherited from 104307512)'
    assert orb.get('103316312', {}).get('PB') == ['PB_Hit_#'], 'Vultee-Lr PB_Hit_<bullets>'
    assert orb.get('103827212', {}).get('Library_PB_Hit') == ['PB_Hit'], 'Ultimate Paladin Roy PB_Hit'
    assert dro.get('103286512') == {'b': {'*': 1, '2': 0.25, 'a': 1}, 'o': {'shot': 0.25}}, 'Hart-Xi DamageRateOffset (in game)'
    assert link.get('102996112') == ['link_298299', ['linkSkill_298', 'linkSkill_299', 'linkSkill_ef'], ['102986312', '102996112'], [3, 1]], 'Awoken Radak Cross Arts'


if __name__ == '__main__':
    main()
