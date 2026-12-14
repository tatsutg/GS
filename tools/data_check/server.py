"""Data Check app server: a local web server (127.0.0.1 only, random port + token) behind the app window (web/).
data_check.pyw starts it and opens the window; it stops when the window closes.

API (all need the X-Token header; the page gets the token in its URL):
  GET  /api/check?region=Japan[&fresh=1]   rows for units / equips / quests (quest boss details via /api/quest)
  GET  /api/quest?region=&id=               one dungeon: quests with boss stats, gimmicks, ailment resistances
  GET  /api/enemy?region=&id=               one enemy_master row (to pick boss ids by hand)
  GET  /api/compare                         Japan vs Global (checks.compare)
  GET  /api/voices?base=                    the unit's voice buttons as the site has them
  GET  /api/overview?region=                history of past checks, recent git activity, uncommitted changes
  GET  /api/update?region=                  new game data on the drive? units new since the last check + their pipeline
  POST /api/plan {steps}                    the scripts a fix would run (titles only)
  POST /api/run {steps, what}               run them (one job at a time); GET /api/job for the live log
  POST /api/edit {...}                      hand edits (fixes.py), returns the rebuild steps to run
  POST /api/open {url | path}               open a link in the default browser / a folder in Explorer
  GET  /img?p= /audio?p=                    files under the GitHub folder only
"""
import datetime, glob, json, mimetypes, os, re, secrets, subprocess, sys, threading, time, urllib.parse, webbrowser
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

APP = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [APP]
import checks, fixes   # noqa: E402

WEB = os.path.join(APP, 'web')
STATE = os.path.join(APP, '.state')   # local only (gitignored): check history
GH = os.path.realpath(checks.GH)
REPOS = {'GS': checks.REPO, 'GS-voice': os.path.join(checks.GH, 'GS-voice'), 'WEB-DEV': os.path.join(checks.GH, 'WEB-DEV')}
TOKEN = secrets.token_urlsafe(16)
NOWIN = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
CACHE, LOCK = {}, threading.Lock()
JOB = {'id': 0, 'running': False, 'lines': [], 'ok': None, 'what': '', 'step': 0, 'steps': []}


def out_path(p):
    """a local file path -> /img URL the page can load (or '' when the file is not there)"""
    return '/img?p=' + urllib.parse.quote(p) if p and os.path.exists(p) else ''


def slim(r):
    keep = ('id', 'base', 'name', 'jpname', 'date', 'rar', 'cells', 'lines', 'fixes', 'steps', 'csteps', 'kind', 'region', 'rk', 'link',
            'en_miss', 'sub_miss', 'boss_ja')
    o = {k: r[k] for k in keep if k in r}
    o['icon'], o['art'] = out_path(r.get('icon')), out_path(r.get('art'))
    o['prob'] = checks.problems(r)
    o['lore'] = bool(r.get('lore'))
    if r['kind'] == 'quests':
        o['nq'] = len(r.get('quests') or [])
        o['boss'] = [dict(n=b.get('n'), img=out_path(os.path.join(checks.DLC, b['img'])) if b.get('img') else '') for b in r.get('roster', [])[:6]]
    return o


def get_check(region, fresh=False):
    with LOCK:
        if fresh or region not in CACHE:
            t = time.time()
            u, e, q = checks.check(region)
            CACHE[region] = {'raw': {'units': u, 'equips': e, 'quests': q}, 'took': round(time.time() - t, 1), 'at': time.time()}
            remember(region, u, e, q)
        c = CACHE[region]
    return c


def history_path():
    os.makedirs(STATE, exist_ok=True)
    return os.path.join(STATE, 'history.json')


