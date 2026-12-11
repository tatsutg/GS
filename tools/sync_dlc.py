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
# Global keeps only GL-exclusive files: a GL file byte-identical to the same path in
# dlc/Japan is skipped (JP runs first so its new files count).
import os, sys, hashlib, shutil, datetime, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, '..')
REGIONS = {'GL': ('GL GRAND SUMMONERS', 'Global'), 'JP': ('JP GRAND SUMMONERS', 'Japan')}
SKIP_PREFIX = (os.path.join('db', ''), os.path.join('audio', 'adx2', ''))


def tracked_tops(region):
    out = subprocess.run(['git', 'ls-tree', 'HEAD', 'dlc/%s/' % region, '--name-only'],
                         cwd=REPO, capture_output=True, encoding='utf-8').stdout
    return {os.path.basename(l.strip()) for l in out.splitlines() if l.strip()}


def find_src(folder):
    for drv in 'GFEDC':
        p = '%s:\\game data\\%s\\dlc' % (drv, folder)
        if os.path.isdir(p):
            return p
    return None


def md5(path):
    h = hashlib.md5()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.digest()


def run(rk, cutoff):
    folder, region = REGIONS[rk]
    src = find_src(folder)
    if not src:
        print('[%s] dlc not found' % rk); return
    dst_root = os.path.join(REPO, 'dlc', region)
    jp_root = os.path.join(REPO, 'dlc', 'Japan') if rk == 'GL' else None
    tops = tracked_tops(region)
    print('[%s] %s -> %s  (tracked tops: %d, new-file cutoff %s)'
          % (rk, src, dst_root, len(tops), cutoff.date()))
    same = changed = new = skip_gap = skip_untracked = skip_jp = 0
    newfiles = []
    total = sum(len(f) for _, _, f in os.walk(src))   # for the progress line only
    i, last = 0, 0
    for root, _, files in os.walk(src):
        rel_dir = os.path.relpath(root, src)
        rel_dir = '' if rel_dir == '.' else rel_dir
        if any((rel_dir + os.sep).startswith(p) for p in SKIP_PREFIX):
            continue
        top = rel_dir.split(os.sep)[0] if rel_dir else ''
        for fn in files:
            i += 1
            if time.time() - last >= 0.5:        # one progress line, redrawn twice a second (the GUI reads it too)
                last = time.time()
                sys.stdout.write('\r[%s] %d / %d files (%d%%)   ' % (rk, i, total, i * 100 // max(total, 1)))
                sys.stdout.flush()
            if fn.lower().endswith('.zip'):      # game's download packs; unpacked copies are synced
                continue
            rel = os.path.join(rel_dir, fn)
            s = os.path.join(root, fn)
            d = os.path.join(dst_root, rel)
            if jp_root:                          # GL: same bytes already in Japan -> not GL-exclusive
                j = os.path.join(jp_root, rel)
                if os.path.exists(j) and os.path.getsize(j) == os.path.getsize(s) and md5(j) == md5(s):
                    skip_jp += 1; continue
            if os.path.exists(d):               # tracked asset: overwrite if changed
                if md5(s) == md5(d):
                    same += 1; continue
                changed += 1
            else:                                # new file: only if curated + this update
                if top not in tops:
                    skip_untracked += 1; continue
                if datetime.datetime.fromtimestamp(os.path.getmtime(s)) < cutoff:
                    skip_gap += 1; continue
                new += 1; newfiles.append(rel)
            os.makedirs(os.path.dirname(d), exist_ok=True)
            shutil.copy2(s, d)
    print('\r[%s] %d / %d files (100%%)   ' % (rk, total, total))
    print('[%s] same %d / changed %d / new %d  (skipped: %d untracked-dir, %d old-gap%s)'
          % (rk, same, changed, new, skip_untracked, skip_gap,
             ', %d same-as-Japan' % skip_jp if jp_root else ''))
    for f in newfiles[:60]:
        print('   + ' + f)
    if len(newfiles) > 60:
        print('   ... +%d more' % (len(newfiles) - 60))


if __name__ == '__main__':
    arg = (sys.argv[1].upper() if len(sys.argv) > 1 else 'BOTH')
    now = datetime.datetime.now()
    cutoff = datetime.datetime(now.year, now.month, 1)
    for a in sys.argv[2:]:
        try:
            cutoff = datetime.datetime.strptime(a, '%Y-%m-%d')
        except ValueError:
            pass
    for rk in (['JP', 'GL'] if arg == 'BOTH' else [arg]):
        run(rk, cutoff)
