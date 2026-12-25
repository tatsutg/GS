"""Commit and push what a game update changed (step 3 of GS Data Updater).

    python tools/push_update.py --status GL        how many files wait, writes nothing (GL or JP)
    python tools/push_update.py --message "New update: Gachiakuta (Global)" --game GL     (GL, JP; default both)

Only the files the update and build steps write are committed (PATHS). Anything else you changed in the repo
stays as it is, also when it is already staged. GitHub's own builds commit to the same branch, so the push
takes those in first and tries again when one lands in between.
"""
import argparse
import os
import shutil
import subprocess
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATHS = {
    'GL': ['dlc/Global'],
    # the JP builds also write the list of one-server units and the AI translations
    'JP': ['dlc/Japan', 'dlc/v2_servers.json', 'tools/jp_en_auto.json'],
}
# written by hand-run tools (build_ai_presets.py), not by the update: left alone
SKIP = [':(exclude)dlc/*/_DATABASE/others/ai_presets.json', ':(exclude)dlc/*/_DATABASE/others/ai_options.json']
BRANCH = 'main'


def git(*args, ok=False):
    """stdout of a git command; ok=True: return None when it fails instead of stopping"""
    env = dict(os.environ, GIT_TERMINAL_PROMPT='0')   # no hidden password question: fail and say so
    p = subprocess.run(['git', '-C', REPO, '-c', 'core.quotepath=false', *args], capture_output=True, text=True,
                       encoding='utf-8', errors='replace', env=env)
    if p.returncode == 0:
        return p.stdout
    if ok:
        return None
    sys.exit((p.stderr or p.stdout).strip() or f'git {args[0]} failed')


def changed(paths):
    out = git('status', '--porcelain', '-z', '--untracked-files=all', '--no-renames', '--', *paths, *SKIP)
    return [x[3:] for x in out.split('\0') if x]


def ahead():
    """commits made here that GitHub does not have (a push that failed)"""
    return int(git('rev-list', '--count', f'origin/{BRANCH}..HEAD', ok=True) or 0)


def status(key):
    n, wait = len(changed(PATHS[key])), ahead()
    print(f'[{key}] ' + (f'{n} file{"s" * (n != 1)} to push' if n else 'commit not pushed yet' if wait else 'nothing to push'))


def push(message, games):
    branch = git('branch', '--show-current').strip()
    if branch != BRANCH:
        sys.exit(f'The repo is on "{branch or "no branch"}", not on {BRANCH}. Nothing was committed.')
    folder = git('rev-parse', '--absolute-git-dir').strip()
    if any(os.path.exists(os.path.join(folder, x)) for x in ('MERGE_HEAD', 'rebase-merge', 'rebase-apply', 'CHERRY_PICK_HEAD')):
        sys.exit('The repo is in the middle of a merge or rebase. Finish that first. Nothing was committed.')
    # a path git has never seen and that does not exist would be an error
    paths = [p for k in games for p in PATHS[k] if os.path.exists(os.path.join(REPO, p)) or git('ls-files', '--', p)]
    files = changed(paths)
    if files:
        if not message.strip():
            sys.exit('The update has no name. Nothing was committed.')
        git('add', '-A', '--', *paths, *SKIP)
        git('commit', '-q', '-m', message.strip(), '--', *paths, *SKIP)   # only these paths, whatever else is staged
        print(f'Committed {len(files)} files: {message.strip()}')
    elif not ahead():
        print('Nothing to push.')
        return
    for attempt in range(3):
        if git('pull', '-q', '--rebase', '--autostash', 'origin', BRANCH, ok=True) is None:
            why = git('status', '--short', '--branch', ok=True) or ''
            git('rebase', '--abort', ok=True)
            sys.exit(f'{why.strip()}\nCould not take in the newest commits from GitHub (offline, or the same file changed there). '
                     'The commit is kept on this PC: press the button again later.')
        if git('push', '-q', 'origin', BRANCH, ok=True) is not None:
            print(f'Pushed: {git("log", "--oneline", "-1").strip()}')
            return
        print('GitHub had a newer commit or did not answer, trying again...')
    sys.exit('Could not push. The commit is kept on this PC: press the button again later.')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--status', choices=list(PATHS))
    ap.add_argument('--message', default='')
    ap.add_argument('--game', choices=list(PATHS), help='only this game; the other one keeps waiting')
    a = ap.parse_args()
    if not shutil.which('git'):
        sys.exit('Git is not on this PC. Install it from git-scm.com, or push with GitHub Desktop.')
    status(a.status) if a.status else push(a.message, [a.game] if a.game else list(PATHS))