def remember(region, u, e, q):
    """one snapshot per check (counts + unit ids), the last 60 kept: Overview's trend and Update's 'new since last time'"""
    p = history_path()
    try:
        h = json.load(open(p, encoding='utf-8'))
    except (OSError, ValueError):
        h = []
    snap = {'t': datetime.datetime.now().isoformat(timespec='seconds'), 'region': region,
            'bad': {k: sum(checks.problems(r) > 0 for r in rows) for k, rows in (('units', u), ('equips', e), ('quests', q))},
            'units': sorted(r['id'] for r in u)}
    last = next((x for x in reversed(h) if x['region'] == region), None)
    if last and last['units'] == snap['units'] and last['bad'] == snap['bad']:
        last['t'] = snap['t']   # nothing changed: refresh the time only, no duplicate point
    else:
        h.append(snap)
    with open(p, 'w', encoding='utf-8') as f:
        json.dump(h[-60:], f)


def git(repo, *args):
    try:
        return subprocess.run(['git', '-C', repo] + list(args), capture_output=True, encoding='utf-8', errors='replace',
                              timeout=20, creationflags=NOWIN).stdout
    except (OSError, subprocess.SubprocessError):
        return ''


def overview(region):
    try:
        hist = [x for x in json.load(open(history_path(), encoding='utf-8')) if x['region'] == region][-8:]
    except (OSError, ValueError):
        hist = []
    act = []
    for name, repo in REPOS.items():
        for line in git(repo, 'log', '-8', '--format=%ct\t%h\t%s').splitlines():
            t, h, s = line.split('\t', 2)
            act.append({'t': int(t), 'repo': name, 'hash': h, 'msg': s})
    act.sort(key=lambda a: -a['t'])
    return {'history': [{'t': x['t'], 'bad': x['bad']} for x in hist], 'activity': act[:8], 'changes': changes()}


IGNORE = ('tools/__pycache__', '_skillname_report.txt', 'ai_cond_icon_50003.png', 'firestore.rules', 'crest_campaigns.json', '.state/')


def changes():
    """uncommitted files per repo (the known local leftovers left out)"""
    out = {}
    for name, repo in REPOS.items():
        files = [l[3:] for l in git(repo, 'status', '--porcelain', '-uall').splitlines() if l.strip()]
        files = [f for f in files if not any(i in f for i in IGNORE)]
        if files:
            out[name] = files
    return out


def find_src(folder='JP GRAND SUMMONERS'):
    for drv in 'GFEDC':
        p = '%s:\\game data\\%s\\dlc' % (drv, folder)
        if os.path.isdir(p):
            return p
    return None


def newest(path, limit=4000):
    """newest file time under a folder (first `limit` files: enough to see a fresh download)"""
    best, n = 0, 0
    for root, _, files in os.walk(path):
        for f in files:
            try:
                best = max(best, os.path.getmtime(os.path.join(root, f)))
            except OSError:
                pass
            n += 1
            if n >= limit:
                return best
    return best


def update(region):
    c = get_check(region)
    units = c['raw']['units']
    src = find_src('JP GRAND SUMMONERS' if region == 'Japan' else 'GL GRAND SUMMONERS')
    db = os.path.join(src, 'db') if src else None
    built = os.path.getmtime(os.path.join(checks.DLC, region, '_DATABASE', 'others', 'unitsv2_detail.json'))
    src_t = newest(db) if db and os.path.isdir(db) else 0
    try:
        hist = [x for x in json.load(open(history_path(), encoding='utf-8')) if x['region'] == region]
    except (OSError, ValueError):
        hist = []
    now = {r['id'] for r in units}
    prev = next((set(x['units']) for x in reversed(hist[:-1]) if set(x['units']) != now), None)
    if prev is not None:
        new = [r for r in units if r['id'] not in prev]
        why = 'new since the check on %s' % next(x['t'][:16].replace('T', ' ') for x in reversed(hist[:-1]) if set(x['units']) != now)
    else:   # first run: the newest units (highest base ids) instead
        new = sorted(units, key=lambda r: int(r['base']) if r['base'].isdigit() else 0, reverse=True)[:4]
        why = 'newest units (no earlier check to compare yet)'
    cl = os.path.join(REPOS['WEB-DEV'], 'changelog.html')
    cl_txt = open(cl, encoding='utf-8').read() if os.path.exists(cl) else ''
    rows = []
    for r in new:
        s = slim(r)
        s['changelog'] = bool(r['name']) and r['name'] in cl_txt
        rows.append(s)
    return {'src': src, 'src_t': src_t, 'built': built, 'fresh_data': bool(src_t and src_t > built + 60), 'why': why,
            'units': rows, 'changes': changes()}


