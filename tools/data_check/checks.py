r"""GS Data Check: the checks (what the website is still missing per unit / equip / quest). Read-only, changes no file.
The app window is data_check.pyw (server.py + web/); this file has no UI.

  python -I -X utf8 tools\data_check\checks.py [Global|Japan]   the counts as text (also a quick self-check of the data paths)

Units (one row per unit family, the top form's id):
  Icon / Art   unit_thumbnail_<id>.png / unit_detail_<id>.png in dlc/Japan/unit for every form
  SP Art       units with SP arts in the game DB (unit_sp_image_master): detail + icon files, sp_manifest.json entry,
               and the Live animation when the game has one. Units without SP art are skipped.
  Sprite       every form in dlc/Japan/unit/animation/sprite_manifest.json
  Voice        the base in ../GS-voice/voices.json or a hand-made entry in ../WEB-DEV/js/voices.js (as the site merges them)
  Subs         voice lines with Japanese text but no English (voices.json subs)
  English      JP-only units: every Japanese text field has an English line in unitsv2_en.json
  Lore         lore empty or still the "coming soon" placeholder
  Upgrade      the top form in unit_upgrade.json
  Hero         unit_master protagonist_type set, but no matching HERO_UNITS entry in ../WEB-DEV/js/modal.js
  Released     the date from release_dates.json (a hand-kept list: shown only, a missing date is not a problem)
Equips: Icon, English (JP-only), Lore, Released.
Quests (quests_detail.json, one row per dungeon): Banner, Chapter art, Enemies (boss / enemy icons), Quests, Items
  (drop / reward icons), Boss (a boss portrait but no quest with boss stats), Gimmick (boss gimmick lines still in
  Japanese: tools/boss_text_ja2en.json), Released = first open date.
"""
import json, os, re, subprocess, sys, time

TOOLS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # this app lives in tools/data_check/
REPO = os.path.dirname(TOOLS)
GH = os.path.dirname(REPO)
DLC = os.path.join(REPO, 'dlc')
VOICES = os.path.join(GH, 'GS-voice', 'voices.json')
MODAL = os.path.join(GH, 'WEB-DEV', 'js', 'modal.js')
VOICES_JS = os.path.join(GH, 'WEB-DEV', 'js', 'voices.js')   # hand-made voice units: win over voices.json on the site
SITE = 'https://web-dev.nooramin496.workers.dev/'
JA = re.compile(r'[぀-ヿ一-鿿]')
SOON = ('後日公開', 'Coming soon')
OK, BAD, WARN, NA = 'ok', 'bad', 'warn', 'na'
MARK = {OK: '✓', BAD: '✗', WARN: '!', NA: '–'}
UCOLS = ['Icon', 'Art', 'SP Art', 'Sprite', 'Voice', 'Subs', 'English', 'Lore', 'Upgrade', 'Hero']   # Released has its own date column
ECOLS = ['Icon', 'English', 'Lore']
QCOLS = ['Banner', 'Chapter', 'Enemies', 'Quests', 'Items', 'Boss', 'Gimmick']
COLS = {'units': UCOLS, 'equips': ECOLS, 'quests': QCOLS}
KINDS = ['units', 'equips', 'quests']
ALL = 'All'
RAR_ORDER = ['Ascension', 'Awoken', '6★', '5★', '4★', '3★', '2★', '1★']   # filter / sort order (units + equips)
FIX = {
    'Icon': 'Run "(1) Update game data - GUI.bat" (sync_dlc copies the game art)',
    'Art': 'Run "(1) Update game data - GUI.bat" (sync_dlc copies the game art)',
    'Sprite': r'python -I tools\build_sprite_manifest.py',
    'SP Art': r'run "(1) Update game data - GUI.bat" for the files, then  python -I tools\build_sp_manifest.py',
    'Voice': r'python -I tools\build_all_voices.py --only {base}  then  python -I tools\build_all_voices.py --dry  then  python -I -X utf8 tools\voice_subs_extra.py ..\GS-voice',
    'Subs': r'add English in tools\voice_subs_en.json / voice_subs_battle_en.json, then  python -I -X utf8 tools\voice_subs_extra.py ..\GS-voice',
    'English': r'python -I tools\build_unitsv2_en.py --miss',
    'EquipEnglish': r'python -I tools\build_equipsv2_en.py --miss',
    'Quest art': 'Run "(1) Update game data - GUI.bat" (sync_dlc), then rebuild quests_detail.json',
    'Quests': r'rebuild quests_detail.json:  python -I tools\build_quests_detail.py  (GS_REGION=Japan for JP)',
    'Lore': 'lore is not out yet in the game data: re-run the builds after the next update',
    'Upgrade': r'python -I tools\build_unit_upgrade.py',
    'Hero': r'add "{id}: {pt}" to HERO_UNITS in WEB-DEV\js\modal.js (both forms)',
    'Boss': 'the game data does not say which enemy is in which stage (the server sends it at quest start): Edit > Boss placement, paste the Altema page, Match with game rows, Save',
    'Gimmick': 'translate the lines (Edit, saved in tools/boss_text_ja2en.json), then rebuild quests_detail.json',
}


