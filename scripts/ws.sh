#!/usr/bin/env bash
# Start the manager or implementer session for one workstream.
# Both roles share one git worktree (.claude/worktrees/<ws-id>) and talk through
# Claude Code cross-session messaging, addressed by session name.
#
# Usage:   scripts/ws.sh <ws-id> <mgr|impl>
# Example: scripts/ws.sh ws2-audio mgr     (left pane)
#          scripts/ws.sh ws2-audio impl    (right pane)
set -euo pipefail

ws="${1:?workstream id, e.g. ws2-audio}"
role="${2:?role: mgr or impl}"
root="$(git rev-parse --show-toplevel)"

case "$role" in
  mgr)  prompt_file="$root/docs/prompts/manager.md" ;;
  impl) prompt_file="$root/docs/prompts/implementer.md" ;;
  *)    echo "role must be mgr or impl" >&2; exit 1 ;;
esac

if [ ! -f "$root/docs/workstreams/$ws.md" ]; then
  echo "No brief at docs/workstreams/$ws.md" >&2
  exit 1
fi

# Every push from any worktree of this repo is checked first, by the hook in the main folder. The full path
# matters: git looks for a relative one in the worktree that pushes, and pushes unchecked if it isn't there.
# Git lists the main folder first.
main="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
hook="$main/scripts/hooks/pre-push"
if [ ! -f "$hook" ] || [ ! -x "$hook" ]; then
  echo "The check before each push is missing or not executable: $hook" >&2
  exit 1
fi
git config core.hooksPath "$main/scripts/hooks"

prompt="$(sed "s/{{WS_ID}}/$ws/g" "$prompt_file")"

cd "$root"
# The first session creates the worktree; the second opens the same one.
exec claude --worktree "$ws" --name "$ws-$role" "$prompt"
