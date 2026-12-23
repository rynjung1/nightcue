# Nightcue starter kit

Drop these files into a new, empty git repo. They set up the architecture, contracts,
workstream briefs, agent prompts and subagents so several manager + implementer pairs can
build Nightcue at the same time in cmux.

## What's here
| Path | What it is |
| --- | --- |
| CLAUDE.md | Rules every Claude session follows; loaded automatically |
| docs/ARCHITECTURE.md | Modules, ownership, data flow, safety layers |
| docs/CONTRACTS.md | Shared Swift types and protocols (ws0 turns them into code) |
| docs/workstreams/ws0 ... ws5 | One brief per workstream: owned paths, tasks, acceptance criteria |
| docs/prompts/manager.md, implementer.md | First message for each session; `{{WS_ID}}` is filled in by the script |
| .claude/agents/ | reviewer (fresh-eyes review), verifier (runs tests), researcher (checks Apple docs) |
| scripts/ws.sh | Starts a manager or implementer session in the workstream's worktree |

## One-time setup
1. Install Xcode 26.6 (with the iOS 26.5 simulator runtime), cmux, and Claude Code v2.1.232 or later (cross-session messaging and @-mentions).
2. Create a GitHub repo, copy this kit in, `chmod +x scripts/ws.sh`, commit, push `main`.
   Worktrees branch from the remote default branch, so `main` must be pushed first.
3. Run `claude` once in the repo root and accept the trust dialog.

## Run a workstream in cmux
1. New workspace (⌘N), name it after the workstream, `cd` to the repo.
2. Split right (⌘D). Left pane: `scripts/ws.sh ws0-foundation mgr`. Right pane:
   `scripts/ws.sh ws0-foundation impl`.
3. Answer the manager's opening questions, then tell it "go". It hands task 1 to the implementer
   by message; you only step in when cmux rings or the log has a "Needs Ryan" item.
4. When you quit a session and Claude asks whether to keep or remove the worktree, choose keep.
   Resume later with `scripts/ws.sh <ws-id> <role>` again; it reopens the same worktree.
5. Keep both sessions in the same permission mode (both default, or both auto/acceptEdits).
   If one bypasses permission prompts and the other doesn't, messages between them are held
   for your approval.

## Order
1. ws0-foundation alone until it tags `v0-contracts` and pushes main.
2. Then start up to three pairs: ws4-policy, ws2-audio, ws1-sessions (the core loop).
3. Add ws3-sensing and ws5-ui when you have attention to spare. ws0 stays open as the integrator.

Each extra pair costs your review time and usage; three at once is a sensible ceiling for one
person reviewing.

## When pairs finish a milestone
The manager opens a PR to main with evidence. ws0 reviews and merges with CI green. Other
workstreams pull main at their next task boundary (`git merge origin/main`).