def enemy(region, eid):
    hits = glob.glob(os.path.join(checks.DLC, region, '_DATABASE', '*', 'enemy_master.json'))
    if not hits:
        return None
    for e in json.load(open(hits[0], encoding='utf-8')):
        if str(e.get('id')) == str(eid):
            return {k: e.get(k) for k in ('id', 'unit_id', 'name', 'level', 'hp', 'attack', 'deffence', 'break_capacity', 'is_boss')}
    return None


AIL_KEYS = ('poison', 'darkness', 'silent', 'paralyze', 'sickness', 'stun', 'freeze', 'burn')
ENEMY_CACHE = {}


def boss_candidates(region, r):
    """every boss row (is_boss) whose id ties it to this dungeon or one of its quests. The stage -> enemy table is
    server-side (not in the export), so these are what Edit offers to match by hand against a source like Altema."""
    if region not in ENEMY_CACHE:
        hits = glob.glob(os.path.join(checks.DLC, region, '_DATABASE', '*', 'enemy_master.json'))
        ENEMY_CACHE[region] = {e['id']: e for e in json.load(open(hits[0], encoding='utf-8'))} if hits else {}
    rows, did = ENEMY_CACHE[region], int(r['id'])
    ids = set(range(did * 100, did * 100 + (100 if did < 1000000 else 1000)))
    if did >= 1000000:
        ids |= set(range(did, did + 100))
    for x in r['quests']:
        ids |= set(range(int(x['id']) * 100, int(x['id']) * 100 + 100))
    look = {b['u']: b['n'] for b in r.get('roster') or []}   # enemy_master names are often empty
    look.update({b['u']: b['n'] for x in r['quests'] for b in x['boss']})
    used = {b.get('e'): x['n'] for x in r['quests'] for b in x['boss']}
    out = []
    for i in sorted(ids):
        e = rows.get(i)
        if not e or str(e.get('is_boss')) != '1':
            continue
        im = next((x for x in (os.path.join(checks.DLC, rg, 'unit', 'thumbnail', 'unit_thumbnail_%s.png' % e['unit_id'])
                               for rg in (region, 'Japan')) if os.path.exists(x)), '')   # Global keeps only GL-only files
        sp = os.path.join(checks.DLC, 'ASSETS', 'enemy_sprite', 'enemy_sprite_%s.png' % e['unit_id'])
        im = im or (sp if os.path.exists(sp) else '')   # enemy-only units: picture from the battle sprite, as the site uses
        out.append({'id': i, 'n': e.get('name') or look.get(e['unit_id']) or 'unit %s' % e['unit_id'], 'lv': e.get('level'), 'hp': e.get('hp'),
                    'atk': e.get('attack'), 'def': e.get('deffence'), 'brk': e.get('break_capacity'),
                    'ail': [e.get('resistant_%s_base' % k) for k in AIL_KEYS], 'used': used.get(i, ''),
                    'img': out_path(im) if im else ''})
    return out



def _pct(t):
    t = t.strip().rstrip('%').replace(',', '')
    return int(t) if t.lstrip('-').isdigit() else None   # Altema '-' = not stated: matches any game value (user rule)


