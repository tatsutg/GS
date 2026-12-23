# Sync non-DB game dlc files from the removable drive into the repo (gs-dlc-merge rules).
# Run from PowerShell (G:/F: not visible to the Bash tool).
#   python tools/sync_dlc.py GL             # or JP, default both
#   python tools/sync_dlc.py GL 2026-11-01  # new-file cutoff (default: 1st of current month)
# The repo keeps only a CURATED subset: top-level dlc dirs already tracked in git
# (unit/skill/effect/etc are CDN-served and NOT stored). So:
#   - only sync into top dirs git already tracks (per region),
#   - overwrite changed files (updates to tracked assets, any date),
#   - copy NEW files ONLY if mtime >= cutoff (this update); older "new" files are
#     the full-drive mirror gap the repo never wanted -> skip.
# Skips db/ (handled by decrypt_db.py) and audio/adx2 raw banks (~1.8GB).
# A file with the same size and the same date + time in both places is ignored without reading it. Files that turn
# out equal but had another date get the game file's date in the repo, so they are ignored next time.
#   --check  only say what would be copied, write nothing      --all  read every file, ignore the date rule
#   --list   print every new / changed file ("@+ path", "@* path"; GS Data Updater reads it)
# Game data folder: GS_GAME_DATA, else "<drive>:\game data" on G to C.
# Global keeps only GL-exclusive files: a GL file byte-identical to the same path in
# dlc/Japan is skipped (JP runs first so its new files count).
import os, sys, hashlib, shutil, datetime, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, '..')
REGIONS = {'GL': ('GL GRAND SUMMONERS', 'Global'), 'JP': ('JP GRAND SUMMONERS', 'Japan')}
DOUBT_MAX = 5000    # shortcut: --check does not read more files than this (minutes on a hard disk); a real run always does
SKIP_PREFIX = (os.path.join('db', ''), os.path.join('audio', 'adx2', ''))


def tracked_tops(region):
    try:
        out = subprocess.run(['git', 'ls-tree', 'HEAD', 'dlc/%s/' % region, '--name-only'],
                             cwd=REPO, capture_output=True, encoding='utf-8', check=True).stdout
    except (OSError, subprocess.CalledProcessError):      # PC without git: the folders that are there
        return set(os.listdir(os.path.join(REPO, 'dlc', region)))
    return {os.path.basename(l.strip()) for l in out.splitlines() if l.strip()}


def files_of(root):
    """(relative path, full path, size, mtime) of every file; one folder sweep, no extra disk access per file."""
    todo = ['']
    while todo:
        rel = todo.pop()
        for e in os.scandir(os.path.join(root, rel)):
            if e.is_dir():
                todo.append(os.path.join(rel, e.name))
            else:
                st = e.stat()
                yield os.path.join(rel, e.name), e.path, st.st_size, st.st_mtime


def find_src(folder):
    env = os.environ.get('GS_GAME_DATA')
    for base in [env] if env else ['%s:\\game data' % drv for drv in 'GFEDC']:
        p = os.path.join(base, folder, 'dlc')
        if os.path.isdir(p):
            return p
    return None


def md5(path):
    h = hashlib.md5()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.digest()


def same_bytes(a, b):
    return os.path.exists(b) and os.path.getsize(a) == os.path.getsize(b) and md5(a) == md5(b)


