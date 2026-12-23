"""
English for new JP units / equips that Global has no text for yet, by the AI model in LM Studio on this PC
(free, offline). Only lines the builders leave Japanese are translated; Global's official text, the
translation memory and the hand glossaries always win, so a draft disappears by itself once GL ships the unit.

To keep the game's wording every line is sent with
  - the most similar lines Global has already translated (JP text -> GL text) as examples,
  - the official English of every name in it (units, equips, skills, and words mined from GL's own texts).
A draft is refused when Japanese is left in it, a number is missing or changed, or it is far too short / long.
Refused lines stay Japanese and are listed. Drafts go to tools/jp_en_auto.json {"t": {JP: EN}}: fix a line there,
or better in the hand glossaries. Newest units / equips first; what is done is kept when stopped.

    python tools/translate_jp_new.py            translate, then build both overlays again
    python tools/translate_jp_new.py --count    only say how many lines are left
    python tools/translate_jp_new.py --test 40  hide 40 lines GL has, translate them, print both
Needs LM Studio (lmstudio.ai) with a model. GS_LM_MODEL picks one, default google/gemma-4-e4b.
"""
import collections
import concurrent.futures
import contextlib
import difflib
import io
import json
import math
import os
import random
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
import unicodedata

import build_equipsv2_en as E
import build_unitsv2_en as U
from build_unitsv2_en import AUTO, JPCHR, OTH, canon, fix_nums_aligned, load, norm, nums_ok
from build_v2_servers import gl_equip, gl_skill

API = 'http://127.0.0.1:1234/v1/chat/completions'
MODEL = os.environ.get('GS_LM_MODEL') or 'google/gemma-4-e4b'
ID = 'gs-translate'
NUM = U.NUM
RULES = {
    'detail': 'Write skill effects exactly the way the examples do: same words, same order, same short forms '
              '(DMG, ATK, DEF, CRI rate, Arts gauge, "for 20s", "(Only once)"). Keep every number.',
    'lore': 'Write character / weapon lore in the same tone as the examples: natural, literary English in full sentences. '
            'Write ages, years, amounts and percentages in digits.',
    'name': 'Write a short name the way the examples do. Katakana words are usually Western names or loanwords.',
}
SYSTEM = ('You are the official English localizer of the mobile RPG Grand Summoners. Translate the Japanese text. '
          'Translate everything, add nothing, explain nothing. Use the given official names. {} '
          'Answer with the English text only, no Japanese characters.')


def has_jp(s):
    return bool(JPCHR.search(s or ''))


class Examples:
    """JP / GL pairs of one kind, found by shared 2-character pieces (rare pieces weigh more)"""

    def __init__(self, pairs):
        self.p = list(pairs.items())
        self.ix = collections.defaultdict(list)
        self.size = []
        for i, (jp, _) in enumerate(self.p):
            self.index(i, jp)

    def index(self, i, jp):
        g = self.grams(jp)
        self.size.append(len(g) or 1)
        for x in g:
            self.ix[x].append(i)

    def add(self, jp, en):
        """a finished draft: the next lines of the same story get its names as an example"""
        self.p.append((jp, en))
        self.index(len(self.p) - 1, jp)

    @staticmethod
    def grams(s):
        s = NUM.sub('#', s)
        return {s[i:i + 2] for i in range(len(s) - 1)}

    def near(self, jp, n, skip=()):
        score = collections.Counter()
        for x in self.grams(jp):
            hits = self.ix.get(x, ())
            w = math.log((len(self.p) + 1) / (len(hits) + 1)) ** 2
            for i in hits:
                score[i] += w
        out, seen = [], set()
        for i, _ in sorted(((i, s / math.sqrt(self.size[i] + 10)) for i, s in score.items()), key=lambda x: -x[1]):
            jp2, en = self.p[i]
            t = NUM.sub('#', jp2)
            if t in seen or jp2 in skip:
                continue
            seen.add(t)
            out.append((jp2, en))
            if len(out) == n:
                break
        return out


