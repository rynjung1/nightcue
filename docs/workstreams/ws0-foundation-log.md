# ws0-foundation log

Status: Ryan approved the Phase A plan on 2026-12-21. Task 1 is with the implementer.

## Tasks

| # | Task | Status |
| --- | --- | --- |
| 1 | Both packages with all targets and test targets, format config, make-simulators.sh, sideways-import check | sent |
| 2 | NightcueCore: docs/CONTRACTS.md as code, with approved fixes from CCR-1 | CCR-1 approved; starts after task 1 is accepted |
| 3 | FakeClock and a scriptable, call-recording fake per protocol | proposed |
| 4 | Conformance suites: 3 stores, StudySoundPlayer, NightAudioEngine, HearingCheck | proposed |
| 5 | Conformance suites: SleepSignalSource, SleepHistoryProvider, NightPlanning, CueControlling | proposed |
| 6 | Xcode project: app, widget extension, capabilities, shared scheme | proposed |
| 7 | GitHub Actions CI, exact Verify commands in CLAUDE.md, ws.sh test | proposed |
| 8 | Fresh-clone check, contract diff, PR to main; after merge, tag v0-contracts | proposed |

Full specs are written one at a time, when each task starts. Phase B is split after the tag.

### Task 1: package skeletons and guard scripts

**Goal.** Every other workstream has a target to build in, and a sideways import fails a check.

**Acceptance criteria**
1. `Packages/Shared`: iOS 26.5 and macOS 15; library products and targets NightcueCore,
   NightcueTestSupport (depends on Core), NightcuePolicy (depends on Core).
2. `Packages/Features`: iOS 26.5; library products and targets NightcueSessions, NightcueAudio,
   NightcueSensing, NightcueUI, each depending only on NightcueCore from `../Shared`.
3. Every module except NightcueTestSupport has `<Module>Tests` and `<Module>AcceptanceTests`
   targets that depend on the module and NightcueTestSupport. Tests use Swift Testing.
4. Swift 6 language mode in every target. No third-party dependencies.
5. `swift test --package-path Packages/Shared` passes with zero warnings.
6. From `Packages/Features`, `xcodebuild test -scheme Features-Package` passes on `NC-ws0`.
   If the scheme has another name, report what `xcodebuild -list` prints.
7. `scripts/check-imports.sh [root]` (default: this repo) exits 0 when clean, and 1 on a
   violation, naming the file. Sources of the four feature modules and NightcuePolicy may not import each other.
   Sources in Shared may import only Foundation and NightcueCore.
8. `scripts/make-simulators.sh` creates NC-ws0 to NC-ws5 as iPhones on iOS 26.5. Running it again
   creates nothing new, and it never deletes or changes another simulator.
9. `.swift-format` exists and `swift format lint --strict --recursive Packages` passes.

**Acceptance tests.** `python3 Tests/AppAcceptanceTests/Scripts/test_task1_packages.py -v`
(criteria 1 to 4 and 7 to 9). Criteria 5 and 6 are checked by running the commands. The
`*AcceptanceTests` folders already hold manager-owned placeholders; don't edit them.

**Paths.** Both Package.swift files, `scripts/`, `.swift-format`, and one minimal placeholder file in each
module's Sources folder and each `<Module>Tests` folder. Later owners replace the placeholders.

**Out of scope.** Contract types, fakes, the Xcode project, CI, CLAUDE.md edits.

**Main risk.** SwiftPM may let an undeclared import compile when the other module is already
built, so target dependencies alone don't prove rule 2. The script has to catch it.

#### Task 1 plan (implementer)

- **Approach.** Two manifests at tools version 6.0 (Swift 6 mode by default, no per-target
  overrides). Placeholders are comment-only sources and one empty Swift Testing test per unit target.
- **check-imports.sh.** Bash wrapper around Perl (present on macOS and Linux CI). It blanks out
  comments and string literals first, then looks at every `import` anywhere in the file, not only at
  line starts. It reports `file:line`, and exits 2 if it finds nothing to scan, so a wrong path can't pass.
- **make-simulators.sh.** Reads `simctl list -j`, creates only missing names, and never deletes. If an
  `NC-wsN` name exists with the wrong runtime or type, it stops and says so instead of changing it.
- **.swift-format.** 4 spaces (as in CONTRACTS.md), 100 columns, and the no-force-unwrap and
  no-force-try rules turned on, to back hard rule 4.
- **Files.** Both Package.swift, `scripts/check-imports.sh`, `scripts/make-simulators.sh`,
  `.swift-format`, one placeholder per Sources and `<Module>Tests` folder, this log.
- **What could go wrong.** Undeclared sideways imports may compile (I will test this), the
  generated Features scheme may have another name, and odd import spellings may slip past the script.

#### Task 1 report (implementer), code at c08ea9e

**Files.** Both Package.swift, one placeholder per Sources and `<Module>Tests` folder,
`scripts/check-imports.sh`, `scripts/make-simulators.sh`, `.swift-format`, this log.
Commit 810dbea (the brief updates) is the manager's.

**Ran at c08ea9e**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 4 tests passed, 0 warnings |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed, no warnings on this incremental run; the first full build had 8, see gap 1 |
| `test_task1_packages.py -v` | 12 of 12 passed |
| `scripts/check-imports.sh` | exit 0, 7 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**Extra checks, before the commit, on the same sources**
- `xcodebuild -list` shows Features-Package plus one scheme per module.
- 14 more inputs to check-imports.sh gave the expected exit code, including split-line imports,
  nested comments and strings containing `/*`. A missing root exits 2.
- Main risk confirmed: with NightcueAudio already built, an undeclared `import NightcueAudio` in
  NightcueSessions gives BUILD SUCCEEDED. From a clean build it fails. `swift build` in Shared also
  accepts an undeclared, already built import. So the script has to run in CI.