def load(*p):
    with open(os.path.join(*p), encoding='utf-8') as f:
        return json.load(f)


GAME = [next((p for p in ('%s:\\game data\\%s GRAND SUMMONERS\\dlc' % (d, f) for d in 'GFEDC') if os.path.isdir(p)), None) for f in ('JP', 'GL')]
# where the site build looks for a drop / reward icon by type (build_quests_detail.icon_of); other types count as there
ICON_REL = {5: 'material/material_thumbnail_%s.png', 13: 'cook/thumbnail/cook_thumbnail_%s.png', 22: 'event/event_icon_%s.png'}


def game_has(key):
    """'<type>:<id>' -> does the game copy on the drive hold the icon sync_dlc would copy? (unknown types: assume yes)"""
    t, i = key.split(':', 1)
    rel = ICON_REL.get(int(t)) if t.isdigit() else None
    if not rel:
        return True
    return any(g and os.path.exists(os.path.join(g, *(rel % i).split('/'))) for g in GAME)


def others(region, name):
    return load(DLC, region, '_DATABASE', 'others', name)


def site_voices():
    """{units, subs} as the site sees them: voices.json, with the hand-made entries in WEB-DEV/js/voices.js on top"""
    vo = load(VOICES) if os.path.exists(VOICES) else {'units': {}, 'subs': {}}
    if os.path.exists(VOICES_JS):
        js = ("global.window={};global.location={host:''};require(process.argv[1]);"
              "process.stdout.write(JSON.stringify({units:window.gsVoices.units,subs:window.gsVoices.subs}))")
        try:
            out = subprocess.run(['node', '-e', js, VOICES_JS], capture_output=True, timeout=30,
                                 creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
            hand = json.loads(out.stdout.decode('utf-8'))
        except (OSError, ValueError, subprocess.SubprocessError):
            # shortcut: no node -> only the hand-made base ids (no buttons / subs); install node for the full read
            with open(VOICES_JS, encoding='utf-8') as f:
                m = re.search(r'\n        units: \{(.*)', f.read(), re.S)
            hand = {'units': {b: [1] for b in re.findall(r'^            (\d+): \[', m.group(1) if m else '', re.M)}, 'subs': {}}
        for b, v in hand['units'].items():
            vo['units'][b] = v
            if b in hand['subs']:
                vo['subs'][b] = hand['subs'][b]
    return vo


def check(region):
    """(unit rows, equip rows). A row: id, name, icon path, cells {col: (status, short)}, lines [(status, col, text)], fixes."""
    jp = region == 'Japan'
    rk = 'jp' if jp else 'gl'
    units = others(region, 'unitsv2_detail.json')
    gl_units = units if not jp else others('Global', 'unitsv2_detail.json')
    en = others('Japan', 'unitsv2_en.json')['units'] if jp else {}
    upg = others(region, 'unit_upgrade.json')['u']
    man = set(load(DLC, 'Japan', 'unit', 'animation', 'sprite_manifest.json')['units'])
    rel = load(REPO, 'release_dates.json')
    um = {str(r['id']): r for r in others(region, 'unit_master.json')}
    pt = {k: r.get('protagonist_type') or 0 for k, r in um.items()}
    vo = site_voices()
    hero = {}
    if os.path.exists(MODAL):
        with open(MODAL, encoding='utf-8') as f:
            m = re.search(r'const HERO_UNITS = \{(.*?)\};', f.read(), re.S)
        hero = dict(re.findall(r'(\d{9}):\s*(\d+)', m.group(1))) if m else {}
    art = os.path.join(DLC, 'Japan', 'unit')
    spm = load(art, 'sp_manifest.json')['sp']
    sps = {}
    for r in others(region, 'unit_sp_image_master.json'):
        sps.setdefault(str(r['base_unit_id']), []).append(r)

    urows = []
    for base, x in units.items():
        top = str(x['_ids']['unit'])
        forms = [top] + [str(f['_ids']['unit']) for f in x.get('_forms', {}).values() if '_ids' in f]
        e = en.get(base, {})
        name = e.get('Name') or x.get('Name', '')
        cells, lines, fixes, steps, csteps = {}, [], [], [], {}
        en_miss, sub_miss, hero_add = [], [], {}

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)
                csteps[col] = list(step)

        miss = [f for f in forms if not os.path.exists(os.path.join(art, 'thumbnail', 'unit_thumbnail_%s.png' % f))]
        put('Icon', BAD if miss else OK, '%d missing' % len(miss) if miss else '', 'thumbnail missing: ' + ', '.join(miss) if miss else '%d forms' % len(forms), FIX['Icon'], ('sync',))
        miss = [f for f in forms if not os.path.exists(os.path.join(art, 'detail', 'unit_detail_%s.png' % f))]
        put('Art', BAD if miss else OK, '%d missing' % len(miss) if miss else '', 'detail art missing: ' + ', '.join(miss) if miss else '%d forms' % len(forms), FIX['Art'], ('sync',))
        if base not in sps:
            put('SP Art', NA, '', 'no SP art in the game')
        else:
            miss = []
            for r in sorted(sps[base], key=lambda r: r['sp_number']):
                n = str(r['sp_number'])
                got = spm.get(base, {}).get(n, {})
                for what, path in (('detail', 'sp_detail/unit_sp_detail_%s_%s.png'), ('icon', 'sp_icon/unit_sp_icon_%s_%s.png')):
                    if not os.path.exists(os.path.join(art, path % (base, n))):
                        miss.append('SP%s %s file' % (n, what))
                if not got:
                    miss.append('SP%s not in sp_manifest.json' % n)
                elif r.get('spine_animation_name') and not got.get('a'):
                    miss.append('SP%s Live animation' % n)
            k = len(sps[base])
            put('SP Art', BAD if miss else OK, '%d missing' % len(miss) if miss else str(k), '; '.join(miss) if miss else '%d SP art%s, files + manifest ok' % (k, 's' * (k > 1)), FIX['SP Art'], ('sync',), ('sp',))
        miss = [f for f in forms if f not in man]
        put('Sprite', BAD if miss else OK, '%d form%s' % (len(miss), 's' * (len(miss) > 1)) if miss else '', 'not in sprite_manifest.json: ' + ', '.join(miss) if miss else 'all forms in sprite_manifest.json', FIX['Sprite'], ('sprite',))
        clips = vo['units'].get(base)
        put('Voice', OK if clips else BAD, str(len(clips)) if clips else 'none', '%d voice buttons in GS-voice/%s' % (len(clips), base) if clips else 'no voices in GS-voice/voices.json for base %s' % base, FIX['Voice'].format(base=base), ('voice', base))
        subs = vo['subs'].get(base) or {}
        noen = sorted(k for k, s in subs.items() if s.get('jp') and not any(s.get('en') or []))
        sub_miss = [(k, subs[k]['jp'], bool(subs[k].get('asr'))) for k in noen]
        if not subs:
            put('Subs', NA, '', 'no subtitle lines')
        else:
            put('Subs', WARN if noen else OK, '%d no EN' % len(noen) if noen else '', 'lines without English: ' + ', '.join(noen) if noen else '%d lines, all with English' % len(subs), FIX['Subs'])
        if jp and base not in gl_units:
            need = [k for k, v in x.items() if isinstance(v, str) and JA.search(v) and k not in ('V.A',) and 'Lore' not in k]
            miss = [k for k in need if not (e.get(k) or '').strip()]
            en_miss = [(k, x[k]) for k in miss]
            put('English', BAD if miss else OK, '%d fields' % len(miss) if miss else '', 'no English for: ' + ', '.join(miss) if miss else 'name and kit in English', FIX['English'], ('en_units',))
        else:
            put('English', NA, '', 'official English (Global unit)' if jp else 'Global server')
        lore = {k: v for k, v in x.items() if k.endswith('Lore')}
        soon = [k.split(' ')[0] for k, v in lore.items() if not (v or '').strip() or any(s in v for s in SOON)]
        if not lore:
            put('Lore', NA, '', 'no lore fields (special unit)')
        else:
            put('Lore', WARN if soon else OK, 'soon' if soon else '', 'lore not out yet: ' + ', '.join(soon) if soon else '%d forms' % len(lore), FIX['Lore'])
        if (um.get(top) or {}).get('is_material') or top.endswith('93'):   # material / special units never upgrade
            put('Upgrade', NA, '', 'material or special unit (no upgrade panel)')
        else:
            put('Upgrade', OK if top in upg else BAD, '' if top in upg else 'missing', 'in unit_upgrade.json' if top in upg else 'not in unit_upgrade.json', FIX['Upgrade'], ('upgrade', region))
        want = {f: str(pt.get(f, 0)) for f in forms if pt.get(f)}
        if not want:
            put('Hero', NA, '', 'not a protagonist unit')
        else:
            bad = [f for f, t in want.items() if hero.get(f) != t]
            hero_add = {f: want[f] for f in bad}
            put('Hero', BAD if bad else OK, 'missing' if bad else 'type %s' % want[top] if top in want else 'ok', 'HERO_UNITS missing or wrong: ' + ', '.join('%s: %s' % (f, want[f]) for f in bad) if bad else 'protagonist card set', FIX['Hero'].format(id=top, pt=want.get(top, '?')), ('hero', tuple(sorted(hero_add.items()))))
        d = rel['units'].get(top, {}).get(rk)
        put('Released', OK if d else NA, d or '', 'release date %s' % d if d else 'no %s date in release_dates.json (hand-kept list, not counted)' % rk)
        urows.append(dict(id=top, base=base, name=name, jpname=x.get('Name', ''), date=d or '', rar=x.get('Rarity') or '?',
                          icon=os.path.join(art, 'thumbnail', 'unit_thumbnail_%s.png' % top),
                          art=os.path.join(art, 'detail', 'unit_detail_%s.png' % top),
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps, csteps=csteps,
                          kind='units', region=region, rk=rk, en_miss=en_miss, sub_miss=sub_miss, lore=lore,
                          link=SITE + '?%stab=units&unit=%s' % ('srv=jp&' if jp else '', top)))

    eq = others(region, 'equipsv2_detail.json')['equips']
    gl_eq = {str(r['b']) for r in (eq if not jp else others('Global', 'equipsv2_detail.json')['equips'])}
    een = others('Japan', 'equipsv2_en.json')['equips'] if jp else {}
    item = os.path.join(DLC, 'Japan', 'item', 'thumbnail')
    erows = []
    for r in eq:
        b, img = str(r['b']), str(r['st'][-1][2])
        e = een.get(b, {})
        cells, lines, fixes, steps, csteps = {}, [], [], [], {}

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)
                csteps[col] = list(step)

        icon = os.path.join(item, 'item_thumbnail_%s.png' % img)
        put('Icon', OK if os.path.exists(icon) else BAD, '' if os.path.exists(icon) else 'missing', 'item_thumbnail_%s.png' % img, FIX['Icon'], ('sync',))
        if jp and b not in gl_eq:
            ok = bool((e.get('n') or '').strip()) and not JA.search(e.get('n', ''))
            put('English', OK if ok else BAD, '' if ok else 'name', 'English name: %s' % e['n'] if ok else 'no English name', FIX['EquipEnglish'], ('en_equips',))
        else:
            put('English', NA, '', 'official English (Global equip)' if jp else 'Global server')
        lore = r.get('lore') or ''
        soon = not lore.strip() or any(s in lore for s in SOON)
        put('Lore', WARN if soon else OK, 'soon' if soon else '', 'lore not out yet' if soon else 'lore set', FIX['Lore'])
        d = rel['equips'].get(img, {}).get(rk)
        put('Released', OK if d else NA, d or '', 'release date %s' % d if d else 'no %s date in release_dates.json (hand-kept list, not counted)' % rk)
        name = e.get('n') or r.get('n', '')
        erows.append(dict(id=img, base=b, name=name, jpname=r.get('n', ''), date=d or '', icon=icon, art=None, rar='%s★' % r.get('r', '?'),
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps, csteps=csteps,
                          kind='equips', region=region, rk=rk, sub_miss=[], lore={'lore': lore} if lore else {},
                          en_miss=[] if cells['English'][0] != BAD else [('n', r.get('n', ''))],
                          link=SITE + '?%stab=equips&eq=%s' % ('srv=jp&' if jp else '', b)))

    qd = others(region, 'quests_detail.json')
    icons = qd.get('icons', {})
    has = lambda rel: bool(rel) and os.path.exists(os.path.join(DLC, rel))
    qrows = []
    try:   # boss placements checked by hand against a source (Altema): exact -> confirmed, else pending
        _h = json.load(open(os.path.join(TOOLS, 'quest_boss_hand.json'), encoding='utf-8'))
    except (OSError, ValueError):
        _h = {}
    HAND = {k: _h.get(region, {}).get(k) or {} for k in ('confirmed', 'pending')}   # per server
    for x in qd['dungeons']:
        cells, lines, fixes, steps, csteps = {}, [], [], [], {}

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)
                csteps[col] = list(step)

        if not x.get('img'):   # the game has none (old events): the site shows the name instead
            put('Banner', NA, '', 'no banner in the game data')
        else:   # the site shows only img (top is unused)
            put('Banner', OK if has(x['img']) else BAD, '' if has(x['img']) else 'missing', x['img'] if has(x['img']) else 'banner file missing: ' + x['img'], FIX['Quest art'], ('sync',), ('qdetail', region))
        if x.get('cimg') is not None:
            ok = has(x['cimg'])
            put('Chapter', OK if ok else BAD, '' if ok else 'missing', 'chapter art %s' % x['cimg'] if ok else 'chapter art missing: %s' % x['cimg'], FIX['Quest art'], ('sync',), ('qdetail', region))
        else:
            put('Chapter', NA, '', 'not a story chapter')
        who = [(b['n'], b.get('img')) for b in x.get('boss', [])] + [(f[0], f[2]) for f in x.get('foes', [])]
        miss = sorted({n for n, img in who if not has(img)})
        if not who:
            put('Enemies', NA, '', 'no boss / enemy list')
        else:
            put('Enemies', BAD if miss else OK, '%d no icon' % len(miss) if miss else str(len(who)), 'enemy icons missing: ' + ', '.join(miss) if miss else '%d bosses / enemies with icons' % len(who), FIX['Quest art'], ('sync',), ('qdetail', region))
        qs = x.get('q') or []
        items = {}
        for q in qs:
            for dr in q.get('drops', []):
                items['%s:%s' % (dr[0], dr[1])] = dr[2]
            for rw in q.get('rew', []):
                items['%s:%s' % (rw[1], rw[2])] = rw[3]
        miss = sorted(n for k, n in items.items() if not has(icons.get(k)))
        # sync can only copy what the game copy holds: some old event items have no icon there,
        # so offering Run fix for those just re-runs a no-op
        can_sync = any(game_has(k) for k, n in items.items() if not has(icons.get(k)))
        put('Quests', OK if qs else WARN, str(len(qs)) if qs else 'none', '%d quests' % len(qs) if qs else 'no quests in this dungeon', FIX['Quests'], ('qdetail', region))
        if not items:
            put('Items', NA, '', 'no drops / rewards')
        else:
            put('Items', WARN if miss else OK, '%d no icon' % len(miss) if miss else str(len(items)),
                'drops / rewards without icon: ' + ', '.join(miss[:12]) + (' …' if len(miss) > 12 else '') +
                ('' if can_sync else ' (not in the game copy either: nothing to sync)') if miss
                else '%d drops / rewards, all with icons' % len(items), FIX['Quest art'], *((('sync',), ('qdetail', region)) if can_sync or not miss else ()))
        brows = [b for q in qs for b in q.get('boss', [])]
        pend = [(q, HAND['pending'][str(q['id'])]) for q in qs if str(q['id']) in HAND['pending']]
        if not x.get('boss') and not brows:
            put('Boss', NA, '', 'no boss in this dungeon')
        else:
            nostat = [q['n'] for q in qs if not any(b.get('hp') for b in q.get('boss', []))]
            if pend:
                put('Boss', WARN, 'needs confirmation', 'not an exact match with the source: ' + ' · '.join('%s: %s' % (q['n'], t) for q, t in pend),
                    'compare the game rows with the source again (Edit > Boss placement), then mark the note as an exact match')
            elif not any(b.get('hp') for b in brows):
                put('Boss', WARN, 'no stats', 'boss portrait only: no quest has boss stats (the export has no stage table)', FIX['Boss'])   # no script can place them: Edit
            else:
                put('Boss', OK, str(len(brows)), '%d boss rows with stats%s' % (len(brows), ' · no boss on: ' + ', '.join(nostat[:4]) if nostat else ''))
        ja = [m for b in brows for m in b.get('mech', []) if JA.search(m[0])]
        allm = sum(len(b.get('mech', [])) for b in brows)
        if not allm:
            put('Gimmick', NA, '', 'no gimmick lines')
        else:
            put('Gimmick', WARN if ja else OK, '%d JP' % len(ja) if ja else str(allm), 'gimmick lines still in Japanese: ' + ' / '.join(sorted({m[0] for m in ja})[:6]) if ja else '%d gimmick lines in English' % allm, FIX['Gimmick'], ('qdetail', region))
        d = (x.get('first') or '')[:10]
        put('Released', OK if d else NA, d, 'first open %s · last %s' % (d, (x.get('last') or '')[:10]) if d else 'no schedule')
        qrows.append(dict(id=str(x['id']), base=x.get('cat', ''), name=x.get('n', ''), jpname=x.get('cat', ''), date=d, rar=x.get('cat') or '?',
                          icon=os.path.join(DLC, x['img']) if x.get('img') else '', art=os.path.join(DLC, x['top'] if has(x.get('top')) else x.get('img') or ''),
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps, csteps=csteps,
                          kind='quests', region=region, rk=rk, sub_miss=[], lore={}, en_miss=[],
                          quests=[dict(id=q['id'], n=q.get('n', ''), dif=q.get('dif'), boss=q.get('boss', []),
                                      note=['ok', HAND['confirmed'][str(q['id'])]] if str(q['id']) in HAND['confirmed'] else
                                      ['pending', HAND['pending'][str(q['id'])]] if str(q['id']) in HAND['pending'] else None) for q in qs],
                          roster=x.get('boss', []), boss_ja=sorted({m[3] if len(m) > 3 else m[0] for m in ja}),
                          link=SITE + '?%stab=quests&quest=%s' % ('srv=jp&' if jp else '', x['id'])))
    return urows, erows, qrows