def collect():
    """({kind: {JP: GL}}, {JP name: EN}, [JP text in release order, newest first], {unit lore: 1 man, 2 woman})"""
    pairs, names = {'detail': {}, 'lore': {}, 'name': {}}, {}

    def put(kind, jp, en):
        if not has_jp(jp) or not en or has_jp(en):
            return
        jp, en = canon(jp), re.sub(r'\s+', ' ', en).strip()
        if kind == 'detail':     # GL wording with JP's numbers, or the example would teach wrong numbers
            en = fix_nums_aligned(jp, en)
            if not en or not nums_ok(jp, en):
                return
        pairs[kind].setdefault(jp, en)

    j = {r: {f: load(os.path.join(OTH(r), f)) for f in ('unitsv2_detail.json', 'equipsv2_detail.json', 'skill_master.json')}
         for r in ('Japan', 'Global')}
    gsk = {s['id']: s for s in j['Global']['skill_master.json']}
    for s in j['Japan']['skill_master.json']:
        g = gsk.get(gl_skill(s['id']))
        if g:
            put('name', s.get('name'), g.get('name'))
            put('detail', s.get('description'), g.get('description'))
    order = []
    gu = j['Global']['unitsv2_detail.json']
    ju = j['Japan']['unitsv2_detail.json']
    texts = lambda u: [v for x in [u, *(u.get('_forms') or {}).values()] for v in x.values() if isinstance(v, str)]
    en_units = load(U.OUT)['units'] if os.path.exists(U.OUT) else {}
    for b in sorted(ju, key=int, reverse=True):
        order += texts(ju[b])
        for a, g, e in [(ju[b], gu.get(b) or {}, en_units.get(b) or {})]:
            for k, v in a.items():
                if isinstance(v, str) and U.LORE.match(k):
                    put('lore', v, g.get(k))
                elif isinstance(v, str) and U.UNIT_NAME.match(k) and has_jp(v):
                    en = g.get(k) if g.get(k) and not has_jp(g.get(k)) else e.get(k)
                    if en and not has_jp(en):
                        names[canon(v)] = en
    ge = {e['b']: e for e in j['Global']['equipsv2_detail.json']['equips']}
    je = j['Japan']['equipsv2_detail.json']
    en_eq = load(E.OUT)['equips'] if os.path.exists(E.OUT) else {}
    for e in sorted(je['equips'], key=lambda e: -e['b']):
        g = ge.get(gl_equip(e['b'])) or {}
        put('lore', e.get('lore'), g.get('lore'))
        put('name', e.get('n'), g.get('n'))
        en = (en_eq.get(str(e['b'])) or {}).get('n')
        if has_jp(e.get('n')) and en and not has_jp(en):
            names[canon(e['n'])] = en
            q, q2 = re.search('[『「](.+?)[』」]', e['n']), re.search('"(.+?)"', en)     # 重錠『アイゼンレーベン』 = Heavy Lock "Eisenleben"
            if q and q2:
                names.setdefault(canon(q.group(1)), q2.group(1))
        order += [e.get('n') or '', e.get('lore') or '']
    gm = j['Global']['equipsv2_detail.json'].get('mats') or {}
    for k, v in (je.get('mats') or {}).items():
        put('name', v, gm.get(k))
    for path in (U.GLOSS, E.GLOSS):          # hand English is as good an example as GL's
        g = load(path)
        pairs['lore'].update({k: v for k, v in g.get('_lore', {}).items()})
        names.update({canon(k): v for k, v in {**g.get('_units', {}), **g.get('_terms', {})}.items()})
        for k, v in g.items():
            if isinstance(v, str) and not k.startswith('_') and '#' not in k:
                pairs['detail' if re.search(r'[%。]|\d', k) else 'name'].setdefault(canon(k), v)
    sex = {canon(u['description']): u['sexuality'] for u in load(os.path.join(OTH('Japan'), 'unit_master.json')) if u.get('description')}
    rank = {}
    for i, t in enumerate(order):
        rank.setdefault(canon(t), i)
    return pairs, names, rank, sex