- make-simulators.sh with a stubbed `xcrun` reporting NC-ws0 on iOS 18: exits 1, creates nothing.

**Not verified.** Linux (not run); a real device (not needed here).

**Known gaps**
1. The Features build prints 8 "Metadata extraction skipped. No AppIntents.framework dependency
   found" warnings from Apple's tool. Criterion 5 covers only Shared, so I left them.
2. check-imports.sh accepts `import NightcueTestSupport` in feature sources. Criterion 7 doesn't
   list it, but hard rule 2 forbids it. It depends on Q5, so I need a decision.
3. Criterion 7 also stops NightcueTestSupport from importing `Testing`. If the task 4 and 5
   conformance suites use `#expect`, the rule needs an exception.

## Decisions

- **D1. iOS 26.5 deployment target** (Ryan). His iPhone runs 26.5.2, and 26.5 is the installed
  simulator runtime. Rejected: 26.5.2, because the 26.5 simulator could not run the app.
- **D2. Xcode 26.6** (Ryan). Rejected: moving to Xcode 27 now.
- **D3. Import rule enforced by a script**, not only by target dependencies. Rejected: relying on
  the build, for the reason in task 1's main risk.
- **D4. Lint runs with `--strict`.** Observed with swift-format 6.3.0: plain `lint` exits 0 even
  when it prints warnings. Rejected: the current Verify command, which could never fail on them.
  CLAUDE.md is updated in task 7.
- **D5. Core acceptance tests live in `Packages/Shared/Tests/NightcueCoreAcceptanceTests`**, the
  pattern in CLAUDE.md. Rejected: only `Tests/AppAcceptanceTests`, which can't run under `swift test`.
- **D6. Safety suites need a probe and broken fakes** (Ryan). In tasks 4 and 5, suites read the level actually
  played through a test probe, and must fail against deliberately broken fakes. Rejected: suites
  that only check calls succeed.
- **D7. Signing** (Ryan): his paid team, the one Pathfinder Run uses. App ID `com.rynjung.nightcue`.
- **D8. No real-night data in the repo** (Ryan), including level-only recordings. The repo is
  public. It goes in the gitignored `Fixtures/private/`. ws3's brief says so.

## Reviews

None yet.

## Needs Ryan

- Q5 (needed before the ws5 pair starts): ws5's brief wants previews that run on fakes, but ws0's brief lets NightcueUI
  depend only on NightcueCore. Task 1 follows the stricter rule for now.
  - Ryan's lean: NightcueUI may depend on NightcueTestSupport for previews only.
  - Manager's recommendation: agree, with a guard. The import and every preview that uses a fake sit
    inside `#if DEBUG`; `check-imports.sh` rejects any other use in NightcueUI and any use in the other
    feature modules; task 6 checks that a Release app build contains no fakes. The guard matters
    because the package dependency itself is not limited to previews, and a fake engine or store in
    the real app would fail silently.
  - Rejected: a separate previews target. It keeps fakes out by structure, but moves previews away
    from their views and forces view access to widen beyond `internal`.
  - If approved: added to task 3, with the ws0 and ws5 briefs and CLAUDE.md rule 2 updated to match.

## Contract Change Requests

### CCR-1: three fixes before the freeze (approved by Ryan 2026-12-21, as drafted)

**1. Lower the engine's ceiling mid-night.** Affects ws2, ws4 and the ws0 coordinator.

```swift
public enum NightAudioError: Error, Equatable, Sendable {
    case notRunning                        // no night in progress
    case invalidCeilingReduction           // negative, NaN or infinite: would raise or corrupt it
}

// added to NightAudioEngine
/// Lowers tonight's ceiling and returns the new one. Applies at once, including to a cue that
/// is already sounding. Throws, leaving the ceiling unchanged, if `decibels` is negative or not
/// finite. Only the next `beginNight`, with a new hearing check, can set a higher ceiling.
func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS
```

It takes decibels, like `CueAction.lowerCeiling`, so the coordinator passes the value straight
through. Rejected: `lowerCeiling(to:)`, because the coordinator would have to track the current ceiling.

Invariant 1 becomes: "A `.play` level is at most the current ceiling: `plan.ceiling` minus every
`.lowerCeiling` emitted so far tonight. NightAudioEngine lowers its own ceiling to match, clamps
again, and never raises it during a night."

**2. Cap cue time by count.** Affects ws4 and ws5. No new field.

`maxCueTime` comment becomes: "default 1_800 (30 min of cueing); cue time = cues × cueInterval".
Invariant 3 becomes: "Cues per night × `plan.cueInterval` ≤ `plan.maxCueTime` (defaults: 180
cues); gap between cue starts ≥ `plan.cueInterval`." Control cues on an adaptation night count too.

**3. Delete everything, and store self-check scores.** Affects ws1 and ws5.

```swift
// added to SubjectStore, StudySessionStore and NightLogStore
func deleteAll() async throws

public struct SelfCheckScore: Hashable, Codable, Sendable {
    public var subjectID: SubjectID
    public var date: Date
    public var score: Double               // 0...1, share of practice problems correct
}

public protocol SelfCheckStore: Sendable {  // implemented by NightcueSessions, ws1
    func save(_ score: SelfCheckScore) async throws
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore]
    func deleteAll() async throws
}
```

Saving the same subject and date again replaces the score. Rejected: scores inside NightSummary,
because a self-check can happen on a day with no logged night.

**Follow-up:** the ws1, ws2, ws4 and ws5 briefs are updated. Task 2 updates docs/CONTRACTS.md, the
safety layers in docs/ARCHITECTURE.md and the code together.