def problems(row):
    return sum(st in (BAD, WARN) for st, _ in row['cells'].values())


def cli(region):
    t = time.time()
    u, e, qs = check(region)
    assert u and e and qs, 'no units / equips / quests read'
    assert all(r['id'].isdigit() and len(r['id']) == 9 for r in u), 'unit ids not 9 digits'
    for kind, rows, cols in (('units', u, UCOLS), ('equips', e, ECOLS), ('quests', qs, QCOLS)):
        print('%s %s: %d, %d with problems' % (region, kind, len(rows), sum(problems(r) > 0 for r in rows)))
        for c in cols:
            b = sum(r['cells'][c][0] == BAD for r in rows)
            w = sum(r['cells'][c][0] == WARN for r in rows)
            print('  %-9s %4d missing  %4d warn' % (c, b, w))
    print('done in %.1f s' % (time.time() - t))


if __name__ == '__main__':
    for reg in [a for a in sys.argv[1:] if a in ('Global', 'Japan')] or ['Global', 'Japan']:
        cli(reg)


NUM_FIELDS = ['Rarity', 'Max Lv', 'HP', 'ATK', 'DEF', 'Luck Max', 'Skill CT', 'Skill BREAK', 'Arts BREAK', 'True Arts BREAK', 'Super Arts BREAK']
PCT = re.compile(r'\d[\d,.]*\s*[%％]')