def parse_altema(text, names):
    """Altema page text (Ctrl+A, Ctrl+C in the user's browser) -> {quest name: [{'hp', 'ail'[8]}]}.
    A quest's part runs from its title to the next quest title; only parts that hold a resistance table count."""
    hits = [(m.start(), m.end(), n) for n in names for m in re.finditer(re.escape(n), text)]
    seen = {n for _, _, n in hits}
    for n in names:   # Altema sometimes words the 【tag】 differently (【EX】 for 【EX1】): fall back to the title after 】
        core = n.split('】', 1)[-1].strip()
        if n not in seen and core != n and len(core) >= 3:
            hits += [(m.start(), m.end(), n) for m in re.finditer(re.escape(core), text)]
    # a title inside a longer one (暁星の双騎士 in 【真EX】暁星の双騎士、立つ) is not its own heading
    hits = sorted((a, n) for a, b, n in hits if not any(a2 <= a and b <= b2 and (a2, b2) != (a, b) for a2, b2, _ in hits))
    out = {}
    for k, (at, n) in enumerate(hits):
        part = text[at:hits[k + 1][0] if k + 1 < len(hits) else len(text)]
        hdr = [m.start() for m in re.finditer(r'ボス\s+属性', part)]
        part = part[:hdr[1]] if len(hdr) > 1 else part   # next boss table = a heading this dungeon does not name
        if '毒耐性' not in part or n in out:
            continue
        tok, bosses, hp, name, half = part.split(), [], None, '', {}
        for i, t in enumerate(tok):
            if t == 'HP':
                j = next((k for k in range(i + 1, min(i + 12, len(tok))) if re.fullmatch(r'[\d,]{3,}', tok[k])), None)
                if j:
                    hp, name = int(tok[j].replace(',', '')), ''.join(tok[i + 1:j - 2])   # name, element, race, HP
            elif t in ('毒耐性', '病気耐性') and len(tok) >= i + 8:
                half[t] = [_pct(x) for x in tok[i + 4:i + 8]]
                if t == '病気耐性' and '毒耐性' in half:
                    bosses.append({'hp': hp, 'ail': half['毒耐性'] + half['病気耐性'], 'n': name})
                    half = {}
        if bosses:
            out[n] = bosses
    return out


def altema_match(region, r, text):
    """per quest: Altema bosses vs this dungeon's boss rows. Exact = same HP and every resistance Altema states
    (its '-' cells are not stated, user rule 2026-12-14), and only one row fits."""
    cands = boss_candidates(region, r)
    got = parse_altema(text, [x['n'] for x in r['quests']])
    res = []
    for x in r['quests']:
        bs = got.get(x['n'])
        if not bs:
            continue
        ids, lines, ok = [], [], True
        for b in bs:
            show = 'HP %s, %s' % ('{:,}'.format(b['hp']) if b['hp'] else '?', '/'.join('-' if a is None else str(a) for a in b['ail']))
            same = lambda c: c['hp'] == b['hp'] and all(m is None or a == m for a, m in zip(c['ail'], b['ail']))
            ex = [c['id'] for c in cands if same(c)]
            gap = [n for n, m in zip(('poison', 'blind', 'seal', 'paralysis', 'disease', 'faint', 'freeze', 'burn'), b['ail']) if m is None]
            show += ' (Altema \'-\' on %s)' % ', '.join(gap) if gap else ''
            stated = sum(m is not None for m in b['ail'])
            row = next((c for c in cands if c['id'] == ex[0]), {}) if len(ex) == 1 else {}
            named = bool(b.get('n')) and bool(row.get('n')) and (row['n'] in b['n'] or b['n'] in row['n'])
            if len(ex) == 1 and (stated >= 4 or named):   # HP alone is too weak: need 4+ stated resists or the same boss name
                ids.append(ex[0]); lines.append('%s %s = game row %d %s exact' % (b.get('n', ''), show, ex[0], row.get('n', '')))
                continue
            if len(ex) == 1:
                ok = False
                lines.append('%s %s: only HP matches game row %d (%s); Altema states %d resists and the name differs' % (b.get('n', ''), show, ex[0], row.get('n', ''), stated))
                continue
            ok = False
            if ex:
                lines.append('%s: %d game rows match (%s), pick one' % (show, len(ex), ', '.join(map(str, ex))))
                continue
            score = lambda c: (c['hp'] == b['hp']) * 9 + sum(a == m for a, m in zip(c['ail'], b['ail']))
            top = max(map(score, cands), default=0)
            near = [c for c in cands if top and score(c) == top][:4]
            lines.append('%s: no exact game row' % show + (' (closest: %s)' % '; '.join('%d HP %s, %s' % (c['id'], '{:,}'.format(c['hp']), '/'.join(map(str, c['ail']))) for c in near) if near else ''))
        res.append({'qid': x['id'], 'exact': ok, 'ids': ids if ok else [], 'note': 'Altema %s: %s' % (x['n'], '; '.join(lines))})
    return {'quests': res, 'found': len(got)}


