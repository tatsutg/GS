#!/usr/bin/env bash
# Commit + push the files a GitHub Actions build made. Safe when several builds finish at once.
# One push to main can start 7 builds together; each one commits and pushes. The old
# "git pull --rebase; git push" step failed for the losers of that race on the depth-1 clone
# (2026-12-03: Units / Equips / Items not built, site tabs missing the new units and equips).
# This keeps a copy of the built files, then up to 8 times: fetch main, reset to it, put the
# files back, commit, push. A rejected push just tries again on the newer main.
#
# usage: bash tools/ci_commit_push.sh "<commit message>" <file> [<file> ...]
# Writes changed=true|false to $GITHUB_OUTPUT when it is set.
set -euo pipefail
msg="$1"; shift

out() { [ -n "${GITHUB_OUTPUT:-}" ] && echo "changed=$1" >> "$GITHUB_OUTPUT" || true; }

git config user.name "github-actions[bot]"
git config user.email "github-actions[bot]@users.noreply.github.com"

keep=$(mktemp -d)
for f in "$@"; do
  if [ -e "$f" ]; then mkdir -p "$keep/$(dirname "$f")"; cp "$f" "$keep/$f"; fi
done

for i in 1 2 3 4 5 6 7 8; do
  git fetch -q --depth=1 origin main
  git reset -q --hard origin/main
  have=()
  for f in "$@"; do
    if [ -e "$keep/$f" ]; then mkdir -p "$(dirname "$f")"; cp "$keep/$f" "$f"; have+=("$f"); fi
  done
  # this list is made from the unit, equip and item files together: the copy kept above can be older than another
  # build's push (2026-12-25: Units put back the list from before the Gachiakuta equips), so make it again here
  case " $* " in *" dlc/v2_servers.json "*) python tools/build_v2_servers.py ;; esac
  [ ${#have[@]} -gt 0 ] && git add -- "${have[@]}"
  if git diff --staged --quiet; then
    echo "No changes in: $*"; out false; exit 0
  fi
  git commit -q -m "$msg"
  if git push -q origin HEAD:main; then
    echo "Pushed: $*"; out true; exit 0
  fi
  echo "Push rejected (another build pushed first). Try $i of 8 again..."
  sleep $(( i * 4 + RANDOM % 8 ))
done
echo "::error::Could not push after 8 tries: $*"
exit 1
