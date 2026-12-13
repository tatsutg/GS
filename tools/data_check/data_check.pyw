r"""GS Data Check: what the website is still missing for each unit and equip. Read-only, changes no file.

  "tools\data_check\GS Data Check.exe"  the window (Units / Equips, Global / Japan, one row per unit with its icon)
  python -I tools\data_check\data_check.pyw --cli  the same counts as text (also a quick self-check of the data paths)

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
  (drop / reward icons), Released = first open date.
Run fix: runs the scripts that fix the picked row (fixes.py); Fix all shown: the same for every row on screen.
Edit…: release date, JP-only English, subtitle English by hand (editor.py), then the matching rebuild.
Both ask first and write the repo files (GS, GS-voice, WEB-DEV modal.js): commit afterwards.
Light or dark follows the Windows app theme (same look as steps_gui.pyw).
"""
import json, os, queue, re, subprocess, sys, threading, time, webbrowser
import tkinter as tk
from tkinter import ttk, messagebox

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
QCOLS = ['Banner', 'Chapter', 'Enemies', 'Quests', 'Items']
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
}


def load(*p):
    with open(os.path.join(*p), encoding='utf-8') as f:
        return json.load(f)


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
        cells, lines, fixes, steps = {}, [], [], []
        en_miss, sub_miss, hero_add = [], [], {}

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)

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
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps,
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
        cells, lines, fixes, steps = {}, [], [], []

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)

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
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps,
                          kind='equips', region=region, rk=rk, sub_miss=[], lore={'lore': lore} if lore else {},
                          en_miss=[] if cells['English'][0] != BAD else [('n', r.get('n', ''))],
                          link=SITE + '?%stab=equips&eq=%s' % ('srv=jp&' if jp else '', b)))

    qd = others(region, 'quests_detail.json')
    icons = qd.get('icons', {})
    has = lambda rel: bool(rel) and os.path.exists(os.path.join(DLC, rel))
    qrows = []
    for x in qd['dungeons']:
        cells, lines, fixes, steps = {}, [], [], []

        def put(col, st, short, text, fix=None, *step):
            cells[col] = (st, short)
            lines.append((st, col, text))
            if st in (BAD, WARN) and fix:
                fixes.append(fix)
                steps.extend(step)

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
        put('Quests', OK if qs else WARN, str(len(qs)) if qs else 'none', '%d quests' % len(qs) if qs else 'no quests in this dungeon', FIX['Quests'], ('qdetail', region))
        if not items:
            put('Items', NA, '', 'no drops / rewards')
        else:
            put('Items', WARN if miss else OK, '%d no icon' % len(miss) if miss else str(len(items)), 'drops / rewards without icon: ' + ', '.join(miss[:12]) + (' …' if len(miss) > 12 else '') if miss else '%d drops / rewards, all with icons' % len(items), FIX['Quest art'], ('sync',), ('qdetail', region))
        d = (x.get('first') or '')[:10]
        put('Released', OK if d else NA, d, 'first open %s · last %s' % (d, (x.get('last') or '')[:10]) if d else 'no schedule')
        qrows.append(dict(id=str(x['id']), base=x.get('cat', ''), name=x.get('n', ''), jpname=x.get('cat', ''), date=d, rar=x.get('cat') or '?',
                          icon=os.path.join(DLC, x['img']) if x.get('img') else '', art=os.path.join(DLC, x['top'] if has(x.get('top')) else x.get('img') or ''),
                          cells=cells, lines=lines, fixes=list(dict.fromkeys(fixes)), steps=steps,
                          kind='quests', region=region, rk=rk, sub_miss=[], lore={}, en_miss=[],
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


# ------------------------------------------------------------------------------------------------ window
class App:
    def __init__(self, root):
        sys.path[:0] = [TOOLS, os.path.dirname(os.path.abspath(__file__))]
        import steps_gui as sg                # same palette, theme detection and ttk look as the update GUIs
        self.root, self.data, self.imgs, self.sort = root, {}, {}, ('prob', True)
        self.busy, self.outq = False, queue.Queue()
        self.mode = 'dark' if sg.windows_dark() else 'light'
        self.p = sg.PAL[self.mode]
        sg.App.style(self)
        st = ttk.Style(root)
        st.configure('Treeview', rowheight=40)
        st.configure('Toolbutton', background=self.p['btn'], bordercolor=self.p['line'], padding=(12, 4))
        st.map('Toolbutton', background=[('selected', self.p['sel']), ('active', self.p['btnh'])])
        st.configure('TNotebook', background=self.p['bg'], bordercolor=self.p['line'])
        st.configure('TNotebook.Tab', background=self.p['btn'], foreground=self.p['mut'], bordercolor=self.p['line'], padding=(12, 3))
        st.map('TNotebook.Tab', background=[('selected', self.p['sel'])], foreground=[('selected', self.p['fg'])])
        st.configure('TCombobox', arrowcolor=self.p['fg'], background=self.p['btn'])
        st.map('TCombobox', fieldbackground=[('readonly', self.p['field'])], foreground=[('readonly', self.p['fg'])],
               selectbackground=[('readonly', self.p['field'])], selectforeground=[('readonly', self.p['fg'])])
        for k, v in (('background', self.p['field']), ('foreground', self.p['fg']), ('selectBackground', self.p['sel']), ('selectForeground', self.p['fg'])):
            root.option_add('*TCombobox*Listbox.' + k, v)   # the drop-down list
        self.kind, self.region = tk.StringVar(value='units'), tk.StringVar(value='Japan')
        self.q, self.only = tk.StringVar(), tk.BooleanVar(value=True)
        self.rar = tk.StringVar(value=ALL)
        self.build()
        root.after(50, self.run)

    def build(self):
        p, f = self.p, ttk.Frame(self.root, padding=14)
        f.pack(fill='both', expand=True)
        top = ttk.Frame(f)
        top.pack(fill='x')
        ttk.Label(top, text='GS Data Check', font=('Segoe UI', 11, 'bold')).pack(side='left')
        self.stamp = ttk.Label(top, text='', foreground=p['mut'])
        self.stamp.pack(side='left', padx=10)
        ttk.Label(top, text='Theme: auto (%s)' % self.mode, foreground=p['mut']).pack(side='right')

        bar = ttk.Frame(f)
        bar.pack(fill='x', pady=(10, 8))
        for var, opts in ((self.kind, (('Units', 'units'), ('Equips', 'equips'), ('Quests', 'quests'))), (self.region, (('Global', 'Global'), ('Japan', 'Japan')))):
            seg = ttk.Frame(bar)
            seg.pack(side='left', padx=(0, 8))
            for t, v in opts:
                ttk.Radiobutton(seg, text=t, value=v, variable=var, style='Toolbutton', command=self.switch).pack(side='left')
        e = ttk.Entry(bar, textvariable=self.q, width=28)
        e.pack(side='left', padx=(0, 8))
        e.insert(0, '')
        self.q.trace_add('write', lambda *a: self.fill())
        self.rarbox = ttk.Combobox(bar, textvariable=self.rar, state='readonly', width=16)
        self.rarbox.pack(side='left', padx=(0, 8))
        self.rarbox.bind('<<ComboboxSelected>>', lambda e: self.fill())
        ttk.Checkbutton(bar, text='Only with problems', variable=self.only, command=self.fill).pack(side='left')
        self.b_run = ttk.Button(bar, text='Run check', style='Accent.TButton', command=self.run)
        self.b_run.pack(side='right')
        ttk.Button(bar, text='Open in site', command=self.open_site).pack(side='right', padx=8)
        self.b_all = ttk.Button(bar, text='Fix all shown', command=self.fix_all)
        self.b_all.pack(side='right')

        body = ttk.Frame(f)
        body.pack(fill='both', expand=True)
        self.tv = ttk.Treeview(body, show='tree headings', selectmode='browse')
        sb = ttk.Scrollbar(body, orient='vertical', command=self.tv.yview)
        self.tv.configure(yscrollcommand=sb.set)
        self.tv.pack(side='left', fill='both', expand=True)
        sb.pack(side='right', fill='y')
        self.tv.bind('<<TreeviewSelect>>', lambda e: self.show())
        self.tv.bind('<Double-1>', lambda e: self.open_site())
        self.tv.tag_configure(BAD, foreground=p['bad'])
        self.tv.tag_configure(WARN, foreground='#9d5d00' if self.mode == 'light' else '#fce100')

        low = ttk.Frame(f)
        low.pack(fill='x', pady=(10, 0))
        self.pic = tk.Label(low, bg=p['bg'], bd=0)
        self.pic.pack(side='left', anchor='n', padx=(0, 12))
        right = ttk.Frame(low)
        right.pack(side='left', fill='both', expand=True)
        hd = ttk.Frame(right)
        hd.pack(fill='x')
        ttk.Button(hd, text='Open folder', command=self.open_folder).pack(side='right')
        ttk.Button(hd, text='Copy fix commands', command=self.copy_fix).pack(side='right', padx=8)
        self.b_edit = ttk.Button(hd, text='Edit…', command=self.edit)
        self.b_edit.pack(side='right')
        self.b_fix = ttk.Button(hd, text='Run fix', style='Accent.TButton', command=self.fix_one)
        self.b_fix.pack(side='right', padx=8)
        self.title = ttk.Label(hd, text='', font=('Segoe UI', 10, 'bold'))   # packed last: a long name gets cut, not the buttons
        self.title.pack(side='left', fill='x', expand=True)
        self.nb = ttk.Notebook(right)
        self.nb.pack(fill='both', expand=True, pady=(6, 0))
        tabs = []
        for _ in range(2):
            fr = ttk.Frame(self.nb)
            sbt = ttk.Scrollbar(fr, orient='vertical')
            sbt.pack(side='right', fill='y')
            tabs.append((fr, sbt))
        self.log = tk.Text(tabs[0][0], height=13, font=('Consolas', 9), relief='flat', bd=0, bg=p['field'], fg=p['fg'],
                           padx=10, pady=8, wrap='none', highlightthickness=1, highlightbackground=p['line'], tabs=(24, 110))
        self.out = tk.Text(tabs[1][0], height=13, font=('Consolas', 9), relief='flat', bd=0, bg=p['field'], fg=p['fg'],
                           padx=10, pady=8, wrap='none', highlightthickness=1, highlightbackground=p['line'])
        for t, (fr, sbt) in zip((self.log, self.out), tabs):
            t.pack(side='left', fill='both', expand=True)
            t.configure(yscrollcommand=sbt.set)
            sbt.configure(command=t.yview)
        self.nb.add(tabs[0][0], text='Checklist')
        self.nb.add(tabs[1][0], text='Run log')
        for t in (self.log, self.out):
            t.bind('<Key>', lambda e: 'break' if e.keysym not in ('c', 'C', 'Control_L', 'Control_R') else None)
        for k, c in ((OK, '#0f7b0f' if self.mode == 'light' else '#6ccb5f'), (BAD, p['bad']),
                     (WARN, '#9d5d00' if self.mode == 'light' else '#fce100'), (NA, p['mut'])):
            self.log.tag_configure(k, foreground=c)
            self.out.tag_configure(k, foreground=c)
        foot = ttk.Frame(f)
        foot.pack(fill='x', pady=(8, 0))
        self.status = ttk.Label(foot, text='Reading data…', foreground=p['mut'])
        self.status.pack(side='left')
        self.pb = ttk.Progressbar(foot, length=240, mode='indeterminate')   # shown only while a check runs

    # ---------------------------------------------------------------- data
    def run(self):
        reg = self.region.get()
        self.b_run.state(['disabled'])
        self.pb.pack(side='right')
        self.pb.start(12)
        self.status.configure(text='Checking %s…' % reg)
        t = time.time()

        def work():
            try:
                res = check(reg)
                err = None
            except Exception as ex:   # bad / missing data file: show it, keep the window
                res, err = None, '%s: %s' % (type(ex).__name__, ex)
            self.root.after(0, lambda: self.done(reg, res, err, time.time() - t))
        threading.Thread(target=work, daemon=True).start()

    def done(self, reg, res, err, secs):
        self.pb.stop()
        self.pb.pack_forget()
        self.b_run.state(['!disabled'])
        if err:
            self.status.configure(text='Check failed: ' + err)
            return
        self.data[reg] = res
        f = os.path.join(DLC, reg, '_DATABASE', 'others', 'unitsv2_detail.json')
        self.stamp.configure(text='%s data built %s' % (reg, time.strftime('%Y-%m-%d %H:%M', time.localtime(os.path.getmtime(f)))))
        self.status.configure(text='%s: ' % reg + ' · '.join('%d %s (%d with problems)' % (len(rs), k, sum(problems(r) > 0 for r in rs))
                                                              for k, rs in zip(KINDS, res)) + ' · %.1f s' % secs)
        keep = self.tv.selection()
        self.fill()
        if keep and self.tv.exists(keep[0]):
            self.tv.selection_set(keep[0])
            self.tv.see(keep[0])

    def switch(self):
        if self.region.get() not in self.data:
            self.run()
        else:
            self.fill()

    def icon(self, path, h):
        key = (path, h)
        if key not in self.imgs:
            try:
                from PIL import Image, ImageTk
                im = Image.open(path)
                im.thumbnail((min(h * 4, 320), h), Image.LANCZOS)   # wide quest banners stay beside the checklist
                self.imgs[key] = ImageTk.PhotoImage(im)
            except Exception:    # no Pillow or no file: the row just has no picture
                self.imgs[key] = None
        return self.imgs[key]

    def rows(self):
        res = self.data.get(self.region.get())
        if not res:
            return [], []
        rows, cols = res[KINDS.index(self.kind.get())], COLS[self.kind.get()]
        self.rar_options(rows)
        if self.rar.get() != ALL:
            rows = [r for r in rows if r['rar'] == self.rar.get()]
        q = self.q.get().strip().lower()
        if q:
            rows = [r for r in rows if q in r['id'] or q in r['base'] or q in r['name'].lower() or q in r['jpname'].lower()]
        if self.only.get():
            rows = [r for r in rows if problems(r)]
        k, rev = self.sort
        key = {'prob': lambda r: (problems(r), r['date'], r['id']), 'id': lambda r: r['id'], 'name': lambda r: r['name'].lower(),
               'date': lambda r: r['date'], 'rar': lambda r: (RAR_ORDER.index(r['rar']) if r['rar'] in RAR_ORDER else 99, r['rar'])}.get(k) or (lambda r: (r['cells'][k][0] == OK, r['id']))
        return sorted(rows, key=key, reverse=rev), cols

    def rar_options(self, rows):
        """the filter's list: rarities of this tab (units / equips) or categories (quests); reset when the pick is gone"""
        have = {r['rar'] for r in rows}
        opts = [ALL] + sorted(have, key=lambda v: (RAR_ORDER.index(v) if v in RAR_ORDER else 99, v))
        if list(self.rarbox['values']) != opts:
            self.rarbox['values'] = opts
        if self.rar.get() not in opts:
            self.rar.set(ALL)

    def fill(self):
        rows, cols = self.rows()
        tv = self.tv
        tv.delete(*tv.get_children())
        allc = ['id', 'name', 'rar', 'date'] + cols + ['prob']
        tv.configure(columns=allc)
        tv.heading('#0', text='')
        tv.column('#0', width=160 if self.kind.get() == 'quests' else 56, stretch=False)   # quest banners are wide
        for c, t, w in (('id', 'ID', 90), ('name', 'Name', 210), ('rar', 'Category' if self.kind.get() == 'quests' else 'Rarity', 110 if self.kind.get() == 'quests' else 72), ('date', 'Released', 110), ('prob', 'Problems', 70)):
            tv.heading(c, text=t, command=lambda c=c: self.resort(c))
            tv.column(c, width=w, minwidth=150 if c == 'name' else 20, stretch=c == 'name', anchor='center' if c == 'prob' else 'w')
        for c in cols:
            tv.heading(c, text=c, command=lambda c=c: self.resort(c))
            tv.column(c, width=70, stretch=False, anchor='w')
        for r in rows[:1500]:    # shortcut: shows the first 1500 rows; search narrows it if a list ever gets longer
            vals = [r['id'], r['name'], r['rar'], r['date']] + ['%s %s' % (MARK[s], t) if t else MARK[s] for s, t in (r['cells'][c] for c in cols)] + [problems(r)]
            sts = {s for s, _ in r['cells'].values()}
            tag = BAD if BAD in sts else WARN if WARN in sts else ''
            tv.insert('', 'end', iid=r['id'], image=self.icon(r['icon'], 36) or '', values=vals, tags=(tag,))
        kids = tv.get_children()
        if kids:
            tv.selection_set(kids[0])
            tv.see(kids[0])
        else:
            self.show()

    def resort(self, c):
        k, rev = self.sort
        self.sort = (c, not rev if k == c else c in ('prob', 'date', 'id'))
        self.fill()

    def current(self):
        sel = self.tv.selection()
        rows, _ = self.rows()
        return next((r for r in rows if sel and r['id'] == sel[0]), None)

    def show(self):
        r = self.current()
        self.log.configure(state='normal')
        self.log.delete('1.0', 'end')
        if not r:
            self.title.configure(text='Nothing to show')
            self.pic.configure(image='')
            self.log.configure(state='disabled')
            return
        n = problems(r)
        self.title.configure(text='%s  %s  ·  %d problem%s' % (r['id'], r['name'], n, '' if n == 1 else 's'))
        img = self.icon(r['art'], 150) if r['art'] else None
        self.pic.configure(image=img or self.icon(r['icon'], 96) or '')
        order = {BAD: 0, WARN: 1, OK: 2, NA: 3}
        for st, col, text in sorted(r['lines'], key=lambda l: order[l[0]]):
            self.log.insert('end', '%s\t%s\t' % (MARK[st], col), st)
            self.log.insert('end', text + '\n')
        if r['fixes']:
            self.log.insert('end', '\nFix:\n', NA)
            for x in r['fixes']:
                self.log.insert('end', '  ' + x + '\n')
        self.log.configure(state='disabled')

    def copy_fix(self):
        r = self.current()
        if r and r['fixes']:
            self.root.clipboard_clear()
            self.root.clipboard_append('\n'.join(r['fixes']))
            self.status.configure(text='Copied %d fix lines for %s' % (len(r['fixes']), r['id']))

    def open_site(self):
        r = self.current()
        if r:
            webbrowser.open(r['link'])

    # ---------------------------------------------------------------- fixes + edits
    def fix_one(self):
        r = self.current()
        if r:
            self.run_steps(r['steps'], '%s %s' % (r['id'], r['name']))

    def fix_all(self):
        rows, _ = self.rows()
        self.run_steps([s for r in rows for s in r['steps']], '%d shown %s' % (len(rows), self.kind.get()))

    def edit(self):
        r = self.current()
        if r:
            import editor
            editor.Editor(self, r)

    def lock(self, on):
        self.busy = on
        for b in (self.b_fix, self.b_all, self.b_edit, self.b_run):
            b.state(['disabled'] if on else ['!disabled'])

    def run_steps(self, steps, what, done_note=''):
        """run fixes.plan(steps) one after another in a thread, output in the Run log tab; stop at the first failure"""
        import fixes
        todo = fixes.plan(steps)
        if self.busy:
            return
        if not todo:
            self.status.configure(text='Nothing to run for %s: the problems left need a hand edit (Edit…) or new game data.' % what)
            return
        if not messagebox.askyesno('Run fix', 'Run for %s:\n\n' % what + '\n'.join('• ' + t for t, _, _ in todo)
                                   + '\n\nThis writes the repo files (GS, GS-voice, WEB-DEV). Commit afterwards.', parent=self.root):
            return
        self.lock(True)
        self.nb.select(1)
        self.out.delete('1.0', 'end')
        if done_note:
            self.outq.put((OK, done_note + '\n'))

        def work():
            ok = True
            for title, cmd, env in todo:
                self.outq.put((NA, '\n▶ %s\n' % title))
                try:
                    if callable(cmd):
                        self.outq.put(('', str(cmd()) + '\n'))
                        continue
                    e = dict(os.environ, PYTHONIOENCODING='utf-8', **env)
                    pr = subprocess.Popen(cmd, cwd=REPO, env=e, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                          encoding='utf-8', errors='replace', creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
                    for line in pr.stdout:
                        self.outq.put(('', line))
                    if pr.wait():
                        self.outq.put((BAD, '✗ %s failed (exit %d), stopped here\n' % (title, pr.returncode)))
                        ok = False
                        break
                    self.outq.put((OK, '✓ done\n'))
                except Exception as ex:   # missing script / data: report, stop, keep the window
                    self.outq.put((BAD, '✗ %s: %s: %s\n' % (title, type(ex).__name__, ex)))
                    ok = False
                    break
            self.outq.put((None, ok))
        threading.Thread(target=work, daemon=True).start()
        self.root.after(100, self.pump)

    def pump(self):
        try:
            while True:
                tag, text = self.outq.get_nowait()
                if tag is None:
                    self.lock(False)
                    self.out.insert('end', '\n%s Re-checking…\n' % ('All steps done.' if text else 'Stopped.'), OK if text else BAD)
                    self.out.see('end')
                    self.data.clear()   # a fix can change both servers' data
                    self.run()
                    return
                self.out.insert('end', text, tag or ())
                self.out.see('end')
        except queue.Empty:
            pass
        self.root.after(100, self.pump)

    def open_folder(self):
        r = self.current()
        if r:
            os.startfile(os.path.dirname(r['icon']))


if __name__ == '__main__':
    if '--cli' in sys.argv:
        for reg in [a for a in sys.argv[1:] if a in ('Global', 'Japan')] or ['Global', 'Japan']:
            cli(reg)
        sys.exit()
    try:
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(2)
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID('GS.DataCheck')   # own taskbar button + icon, not Python's
    except (AttributeError, OSError):
        pass
    root = tk.Tk()
    root.title('GS Data Check')
    ico = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'app.ico')
    if os.path.exists(ico):
        root.iconbitmap(default=ico)   # window + taskbar + Edit… windows
    root.geometry('1280x860')
    root.minsize(900, 560)
    App(root)
    root.mainloop()