VOICE_CACHE = {}


def voices(base):
    if 'v' not in VOICE_CACHE:
        VOICE_CACHE['v'] = checks.site_voices()
    v = VOICE_CACHE['v']
    btns = v['units'].get(str(base)) or []
    out = []
    for label, slug in btns:
        s = slug[0] if isinstance(slug, list) else slug
        p = os.path.join(REPOS['GS-voice'], str(base), s + '.m4a')
        sub = (v['subs'].get(str(base)) or {}).get(s) or {}
        out.append({'label': label, 'url': '/audio?p=' + urllib.parse.quote(p) if os.path.exists(p) else '',
                    'jp': ' '.join(sub.get('jp') or []), 'en': ' '.join(sub.get('en') or [])})
    return out


# ------------------------------------------------------------------------------------------------ jobs
def run_job(steps, what):
    todo = fixes.plan([tuple(s) for s in steps])
    if JOB['running']:
        return {'error': 'a fix is already running'}
    if not todo:
        return {'error': 'nothing to run: the problems left need a hand edit or new game data'}
    JOB.update(id=JOB['id'] + 1, running=True, lines=[], ok=None, what=what, step=0, steps=[t for t, _, _ in todo])

    def say(tag, text):
        JOB['lines'].append([tag, text])

    def work():
        ok = True
        for i, (title, cmd, env) in enumerate(todo):
            JOB['step'] = i + 1
            say('h', '▶ %s' % title)
            try:
                if callable(cmd):
                    say('', str(cmd()))
                    say('ok', '✓ done')
                    continue
                e = dict(os.environ, PYTHONIOENCODING='utf-8', **env)
                pr = subprocess.Popen(cmd, cwd=checks.REPO, env=e, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                      encoding='utf-8', errors='replace', creationflags=NOWIN)
                for line in pr.stdout:
                    say('', line.rstrip('\n'))
                if pr.wait():
                    say('bad', '✗ %s failed (exit %d), stopped here' % (title, pr.returncode))
                    ok = False
                    break
                say('ok', '✓ done')
            except Exception as ex:   # missing script / data: report and stop
                say('bad', '✗ %s: %s: %s' % (title, type(ex).__name__, ex))
                ok = False
                break
        with LOCK:
            CACHE.clear()   # a fix can change both servers' data
        VOICE_CACHE.clear()
        JOB.update(running=False, ok=ok)
    threading.Thread(target=work, daemon=True).start()
    return {'id': JOB['id'], 'steps': JOB['steps']}


def edit(b):
    """hand edits -> files (fixes.py); returns the rebuild steps and what was saved"""
    kind, region, rk, steps, done = b.get('kind'), b.get('region', 'Japan'), b.get('rk', 'jp'), [], []
    d = (b.get('date') or '').strip()
    if d:
        fixes.set_date(kind, b['id'], rk, d)
        steps.append(['detail' if kind == 'units' else 'eqdetail', region])
        done.append('release date %s' % d)
    en = [(jp, v.strip()) for jp, v in b.get('en', []) if v.strip()]
    if en:
        fixes.set_gloss(kind, en)
        steps.append(['en_units' if kind == 'units' else 'en_equips'])
        done.append('%d English lines' % len(en))
    menu = []
    for jp, vals in b.get('menu', []):
        vals = [v.strip() for v in vals]
        if any(vals) and not all(vals):
            raise ValueError('fill every line of a subtitle or none (the subtitle timing needs the same line count)')
        if all(vals):
            menu.append((jp, vals))
    battle = [(h, f.strip(), e.strip()) for h, f, e in b.get('battle', []) if e.strip()]
    if menu or battle:
        fixes.set_subs(menu, battle)
        steps.append(['subs'])
        done.append('%d subtitle lines' % (len(menu) + len(battle)))
    bt = [(jp, v.strip()) for jp, v in b.get('bossText', []) if v.strip()]
    ma = {k: v for k, v in (b.get('mechAdd') or {}).items() if v}
    bf = {k: v for k, v in (b.get('bossFix') or {}).items() if v}
    bn = {k: v for k, v in (b.get('bossNote') or {}).items() if v}
    if bt or ma or bf or bn:
        fixes.set_boss(bt, ma, bf, bn, b.get('region'))
        # gimmick texts are shared by both servers; placements and notes only touch the server being edited
        steps += [['qdetail', 'Global'], ['qdetail', 'Japan']] if bt or ma else [['qdetail', b.get('region')]]
        done.append(', '.join(x for x in ('%d gimmick translations' % len(bt) if bt else '', '%d added gimmicks' % sum(map(len, ma.values())) if ma else '',
                                          '%d boss placements' % len(bf) if bf else '', '%d source notes' % len(bn) if bn else '') if x))
    return {'steps': steps, 'done': done}


