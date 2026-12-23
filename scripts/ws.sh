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

prompt="$(sed "s/{{WS_ID}}/$ws/g" "$prompt_file")"

cd "$root"
# From now on every push from any worktree of this repo is checked first. Git takes the path from the top of
# the worktree that pushes, so a branch without this folder has no check.
git config core.hooksPath scripts/hooks
# The first session creates the worktree; the second opens the same one.
exec claude --worktree "$ws" --name "$ws-$role" "$prompt"