WORD = re.compile(r'[ァ-ヶー＝=]{3,}')
PHRASE = re.compile(r"[A-Z][\w'-]*(?: (?:of|the|of the|and) [A-Z][\w'-]*| [A-Z][\w'-]*)*")


def skeleton(s):
    """consonants of a katakana or English name, close sounds merged: レイグラード / Reigrad -> 'rkrt'"""
    if has_jp(s):
        s = ' '.join(unicodedata.name(c, '').rsplit(' ', 1)[-1] if 'ァ' <= c <= 'ヶ' else '' for c in s)
        s = re.sub(r'\b(SMALL|[AEIOU]+)\b', '', s)
    s = re.sub(r'[aeiouwyh\W_]', '', re.sub(r'ph|f|v', 'b', re.sub(r'th', 's', s.lower())))
    for a, b in ('l', 'r'), ('c', 'k'), ('q', 'k'), ('g', 'k'), ('x', 'ks'), ('z', 's'), ('j', 's'), ('d', 't'), ('p', 'b'), ('m', 'n'):
        s = s.replace(a, b)
    return re.sub(r'(.)\1+', r'\1', s)


def sounds_like(jp, en):
    return difflib.SequenceMatcher(None, skeleton(jp), skeleton(en)).ratio() >= .6 and len(skeleton(jp)) > 2


class Terms:
    """names in a text -> official English: the known names, else the capitalised words GL's lore uses with them"""

    def __init__(self, names, lore):
        self.names = {k: v for k, v in names.items() if len(k) > 1}
        self.docs = [(jp, set(PHRASE.findall(re.sub(r'(^|[.!?]\s+["\']?)(\w)', lambda m: m.group(1) + m.group(2).lower(), en))))
                     for jp, en in lore.items()]
        self.df = collections.Counter(p for _, ps in self.docs for p in ps)
        self.cache = {}

    def mined(self, w):
        if w not in self.cache:
            bare = w.strip('『』')
            hits = [ps for jp, ps in self.docs if bare in jp]
            best = None
            if len(hits) > 1:
                c = collections.Counter(p for ps in hits for p in ps)
                top = [(n * n / (len(hits) * self.df[p]), n, p) for p, n in c.items()]
                top = [t for t in top if t[0] >= .3 and sounds_like(bare, t[2])]
                best = re.sub(r"'s?$", '', max(top, default=(0, 0, ''))[2]) or None
            self.cache[w] = best
        return self.cache[w]

    def of(self, text, skip=()):
        out = {}
        for k in sorted(self.names, key=len, reverse=True):
            # a katakana name must stand alone: グラード is not a name inside レイグラード
            if k in text and k != text and k not in skip and not any(k in o for o in out) \
                    and re.search((r'(?<![ァ-ヶー])' if 'ァ' <= k[0] <= 'ー' else '') + re.escape(k) + (r'(?![ァ-ヶー])' if 'ァ' <= k[-1] <= 'ー' else ''), text):
                out[k] = self.names[k]
        for w in dict.fromkeys(WORD.findall(text)):
            if not any(w.strip('『』') in o or o in w for o in out):
                en = self.mined(w)
                if en:
                    out[w] = en
        return dict(list(out.items())[:14])