# ------------------------------------------------------------------------------------------------ http
class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, ctype='application/json; charset=utf-8', cache=False):
        if not isinstance(body, (bytes, bytearray)):
            body = json.dumps(body, ensure_ascii=False).encode('utf-8')
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'max-age=3600' if cache else 'no-store')
        self.end_headers()
        self.wfile.write(body)

    def file(self, path, cache=False):
        rp = os.path.realpath(path)
        if not (rp.startswith(GH + os.sep) or rp.startswith(os.path.realpath(WEB) + os.sep)) or not os.path.isfile(rp):
            return self.send(404, {'error': 'not found'})
        with open(rp, 'rb') as f:
            self.send(200, f.read(), mimetypes.guess_type(rp)[0] or 'application/octet-stream', cache)

    def authed(self):
        if self.headers.get('X-Token') != TOKEN:
            self.send(403, {'error': 'bad token'})
            return False
        return True

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        try:
            if u.path in ('/', '/index.html'):
                return self.file(os.path.join(WEB, 'index.html'))
            if u.path == '/favicon.ico':
                return self.file(os.path.join(APP, 'app.ico'), True)
            if u.path.startswith('/web/'):
                return self.file(os.path.join(WEB, u.path[5:]))
            if u.path in ('/img', '/audio'):   # <img>/<audio> cannot send headers: paths are limited to the GitHub folder instead
                return self.file(q.get('p', ''), True)
            if not self.authed():
                return
            reg = q.get('region', 'Japan')
            if u.path == '/api/check':
                c = get_check(reg, q.get('fresh') == '1')
                raw = c['raw']
                tot = {k: {'n': len(rows), 'bad': sum(checks.problems(r) > 0 for r in rows),
                           'col': {col: {} for col in checks.COLS[k]}} for k, rows in raw.items()}
                for k, rows in raw.items():
                    for r in rows:
                        for col in checks.COLS[k]:
                            st = r['cells'][col][0]
                            tot[k]['col'][col][st] = tot[k]['col'][col].get(st, 0) + 1
                built = os.path.getmtime(os.path.join(checks.DLC, reg, '_DATABASE', 'others', 'unitsv2_detail.json'))
                return self.send(200, {'region': reg, 'took': c['took'], 'built': built, 'cols': checks.COLS, 'tot': tot,
                                       **{k: [slim(r) for r in rows] for k, rows in raw.items()}})
            if u.path == '/api/quest':
                r = next((x for x in get_check(reg)['raw']['quests'] if x['id'] == q.get('id')), None)
                if not r:
                    return self.send(404, {'error': 'no such dungeon'})
                qs = json.loads(json.dumps(r['quests']))
                for x in qs:
                    for b in x['boss']:
                        b['img'] = out_path(os.path.join(checks.DLC, b['img'])) if b.get('img') else ''
                return self.send(200, {'id': r['id'], 'name': r['name'], 'quests': qs, 'banner': out_path(r.get('icon')),
                                       'cands': boss_candidates(reg, r),
                                       'hand': fixes.load_json(fixes.BOSS_HAND) if os.path.exists(fixes.BOSS_HAND) else {}})
            if u.path == '/api/editinfo':   # the boxes the Edit window needs, split the way the English build looks them up
                r = next((x for x in get_check(reg)['raw'][q.get('kind', 'units')] if x['id'] == q.get('id')), None)
                if not r:
                    return self.send(404, {'error': 'not found'})
                sys.path.insert(0, checks.TOOLS)
                from build_unitsv2_en import jsplit
                en = []
                for field, jp in r['en_miss']:
                    parts = jsplit(jp) if 'Detail' in field else [jp.strip()]
                    en += [['%s%s' % (field, ' %d' % (i + 1) if len(parts) > 1 else ''), p] for i, p in enumerate(parts)]
                return self.send(200, {'en': en, 'menu': [[s, jp] for s, jp, asr in r['sub_miss'] if not asr],
                                       'battle': [[s, line] for s, jp, asr in r['sub_miss'] if asr for line in jp],
                                       'date': r['date'], 'rk': r['rk'], 'boss_ja': r.get('boss_ja', [])})
            if u.path == '/api/enemy':
                return self.send(200, enemy(reg, q.get('id')) or {'error': 'no enemy %s in %s enemy_master' % (q.get('id'), reg)})
            if u.path == '/api/compare':
                c = checks.compare()
                for k in c:
                    for r in c[k]:
                        r['icon'] = out_path(r['icon'])
                return self.send(200, c)
            if u.path == '/api/voices':
                return self.send(200, voices(q.get('base')))
            if u.path == '/api/overview':
                return self.send(200, overview(reg))
            if u.path == '/api/update':
                return self.send(200, update(reg))
            if u.path == '/api/job':
                since = int(q.get('since', 0))
                return self.send(200, {**{k: JOB[k] for k in ('id', 'running', 'ok', 'what', 'step', 'steps')},
                                       'lines': JOB['lines'][since:], 'n': len(JOB['lines'])})
            return self.send(404, {'error': 'unknown'})
        except Exception as ex:   # keep the app alive, show the error in the page
            return self.send(500, {'error': '%s: %s' % (type(ex).__name__, ex)})

    def do_POST(self):
        if not self.authed():
            return
        try:
            b = json.loads(self.rfile.read(int(self.headers.get('Content-Length') or 0)) or b'{}')
            p = self.path
            if p == '/api/plan':
                return self.send(200, {'steps': [t for t, _, _ in fixes.plan([tuple(s) for s in b.get('steps', [])])]})
            if p == '/api/run':
                return self.send(200, run_job(b.get('steps', []), b.get('what', '')))
            if p == '/api/edit':
                try:
                    return self.send(200, edit(b))
                except ValueError as ex:
                    return self.send(400, {'error': str(ex)})
            if p == '/api/altema':   # pasted Altema page -> boss match per quest (Altema blocks automated fetches)
                r = next((x for x in get_check(b.get('region', 'Japan'))['raw']['quests'] if x['id'] == b.get('id')), None)
                return self.send(200, altema_match(b.get('region', 'Japan'), r, b.get('text', ''))) if r else self.send(404, {'error': 'no such dungeon'})
            if p == '/api/open':
                if b.get('url', '').startswith('https://'):
                    webbrowser.open(b['url'])
                elif b.get('path'):
                    rp = os.path.realpath(b['path'])
                    if rp.startswith(GH) and os.path.exists(rp):
                        os.startfile(rp if os.path.isdir(rp) else os.path.dirname(rp))
                return self.send(200, {'ok': True})
            return self.send(404, {'error': 'unknown'})
        except Exception as ex:
            return self.send(500, {'error': '%s: %s' % (type(ex).__name__, ex)})


def start(port=0):
    """serve in a thread; returns (server, url with the token)"""
    srv = ThreadingHTTPServer(('127.0.0.1', port), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv, 'http://127.0.0.1:%d/?t=%s' % (srv.server_address[1], TOKEN)


if __name__ == '__main__':   # dev: python -I -X utf8 tools/data_check/server.py [port]
    s, url = start(int(sys.argv[1]) if len(sys.argv) > 1 else 0)
    print(url, flush=True)
    while True:
        time.sleep(3600)