def norm(v):
    try:
        return int(float(str(v).replace(',', '')))   # Skill CT: Global 6.29 vs Japan 6 is the same CT shown rounded
    except ValueError:
        return str(v)


def big(text):
    return {int(float(p.rstrip('%％ ').replace(',', ''))) for p in PCT.findall(text) if float(p.rstrip('%％ ').replace(',', '')) >= 100}


def compare():
    """Japan vs Global: JP-only units / equips, and shared units whose numbers differ (stats, break, CT, the % numbers in
    each skill text). Text itself is not compared: one side is Japanese."""
    jp, gl = others('Japan', 'unitsv2_detail.json'), others('Global', 'unitsv2_detail.json')
    en = others('Japan', 'unitsv2_en.json')['units']
    art = os.path.join(DLC, 'Japan', 'unit', 'thumbnail')
    def head(b, x):
        top = str(x['_ids']['unit'])
        return dict(id=top, base=b, name=(en.get(b, {}).get('Name') or (gl.get(b) or {}).get('Name') or x.get('Name', '')),
                    rar=x.get('Rarity', ''), icon=os.path.join(art, 'unit_thumbnail_%s.png' % top))
    only = [head(b, x) for b, x in jp.items() if b not in gl]
    diff = []
    for b, x in jp.items():
        g = gl.get(b)
        if not g:
            continue
        d = []
        for k in NUM_FIELDS:
            if norm(x.get(k)) != norm(g.get(k)) and x.get(k) not in (None, '') and g.get(k) not in (None, ''):
                d.append([k, str(g.get(k)), str(x.get(k))])
        for k in x:
            if k.endswith(' Detail') and isinstance(x[k], str) and isinstance(g.get(k), str):
                a, c = big(g[k]), big(x[k])   # damage multipliers only (>= 100%): chance / buff % are worded differently
                if a and c and a != c:
                    d.append([k, ' '.join('%d%%' % v for v in sorted(a)), ' '.join('%d%%' % v for v in sorted(c))])
        if d:
            r = head(b, x)
            r['diff'] = d
            diff.append(r)
    ejp, egl = others('Japan', 'equipsv2_detail.json')['equips'], {str(r['b']) for r in others('Global', 'equipsv2_detail.json')['equips']}
    een = others('Japan', 'equipsv2_en.json')['equips']
    item = os.path.join(DLC, 'Japan', 'item', 'thumbnail')
    eonly = [dict(id=str(r['st'][-1][2]), base=str(r['b']), name=een.get(str(r['b']), {}).get('n') or r.get('n', ''),
                  rar='%s★' % r.get('r', '?'), icon=os.path.join(item, 'item_thumbnail_%s.png' % r['st'][-1][2]))
             for r in ejp if str(r['b']) not in egl]
    return dict(units_only=only, units_diff=diff, equips_only=eonly)