def run(rk, cutoff, check=False, every=False, listing=False):
    folder, region = REGIONS[rk]
    src = find_src(folder)
    if not src:
        print('[%s] dlc not found' % rk); return
    dst_root = os.path.join(REPO, 'dlc', region)
    tops = tracked_tops(region)
    since = cutoff.timestamp()
    jp_root = jp_src = None
    if rk == 'GL':
        jp_root = os.path.join(REPO, 'dlc', 'Japan')
        if check:                                # JP is not synced yet: look at what it will bring
            jp_src, jp_tops = find_src(REGIONS['JP'][0]), tracked_tops('Japan')
    print('[%s] %s -> %s  (tracked tops: %d, new-file cutoff %s)'
          % (rk, src, dst_root, len(tops), cutoff.date()))

    def in_japan(rel, s):
        """GL: same bytes already in Japan -> not GL-exclusive."""
        if not jp_root:
            return False
        j = os.path.join(jp_root, rel)
        if jp_src:
            js = os.path.join(jp_src, rel)
            if os.path.exists(js) and (os.path.exists(j) or (rel.split(os.sep)[0] in jp_tops and os.path.getmtime(js) >= since)):
                j = js
        return same_bytes(s, j)

    have = {os.path.normcase(r): (size, mt) for r, _, size, mt in files_of(dst_root)} if os.path.isdir(dst_root) else {}
    same = changed = new = skip_gap = skip_untracked = skip_jp = not_read = 0
    newfiles, todo, doubt = [], [], 0
    for rel, s, size, mt in files_of(src):
        if rel.startswith(SKIP_PREFIX) or rel.lower().endswith('.zip'):   # .zip: download packs; unpacked copies are synced
            continue
        old = have.get(os.path.normcase(rel))
        if old:                                  # tracked asset: overwrite if changed
            if not every and old[0] == size and abs(old[1] - mt) < 2:
                same += 1; continue
            doubt += old[0] == size
        elif rel.split(os.sep)[0] not in tops or os.sep not in rel:       # new file: only if curated + this update
            skip_untracked += 1; continue
        elif mt < since:
            skip_gap += 1; continue
        todo.append((rel, s, size, mt, old))
    skipped = same + skip_untracked + skip_gap
    total, last = skipped + len(todo), 0
    todo.sort(key=lambda t: bool(t[4]) and t[4][0] == t[2])               # surely new / changed first, compare the rest after
    for i, (rel, s, size, mt, old) in enumerate(todo, skipped + 1):
        if time.time() - last >= 0.5:            # one progress line, redrawn twice a second (the GUI reads it too)
            last = time.time()
            sys.stdout.write('\r[%s] %d / %d files (%d%%)   ' % (rk, i, total, i * 100 // max(total, 1)))
            sys.stdout.flush()
        d = os.path.join(dst_root, rel)
        if old and old[0] == size:
            if check and doubt > DOUBT_MAX:
                not_read += 1; continue
            if md5(s) == md5(d):
                same += 1
                if not check:
                    os.utime(d, (mt, mt))
                continue
        if in_japan(rel, s):
            skip_jp += 1; continue
        if old:
            changed += 1
        else:
            new += 1; newfiles.append(rel)
        if listing:
            print('\n@%s %s' % ('*' if old else '+', rel))
        if not check:
            os.makedirs(os.path.dirname(d), exist_ok=True)
            shutil.copy2(s, d)
    print('\r[%s] %d / %d files (100%%)   ' % (rk, total, total))
    print('[%s] same %d / changed %d / new %d  (skipped: %d untracked-dir, %d old-gap%s)'
          % (rk, same, changed, new, skip_untracked, skip_gap,
             ', %d same-as-Japan' % skip_jp if jp_root else ''))
    if not_read:
        print('[%s] %d files with another date not compared yet (a real run does)' % (rk, not_read))
    if listing:
        return
    for f in newfiles[:60]:
        print('   + ' + f)
    if len(newfiles) > 60:
        print('   ... +%d more' % (len(newfiles) - 60))


if __name__ == '__main__':
    flags = [a for a in sys.argv[1:] if a.startswith('--')]
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    arg = (args[0].upper() if args else 'BOTH')
    now = datetime.datetime.now()
    cutoff = datetime.datetime(now.year, now.month, 1)
    for a in args[1:]:
        try:
            cutoff = datetime.datetime.strptime(a, '%Y-%m-%d')
        except ValueError:
            pass
    for rk in (['JP', 'GL'] if arg == 'BOTH' else [arg]):
        run(rk, cutoff, '--check' in flags, '--all' in flags, '--list' in flags)