def lms(*args):
    exe = shutil.which('lms') or os.path.join(os.path.expanduser('~'), '.lmstudio', 'bin', 'lms.exe')
    if not os.path.exists(exe):
        sys.exit('LM Studio not found. Install it from lmstudio.ai and download a model (' + MODEL + ').')
    r = subprocess.run([exe, *args], capture_output=True, encoding='utf-8', errors='replace', stdin=subprocess.DEVNULL,
                       creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
    return r.returncode, (r.stdout or '') + (r.stderr or '')


def start_model():
    """server on, model loaded (LM Studio unloads it by itself after 5 idle minutes)"""
    print('Starting ' + MODEL + ' in LM Studio ...', flush=True)
    lms('server', 'start')
    if ID not in lms('ps')[1]:
        code, out = lms('load', MODEL, '-c', '8192', '--gpu', 'max', '--ttl', '300', '--identifier', ID, '-y')
        if code:
            sys.exit('LM Studio could not load ' + MODEL + ': ' + out.strip()[-300:])


def ask(messages, temperature):
    body = {'model': ID, 'temperature': temperature, 'max_tokens': 1200, 'reasoning_effort': 'none', 'messages': messages}
    req = urllib.request.Request(API, json.dumps(body).encode(), {'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.load(r)['choices'][0]['message']['content'] or ''


# game terms a skill line must have on both sides (or on neither)
TERMS = [(re.compile(j), re.compile(e, re.I)) for j, e in [
    (r'超奥義', r'Super Arts'), (r'真奥義', r'True Arts'), (r'物理', r'Physical'), (r'魔法', r'Magic'),
    (r'炎属性', r'\bFire'), (r'水属性', r'\bWater'), (r'樹属性', r'\bEarth'), (r'光属性', r'\bLight'), (r'闇属性', r'\bDark\b'),
    (r'攻撃力', r'\bATK'), (r'防御力', r'\bDEF'), (r'クリティカル', r'\bCRI|Critical'), (r'ゲージ', r'gauge'), (r'耐性', r'resist'),
    (r'燃焼', r'Burn'), (r'氷結', r'Freez|Frozen'), (r'暗闇', r'Blind'), (r'麻痺', r'Paraly'), (r'気絶', r'Faint'), (r'毒', r'Poison'),
    (r'重複なし', r'Only once|No stack|not stack'), (r'重複あり', r'\bStack')]]


def wrong_term(jp, en):
    return next((e.pattern for j, e in TERMS if bool(j.search(jp)) != bool(e.search(en))), None)


def problem(kind, jp, en):
    """why a draft is refused, or None"""
    if not en:
        return 'empty'
    if has_jp(en):
        return 'Japanese left'
    a, b = {float(x) for x in NUM.findall(norm(jp))}, {float(x) for x in NUM.findall(re.sub(r'(?<=\d),(?=\d{3})', '', en))}
    if kind == 'detail' and a != b:
        return 'numbers differ'
    if kind == 'detail' and wrong_term(jp, en):
        return 'wrong term ' + wrong_term(jp, en)
    if kind == 'lore' and not {x for x in a if x > 12} <= b:   # small ones may be written as words
        return 'numbers differ'
    if len(en) > max(60, len(jp) * 6) or (kind != 'name' and len(en) < len(jp) * .9):
        return 'length'
    return None


def clean(s):
    s = re.sub(r'<think>.*?</think>', '', s, flags=re.S)
    s = re.sub(r'\s+', ' ', s.replace('“', '"').replace('”', '"').replace('’', "'").replace('‘', "'")).strip()
    return s[1:-1] if len(s) > 2 and s[0] == s[-1] == '"' and '"' not in s[1:-1] else s


def kind_of(jp, detail):
    return 'detail' if detail else 'lore' if '。' in jp or len(jp) > 45 else 'name'


def translate(jp, kind, ex, terms, skip=(), sex=None):
    names = terms.of(jp, skip)
    msg = [{'role': 'system', 'content': SYSTEM.format(RULES[kind])}]
    for a, b in reversed(ex[kind].near(jp, {'detail': 8, 'lore': 4, 'name': 10}[kind], skip)):   # closest one last
        msg += [{'role': 'user', 'content': a}, {'role': 'assistant', 'content': b}]
    note = '\n\nOfficial names:\n' + '\n'.join(f'{k} = {v}' for k, v in names.items()) if names else ''
    if sex in (1, 2):
        note += '\n\nThe character is a ' + ('man (he).' if sex == 1 else 'woman (she).')
    msg.append({'role': 'user', 'content': jp + note})
    why = None
    for t in (0.1, 0.5, 0.8):
        en = clean(ask(msg, t))
        why = problem(kind, jp, en)
        if not why:
            return en, None
    return None, why


def left_lines():
    """{JP: detail?} still Japanese; builds both overlays"""
    out = {}
    with contextlib.redirect_stdout(io.StringIO()):
        for m in (U, E):
            out.update(m.main())
    return out


def test(n):
    pairs, names, *_ = collect()
    ex, terms = {k: Examples(v) for k, v in pairs.items()}, Terms(names, pairs['lore'])
    random.seed(7)
    pick = [(k, *random.choice(list(pairs[k].items()))) for k in random.choices(['detail', 'lore', 'name'], [6, 3, 1], k=n)]
    start_model()
    same = collections.defaultdict(list)
    for kind, jp, gl in pick:
        t = NUM.sub('#', jp)     # hide the line and its twins with other numbers
        skip = {a for a in pairs[kind] if NUM.sub('#', a) == t}
        en, why = translate(jp, kind, ex, terms, skip)
        r = difflib.SequenceMatcher(None, (en or '').lower().split(), gl.lower().split()).ratio()
        same[kind].append(r)
        print(f'[{kind}] {r:.2f} {why or ""}\n  JP {jp[:200]}\n  GL {gl[:300]}\n  AI {(en or "")[:300]}', flush=True)
    print({k: f'{sum(v) / len(v):.2f} of 1 ({len(v)})' for k, v in same.items()})


def main():
    if '--test' in sys.argv:
        return test(int(sys.argv[sys.argv.index('--test') + 1]))
    left = left_lines()
    print(f'{len(left)} lines still Japanese', flush=True)
    if '--count' in sys.argv or not left:
        return
    pairs, names, rank, sex = collect()
    ex, terms = {k: Examples(v) for k, v in pairs.items()}, Terms(names, pairs['lore'])
    start_model()
    about = 'Machine drafts by translate_jp_new.py (LM Studio). Lowest priority: Global text and the hand glossaries win.'
    auto = load(AUTO) if os.path.exists(AUTO) else {'_about': about, 't': {}}
    todo = sorted(left.items(), key=lambda x: rank.get(x[0], 10 ** 9))
    done, bad = 0, []
    pool = concurrent.futures.ThreadPoolExecutor(3)      # LM Studio answers a few requests at the same time
    jobs = [(jp, detail, pool.submit(translate, jp, kind_of(jp, detail), ex, terms, (), sex.get(jp))) for jp, detail in todo]
    for i, (jp, detail, job) in enumerate(jobs, 1):
        try:
            en, why = job.result()
        except (urllib.error.URLError, OSError, KeyError, ValueError) as e:
            pool.shutdown(cancel_futures=True)
            sys.exit(f'LM Studio stopped answering ({e}). {done} translated lines are kept.')
        if en:
            auto['t'][jp] = en
            ex[kind_of(jp, detail)].add(jp, en)
            done += 1
            with open(AUTO + '.tmp', 'w', encoding='utf-8', newline='\n') as f:
                json.dump(auto, f, ensure_ascii=False, indent=1)
            os.replace(AUTO + '.tmp', AUTO)
            print(f'JP {jp[:110]}\nEN {en[:260]}\n', flush=True)
        else:
            bad.append((jp, why))
        print(f'[JP] {i} / {len(todo)} files ({i * 100 // len(todo)}%)', flush=True)
    left_lines()
    print(f'{done} translated, {len(bad)} still Japanese')
    for jp, why in bad:
        print(f'  {why}: {jp[:120]}')


if __name__ == '__main__':
    main()
