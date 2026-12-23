# Nightcue

iOS app (iPhone first) for Ryan's own use. While you study in any app, it plays a soft
"signature" sound unique to that subject. That night it replays the signature, barely
audible, during likely deep sleep (targeted memory reactivation). It logs only subject
and minutes studied, never note content.

## Read before working
1. docs/ARCHITECTURE.md: modules, ownership, rules, data flow
2. docs/CONTRACTS.md: shared types and protocols (frozen after WS0)
3. docs/workstreams/<your-workstream>.md: your brief, owned paths, tasks
4. docs/workstreams/<your-workstream>-log.md: current task, decisions, reviews

## Layout
```
Nightcue.xcodeproj            app shell + widget extension          (owner: ws0)
App/  WidgetExtension/        composition root, extension host      (owner: ws0)
Packages/Shared/              pure Swift, builds on macOS and Linux
  Sources/NightcueCore        contracts                             (owner: ws0, frozen)
  Sources/NightcueTestSupport fakes + conformance suites            (owner: ws0)
  Sources/NightcuePolicy      night planner + cue controller        (owner: ws4)
Packages/Features/            iOS frameworks, test on simulator
  Sources/NightcueSessions    data store, App Intents, widgets      (owner: ws1)
  Sources/NightcueAudio       AVAudioSession/Engine, all sound      (owner: ws2)
  Sources/NightcueSensing     sleep estimates, HealthKit read       (owner: ws3)
  Sources/NightcueUI          SwiftUI screens                       (owner: ws5)
Packages/*/Tests/<Module>Tests            unit tests, owned by the implementer
Packages/*/Tests/<Module>AcceptanceTests  acceptance tests, owned by the manager
Spikes/<name>/                throwaway experiments, never imported
Tools/replay/                 replay CLI for logged nights          (owner: ws4)
```

## Hard rules
1. Edit only the paths your brief owns. Need something elsewhere? Ask your manager.
2. Feature modules import NightcueCore and Apple frameworks, never each other. One exception:
   NightcueUI may import NightcueTestSupport inside `#if DEBUG`, for previews only.
3. After the `v0-contracts` tag, NightcueCore changes need a Contract Change Request approved by
   Ryan. Before it, the ws0 manager may decide and log them.
4. Swift 6 language mode, strict concurrency. No force unwraps or `try!` in Sources/.
5. No third-party dependencies without Ryan's OK.
6. Night sound safety: every cue goes through CueController output, and
   NightAudioEngine clamps to the ceiling as a second guard. Never bypass either.
7. Only NightcueAudio touches AVAudioSession. Others get audio data through Core protocols.
8. Never commit secrets, audio recordings, or health data. Test fixtures are synthetic. Logs and commit messages hold
   conclusions only: no device names or identifiers (model and iOS version are fine), and no levels or clock times from
   a real night.
9. Claims about Apple API behaviour need a source or a device test (use the researcher
   subagent). Don't settle them from memory.
10. Nothing leaves the phone. One exception, off by default: if Ryan turns on subject names, iOS can show them on their own Mac
    or Apple Watch. In Swift outside tests: no networking or http(s) URLs, no iCloud or CloudKit,
    no recording audio to files. No subject names, scores or sleep data in logs, `print` or crash text. Stores keep
    the default file protection, so they can be written while the phone is locked. No Team ID in any file: every
    project, spikes too, takes it only from the ignored `Config/Local.xcconfig`. Never pick a team in Xcode's Signing
    tab, which writes it into the project file. `scripts/check-privacy.sh` checks this in CI, and before each push once
    `scripts/ws.sh` has run. That check runs from the main folder: keep it on an up-to-date main.
11. Nothing that can be seen or heard on a locked phone names a subject by default: widgets, Live Activities, controls,
    notifications, Now Playing, and App Intent dialogs, results and suggestions (Siri, Spotlight). No part of a notification, and nothing that CarPlay can show, ever
    names one, also with names turned on.

## Verify (WS0 makes these exact; run in this order)
```
swift test --package-path Packages/Shared
swift test --package-path Tools/replay
xcodebuild test -scheme Features-Package -destination 'platform=iOS Simulator,name=<your simulator>' (from Packages/Features)
xcodebuild test -scheme Nightcue -destination 'platform=iOS Simulator,name=<your simulator>'
swift format lint --strict --recursive Packages App WidgetExtension Tools
```
Switch the simulator on first: `xcrun simctl bootstatus <your simulator> -b`. From off, it can refuse to
open the app ("Busy", "Application failed preflight checks").

Each workstream uses its own simulator (named in its brief) so parallel test runs
don't collide.

## Disk space and build turns
Check `df -h /System/Volumes/Data` before each build. Builds also fill the memory, and macOS then uses the disk for it.
- 25 GB free or more: every workstream may build.
- 15 to 25 GB: one workstream at a time, one run at a time. The ws0 manager gives out the turns; say when you are done. A turn covers
  `xcodebuild`, simulator runs and extra build copies, also by subagents. Plain `swift test` needs none, also when it
  has to build again after a clean-up.
- Below 15 GB: nobody starts a build, `swift test` included. Tell the ws0 manager, who tells Ryan.

After every review, manager and implementer delete the build files they made, and shut down their simulator when it isn't
needed. Look before deleting, and leave other workstreams' files alone.

## Audit gate
The manager runs the `auditor` subagent, fresh each time, giving it only the commit or range and the brief paths:
- after each accepted task that touches data, audio, permissions, storage or the night flow;
- before every PR to main is merged, on its final commit;
- after every workstream merge, on main as merged.

Not for small tooling fixes. Every finding is fixed or logged, with a reason and an owner, before the next task
or the merge. Critical and high findings are fixed, not only logged. The one exception is a finding that needs a device
test or a contract change first: the log then names its owner and what may not happen until it is settled. A commit that
only logs findings needs no new audit. The night edge cases it covers are listed in
`.claude/agents/auditor.md`: use that list when writing criteria and tests.

## Commits and branches
- Commit message: `<ws-id>: <what changed>`.
- Each workstream works on its own worktree branch. Don't rebase or push another
  workstream's branch.
- Bring in main only at a task boundary: `git merge origin/main`.

## Pushing to GitHub
- Push the workstream branch after every commit: `git push -u origin HEAD`. This applies to the manager and
  the implementer, and to every commit, including logs and acceptance tests.
- Work reaches `main` only through a pull request that ws0 reviews and merges.
- The ws0 manager merges with a merge commit, without asking Ryan, once the review passed, the audit has nothing critical or high,
  and CI passed. Ask Ryan first if the pull request changes the frozen contracts, weakens a privacy or safety rule, or would merge
  without CI passing. Tell Ryan after each merge in one line.
