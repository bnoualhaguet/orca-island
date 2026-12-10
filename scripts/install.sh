#!/bin/bash
# Install Orca Island in ~/Applications from a git ref, then relaunch it.
#   scripts/install.sh            production: main
#   scripts/install.sh <branch>   try a branch (local or origin); run again without argument to go back to production
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
ref="${1:-main}"
git -C "$repo" fetch -q origin 2>/dev/null || echo "fetch impossible, on utilise les refs locales"
if git -C "$repo" rev-parse --verify -q "refs/heads/$ref" >/dev/null; then rev="refs/heads/$ref"
elif git -C "$repo" rev-parse --verify -q "refs/remotes/origin/$ref" >/dev/null; then rev="refs/remotes/origin/$ref"
else echo "branche introuvable : $ref" >&2; exit 1; fi
# Build in a throwaway worktree so the checkout being edited is never touched.
src="$repo/.build-ref"
git -C "$repo" worktree remove --force "$src" 2>/dev/null || true
git -C "$repo" worktree add -f --detach "$src" "$rev" >/dev/null
"$src/scripts/build.sh"
mkdir -p ~/Applications
pkill -x OrcaIsland || true
rm -rf ~/Applications/"Orca Island.app"
cp -R "$src/dist/Orca Island.app" ~/Applications/
open ~/Applications/"Orca Island.app"
echo "Orca Island installé depuis $ref ($(git -C "$src" rev-parse --short HEAD))"
