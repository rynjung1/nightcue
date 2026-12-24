# Running the agent workstreams

Nightcue is built by several Claude Code manager + implementer pairs working at the same time in cmux.
These files set up the architecture, contracts, workstream briefs, agent prompts and subagents for that.
All paths are from the root of the repo.

## What's here
| Path | What it is |
| --- | --- |
| CLAUDE.md | Rules every Claude session follows; loaded automatically |
| docs/ARCHITECTURE.md | Modules, ownership, data flow, safety layers |
| docs/CONTRACTS.md | Shared Swift types and protocols; the code is in NightcueCore, frozen since the tag `v0-contracts` |
| docs/workstreams/ws0 ... ws5 | One brief per workstream: owned paths, tasks, acceptance criteria. Its log lies beside it, as `<ws-id>-log.md` |
| docs/prompts/manager.md, implementer.md | First message for each session; `{{WS_ID}}` is filled in by the script |
| .claude/agents/ | reviewer (fresh-eyes review), verifier (runs tests), researcher (checks Apple docs), auditor (privacy, edge cases and bugs at milestones) |
| scripts/ws.sh | Starts a manager or implementer session in the workstream's worktree, and switches on the privacy check before each push |

## One-time setup
1. Install Xcode 26.6 (with the iOS 26.5 simulator runtime), cmux, and Claude Code v2.1.232 or later (cross-session messaging and @-mentions).
2. Clone the repo, and run `scripts/make-simulators.sh`: each workstream tests on its own simulator.
   Worktrees branch from the remote default branch, so anything new on `main` must be pushed first.
   Keep the main folder up to date too (`git pull`): the check before each push runs from there.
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
1. ws0-foundation alone until it tags `v0-contracts` and pushes main (done on 2026-12-22).
2. Then up to three more pairs: ws4-policy, ws2-audio, ws1-sessions (the core loop).
3. Add ws3-sensing and ws5-ui when you have attention to spare. ws0 stays open as the integrator.

Each extra pair costs your review time and usage; three at once is a sensible ceiling for one
person reviewing.

## When pairs finish a milestone
The manager opens a PR to main with evidence. ws0 reviews it and has it audited, and merges it once the audit has
nothing critical or high and CI is green. Ryan is asked first if a PR changes the frozen contracts,
weakens a privacy or safety rule, or would merge without CI passing. Other
workstreams pull main at their next task boundary (`git merge origin/main`).
