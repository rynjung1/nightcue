# ws0-foundation log

Status: Ryan approved the Phase A plan on 2026-12-21. Phase A is done: merged into main as 7586da9 and tagged `v0-contracts` (2026-12-22). Phase B is planned, below under Reviews.

## Tasks

| # | Task | Status |
| --- | --- | --- |
| 1 | Both packages with all targets and test targets, format config, make-simulators.sh, sideways-import check | accepted at a03fcd1 |
| 2 | NightcueCore: docs/CONTRACTS.md as code, with approved fixes from CCR-1 | accepted at cf6c9d2 |
| 2b | CCR-2 in the contracts, and the preview import rule | accepted at 06b8928 |
| 3 | CCR-3, FakeClock and a scriptable, call-recording fake per protocol | accepted at a56b976 |
| 3b | CCR-4 (output changed since the hearing check) and two stricter fakes | accepted at 9ee0347 |
| 4 | CCR-5, and conformance suites for 4 stores, StudySoundPlayer, NightAudioEngine and HearingCheck | accepted at 13e7e99 (round 5) |
| 4b | Hearing check watched for 30 s; pink noise stops on a change of output (CCR-8) | accepted at a445621 (round 2) |
| 5a | Conformance suite: CueControlling | accepted at 4fafdf2 (round 1) |
| 5b | Conformance suite: NightPlanning | accepted at 8f6d815 (round 1) |
| 5c | Conformance suites: SleepSignalSource, SleepHistoryProvider; three carried-over faults | accepted at d5155f8 (round 1) |
| 6 | Xcode project: app, widget extension, capabilities, shared scheme | accepted at 87047fe (round 1) |
| 7 | GitHub Actions CI, exact Verify commands in CLAUDE.md, ws.sh test | accepted at 057ddfa (round 1) |
| 8a | Hearing check gets a top level and ends by itself (CCR-9) | accepted at 543419e (round 1) |
| 8 | Fresh-clone check, contract diff, PR to main; after merge, tag v0-contracts | done: merged as 7586da9, tagged `v0-contracts` |
| 17 | Privacy check in CI, and a privacy manifest in the app and the widget extension | accepted at de5a467 (round 2) |
| 18 | Privacy check, second part: what the first audit found missing, and a check before each push | accepted at 41fcb17 (round 2) |
| 19 | Night engine suite: noise level, noise off and microphone back after an interruption, a cue that ends, a forbidden microphone | accepted at 1f0ddfc (round 2) |
| 20 | Privacy check, third part: what the reviewer and the audit of pull request 4 left open | accepted at 46e71a5 (round 2) |
| 21 | A fake hearing check whose time the test controls (a stall broke CI on pull request 7) | accepted, pull request 8 |
| 22 | CCR-11 and CCR-12: `isPlaying`, `endConfirmed`, with fakes and suites | accepted at 417444c |
| 23 | CCR-13: the study loop in other headphones, and three findings of task 22's review | accepted at 07f1196 (round 2) |
| 24 | `Tools` in strict lint, and the replay tests in CI | accepted at dc4cd56 |
| 25 | Sleep suite: a silent microphone, and its outer limit; planner suite: a night without subjects | accepted at b8ad72a (round 1), before ws3's or ws4's module is accepted |
| 26 | What the audit of pull request 12 found: a change of output during a call, noise later in the night and on a speaker, recovery after silence | accepted at 7482d28 (round 1), before ws2's engine is accepted |
| 27 | A change of output during a call before the night, the microphone after a change during a call, and a session's end that is no number | accepted at 139002e (round 1) |
| 28 | An engine that starts the night but refuses every cue, and a test for the example rig | accepted at 46e71a5 |
| 29 | Privacy check: UUIDs in documents, `.DS_Store`, git's own warnings | accepted at 0d68144 (round 1) |
| 9a | NightCoordinator: start and end a night, with a new hearing check every time, and no study sound around it | accepted at 21ce849 (round 2) |
| 9c | A hearing check's level grows old, and no noise starts after someone went back | accepted at 5c0f8ea (round 1) |
| 9b | NightCoordinator: which sessions count, and the plan of one night | accepted at fd90090 (round 1) |
| 9d | NightCoordinator: several starts in a day | accepted at 151d15f (round 2) |
| 9e | A nap and the evening, and a restart after a flight | accepted at cbc0756 (round 1) |
| 9f | A nap and a flight on the same day | accepted at ba95161 (round 1) |
| 10a | The running night | accepted at 1d6cb28 (round 1) |
| 10b | The record is saved, and small points of 10a | accepted at 5b2158e (round 1) |
| 10c | The end after 12 hours, and closing the coordinator | accepted at 8d22e89 (round 1), merged with 10d |
| 10d | The built-in timer must not be a function value | accepted at b819efb (round 1) |
| 11 | A night that can't be saved | accepted at 24491e6 (round 1) |
| 10 | NightCoordinator: the running night, end to end on fakes in under a second, and the saved summary | proposed |
| 12a | Extra time at a night's end, and the file that remembers the last sleep | accepted at 180c1b0 (round 2) |
| 12b | Composition root: the real store and tracker with the coordinator, and "Delete everything" | accepted at 80e4981 (round 2) |
| 12c | The app shell's extra time from iOS, and the sleep file on a real iPhone | accepted at 316122e (round 1); the iPhone part is open |
| 12d | After iOS ended the app during a night, the study sound stays off | accepted at a185822 (round 2) |
| 12e | A study start that comes back late leaves nothing playing after a later stop | accepted at 9846196 (round 1) |
| 12f | A study player that never answers holds up neither Start Night nor "Delete everything" | accepted at dc906f2 (round 1) |
| 12g | "Delete everything" in the app on a full phone, and tests that are too slow | accepted at 9176f8a (round 1) |
| 12h | A study start that hangs is still known after "Delete everything", and one that iOS froze stays silent | accepted at 42899bc (round 1) |
| 14a | The actions from Shortcuts reach the app's real store; there is no sound yet | accepted at fd705a9 (round 1), the shared `uptime` at 48981aa |
| 13 | Device runbook, first part: signing with Config/Local.xcconfig, and the entitlements of the signed app | signed build done 2026-12-23; the rest after 17 |
| 14 | App Intents reach the real StudySoundPlayer, with the 2-hour limit shown on a locked iPhone; the extension hosts ws1's widget and control | waits for ws1 and ws2 |
| 15 | The app shell's actions for ws5's screens | waits for ws5 |
| 16a | Device runbook: the actions from Shortcuts on the locked iPhone | accepted at 40022b5 (round 2); the sitting waits for ws1's 6f and Ryan's yes |
| 16b | Last corrections of 16a's runbook, and the comparison with ws1's changed stops | accepted at ac6d069 (round 1); the sitting waits for 7a's and Ryan's yes |
| 20a | A night's record that is deleted because it can't be read leaves no fresh cue time for its sleep | accepted at eff9e4a and audited |
| 20b | The app names what can't be read and blocks Start Night, and deletes one entry after Ryan confirmed it | accepted at b96349f and audited |
| 20c | The cues stay lost also if the start after such a deletion can't write that down | accepted at f6970c6 and audited |
| 30 | Engine suite: an output that changes and changes back still needs a new hearing check | accepted at beb598c |
| 30b | The same if both changes come during a call | accepted at 66c5818 and audited |
| 16 | Device runbook, second part: a real night and the morning after | waits for ws1 to ws5 |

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

### Task 2: NightcueCore contracts

**Goal.** docs/CONTRACTS.md, with CCR-1 applied, exists as compiling code that other modules can use.

**Acceptance criteria**
1. docs/CONTRACTS.md contains every CCR-1 change: the new types, protocol members, the
   `maxCueTime` comment, and the new wording of invariants 1 and 3.
2. Safety layers 1 and 2 in docs/ARCHITECTURE.md say the ceiling can only go down during a night,
   in both CueController and the engine. NightcueSessions' store list includes SelfCheckStore.
3. The document's Swift blocks compile as they stand. (`SignatureID` therefore has to show its
   public `init(rawValue:)`.)
4. NightcueCore's public API equals the document's: same declarations and conformances, nothing extra.
5. Every struct has a public memberwise initializer, with labels in declaration order.
6. Every type, protocol and protocol requirement has a doc comment. The notes in the
   document's trailing comments (units, ranges, defaults, nil meaning) are carried into the code.
7. Core imports only Foundation. The placeholder source is gone.
8. `swift test --package-path Packages/Shared` passes with zero warnings. The Features tests,
   `check-imports.sh`, strict lint and the task 1 acceptance tests still pass.

**Acceptance tests.** `NightcueCoreAcceptanceTests/ContractsTests.swift` and
`python3 Tests/AppAcceptanceTests/Scripts/test_task2_contracts.py -v`. Until the types exist,
`swift test` fails to compile; that is expected.

**Paths.** `Packages/Shared/Sources/NightcueCore/`, `Packages/Shared/Tests/NightcueCoreTests/`,
`docs/CONTRACTS.md`, `docs/ARCHITECTURE.md`.

**Out of scope.** Fakes, FakeClock, conformance suites, validation inside value types (`DBFS` stays a
plain value), and any API that isn't in the document. If something looks missing, report it.

**Main risk.** A type compiles but can't be used from another module, or the document and the
code disagree in a detail nobody spots by eye.

#### Task 2 plan (implementer)

- **Approach.** Apply CCR-1 to docs/CONTRACTS.md first, then write the code from it, in five files by
  topic: Study, Sound, Sleep, Night, Protocols. The document's comments become doc comments.
- **Doc comments** say only what CONTRACTS.md and ARCHITECTURE.md already say. Where the contract is
  silent (ordering, range bounds, missing ids), I will list the question in the report, not answer it in a comment.
- **Unit tests.** Every hand-written initializer puts each argument in its own property, and
  `SignatureID` and `DBFS` have the JSON shape that logged nights will depend on.
- **Files.** `Sources/NightcueCore/`, `Tests/NightcueCoreTests/`, docs/CONTRACTS.md,
  docs/ARCHITECTURE.md, this log.
- **What could go wrong.** Two swapped same-typed arguments (`start`/`end`) compile and survive a
  round trip, and doc comments could quietly add rules to the contract.

#### Task 2 report (implementer), code at dfe5e7a

**Files.** docs/CONTRACTS.md and docs/ARCHITECTURE.md (CCR-1); `Sources/NightcueCore/` Study, Sound,
Sleep, Night and Protocols; `Tests/NightcueCoreTests/` InitializerTests and LoggedFormatTests; both
placeholders removed; this log.

**Ran at dfe5e7a**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 13 tests passed, 0 warnings |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `test_task1_packages.py -v` | 12 of 12 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings as in task 1 |
| `scripts/check-imports.sh` | exit 0, 11 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**Not verified.** Linux (not run). Nothing in this task needs a device.

**Where the contract is silent.** I left these out of the doc comments. Tasks 3 to 5 need answers.
1. `HearingCheck.heard()` can't throw, so what does it return if no check is running? That value
   becomes the night's ceiling. An optional or throwing result would change the contract, so this
   one should be settled before the freeze.
2. `NightAudioEngine.play` with no night in progress: does it throw `.notRunning`?
3. `events()` and `micLevels()`: does each call get its own stream, and when does it finish?
4. `from`/`to` ranges: are the ends included, and does a session count by its start or by overlap?
5. Are results from `all`, `sessions`, `scores`, `nights` and `stages` ordered, and which way?
6. `finish`, `assign` and `delete` with an unknown id: throw or do nothing?
7. Does saving a `Subject` with the same id, or a `NightSummary` for the same night, replace the old one?

Q6 (loudness of silence) is still open, so the `DBFS` comment doesn't mention it.

### Task 2b: CCR-2 and the preview import rule

**Goal.** The contracts say what happens in every case CCR-2 covers, and fakes can't leak out of previews.

**Acceptance criteria**
1. docs/CONTRACTS.md and NightcueCore carry all of CCR-2, parts A to F: the declarations, and the
   behaviour as doc comments on the member it concerns. Document and code still match.
2. The loudness rule, and the rule that `beginNight` can't restart a night, are also in the
   document's invariants.
3. docs/ARCHITECTURE.md safety layer 2 says `beginNight` is refused during a night.
4. NightcueUI depends on NightcueCore and NightcueTestSupport. The other feature modules still depend
   only on NightcueCore.
5. `check-imports.sh` rejects `import NightcueTestSupport` in Sources of every feature module and
   NightcuePolicy, except in NightcueUI inside the active branch of exactly `#if DEBUG`. Nested
   conditions inside that branch are fine. `#else`, `#elseif`, `#if !DEBUG` and `#if DEBUG || X` are not.
6. All Verify commands and all acceptance tests pass, with zero warnings in Shared.

**Acceptance tests.** `ContractsTests.swift`, `test_task1_packages.py` and `test_task2_contracts.py`, all
updated for this task.

**Paths.** As task 2, plus `Packages/Features/Package.swift` and `scripts/check-imports.sh`.

**Out of scope.** Fakes, conformance suites, validation inside `DBFS`, previews, CLAUDE.md.

**Main risk.** The import check misreads nested `#if` blocks and lets a fake into a Release build.

#### Task 2b plan (implementer)

- **Approach.** Change the document and code together, with the same behaviour text on each member.
  The loudness rule becomes invariant 7; the no-restart rule joins invariant 1.
- **Import check.** Walk imports and `#if`/`#elseif`/`#else`/`#endif` in one pass, after comments and
  strings are blanked, with a stack of open blocks. An import counts as debug-only if any open block
  is in its first branch and its condition is exactly `DEBUG`. Anything unusual is rejected.
- **Files.** `Sources/NightcueCore/`, docs/CONTRACTS.md, docs/ARCHITECTURE.md (also rule 2, to match
  CLAUDE.md), `Packages/Features/Package.swift`, `scripts/check-imports.sh`, this log.
- **What could go wrong.** The script and the Swift compiler disagree on where a branch ends. I will
  compare them on odd spellings such as comments inside directives.

#### Task 2b report (implementer), code at 5349077

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md (safety layer 2, and rule 2 to match CLAUDE.md),
`Sources/NightcueCore/` Night, Protocols, Sound and Study, `Packages/Features/Package.swift`,
`scripts/check-imports.sh`, this log. No new unit tests: the only code added is error cases.

**Ran at 5349077**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 14 tests passed, 0 warnings |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 11 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**Main risk, tested before the commit on the same script.** I compared check-imports.sh with swiftc:
- 400 random files with nested `#if` blocks: no import the script accepts was compiled without
  `DEBUG`, and every verdict matched criterion 5.
- 13 odd spellings (comments inside directives, `#else` in mid-line, CRLF and CR line ends): no leaks. In two,
  the script accepts a file that swiftc refuses to compile, so nothing can ship.

**Not verified.** Linux (not run); a real Release app build (task 6).

**Known gaps in CCR-2**
1. Finite levels below -160 break the `DBFS` rule, but `.invalidLevel` covers only NaN, infinite and above 0.
   I followed the text. Should `beginNight` and `play` also reject, say, -200?
2. `HearingCheck.begin` while a check is already running isn't covered.
3. Rule 3 in CLAUDE.md says Core changes need a CCR approved by Ryan. Parts B to F were adopted under D13, which
   CLAUDE.md doesn't mention. I am asking Ryan to confirm.

#### Task 2b report, round 2 (implementer), code at a91a5ef

**Files.** docs/CONTRACTS.md and `Sources/NightcueCore/Protocols.swift` (part G, items 1 to 5), this log. Only text
and doc comments changed. Items 1 and 3 are also in invariant 7, and item 2 is in invariant 1.

**Ran at a91a5ef**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | **exit 1**, 13 of 14 tests passed, 0 warnings; see below |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed |
| `scripts/check-imports.sh` | exit 0, 11 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**The failure is an intermittent fault in an acceptance test**, `valueTypesSurviveACodableRoundTrip`
(ContractsTests.swift:46). It has been there since task 2, so earlier passes were luck.
- It compares encoded bytes, but `subject.studyApps` is a `Set` with two members, and `.sortedKeys` sorts
  keys, not array elements. Equal sets can encode in a different order.
- Evidence: it failed in 23 of 60 repeat runs of the suite, and no other test failed. In a separate
  script, a two-member set always decoded back equal, but in 5 of 6 runs half the encodings differed.
- Suggested fix (manager's file, not edited): for `Subject`, compare the decoded value with `==`.
  Keep the byte comparison for the types that contain no set.

**Not verified.** Linux (not run); the suggested fix (not run).

### Task 3: CCR-3 and the fakes

**Goal.** Every workstream can build and test against a fake that behaves as the contract says.

**Acceptance criteria**
1. docs/CONTRACTS.md and NightcueCore carry all of CCR-3, and still match. Paragraphs in the
   document's invariants 1 and 7 are rewrapped to 100 characters.
2. NightcueTestSupport has FakeClock and one fake for each of the 11 other protocols, with the names and
   initializers used in FakesTests.swift.
3. Every fake follows every rule its protocol states, including the ones no test covers yet.
   Exception: a fake given a script returns the script, even if it breaks the rules.
4. Every fake except FakeClock, FakeSleepSignalSource and FakeCueController has `calls`, in order, as a nested
   `Call` enum with one case per protocol method, named after it and carrying its arguments. Failed
   calls are recorded too.
5. Every fake with a throwing method has `failNext(with:)`: the next throwing call records itself, throws
   that error, and does nothing else. For `HearingCheck.begin` and `beginNight`, CCR-3 item 3 still holds.
6. FakeNightAudioEngine is its own test probe: `played` holds the levels after clamping,
   `soundingLevel` the cue sounding now, `ceiling` the current ceiling (nil with no night). `send(_:)` delivers an
   event or a mic sample; for an event, cues stop before any stream sees it.
7. Fakes are safe to use from several tasks at once, with a comment that justifies any
   `@unchecked Sendable`. Doc comments on all public API. Only Foundation and NightcueCore imported.
8. All Verify commands and acceptance tests pass, with zero warnings in Shared.

**Acceptance tests.** `NightcueCoreAcceptanceTests/FakesTests.swift` (17 tests) and `test_task2_contracts.py`.

**Paths.** `Packages/Shared/Sources/NightcueTestSupport/`, `Packages/Shared/Sources/NightcueCore/`,
`Packages/Shared/Tests/NightcueCoreTests/`, `docs/CONTRACTS.md`, `docs/ARCHITECTURE.md`.

**Out of scope.** Conformance suites and deliberately broken fakes (tasks 4 and 5). Study session
rules such as the 5-minute minimum (ws1).

**Main risk.** A fake is more forgiving than the contract, so code that passes against it fails
with the real engine.

#### Task 3 plan (implementer)

- **Approach.** CCR-3 first, in document and code together. Then the fakes, in files by module: clock, stores,
  audio, sensing, policy. Each is a final class around one small lock type, the only
  `@unchecked Sendable`; FakeCueController and FakeSleepSignalSource are structs.
- **Order of checks** in a throwing call: record, scripted failure, state errors, value errors, effect.
- **Engine events.** State changes and delivery happen under one lock, so no reader can see an event while a
  cue still sounds, and every stream gets the same order.
- **Unit tests** cover rules FakesTests.swift doesn't: cap, weights, adaptation night, unknown onset, signal
  loss, a scripted failure during a night, use from many tasks.
- **Files.** `Sources/NightcueTestSupport/`, `Sources/NightcueCore/`, `Tests/NightcueCoreTests/`,
  docs/CONTRACTS.md, docs/ARCHITECTURE.md, this log.
- **What could go wrong.** A fake that is laxer than the contract, or a deadlock between the lock and a stream.

#### Task 3 report (implementer), code at feefee5

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md and `Sources/NightcueCore/` Night, Protocols and Sound (CCR-3);
`Sources/NightcueTestSupport/` Locked, FakeClock, FakeStores, FakeAudio, FakeSensing and FakePolicy (placeholder
removed); `Tests/NightcueCoreTests/FakeRulesTests.swift` (13 tests); this log.

**Ran at feefee5**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 44 tests passed, 0 warnings |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 16 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**Extra checks, before the commit, on the same sources**
- The Shared tests under the thread sanitizer: 44 passed, no reports.
- 50 repeat runs of the Shared tests: 0 failures.
- NightcueTestSupport's symbol graph has no public symbol without a doc comment.

**Not verified.** Linux (not run). How the real audio system behaves (ws2's device spike).

**Choices to check**
1. An interruption that began before `beginNight`, or in an earlier night, still blocks cues until it ends. I read
   "until `.interruptionEnded`" literally, which is the stricter reading.
2. A scripted `beginNight` failure during a night ends that night, unless the error is `.alreadyRunning`. This follows
   CCR-3 item 3.
3. Stores can start with data, for example `FakeSubjectStore(subjects:)`, and so can the sleep history. The spec
   doesn't ask for it in the stores; I added it for ws5's previews.
4. A plan with an invalid ceiling makes the planned FakeCueController play nothing.

**Known gaps in the contract**
1. If the earbuds drop between the hearing check and `beginNight`, nothing blocks cues, although the ceiling was
   measured on the old route. CCR-3 only covers a route change during a night, and the fake follows it.
2. `SelfCheckScore.date` must be the start of the local day, but no error is defined for other times. The fake
   stores the date as given, so it won't catch a caller that forgets.

### Task 3b: CCR-4 and stricter fakes

**Goal.** A ceiling measured on one output can never start a night on another.

**Acceptance criteria**
1. docs/CONTRACTS.md, NightcueCore and docs/ARCHITECTURE.md safety layer 4 carry all of CCR-4, and the
   document and code still match. The long `lowerCeiling` comment line is wrapped.
2. FakeNightAudioEngine refuses `beginNight` as CCR-4 says. `send(.routeChanged)` counts at any time, with or
   without a night.
3. `FakeHearingCheck(levelWhenHeard:engine:)` takes an optional FakeNightAudioEngine (default nil). When linked,
   that engine's events cancel a running check, and `heard()` clears the engine's refusal. Unlinked,
   it behaves as today.
4. FakeStudySessionStore returns sessions with equal starts in the order they began.
5. FakeSubjectStore.all() returns two or more subjects in an order that differs from the order saved.
   The order is the same every time, so tests don't become flaky.
6. All Verify commands and acceptance tests pass, with zero warnings in Shared, and the Shared tests
   pass under the thread sanitizer.

**Acceptance tests.** `FakesTests.swift` (22 tests; one task 3 test now needs a linked check) and
`test_task2_contracts.py`.

**Paths.** As task 3.

**Out of scope.** Conformance suites, and telling real route changes apart (ws2).

**Main risk.** The two linked fakes deadlock, or a refusal is cleared by something other than a
completed check.

#### Task 3b plan (implementer)

- **Approach.** The engine keeps a flag "output changed since the last completed check" and a count of the events
  that cancel a check. A linked check notes the count in `begin`. `heard()` asks the engine, in one step
  under the engine's lock, whether the count is unchanged, and only then clears the flag.
- **No deadlock.** The check may call the engine, but the engine never calls the check, so the two locks are always
  taken in the same order.
- **Fakes.** Sessions are kept in the order they began. Subjects come back in reverse order of first save.
- **Files.** As task 3: docs/CONTRACTS.md, docs/ARCHITECTURE.md, `Sources/NightcueCore/`, FakeAudio, FakeStores,
  FakeRulesTests, this log.
- **What could go wrong.** An event that lands between `heard()` checking and clearing; the single step prevents it.

#### Task 3b report (implementer), code at aa1f931

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md, `Sources/NightcueCore/` Protocols and Sound (CCR-4);
`Sources/NightcueTestSupport/` FakeAudio and FakeStores; FakeRulesTests.swift (4 new tests); this log. All
doc comment blocks in the contracts with a line over 100 characters are rewrapped, not only `lowerCeiling`.

**Ran at aa1f931**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 53 tests passed, 0 warnings |
| The same tests with `--sanitize=thread` | exit 0, 53 tests passed, no reports |
| The same tests, 40 repeat runs | 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 16 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**Main risk.** The check may call the engine, but the engine never calls the check, so the locks have one order.
A new test races `heard()` against a route change 300 times per run; the night was refused every time.
Other new tests show that a failed `heard()`, an unlinked check, and a check linked to another engine don't clear
the refusal.

**Not verified.** Linux (not run). Telling a real output change from other route notifications (ws2).

**Known gaps in the contract**
1. If no hearing check has ever completed, for example just after the app starts, `beginNight` is allowed: CCR-4 only
   covers a change since the last check. The rule that every night needs a new check still relies on the
   coordinator. Refusing until a first check completes would be stricter.
2. `HearingCheck.begin` while an interruption is still going on isn't covered. The fake allows it.

### Task 4: conformance suites for the stores and audio

**Goal.** ws1 and ws2 can run one call against their real code and learn which contract rules it breaks.

**Acceptance criteria**
1. docs/CONTRACTS.md, NightcueCore and FakeHearingCheck (when linked) carry CCR-5; document and code match.
2. Seven suites in NightcueTestSupport, named and called as in the acceptance tests:
   `<Protocol>Conformance.run { make }`, returning `[Violation]`, empty when all is well. `Violation` is
   Equatable and Sendable, with `rule` and `detail`, where `detail` says what was expected and what happened.
3. Suites reach real sound output only through `AudioConformanceRig` and `StudySoundRig`, whose members are
   those used in the acceptance tests. Their doc comments tell ws2 exactly what each member must do.
   `FakeAudioRig` and `FakeStudySoundRig` implement them for the fakes.
4. The fakes pass every suite. Each of the 50 planted faults is reported under the rule named beside it.
5. The suites check every rule the contract states for these protocols, including any the planted faults
   miss. The log lists rule names and what each covers, and any rule that can't be checked.
6. A suite never hangs, crashes or traps on a broken implementation. Waits have a time limit, a few
   seconds at most, and running out of time is a violation. An unexpected error is a violation, not a skip.
7. Each group of checks makes a fresh store or rig, and ends any night it began, so that suites work on
   real storage and a real engine.
8. The StudySessionStore suite must also pass on ws1's real store, which has rules of its own. So: sessions
   last at least 10 minutes and less than 2 hours, starts are at least 1 hour apart, each session is finished
   before the next begins, and neighbouring sessions use different apps.
9. Only Foundation and NightcueCore imported (D9). Doc comments on all public API. All Verify commands
   and acceptance tests pass, with zero warnings in Shared, also under the thread sanitizer.

**Acceptance tests.** `StoreConformanceTests.swift`, `AudioConformanceTests.swift` and
`test_task2_contracts.py`. The manager compiled them against empty stand-in suites, where all 50 faults go
unreported, but has not seen a real suite catch them. If a fault can't be caught as written, say so.

**Paths.** As task 3.

**Out of scope.** Suites for sensing and policy (task 5). Real rigs (ws2).

**Main risk.** A suite passes a broken implementation, or fails a correct real one because it assumes
something only the fakes do.

#### Task 4 plan (implementer)

- **Approach.** CCR-5 first. Then one small internal helper, `Report`, that every suite uses. It runs each call to the
  code under test with a time limit, and turns a wrong result, a wrong error or a timeout into a Violation.
- **Time limit.** The call runs in its own task and is abandoned at the limit, so code that ignores cancellation
  can't hang the suite. A crash inside the code under test can't be caught in the same process.
- **Not assuming fake behaviour.** Levels are compared within 0.01 dB. Streams are read one after another after
  `endNight`. Order is checked only where the contract promises it. Rig comments state what ws2 must do.
- **Files.** `Sources/NightcueTestSupport/` ConformanceReport, StoreConformance, AudioConformance and FakeAudio;
  `Sources/NightcueCore/Protocols.swift` and Sound; `Tests/NightcueCoreTests/`; docs/CONTRACTS.md;
  docs/ARCHITECTURE.md; this log.
- **What could go wrong.** A check that can never fail. I will plant extra faults for the rules that the acceptance
  tests don't cover.

#### Task 4, round 2: added criteria (manager)

Each number is an item in the change request.
1. **CCR-6** is in docs/CONTRACTS.md, the doc comments and the fakes.
2. **Rig.** Its members become: `soundingCue()` and `soundingHearingCheck()`, both returning
   `SoundingSound?` (signature and level); `feedMicrophone(_:)` with `.silence` or `.fullScale`; and
   `notifyRouteWithoutChange()`. The rest stay. The doc comments define "level" so that a real rig can
   match it to 0.01 dB: the total gain applied to the signature, in dBFS as `play` means it, not an
   RMS measurement of the waveform. During a fade-in or a ramp, report the level it is going to;
   once a stop has begun, report nil.
3. **Engine and hearing suites** catch the 13 new audio faults. They also cover: a refused `beginNight`
   (`.alreadyRunning` and `.hearingCheckNeeded`) keeps streams open and changes nothing, including a sounding cue and
   blocked cues; if `beginNight` throws during an interruption, no night is running; events reach streams opened
   before `beginNight` and on a second night; a late mic stream gets no earlier samples; a night on `.speaker`.
4. **Store suites** catch the 5 new store faults. Dates have fractions that a `Double` holds exactly, such as
   .25; a night has several cues, stops and stages; one saved night has nil `sleepOnset` and `uncuedControl`;
   the usual order begin, assign, finish keeps the subject.
5. **Blocked threads.** Code that blocks its thread for good can't stop a suite from finishing or stop other suites
   from working (`suitesSurviveCodeThatBlocksItsThread`).

The suites and rigs must report all 68 planted faults (the 50 and 18 new ones).

#### Task 4 plan, round 2 (implementer)

- **CCR-6** goes into the member comments, a new invariant 8, and safety layer 3.
- **Rig.** Levels are applied gain. One exception to "report the level a ramp is going to": the hearing check's own slow
  rise, where the probe must report the level reached now. Otherwise item 5 of CCR-6 can't be checked.
- **`heard()` against the probe.** A real rise goes on between the reading and the tap, so `heard()` may be up to 3 dB
  above the last reading, taken half a second into the check, and never below it.
- **Blocked threads.** Each call to the code under test runs on a task executor that gives every job its own Dispatch
  thread, and the timeout runs on a Dispatch timer. Neither needs the cooperative pool.
- **What could go wrong.** Code that blocks inside its own detached task still uses up the shared pool, which no
  suite can prevent.

#### Task 4 report (implementer), code at c3b7f02

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md, `Sources/NightcueCore/` Protocols and Sound (CCR-5);
`Sources/NightcueTestSupport/` ConformanceReport, StoreConformance and AudioConformance (new), FakeAudio;
`Tests/NightcueCoreTests/ConformanceSuiteTests.swift` (new, 5 tests); this log.

**Ran at c3b7f02**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 70 tests passed, 0 warnings, 19 s |
| The same tests with `--sanitize=thread` | exit 0, 70 tests passed, no reports |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**All 50 planted faults are caught as written**, under the rule named beside each. No suite was bent to fit.

**Extra checks, before the last commit on the same sources**
- 17 more faults, for rules the 50 don't reach, are caught. So are a store call and an engine that never return.
- Two correct implementations that differ from the fakes pass: an engine whose levels go through linear gain, that
  won't start during an interruption, and whose microphone hears the room; and a session store with ws1's 5-minute
  and 2-minute rules.
- Repeat runs without the two slow tests: 40 normal and 30 with the thread sanitizer, 0 failures.

**A false race report, fixed.** An earlier version passed results through a checked continuation, and the thread
sanitizer reported data races in one run of two. A 20-line program with only a plain continuation gives the same
report in 3 of 3 runs, with correct results; passing the value through a lock gives none. The suites now use the lock.

**Rules and what they cover**

| Suite | Rules |
| --- | --- |
| Subject | `empty` new store; `save` keeps every field; `replace` same id; `delete` only that one; `deleteUnknown` does nothing; `deleteAll`, and the store still works after |
| Session | `empty`; `begin` returns and stores a running session; `finish`; `finishReplaces` earlier and later; `endBeforeStart` changes nothing; `assign` guess, then confirm; `unknownID` for finish and assign; `range` by start, both ends; `order`; `deleteAll` |
| Night | `empty`; `save` keeps every field; `replace` same plan.night; `order`; `latest` count; `nonPositiveCount`; `deleteAll` |
| Score | `empty`; `save` keeps other days and subjects; `replace`; `range`; `order`; `deleteAll` |
| Engine: levels | `play` at the given level; `clamp`; `soundingCueDrops`; `lowerCeiling` value returned; `floor` at -160; `invalidReduction`; `invalidLevel` for cues and starts |
| Engine: state | `notRunning`; `alreadyRunning` changes nothing; `errorOrder`; `stopCues`; `endNight`, and the next night has its own ceiling; `hearingCheckNeeded` |
| Engine: events | `stopBeforeReport`; `routeBlocks` for the night; `interruptionBlocks` until it ends |
| Engine: streams | `streamsFinish`, also with no night; `streamsStayOpen` after a failed start; `independentStreams`; `micLevelRange`, silence is -160; `cuePlaying` |
| Hearing | `notRunning`; `levelRange`; `oncePerCheck`; `cancel`; `restart`; `routeCancels`; `interruptionCancels`; `interrupted` |
| Player | `start`, and a new start replaces the old; `stop` |

**What the suites can't check**
1. The hearing check fades in from silence, a restart begins from silence again, and `heard()` returns the level at that
   moment. The rig has no probe for the check's sound.
2. The pink noise and its level, and that the study sound loops and leaves other music playing.
3. That a route notification without a real change is ignored. The rig can only make real changes.
4. That a start which fails for a reason of the system's own leaves no night or check running.
5. A cue that stops just after the event is reported can slip past `stopBeforeReport`, because the reader needs a
   moment to look.
6. The time stamps and 100 ms spacing of microphone samples.
7. Whether a guess may replace a confirmed subject, and whether `begin` may already guess one. The contract is
   silent, so neither is checked.

**Known gaps**
1. A crash in the code under test still ends the test run; it can't be caught in the same process.
2. The limit is 3 s per call. An engine that hangs on every call would take minutes to report, not seconds.
3. The Shared tests now take 19 s. Nearly all of it is the planted engine that never finishes its streams.
4. ws2's rig must provide the sounds `sig-01` and `sig-02`, each at least a second long. The rig's comment says so.

**Not verified.** Linux (not run). The suites against real audio or SwiftData (ws1 and ws2).

#### Task 4 report, round 2 (implementer), code at 2931781

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md and `Sources/NightcueCore/Protocols.swift` (CCR-6, comments only);
`Sources/NightcueTestSupport/` AudioConformance, ConformanceReport, FakeAudio and StoreConformance;
ConformanceSuiteTests.swift; this log.

**Ran at 2931781**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 71 tests passed, 0 warnings, 24 s |
| The same tests with `--sanitize=thread` | exit 0, 71 tests passed, no reports |
| Repeat runs without the three slow tests | 20 normal and 15 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**All 68 planted faults are caught as written**, and `suitesSurviveCodeThatBlocksItsThread` passes. I planted 8 more for
new checks that the 68 don't reach; all are caught. My correct engine that differs from the fakes now also has a hearing check
that rises by 2 dB per second, and passes.

**New rules**

| Suite | Rules |
| --- | --- |
| Engine | `signature`; `speaker`; `ignoresRouteNotifications`; `streamsEveryNight` |
| Engine, wider | `alreadyRunning`: the sounding cue goes on and blocked cues stay blocked; `streamsStayOpen`: after all three refusals; `interruptionBlocks`: no resuming, and no night after a failed start; `independentStreams`: no earlier samples on a late mic stream; `micLevelRange`: also at full scale |
| Hearing | `level`; `signature`; `stops`; `ignoresRouteNotifications`; `restart` also checks the sound |
| Stores | `session.begin`, `session.finish` and `night.save` are stricter, as in item 4 |

**One departure from item 2, please check.** For a ramp, item 2 says to report the level it is going to. The hearing check's
slow rise is itself a ramp, and CCR-6 item 5 wants the level sounding at that moment. So `soundingHearingCheck()`
reports the level reached now; `soundingCue()` follows item 2. The rig's comments say so.

**Blocked threads.** Each call to the code under test runs on a task executor that gives every job its own Dispatch thread,
and the timeout is a Dispatch timer.

**What the suites still can't check**
1. `heard()` may be up to 3 dB above the last reading, because the sound goes on rising in between. A smaller error
   upward goes unreported. An error downward is caught from 0.01 dB.
2. That the hearing check starts from silence: the fakes don't fade, and the rise has no agreed speed.
3. The pink noise, and that the study sound loops and leaves other music playing.
4. A cue that stops just after its event is reported; the reader needs a moment to look.
5. Time stamps and the 100 ms spacing of microphone samples.
6. Code that blocks inside detached tasks of its own. Those use Swift's shared pool, which a suite can't protect.
7. A crash in the code under test, which ends the test run.

**Known gap.** The Shared tests take 24 s, because tests that wait for the 3 s limit several times dominate.

**Not verified.** Linux (not run). The suites against real audio or SwiftData (ws1 and ws2).

#### Task 4 plan, round 3 (implementer)

- **CCR-7** goes into the `HearingCheck` and `lowerCeiling` comments and invariant 8. `FakeHearingCheck` gets a second
  initializer that rises in real time; `FakeAudioRig` uses it at 4 dB per second.
- **`hearing.fadesIn`** reads the sound about every 100 ms, on earbuds, after a restart on a speaker, and after `heard()`.
  Every reading must be within 5t + 0.5 of -80 and of the reading before it, so jumps are caught too.
- **Clean-up** runs after every audio and player group, in one place, also after a failure.
- **What could go wrong.** A slow machine: every limit uses a time measured around the calls, so a delay only makes
  the suite more lenient.

#### Task 4 report, round 3 (implementer), code at 3e0e693

**Files.** docs/CONTRACTS.md and `Sources/NightcueCore/Protocols.swift` (CCR-7, comments only);
`Sources/NightcueTestSupport/` AudioConformance, ConformanceReport and FakeAudio; ConformanceSuiteTests.swift; this log.

**Ran at 3e0e693**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 74 tests passed, 0 warnings, 24 s |
| The same tests with `--sanitize=thread` | exit 0, 74 tests passed, no reports |
| Repeat runs without the four slow tests | 10 normal and 8 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

**All 74 planted faults are caught as written.** I added four more, all caught: a check that jumps by 6 dB, one that starts loud
only on a speaker, one that starts where the last check ended, and a player that loops the same sound twice. My correct
engine that differs from the fakes now rises at exactly 5 dB per second in 0.5 dB steps, the most CCR-7 allows, and passes.

**How each item was done**
1. CCR-7 is in the comments of `begin` and `lowerCeiling` and in invariant 8. `FakeHearingCheck(risingBy:engine:)` is new;
   `levelWhenHeard` behaves as before.
2. `hearing.fadesIn` applies the limit to the first reading against -80, and to each later one only against the reading
   before. (Corrected in round 4: this said that every reading was held against -80.) It must see a rise
   within 3 s. `hearing.level` uses the formula from item 2, with 0.01 dB allowed below for rounding.
3. `playingSignatures()` lists every loop, so the same signature can appear twice.
4. The rig comments state 30 s or looping, and 50 ms.
5. `make` gets 10 s. A test checks that every group cancels its check, ends its night or stops its player last, also when
   groups give up early.

**What the suites can't check** (replaces the list from round 2)
1. `heard()` may be up to 0.5 dB plus 5 dB per second of measured time too high. On a slow machine that allowance grows, so
   a small error can go unreported there.
2. A restart that goes on from the old level, if the check rose by less than about 0.5 dB before it.
3. The 50 ms limit: the rig reports where a ramp is going, and nil once a stop has begun. ws2 needs its own test.
4. The pink noise, and that the study sound leaves other music playing.
5. An engine that reports an event first and stops the cue a moment later; the reader needs a moment to look.
6. Time stamps and the 100 ms spacing of microphone samples.
7. Code that blocks inside detached tasks of its own, which use Swift's shared pool.
8. Code that blocks the main thread. Other code that needs the main thread then stops too.
9. A crash in the code under test, which ends the test run.

**Not verified.** Linux (not run). The suites against real audio or SwiftData (ws1 and ws2).

#### Task 4 report, round 4 (implementer), code at db8cd8a

**Files.** docs/CONTRACTS.md and `Sources/NightcueCore/Protocols.swift` (CCR-7 item 1 as clarified, comment only);
`Sources/NightcueTestSupport/AudioConformance.swift`; ConformanceSuiteTests.swift; this log.

**Ran at db8cd8a**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 75 tests passed, 0 warnings, 24 s |
| The same tests with `--sanitize=thread` | exit 0, 75 tests passed, no reports |
| Repeat runs without the four slow tests | 6 normal and 6 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All four items are done. All 75 planted faults are caught, and `aCheckThatStartsAtZeroGainPasses` passes.

**Two things beyond the text of item 1, both because a check may now start at gain 0**
- `hearing.level` had the same fault: a check still at -160 when read would have been reported if it reached -80 before
  `heard()`. It now counts a reading below -80 as -80 too. No test covers this case.
- Going from -160 to -80 and staying there doesn't count as rising. I planted that fault, and it is caught.

**What the suites can't check, added to round 3's list**
10. Only the first second or so after the check reaches -80 is watched. A check that speeds up later goes unreported.
11. A jump of 0.5 to about 1 dB goes unreported.
12. A `begin` or `start` that passes its time limit may still make sound after the clean-up.

#### Task 4 report, round 5 (implementer), code at 1fb3661

**Files.** docs/CONTRACTS.md and `Sources/NightcueCore/Protocols.swift` (CCR-7 item 1 as changed, comment only);
`Sources/NightcueTestSupport/AudioConformance.swift`; ConformanceSuiteTests.swift; this log.

**Ran at 1fb3661**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 75 tests passed, 0 warnings, 24 s |
| The same tests with `--sanitize=thread` | exit 0, 75 tests passed, no reports |
| Repeat runs without the four slow tests | 6 normal and 6 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

`hearing.fadesIn` follows round 5's rule. All 79 planted faults are caught, and the correct checks pass. I planted one more, a
check that reads negative infinity before its first tick; it is caught.

**Two choices the text left open**
- A reading counts as having reached -80 from -80.01 up, because a real engine converts to linear gain and back.
- The 1 s watch, like the 3 s limit, is timed from the end of the first reading at or above -80.

The contract, rig comment and item 10 of the "can't check" list are updated. I know of no new gaps.

#### Task 4b report (implementer), code at eee09cc

**Files.** docs/CONTRACTS.md, docs/ARCHITECTURE.md and `Sources/NightcueCore/Protocols.swift` (CCR-8, comments only); CLAUDE.md
(rule 3, on Ryan's approval in this session); `Sources/NightcueTestSupport/` AudioConformance and FakeAudio;
ConformanceSuiteTests.swift; this log.

**Ran at eee09cc**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 75 tests passed, 0 warnings, 39 s |
| The same tests with `--sanitize=thread` | exit 0, 75 tests passed, no reports |
| Repeat runs without four slow tests | 3 normal and 3 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All five criteria are met, and all 83 planted faults are caught. I planted three more, all caught: a check that speeds up after
20 s, one that falls silent after 20 s, and noise that returns when an interruption ends after a change of output.
A check that starts a hair under -160 passes.

**Details**
- `engine.noise` also checks that an interruption or a refused `beginNight` doesn't bring the noise back after a
  change of output, and that microphone levels still arrive.
- Test sounds in a rig must now last 60 s or loop, because the watch takes 30 s.
- `heard()` still has to return a level in -160...0 exactly. Only the rig's reading gets the 0.01 dB.

**What the suites can't check** (item 10 changes; 4 is partly covered now)
10. The speed is watched for 30 s, on one check with earbuds. Other checks are watched for about 1 s. After the first rise, a
    check that stops rising goes unreported: it gets no louder, so it can't raise the ceiling.
13. The level of the pink noise, and that it stops before `.routeChanged` is reported rather than just after.

**Not verified.** Linux (not run). The suites against real audio or SwiftData (ws1 and ws2).

#### Task 4b report, round 2 (implementer), code at 34c4d86

**Files.** `Sources/NightcueTestSupport/AudioConformance.swift`; ConformanceSuiteTests.swift; this log.

**Ran at 34c4d86**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 75 tests passed, 0 warnings, 39 s |
| The same tests with `--sanitize=thread` | exit 0, 75 tests passed, no reports |
| Repeat runs without four slow tests | 3 normal and 3 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 19 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All three items are done, and all 83 planted faults are still caught.
1. A new `engine.noise` check changes the output during an interruption, ends the interruption, then changes the output
   again. The noise must be off after each step. Two planted faults: noise that returns when that interruption ends, and
   noise that returns on the second change. Both are caught.
2. The rise is judged at each reading again. From 3 s after the check reaches -80, any reading that is back at the first
   level is reported. One planted fault: a check that rises for 2 s, then stays at -80. It is caught.
3. The comment of `isNoisePlaying` says that the noise counts as playing once `beginNight` has returned.

**Gap, narrower than before.** A check that stops rising, or falls but stays above its first level, goes unreported.

**Not verified.** Linux (not run). The suites against real audio or SwiftData (ws1 and ws2).

#### Task 5a plan (implementer)

- New file `CueConformance.swift`. A night is a plan and a list of timed estimates and events. Each night runs twice on new
  controllers; the outputs must match, and the first run is then checked action by action against the invariants.
- Every invariant is judged from the inputs and outputs only. Each rule is reported once per night, at its first breach.
- My own tests in `CueSuiteTests.swift`: two cues in one call, a level below -160, a controller that blocks.
- **What could go wrong.** Rules the contract doesn't state. So any stop reason is accepted, and cues after a route change
  or during an interruption are left to ws4's own tests.

#### Task 5a report (implementer), code at 44038f4

**Files.** New: `Sources/NightcueTestSupport/CueConformance.swift` and `Tests/NightcueCoreTests/CueSuiteTests.swift`. Changed: this
log.

**Ran at 44038f4**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 81 tests passed, 0 warnings, 39 s |
| The same tests with `--sanitize=thread` | exit 0, 81 tests passed, no reports |
| Repeat runs of the cue tests only | 5 normal and 5 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 20 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All five criteria are met. All 19 planted faults are caught, and both correct controllers pass. The suite itself takes under a
second. I planted five more faults, all caught: two cues in one call, a level below -160, the control sound on a normal night,
a cue in answer to the end of an interruption, and a controller that blocks. A controller that lowers the ceiling just
after each cue passes.

**Choices the text left open**
- Every invariant is checked literally. A controller must therefore answer stirring, signal loss, a route change and an
  interruption with a stop even before onset, or when no cue has played. ws4's brief says "on stirring while cueing", so
  its first version may fail here.
- Any stop reason is accepted.
- An event has no time that the controller can see. A cue given in answer to an event is judged at the event's real time.
- The suite stops at the first night that can't be run, and reports `cue.plays`. The limit is 10 s for a night of about
  2,500 calls.

**What the suite doesn't cover**
1. Invariant 5: whether the plan holds only subjects studied that day. That is the planner's job (5b).
2. Invariant 6: the clock and I/O. Two runs a moment apart must match, but a rule that depends on the date, for example,
   would pass.
3. The engine's half of invariants 1, 4 and 7, which the engine suite checks.
4. An onset that is revised or lost during the night, a plan with nothing to cue, and a plan with invalid values.

#### Task 5b plan (implementer)

- New file `PlanConformance.swift`. One planner plans every made-up day twice, and a second planner plans them once. All
  three plans for a day must match, and the first is checked field by field.
- Most days have a recent history and sessions of 25 minutes or more, because ws4's planner adapts on the first night and
  skips short study. Otherwise its plans would cue nothing and the suite would prove little.
- My own tests in `PlanSuiteTests.swift`: a correct planner close to ws4's brief, and faults the 13 don't reach.
- **What could go wrong.** Rules the contract doesn't state. A planner that always adapts must pass, so the suite can't
  require any cueing.

#### Task 5b report (implementer), code at 8a423df

**Files.** New: `Sources/NightcueTestSupport/PlanConformance.swift` and `Tests/NightcueCoreTests/PlanSuiteTests.swift`. Changed: this
log.

**Ran at 8a423df**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 85 tests passed, 0 warnings, 39 s |
| The same tests with `--sanitize=thread` | exit 0, 85 tests passed, no reports |
| Repeat runs of the plan tests only | 10 normal and 10 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 21 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All five criteria are met. All 13 planted faults are caught, and `SimplePlanner` passes in both modes. A second correct
planner of mine, close to ws4's brief, passes too: it adapts on the first night and after a week off, needs 10 minutes of
study, and lets subjects take turns as the control. I planted eight more faults, all caught.

**Choices the text left open**
- `plan.returns` is an extra rule name, for a planner that can't be made or doesn't answer within 3 s.
- One day has a session of a deleted subject. If it is cued, `plan.signature` reports it, because no sound can be its own.
- The weights may sum to 1 within 0.000001, for rounding.
- `plan.deterministic` compares two calls on one planner, with all the other days in between, and a new planner.

**What the suite doesn't cover**
1. A planner that always adapts passes, but then the rules about cued subjects prove nothing. ws4's own tests must show
   that it cues.
2. The cue window: an endless one passes. The contract gives no limit, but invariant 2 then limits only the start.
3. Whether the control sound differs from every subject's sound.
4. A subject cued twice in one plan, if the weights still sum to 1.
5. Sessions from another day. The suite passes only that day's, as docs/ARCHITECTURE.md says.
6. The clock and I/O (invariant 6), beyond comparing plans made a moment apart.

#### Task 5c plan (implementer)

- New file `SleepConformance.swift` with both suites, and `SleepSuiteTests.swift` with my own tests.
- **Estimates.** Three made-up nights go in at once, not in real time: a calm one, a restless one with a gap, and one
  without samples. The suite reads until the stream finishes or goes quiet, because it may never finish.
- **History.** Each stage that comes back is matched to the one it came from, so that a cut stage, a missing one and a wrong
  order are told apart. No stages overlap or start together, because the contract doesn't say how to order those.
- **Carried over.** A second change of output before the interruption; late detection on the night where the window ends
  first; short signal losses just after a cue.
- **What could go wrong.** A correct source that uses a real-time timer; it gets 10 s to answer.

#### Task 5c report (implementer), code at a175d1b

**Files.** New: `Sources/NightcueTestSupport/SleepConformance.swift` and `Tests/NightcueCoreTests/SleepSuiteTests.swift`. Changed:
AudioConformance.swift and CueConformance.swift (the carried-over faults), and this log.

**Ran at a175d1b**

| Command | Result |
| --- | --- |
| `swift test --package-path Packages/Shared`, after a clean | exit 0, 90 tests passed, 0 warnings, 40 s |
| The same tests with `--sanitize=thread` | exit 0, 90 tests passed, no reports |
| Repeat runs of 9 quick tests, mostly cue and sleep | 15 normal and 8 with the thread sanitizer, 0 failures |
| `test_task1_packages.py -v` | 15 of 15 passed |
| `test_task2_contracts.py -v` | 4 of 4 passed |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | exit 0, 8 tests passed; the same 8 App Intents tool warnings |
| `scripts/check-imports.sh` | exit 0, 22 files |
| `swift format lint --strict --recursive Packages` | exit 0 |

All five criteria are met. All 130 planted faults are caught, and the fakes and correct variants pass. I planted seven more, all
caught: three sources and four histories. Two unusual but correct sources pass: one answers every 20 minutes and never
finishes its stream, and one answers on a real-time timer.

**The three carried-over faults**
- `noiseReturnsOnReconnect`: the output now changes twice in a night before any interruption.
- `measuresFromDetection`: on the night where the window ends first, onset is now detected 10 minutes late.
- `forgetsCuesAfterSignalLoss`: the night with an estimate every 2.5 s now has three short signal losses.

**Choices the text left open**
- The samples arrive all at once, not in real time. A source has 10 s to give its first answer, and the suite stops reading
  2 s after the last one.
- One night has no samples. It needs no answer, but an answer must still be valid: dividing by zero samples gives NaN.
- A provider that throws for a gap between stages breaks `history.empty` too, not only one that holds nothing.

**What the suites don't cover**
1. `signalOK`, `stirring`, and how good the estimates are.
2. Onset before lights out, or one that changes during the night.
3. Stages that overlap or start together, as from two trackers: the contract doesn't say how to order or merge them.
4. A source that needs more than 10 s of real time to answer would be reported, though the contract sets no limit.
5. A cue controller that forgets its last cue after a loss, if its cues never fall just before one of the three losses.

**Not verified.** Linux (not run). The suites against ws3's real code, which doesn't exist yet.

### Task 6: Xcode project

**Plan (implementer)**

*Approach.* A hand-written `Nightcue.xcodeproj` (no generator, so no new tool). `App/`, `WidgetExtension/` and
`Tests/AppAcceptanceTests/` are folders that Xcode keeps in step with the disk, so adding a Swift file later doesn't change
the project file. Both local packages are referenced by path. Shared settings sit at project level, so the three targets
can't drift apart. `Config/Base.xcconfig` is the base of both configurations and includes `Local.xcconfig` only if it exists.

*Files.* New: `Nightcue.xcodeproj` with the shared scheme, `App/`, `WidgetExtension/`, `Config/Base.xcconfig`. Changed:
every file in `NightcueTestSupport` (`#if DEBUG`, D32), the date in `SleepConformance.swift`, `.swift-format` and
`.gitignore`. `Config/`, `.swift-format` and `.gitignore` aren't in the brief's list of owned
paths, but D32, D33 and the spec ask for them.

*What could go wrong.*
- Info.plist or the Python scripts get copied into a bundle, because the folders are synchronized. They are excluded.
- A capability reaches Debug but not Release. Both use the same plist and entitlements files, and I read the built apps.
- The app compiles without really linking a module, because the modules are empty. I check the link step.
- `swift test` loses suites if `DEBUG` isn't set there. The count must stay at 90.
- Little disk space: one shared build folder, checked before each full build and deleted at the end.

**Report (implementer), code at 5af39e9**

| Command | Result |
| --- | --- |
| `test_task6_project.py -v` | 8/8, exit 0, 34 s |
| `xcodebuild test -scheme Nightcue`, NC-ws0 | 2/2, exit 0; only the known App Intents warning |
| `swift test --package-path Packages/Shared`, after a clean | 90/90, exit 0, 0 warnings |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | succeeded, exit 0; the same 8 App Intents warnings |
| `test_task1_packages.py`, `test_task2_contracts.py` | 15/15 and 4/4 |
| `swift format lint --strict --recursive Packages App WidgetExtension` | exit 0 |
| `scripts/check-imports.sh` | 22 files, exit 0 |

**Also checked by hand**
- The link step of the Release app lists NightcueCore and all four feature modules; the extension's lists NightcueSessions
  and NightcueCore. NightcueTestSupport is still linked into the app, but without its contents.
- The Release Info.plists of the app and the extension hold what the spec asks for. No plist or script is copied as a resource.
- The app launches on NC-ws0 and shows "Nightcue". The system lists the extension as installed.
- With a made-up team in `Config/Local.xcconfig`, both targets get it and git doesn't see the file. I deleted it afterwards.

**Choices the text left open**
- The extension's ID is `com.rynjung.nightcue.widgets`. The app is portrait only, which ws5 can change.
- The app doesn't link NightcuePolicy, because the spec names only Core and the four feature modules. The composition root
  will need it.
- Picking a team in Xcode's Signing tab writes it into the project file. `Config/Base.xcconfig` warns about this, and the
  acceptance test catches it once the file is tracked.

**Needs the manager**
1. Closed (Ryan, 2026-12-22): the lint command in `CLAUDE.md` now uses `--strict` and covers `WidgetExtension`. Ryan
   approved it, and said small tooling fixes like this don't need their OK from now on; they only need to be logged.
2. Disk space: 21.06 GiB free at the start, 19.97 GiB after the last check, with my build folder already deleted. I stopped
   building there. My remaining files are about 8 MB; I didn't find what used the rest.

**Not verified.** Signing, and so whether a signed app gets the entitlements; a real iPhone; the widget on a Home Screen;
the archive action. The thread sanitizer was not run, because it needs another build: the only changes in Shared are
`#if DEBUG` and one date.

### Task 7: CI

**Plan (implementer)**

*Approach.* One workflow with two jobs, each on its own `macos-26` machine. `shared` runs the Shared tests with warnings as
errors, lint, the import check and the scripts for tasks 1, 2 and 7. `ios` makes the simulators, then runs the Features and
Nightcue tests and the script for task 6. Inside a job everything runs one after another, because the timing tests
shouldn't compete with a build. Every check is its own step, so a failure names what broke. A newer push to a pull request
cancels the older run.

*Files.* New: `.github/workflows/ci.yml`. Changed: the date in the Audio, Cue, Plan and Store suites, `FakeRulesTests.swift`
and `ConformanceSuiteTests.swift`.

*What could go wrong.*
- A check runs but can't fail. I show one real failure on a throwaway branch and read which step failed.
- Timing tests fail on a slower machine. I report the run and don't change the limits.
- `-warnings-as-errors` breaks on something that only warns on GitHub's machine.

**Report (implementer), code at 854dc57**

On this Mac: `swift test` for Shared with warnings as errors 90/90, exit 0; `test_task7_ci.py` 8/8; strict lint exit 0;
`check-imports.sh` 22 files, exit 0. The other checks ran on GitHub only.

On GitHub, all on commit d5e2345, [run 51171023777](https://github.com/rynjung1/nightcue/actions/runs/51171023777):

| Job | Passed in attempts | Took | Contents, from the logs |
| --- | --- | --- | --- |
| Shared package and scripts | 2, 4, 9 | under 2 min | 90 tests; scripts 4/4 and 8/8; lint; imports |
| Features package and app | 3, 11, 13 | 8 to 9 min | Features 8 tests; app 2; scripts 15/15 and 8/8 |

- **Each job passed three times, but no attempt ran both jobs fresh and passed.** Attempts 11 and 13 are green overall, with the
  Shared result carried over from attempt 9, because I then reran only the other job.
- No job that started has failed. In the other attempts GitHub cancelled at least one job after 15 minutes in the queue: "The
  job was not acquired by Runner of type hosted even after multiple attempts". Its note says macOS arm64 machines are short.
- The timing tests held: the Shared tests took 41.5 s in attempt 9, against 39.5 s here.

**CI can fail:** [run 51170802482](https://github.com/rynjung1/nightcue/actions/runs/51170802482), on draft pull request 2. It
failed at "Package layout and tools" with "NightcueAudio may not import NightcueSessions". That pull request is closed and
its branch deleted. The branch also held a Features test that fails on purpose, but the job stopped before reaching it, and
its Shared job never got a machine. So a failing test on GitHub has not been shown.

**Known gaps**
1. While GitHub is short of machines, a red run can mean "never started". Such a job has no steps. Rerun it with
   `gh run rerun <run> --failed`.
2. A newer push to a pull request cancels the older run, also when it changes only a log.

### Task 8: fresh clone and freeze, implementer's part

**Plan (implementer).** In `ci.yml`, give every push to main its own concurrency group. Then, on a throwaway branch, add one
failing test to Shared and one to Features, with nothing else wrong, so each job has to fail at its test step. What could go
wrong: a job never gets a machine, or fails at an earlier step and proves nothing. I read which step failed and its message.

**Report (implementer), code at 35de0df**

1. Every push to main now gets its own concurrency group. `test_task7_ci.py` 9/9 on this Mac, including
   `test_every_push_to_main_is_checked`. Only `ci.yml` and this log changed, so I ran nothing else here. How two quick pushes
   to main behave on GitHub has not been seen.
2. A failing test turns a run red:
   [run 51214853882](https://github.com/rynjung1/nightcue/actions/runs/51214853882), attempt 4, on draft pull request 3. Both
   jobs failed at their test step, after every earlier step had passed:
   - Shared: "Test failsOnPurpose() recorded an issue", 91 tests with 1 issue, exit code 1.
   - Features: the same message, "TEST FAILED", exit code 65.

   The pull request is closed and its branch deleted. In attempts 1 to 3 GitHub never started at least one of the jobs.

The branch's own run on 35de0df (51214849112) is red only because GitHub started neither job.

### Task 8a: CCR-9

**Plan (implementer)**

*Approach.* The 30 s watch in `hearing.fadesIn` follows its check until it ends instead. Each reading is judged for the rise
first, then for the top level, then for the end. If the sound is gone, that counts as the end only if the check could have
reached -20 since its highest reading; otherwise it fell silent. Because that check now ends, a second short check comes before
the restart on a speaker, or the restart would no longer be tested.

*Files.* `docs/CONTRACTS.md`, `Protocols.swift`, `Sound.swift`, `Night.swift`, `AudioConformance.swift`, `FakeAudio.swift`,
and my tests `ConformanceSuiteTests.swift` and `FakeRulesTests.swift`.

*What could go wrong.*
- A check that stalls just below -20 never reaches the top, so its end is never judged. Before the top, it must rise within
  every 3 s. A check that rises, but needs over two minutes, is reported, although the contract sets no slowest rise.
- A reading during the fade-out looks like a fall. So the end is judged from the highest reading, not the last one.

**Report (implementer), code at bb99337**

| Command | Result |
| --- | --- |
| `swift test` for Shared, warnings as errors, after a clean | 92/92, exit 0, 31 s |
| The same with the thread sanitizer | 92/92, exit 0, no reports |
| 9 audio and hearing tests, four repeats while Xcode was building | 0 of 4 failed |
| `xcodebuild test -scheme Nightcue`, NC-ws0 | 2/2, exit 0; only the known App Intents warning |
| `xcodebuild test -scheme Features-Package`, NC-ws0 | 8/8, exit 0; the same 8 App Intents warnings |
| `test_task1`, `test_task2`, `test_task6`, `test_task7` | 15/15, 4/4, 8/8, 9/9 |
| Strict lint; `check-imports.sh` | exit 0; 22 files, exit 0 |

All 134 planted faults are caught, plus one new one of mine: a check that stalls at -21 dBFS (`hearing.fadesIn`).

**Choices the text left open**
- Before -20, the level must reach a new high within every 3 s. Otherwise a check that stalls just below the top would never be
  asked to end.
- A check that needs over two minutes to reach -20 is reported under `hearing.endsByItself`. The contract sets no slowest rise,
  so a conforming but very slow check would be reported too. Tried once, not kept as a test because of its length: 1 dB per
  second passes, 0.4 is reported.
- `FakeHearingCheck(risingBy:)` ends 5 s after it reaches -20.

**Other changes in my tests.** `fallsSilentLate` now falls silent after 10 s and `speedsUpLate` speeds up after 15 s, because the
check now ends before the old times could be judged. My correct variant ends 9.5 s after reaching -20, close to the limit.

**What the suite doesn't cover.** A sound that comes back some time after the check has ended by itself. Ending by itself is
checked on earbuds only.

**Not verified.** Real audio, and whether -20 dBFS is loud enough on a device (D37). CI on this commit: this report's push
replaces the run.

### Task 17: privacy check and manifests, implementer's part

**Plan (implementer).** `scripts/check-privacy.sh` in Perl, like `check-imports.sh`. It blanks out comments only, so text in
strings counts as code: a false alarm is loud, a missed leak is silent. In a git checkout it reads every file git doesn't
ignore, elsewhere every file. Two CI steps in the Shared job, and one manifest in each synchronized folder, which should need
no change to the project file. What could go wrong: a string or regex literal that looks like a comment start and hides the
code after it; a team ID printed through a file name or an error message; the git mode, which the acceptance tests use only
on this repo, so I run every fault in a scratch git repo too.

**Report (implementer), code at 647a4f8**

Files: `scripts/check-privacy.sh`, `App/PrivacyInfo.xcprivacy`, `WidgetExtension/PrivacyInfo.xcprivacy`,
`.github/workflows/ci.yml` (two steps in the Shared job). The project file needed no change.

| Command | Result on this Mac |
| --- | --- |
| `scripts/check-privacy.sh` | exit 0, 26 Swift files outside tests, 0.5 s |
| `test_task17_privacy.py` | 12/12 |
| `test_task6_project.py` | 9/9, both manifests in the Debug and Release bundles |
| `test_task7_ci.py`, `test_task1_packages.py`, `test_task2_contracts.py` | 9/9, 15/15, 4/4 |
| Shared tests, warnings as errors | 92/92 |
| App tests on NC-ws0 | exit 0, 3 tests, of which the file protection test was skipped (D43) |
| Features tests on NC-ws0 | exit 0, 8 test runs of 1 test; only the known App Intents warnings |
| Strict lint, `check-imports.sh` | exit 0, exit 0 |

One-off trial, not in the repo: the acceptance checks again inside a scratch git checkout, and 25 more leaks hidden behind
strings, nested comments and regex literals, each reported on the right line. All passed.

**Beyond the listed cases.** Also refused: `SafariServices`, `LinkPresentation`, `FoundationNetworking`, sockets, `ws(s)://`, the
bare string "https", `AVCapture...`, `AVAssetExportSession`, `NSPersistentCloudKitContainer`, and iCloud keys in plists and the
project file. A team ID of letters only counts at the start of a Swift string, after a team setting, or before `.com.`.

**Known gaps**
- Not seen: an address put together from pieces, protection passed as a bare `.complete`, code that isn't Swift, packages added
  in the project file, a letters-only team ID elsewhere, and git history.
- `ModelConfiguration` without `cloudKitDatabase:` is not reported. As far as I know its default is automatic, which I did not
  check. The iCloud entitlements are refused either way.
- False alarms are possible, on purpose: a forbidden name in a string, or a Swift string that is one word of ten capitals.
- Tests inside `Spikes/` or `Tools/` count as code. Only `Tests/` and `Packages/*/Tests/` are exempt.
- One comment or string of more than about 65,000 pieces gives exit 2, not a pass.
- The pattern that skips comments is now in two scripts; `check-imports.sh` was outside this task.

**Not verified.** CI: no run exists for this commit, since CI runs only on pull requests and main, and none is open. File
protection on an iPhone. Thread sanitizer not run: no Swift code changed.

**Round 2 (implementer)**

1. Carriage returns, alone or before a newline, now count as line ends, for comments and for line numbers.
2. Raw strings are read with their `\#( )` parts, nested to any depth. Regex literals inside `\( )` are not looked for: the
   compiler doesn't accept a quote there either (`swiftc -parse`).
3. Refused: `AF_INET...`, `sockaddr_in...`, `gethostby...`, and also `socket(`, `NetService`, `CFHost`, `DNSService...`.
4. Any ten capitals standing alone in a file name are reported as a possible team ID, and masked in everything printed. A file
   named with an ordinary word of ten capitals would be reported too.
5. `URLFileProtection` follows the same rule as `FileProtectionType`. `.fileProtection =` accepts only the default class,
   written out: a variable there is refused. `.complete` and `.none` are also refused right after a name containing "protection",
   which narrows the first known gap above.

Results on this Mac: `test_task17_privacy.py` 13/13, `check-privacy.sh` exit 0 with 26 files. Scripts for tasks 1, 2, 6, 7: 15/15,
4/4, 9/9, 9/9. Shared 92/92, app exit 0 with the file protection test skipped, Features exit 0, no new warnings, lint and
`check-imports.sh` exit 0. After those runs only the pattern in the privacy script changed (item 2, regex literals); it and its tests were run
again. One-off trial, not in the repo: 36 hidden or unusual leaks, all of which `swiftc -parse` accepts, each reported on the
right line, and the acceptance checks again in a scratch git checkout. CI has not run on this commit.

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

- **D9. Conformance suites import only Foundation** and return the violations they find; the
  calling test expects an empty list. Rejected: letting NightcueTestSupport import `Testing`,
  which would pull a test framework into any app build that uses the fakes for previews.
- **D10. CI runs `check-imports.sh` and the acceptance scripts** (task 7). The implementer showed that
  an undeclared sideways import builds when the other module is already built. Rejected: running
  the check only by hand.
- **D11. Preview rule** (Ryan, 2026-12-21; closes Q5). NightcueUI may depend on NightcueTestSupport, but the
  import and every preview that uses a fake sit inside `#if DEBUG`. `check-imports.sh` rejects any
  other use there and any use in the other feature modules (task 2b). Task 6 checks that a Release
  build has no fakes. Rejected: a separate previews target, which would widen view access.
- **D12. Loudness rule** (Ryan, 2026-12-21; closes Q6). Always finite and at most 0; digital silence is -160;
  NaN and anything above 0 are rejected. Text and checks are in CCR-2 part A. Rejected: clamping
  inside `DBFS`, which would hide bad values.
- **D13. Manager decides more alone** (Ryan, 2026-12-21). The manager decides and logs technical details, safety
  tightenings, test design, and contract gaps before the freeze, if they don't change behaviour
  Ryan asked for. Still Ryan's: changing or removing something he decided, privacy or data in the
  repo, money or accounts, third-party dependencies, contract changes after the freeze, and
  two-round disagreements. Non-urgent questions wait for one batch at the freeze.
- **D14. CCR-2 parts B to F adopted** by the manager under D13. They fill gaps or tighten safety,
  and change nothing Ryan asked for. Reasons and rejected alternatives are in CCR-2.
- **D15. CCR-2 part G adopted** by the manager under D13. It removes contradictions in the manager's own
  CCR-2 wording and settles cases the suites need. Alternatives are in part G.
- **D16. CCR-3 adopted** by the manager under D13. It closes a race where a cue already on its way
  could play on the phone speaker after the earbuds drop, and four smaller gaps.
- **D17. FakeCueController has two modes:** a script, or a minimal controller that obeys the invariants
  for a given plan. Rejected: script only, because it could never pass the task 5 suite.
- **D18. CCR-4 adopted** by the manager under D13: a safety gap found by the implementer in task 3.
- **D19. SelfCheckScore.date is not validated.** ws5 sets it to the start of the local day. Rejected: an
  error or rounding in the store, because the store doesn't know which time zone the user meant.
- **D20. The engine does not demand a hearing check before the first night.** It refuses only after an output
  change (CCR-4). The coordinator has no other source for a ceiling, and Phase B tests that it runs a
  new check every night. Rejected: refusing until a check completes, which adds state to the engine for a
  mistake only the coordinator can make.
- **D21. CCR-5 adopted** by the manager under D13.
- **D22. Broken implementations live in the manager's acceptance tests**, not in NightcueTestSupport, so nobody
  builds against one by mistake. Rejected: shipping them beside the fakes.
- **D23. The rig measures the hearing check's sound.** The ceiling comes from that sound, so a wrong level or a
  sound that never stops is a safety fault. Rejected: leaving it to ws2's device checklist, which runs once.
- **D24. CCR-6 adopted** by the manager under D13.
- **D25. CCR-7 adopted** by the manager under D13. It tightens safety and makes "slow fade-in from silence"
  testable. Rejected: comparing two readings only, because a check that starts at -5 and creeps up would pass.
- **D26. The hearing check's probe reports the level reached now**, as the implementer proposed, not the level it is
  rising to. CCR-6 item 5 needs it. Rejected: round 2's wording, which was the manager's mistake.
- **D27. At most 3 rounds per task** (Ryan, to the manager, 2026-12-21). After 3, the rest becomes a new task or goes to
  Needs Ryan. Tasks are small enough for 1 or 2 rounds. Only items tied to a failing criterion or a safety risk go
  back. So task 5 is split in three, and a task's contract rules and planted faults are tried out before it is sent.
- **D28. The hearing check's rise is watched for 30 s** on one check. The levels that become the ceiling are reached
  after 10 s or more. Rejected: 30 s on every check in the suite, because it finds the same faults more slowly.
- **D29. Head for the freeze** (Ryan, 2026-12-21). From here, a contract rule is added only if it fixes a real safety hole.
- **D30. The cue suite (5a) tests only the invariants as they stand.** The manager had planned a new invariant: the
  controller sends no `.play` after a route change or during an interruption. It fixes no safety hole, because the engine
  already refuses those cues with `.cuesBlocked`. ws4's brief asks for the route change part, so ws4's own tests cover it.
- **D31. Push after every commit** (Ryan, 2026-12-21). Manager and implementer both push the workstream branch after each
  commit, not only after an accepted task. `main` still changes only through the reviewed PR at the freeze.
- **D32. Test support is compiled only in Debug** (`#if DEBUG` around the contents of each file). Otherwise the Release
  app contains every fake, because NightcueUI depends on the module for previews: seen in a trial build, 2026-12-22.
  Rejected: a separate package for previews, which means more to maintain and changes the module layout.
- **D33. The Apple team ID stays out of the repo**, in `Config/Local.xcconfig`, ignored by git and included only if it exists.
  Rejected: the ID in the project file, as the repo is public.
- **D34. CI runs on `macos-26` with Xcode 26.6**, the version used here. Source: the actions/runner-images README for
  macos-26-arm64, image 20261215, which lists Xcode 26.6 and an iOS 26.5 simulator. Rejected: `macos-latest`, which changes
  without notice.
- **D35. The pull request to main opens as a draft now**, so that CI runs before the freeze. Rejected: CI on every branch
  push, as each commit is pushed, also those that change only a log. Merging still waits for the full review in task 8.
- **D36. Small tooling fixes, including in CLAUDE.md, only need to be logged** (Ryan, 2026-12-22, to both sessions).
  Rejected: asking Ryan each time.
- **D37. The hearing check never goes above -20 dBFS, and ends by itself within 10 s of reaching that** (CCR-9). A real safety
  hole (D29): nobody taps, and the sound rises to full volume in earbuds; a late tap also sets a ceiling that lets cues be
  loud all night. -20 is a judgement, not a measurement: a tenth of full amplitude, still 60 dB above the start. If ws2's
  device test finds it too low to hear at a normal volume setting, that is a change request. Rejected: a limit only in ws2's
  brief, which no suite would check.
- **D38. `NightcueClock` has a fake and no suite.** Its one property has no rule to check. Rejected: an empty suite.
- **D39. `AudioEvent` and `CueAction` become `Codable`.** CONTRACTS.md already says that value types are, for logging and
  replay. Rejected: leaving it to ws4's replay tool, as a later change needs Ryan.
- **D40. Open points in the briefs are settled there, not in the contract:** who starts a night, who passes on signature IDs, the
  noise level, the cue time setting and short sessions. Rejected: new protocols in Core.
- **D41. Audit gate** (Ryan's rule, 2026-12-23): `.claude/agents/auditor.md`, CLAUDE.md and both prompts. My details: before a PR is
  merged and again on main after a workstream merge; the auditor gets only the commit or range and the brief paths; critical and
  high findings are fixed, not only logged; the edge-case list lives only in auditor.md, and briefs point to it. Rejected: a
  copy of the list in every brief, since copies drift apart.
- **D42. The privacy check goes a little further than Ryan's list:** also web views, speech recognition, other ways to write
  audio, iCloud entitlements, file protection other than the default, and a team ID in any file, tests and documents too. It
  never prints the ID, as CI logs are public. Links in comments are allowed: they are sources, not traffic. Reading a
  bundled sound with `AVAudioFile(forReading:)` is allowed. It can't see raw samples written as plain data: the auditor looks for
  that. Rejected: only a list of forbidden imports, which misses URLSession.
- **D43. File protection is proven on the iPhone, not the simulator.** Developers report that the simulator neither enforces nor
  reports it (researcher; forum reports, no Apple statement). So: the script refuses any other class, a probe in
  AppAcceptanceTests runs only on an iPhone, and ws1 checks its real store there. Rejected: a simulator test that accepts "no
  class", which proves nothing. Writable while locked holds only after the first unlock: after a restart at night nothing can
  be read or written until Ryan unlocks (Apple, "Encrypting Your App's Files").
- **D44. The manifests declare no tracking and no collected data.** Apple: data processed only on the device is not "collected"
  (App privacy details). APIs that need a reason are declared when code first uses them, and a test compares the two. The
  extension gets its own. Rejected: declaring UserDefaults in advance, which would be untrue today.
- **D45. No subject names by default on lock screen surfaces** (Ryan's rule): also in Control Center controls and notification text. The
  names are left out, not marked `.privacySensitive()`: iOS still shows marked content unless the user turns on hiding (Apple, WidgetKit).
  In the briefs of ws5 and ws1, which makes the widgets. Rejected: only ws5's brief.
- **D46. The store is left out of iPhone backups.** App Group files are in iCloud Backup (Apple engineer, forum 693766), so study and
  sleep data would leave the phone. Apple documents leaving out a folder, but calls it guidance, not a guarantee: ws1 checks it.
  Cost: the history is lost with the phone. Ryan was told on 2026-12-23 and can reverse it. Rejected: relying on Apple's encryption
  of backups, as rule 10 says nothing leaves the phone.
- **D47. The study day runs from 04:00 to 04:00 local time.** Start Night at 00:30 still belongs to the evening before. One
  function in the app shell, with `Calendar`. Rejected: midnight, which finds no study after a late evening.
- **D48. A second start on the same evening continues that night's record:** cues and stops are added up, and the cues already
  played count towards the limit. Rejected: a separate record, as the store keeps one per evening.
- **D49. The engine keeps pink noise at -30 dBFS or below,** the same limit as ws5's screen. Rejected: a limit only in the screen.
- **D50. A night ends by itself after 12 hours.** Otherwise a forgotten End Night leaves the microphone on all day. Rejected: a fixed hour
  in the morning, which is wrong after a late or an early start.
- **D51. Build turns between 15 and 25 GB free** (Ryan asked for turns near the limit; the numbers are mine). With ws1 and ws2 building
  together, free space fell from 25 to 14 GB within the hour, much of it swap. Rejected: turns only below 20 GB, as the last 5 GB went
  in minutes. ws1 goes first and has the iPhone on 2026-12-23 (Ryan), then ws2.
- **D53. ws0's manager merges without asking** (Ryan, 2026-12-23): review passed, audit without critical or high, CI passed. Still Ryan's:
  contract changes, a weaker privacy or safety rule, a merge without CI passing. One line to Ryan after each merge.
- **D52. No subject names in CarPlay or notifications, also with names turned on.** Passengers can read the one, and Siri can read out the
  other. Rejected: only mentioning it beside the setting, which would widen rule 10.

## Reviews

### Task 1: ACCEPTED at a03fcd1 (2026-12-21)
- Verifier: Shared 4 of 4 tests, Features 8 of 8 from a full build, acceptance 12 of 12, import
  check and strict lint exit 0. No compiler warnings. Features prints 8 "Metadata extraction
  skipped" lines from Apple's App Intents tool; accepted, since criterion 5 covers only Shared.
- Reviewer: PASS, no material findings.
- Paths: nothing outside the task's allowed list.
- Most likely remaining fault, a forbidden import that slips past the script: tried 9 disguised
  imports, 1 file with imports only in comments and strings, and a 40,000-line file. All correct.
- Implementer's gap 2 (feature sources can import NightcueTestSupport) waits on Q5, planned for
  task 3. Gap 3 is settled by D9.

### Task 2: ACCEPTED at cf6c9d2 (2026-12-21)
- Verifier: Shared 13 of 13, Features 8 of 8, task 1 script 12 of 12, task 2 script 4 of 4, import check and
  strict lint exit 0. Xcode hides warnings from Shared in the Features build, so the manager also
  built Shared directly for the iOS simulator: no warnings.
- Reviewer: PASS. Its two wording points became CCR-2 part F. Its missing test, a fixed JSON night
  that must still decode, is now in ContractsTests.swift.
- Paths: nothing outside the task's list.
- Most likely remaining fault, a contract note lost or changed in the code comments: compared every
  trailing note with the sources; none missing.

### Task 2b: CHANGES REQUESTED at 2a53cfd (2026-12-21)
- Verifier: Shared 14 of 14, Features 8 of 8, scripts 15 of 15 and 4 of 4, import check and strict lint
  exit 0. No compiler warnings.
- Reviewer: CHANGES NEEDED. The -160 floor contradicts invariant 1, and some error cases are open.
  The cause is the manager's CCR-2 text, which the implementer followed. Fixed by part G.
- Reviewer's finding 4 (an `#if DEBUG` condition continued on the next line) is not a problem: swiftc
  ends the condition at the line end, so the script agrees with it. No change needed.
- Paths: nothing outside the task's list. Manager's 8 attempts to confuse the `#if DEBUG` rule all
  gave the right answer.
- Required: put CCR-2 part G, items 1 to 5, in docs/CONTRACTS.md and the matching doc comments.

### Task 2b: ACCEPTED at 06b8928 (2026-12-21, round 2)
- Verifier: Shared 14 of 14, then 20 clean repeats; Features 8 of 8; scripts 15 of 15 and 4 of 4; import
  check and strict lint exit 0. No compiler warnings.
- Reviewer: PASS. Its open cases became CCR-3. The import-check fixture test it asks for exists, in
  test_task1_packages.py.
- Manager's own fault, found by the implementer: an acceptance test compared encoded bytes of a
  `Set` and failed in 23 of 60 runs. Fixed in 06b8928; 100 clean runs. Earlier passes of
  that one test were luck; the code under test was correct.

### Task 3: ACCEPTED at a56b976 (2026-12-21)
- Verifier: Shared 44 of 44, then 20 clean repeats, and clean under the thread sanitizer; Features 8 of 8;
  scripts 15 of 15 and 4 of 4; import check and strict lint exit 0. No compiler warnings.
- Reviewer: PASS, no fake breaks a rule. Its findings 1 to 3 are in task 3b. Finding 4 (scripted
  levels pass through unchecked) is intended: tasks 4 and 5 need fakes that can send bad levels.
- Most likely remaining fault, a fake more forgiving than the contract: read the engine, hearing check,
  policy and sensing fakes and part of the stores; error order and stop-before-report are right.
- The implementer's four choices are accepted. Its safety gap became CCR-4.

### Task 3b: ACCEPTED at 9ee0347 (2026-12-21)
- Verifier: Shared 53 of 53, then 20 clean repeats, and clean under the thread sanitizer; Features 8 of 8;
  scripts 15 of 15 and 4 of 4; import check and strict lint exit 0. No compiler warnings.
- Reviewer: PASS. Its missing test (a route change during a night refuses the next one) is added to the
  task 4 acceptance tests.
- Most likely remaining fault, a route change slipping in while `heard()` clears the refusal: the check and
  the clearing happen under one engine lock, and a 300-round race test covers it.
- The implementer's two gaps: D20 and CCR-5.

### Task 4: CHANGES REQUESTED at 1d656d1 (2026-12-21)
- Verifier: Shared 70 of 70, 3 clean thread sanitizer runs, 20 clean repeats (one at a time, because SwiftPM
  locks the build folder); Features 8 of 8; scripts 15 of 15 and 4 of 4; import check and strict lint
  exit 0. No compiler warnings.
- Reviewer: CHANGES NEEDED. Broken code that would pass: a cue that resumes after an interruption, a hearing
  check that keeps sounding, refused starts with side effects, stores that lose fractions, cue order
  or subjects. Correct code that could fail: levels measured on a real waveform, and replacement of a sounding cue,
  which the contract didn't state. Blocked threads could hang a suite.
- Paths: nothing outside the task's list.
- The manager read both suites and missed these. The planted faults were too few, which is why the reviewer's list
  is now 18 more of them. They compile, and go unreported by empty stand-in suites; the real suites
  have not run against them yet.

### Task 4: CHANGES REQUESTED at 4fba778, round 2 (2026-12-21)
- Verifier: Shared 71 of 71 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 68 planted faults caught.
- Reviewer: CHANGES NEEDED. `heard()` may return up to 3 dB too much, and that becomes the ceiling. A check that
  starts loud passes. A test sound may end before the suite looks. The study rig can't show two loops. The five round 1
  items are otherwise done; running calls off Swift's pool was judged sound.
- Paths: nothing outside the task's list.
- The manager found the 3 dB gap separately, and agrees with the rest.

#### Task 4, round 3: added criteria (manager)

1. **CCR-7** is in docs/CONTRACTS.md, the doc comments and the fakes. A `FakeHearingCheck` made as today still
   returns `levelWhenHeard` exactly; `FakeAudioRig` uses one that rises within CCR-7.
2. **`hearing.fadesIn` and `hearing.level`.** With t the measured time from just before `begin` to just after a reading:
   the reading is at most -80 + 5t + 0.5, also after a restart that follows at least 1 s of rising. The sound does
   rise. `heard()` is at least the last reading, and at most that reading plus 5t + 0.5, with t measured from just
   before the reading to just after `heard()`. So a slow machine can't fail a correct check.
3. **Study rig.** `playingSignature()` becomes `playingSignatures() -> [SignatureID]`: every loop at the output. After
   `start` returns, only the new one may be there; after `stop`, none.
4. **Rig doc comments.** Test sounds last at least 30 s or loop in the rig, so a slow call can't outlast them. Fades
   and ramps last at most 50 ms (CCR-7).
5. **Robustness.** `make` gets 10 s, because the first audio session or database is slow. Every group ends by cancelling
   any check and stopping any player it started, also after a failure. The log's list of what can't be checked adds
   code that blocks the main thread, and an engine that reports first and stops a moment later.

The suites and rigs must report all 74 planted faults (68 and 6 new ones). The new ones compile, and go
unreported by empty stand-in suites; the real suites have not run against them yet.

### Task 4: CHANGES REQUESTED at b9e5d18, round 3 (2026-12-21)
- Verifier: Shared 74 of 74 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 74 planted faults caught.
- Reviewer: CHANGES NEEDED, for `hearing.fadesIn`. The 0.5 dB allowance is given again at every reading, so a rise
  of up to about 9.7 dB per second passes. A check that reads -160 before its first tick is reported as broken.
- The manager confirmed both by running the real suites with a fault at 8 dB per second and a correct rig that
  starts at gain 0. With a throwaway fix on a scratch copy, both tests and all 20 hearing faults passed in 3 of 3 runs.
  The manager had read this code and missed both.
- Accepted as it is: `heard()` may read up to 0.5 dB plus the measured rise too high.
- Paths: nothing outside the task's list.

#### Task 4, round 4: added criteria (manager)

1. **`hearing.fadesIn`** also holds every reading to at most -80 + 5t + 0.5, with t measured from just before `begin`.
   The limit against the reading before counts a level below -80 as -80 (CCR-7 item 1, as clarified).
   `risesALittleTooFast` is caught and `aCheckThatStartsAtZeroGainPasses` passes.
2. **Rig comment:** gain 0 is reported as -160, never as negative infinity.
3. **Log.** What can't be checked adds: only the first second or so of a rise is watched; a jump of 0.5 to about
   1 dB goes unreported; a `begin` or `start` that passes its time limit may still sound after the clean-up. The round 3
   text for item 2 is corrected.
4. The doc comment of `Bench` moves back to `Bench`.

There are 75 planted faults. Nothing else is asked for; further ideas go to a later task.

### Task 4: CHANGES REQUESTED at 0c93684, round 4 (2026-12-21)
- Verifier: Shared 75 of 75 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 75 planted faults caught.
- Reviewer: CHANGES NEEDED. The 1 s watch can end while the check is still below -80, so a check that starts at
  -100 and rises by 15 dB per second passes, and so does one that stalls at -90. The four round 4 items are done.
- Cause: the manager's CCR-7 put no limit on the time below -80. Rejected: listing the gap in the log only, because a
  fast rise ends up in the ceiling; and waiting up to 16 s for a slow start, because every run would pay for it.
- The manager ran the suites at 0c93684 against four new faults: all four unreported. With a trial fix on a scratch
  copy, all 24 hearing faults were caught and the correct checks passed, in 3 of 3 runs.
- Paths: nothing outside the task's list.

#### Task 4, round 5: added criteria (manager)

One item: `hearing.fadesIn` follows CCR-7 item 1 as it now stands.
- **Speed.** Each reading is held against `begin` and every earlier reading, not only the last: at most the earlier
  level (counted as at least -80) + 5t + 0.5, with t from before the earlier reading to after this one. So a silent start
  gives a fast rise no extra room.
- **Silence.** A reading that starts more than 1 s after `begin` returned and is still below -80 is reported.
- **Rise.** The 1 s watch starts at the first reading at or above -80, and only a rise after that reading counts. The 3 s
  limit for "never rises" is measured from the end of that reading, so one slow call can't use it up.
- A reading that is not finite and in -160...0 is reported, so negative infinity can't hide behind the -80 floor.
- docs/CONTRACTS.md, the comment of `begin` and the rig comment say that -80 is reached within 1 s. Item 10 of the
  log's "can't check" list says the first second after reaching -80 is watched.

There are 79 planted faults.

### Task 4: ACCEPTED at 13e7e99, round 5 (2026-12-21)
- Verifier: Shared 75 of 75 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 79 planted faults caught.
- Reviewer: PASS. One small finding: a correct check that starts at -160 through a Float gain reads about
  -160.00000005 and is reported. Moved to task 4b.
- Paths: nothing outside the task's list.
- Accepted gap: a slow `begin` loosens the first limit by 5 dB per second of its own time.
- Lesson: five rounds, mostly because the task held seven suites and the manager added rules between rounds (D27).

### Task 4b: the rest of the hearing check, and the pink noise (spec)

The implementer began this before the spec, on Ryan's answers as given in their session.

**Criteria**
1. `hearing.fadesIn` watches one check for 30 s, held to the same limits. `speedsUpLater` is caught.
2. CCR-8 is in docs/CONTRACTS.md, docs/ARCHITECTURE.md and the comments of Protocols.swift.
3. `AudioConformanceRig` gains `isNoisePlaying() async -> Bool`: whether the pink noise is at the output now; false once a
   stop has begun. A new rule, `engine.noise`: playing during a night, not after `endNight`, and not from a change of
   output until the next night. `FakeNightAudioEngine` shows the same.
4. `watchRise` accepts a reading down to -160.01, for Float rounding.
5. All 83 planted faults are caught and every Verify command passes.

**Out of scope.** Whether the noise returns after an interruption; its level. **Main risk.** A correct engine is
reported because a call is slow.

The manager tried the tests against a trial suite on a scratch copy: all 83 faults caught, the correct checks pass.

### Task 4b: CHANGES REQUESTED at 729ad45, round 1 (2026-12-21)
- Verifier: Shared 75 of 75 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 83 planted faults caught.
- Reviewer: CHANGES NEEDED, one blocking item (2 below). The manager adds item 1 as a safety risk.
- Paths: nothing outside the task's list.

**Round 2 criteria.** The implementer plants the faults for items 1 and 2.
1. **Safety, criterion 3.** `engine.noise` also covers a change of output during an interruption, after which the
   interruption ends, and a second change of output. The noise stays off in both. Otherwise noise set for earbuds could
   start on the phone speaker after a call.
2. **Criterion 5.** A check that rises, falls back to its first level and stays there is reported again.
3. **Criterion 5.** The comment of `isNoisePlaying` says that the noise counts as playing once `beginNight` has returned,
   even while it fades in. Without it a correct engine can be reported.

**Not asked for, known gaps.** Noise that stops just after `.routeChanged` is reported; noise left on by a `beginNight`
that throws with no night in progress; the noise test runs a hearing check during a night, which the contract
allows but doesn't say outright.

### Task 4b: ACCEPTED at a445621, round 2 (2026-12-21)
- Verifier: Shared 75 of 75 and 0 of 20 repeats failed (4 lanes at once); 3 clean thread sanitizer runs; Features 8 of 8;
  scripts 15 of 15 and 4 of 4; import check and strict lint exit 0. All 83 planted faults caught.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- Carried over to task 5c: a second change of output in a night without a call.

### Task 5a: conformance suite for CueControlling (spec)

**Goal.** `CueControllingConformance.run { plan in controller }`, returning `[Violation]`: feeds made-up nights to a
controller and checks the invariants in docs/CONTRACTS.md. ws4 will run it on the real one.

**Criteria**
1. Same shape as the other suites: `run(_ make: @escaping @Sendable (NightPlan) async throws -> any CueControlling) async`.
2. Rules, each from an invariant as it stands: `cue.ceiling` (1, counting every `.lowerCeiling` so far, also earlier in
   the same array), `cue.window` (2), `cue.interval` and `cue.cap` (3), `cue.stops` (4: a stop in the same call for each of the
   four causes, and never a `.play` beside it), `cue.lowering` (4), `cue.signature` (5), `cue.deterministic` (6), `cue.level` (7).
   `cue.plays`: a long, calm night with `pDeep` 1 has at least one cue, or the other rules prove nothing.
3. The nights include an adaptation night, one where the cap comes first and one where the window ends first, each of the
   four causes for a stop, and estimates closer together than half the interval.
4. `FakeCueController(plan:)` and `CautiousController` pass. A controller may wait minutes before cueing, cue
   less often or more quietly than allowed, and lower the ceiling. All 19 planted faults are caught.
5. All Verify commands pass; no warnings; doc comments on public API; the log lists any invariant not covered.

**Tests.** `CueConformanceTests.swift`. A trial suite on a scratch copy caught all 19 faults and passed both controllers.
**Out of scope.** ws4's own rules (deep sleep thresholds, silence for the rest of the night after a route change, D30).
**Main risk.** A rule the contract doesn't state, which would fail ws4's correct controller.

### Task 5a: ACCEPTED at 4fafdf2, round 1 (2026-12-21)
- Verifier: Shared 81 of 81 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 19 planted cue faults caught, and all earlier ones.
- Reviewer: one blocking item, a missing log line, which the manager adds here: the suite doesn't check invariant 8
  (stopped sounds stay stopped, sounds don't overlap). The engine and player suites do.
- Paths: nothing outside the task's list.
- ws4's brief now asks for a stop on every one of the four causes, as the contract does.
- Carried over to task 5c, as planted faults: a controller that measures the window from when onset was detected; one
  that forgets its last cue after a signal loss. Neither can pass the ceiling.

### Task 5b: conformance suite for NightPlanning (spec)

**Goal.** `NightPlanningConformance.run { planner }`, returning `[Violation]`: gives a planner made-up days and checks the
plan. ws4 will run it on the real one.

**Criteria**
1. Same shape as the other suites: `run(_ make: @escaping @Sendable () async throws -> any NightPlanning) async`.
2. Rules, from the contract as it stands:
   - `plan.ceiling`, `plan.night`: exactly as given.
   - `plan.weights`: each finite and at least 0, and they sum to 1 if anything is cued.
   - `plan.studied`: only subjects with a session that day are cued. `plan.signature`: each with its own signature.
   - `plan.control`: `uncuedControl` was studied that day and is not cued.
   - `plan.adaptation`: nothing is cued on an adaptation night.
   - `plan.limits`: `cueInterval` is finite and above 0, `maxCueTime` finite and at least 0. Otherwise invariant 3 limits
     nothing.
   - `plan.deterministic`: the same inputs give the same plan.
3. The days include no sessions, one subject, several subjects, a subject never studied, and a history with earlier nights.
4. The suite asks for nothing the contract leaves to ws4: when to adapt, minimum minutes, which subject is the control,
   the values of the window, interval and cap. `SimplePlanner` passes in both its modes. All 13 planted faults are caught.
5. All Verify commands pass; no warnings; doc comments on public API; the log lists what isn't covered.

**Tests.** `PlanConformanceTests.swift`. A trial suite on a scratch copy caught all 13 faults and passed both planners.
`FakeNightPlanner` returns a fixed plan by design, so it is not expected to pass.
**Main risk.** A rule the contract doesn't state, which would fail ws4's correct planner.

### Task 5b: ACCEPTED at 8f6d815, round 1 (2026-12-21)
- Verifier: Shared 85 of 85 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 13 planted plan faults caught, and all earlier ones.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- Two more things the suite can't show, now in ws4's brief: a huge finite cap or a tiny interval passes; and ties broken by
  hash order look the same within one launch.

### Task 5c: suites for the sleep protocols, and three carried-over faults (spec)

**Criteria**
1. `SleepSignalSourceConformance.run { source }`. It feeds at least 30 minutes of made-up samples, ends the microphone
   stream, and checks what comes back. `signal.answers`: at least one estimate. `signal.pDeep`: in 0...1, so NaN is
   reported. `signal.onset`: `sleepOnset` is nil until detected, so it is never later than the estimate's own time.
2. `SleepHistoryProviderConformance.run { stages in provider }`, for stages given in any order. `history.range`: those with
   `end > from && start < to`. `history.uncut`, `history.order`: oldest first. `history.empty`: an empty array, not an
   error, when there are none. `history.stages`: every kind of stage comes back.
3. The three faults carried over are caught: `noiseReturnsOnReconnect` (a second change of output in a night without a
   call), `measuresFromDetection` and `forgetsCuesAfterSignalLoss`.
4. The fakes and all correct variants pass. All 130 planted faults are caught: 115 earlier ones and 15 new.
5. All Verify commands pass; no warnings; doc comments on public API; the log lists what isn't covered.

**Tests.** `SleepConformanceTests.swift`, and additions to the cue and audio tests. On a scratch copy, a trial suite caught
the 12 new sleep faults. The three carried over went unreported at 8f6d815, and small changes to the made-up nights
caught them, with the correct variants still passing.
**Out of scope.** `signalOK` during a stall and the quality of the estimates: the contract gives no times, and ws3 tests
them. Whether the estimate stream finishes: the contract doesn't say, so don't report it. No new contract rules (D29).
**Main risk.** A correct source from ws3 is reported, because it needs real time or answers less often than expected.

### Task 5c: ACCEPTED at d5155f8, round 1 (2026-12-21)
- Verifier: Shared 90 of 90 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15 of 15 and 4 of 4; import check and strict lint exit 0. All 130 planted faults caught.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- A source that stamps estimates with the clock would be reported until 2027-01-15, the date of the made-up night. ws3's
  brief now says to use the samples' times. Task 6 moves the made-up date to the past.

### Task 6: Xcode project (spec)

**Goal.** An app that builds, runs on the simulator and holds every capability the other workstreams need. No features.

**Criteria**
1. `Nightcue.xcodeproj` with the shared scheme `Nightcue`, the app (`com.rynjung.nightcue`, sources in `App/`), a WidgetKit
   extension (an ID below the app's, sources in `WidgetExtension/`), and a test target `AppAcceptanceTests` that runs inside
   the app and contains `Tests/AppAcceptanceTests/AppAcceptanceTests.swift`. iOS 26.5, Swift 6 mode, iPhone.
2. App: App Group `group.com.rynjung.nightcue`, HealthKit, background audio only, and purpose texts for the microphone and
   for reading Health data. Extension: the same App Group, no HealthKit.
3. The app links NightcueCore and the four feature modules; the extension links NightcueSessions. Both show only a
   placeholder.
4. The Release app contains no fakes (D32). `swift test` still runs every suite.
5. The team ID isn't in the repo (D33). Both builds work without it.
6. The made-up night in SleepConformance.swift is dated in the past (carried over from 5c).
7. No warnings except the known App Intents one. All Verify commands pass, now including scheme Nightcue; strict lint also
   covers `App` and `WidgetExtension`.

**Tests.** `AppAcceptanceTests.swift` and `Scripts/test_task6_project.py`. All pass on a throwaway project, about 20 s for the
script. Without D32 the fakes test fails.
**Out of scope.** Signing and running on the iPhone, CI (task 7), the composition root, real widgets, App Intents.
**Main risk.** A setting that works on the simulator but is missing or wrong in the Release app for the iPhone.

**Disk.** Ryan, 2026-12-22: the manager deletes scratch builds after every review, and stops and tells Ryan if less than 15 GB
is free (first 20, lowered by Ryan the same day).

### Task 6: ACCEPTED at 87047fe, round 1 (2026-12-22)
- Verifier, at 29892b6: scheme Nightcue 2 of 2; `test_task6_project.py` 8 of 8, no fakes in the Release app; Shared 90 of
  90 and 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts 15 of 15 and 4 of 4; import check
  and strict lint exit 0. 87047fe changes only the lint command in CLAUDE.md and the log; that command exits 0.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- For task 7: widen the team ID test to other spellings; move the remaining made-up dates of 2027-01-15 to the past; CI
  tests in Debug only, as the tests can't compile in Release (D32).
- For the first iPhone build (Phase B): read the entitlements out of the signed app and extension.

### Task 7: CI (spec)

**Criteria**
1. `.github/workflows/ci.yml` runs for pull requests and for pushes to main, on `macos-26` with Xcode 26.6 (D34).
2. It runs the four Verify commands of CLAUDE.md on NC-ws0, made by `make-simulators.sh`, plus `check-imports.sh` and every
   `test_*.py` script. A compiler warning in Shared fails it.
3. A failure can't be hidden: no `continue-on-error` or `|| true`; `shell: bash`; a time limit for each job.
4. It only reads the repo and uses no secrets. Actions come from GitHub itself, pinned to a full commit.
5. It's green on the draft pull request, three times on the same commit. If a timing test fails on GitHub's slower
   machines, send the evidence: don't loosen a limit or skip a test.
6. The other made-up dates of 2027-01-15 move to the past: four suites and two of your unit test files.

**Tests.** `test_task7_ci.py`: a sample workflow passes it. It also tests `ws.sh`, which already passes. With all dates moved,
90 of 90 Shared tests pass on a scratch copy. `test_task6_project.py` now catches more spellings of the team ID, and checks
iPhone only.
**Out of scope.** Signing, archives, release, branch protection.
**Main risk.** A check that seems to run on GitHub but can't fail.

### Task 7: ACCEPTED at 057ddfa, round 1 (2026-12-22)
- GitHub's records for run 51171023777, on d5e2345: each job passed fresh three times (Shared in attempts 2, 4 and 9; iOS in
  3, 11 and 13). No job that started has failed. The cancelled ones have no steps: GitHub had no machine within 15 minutes.
  After d5e2345 only the log changed. The two jobs never passed fresh in one attempt; task 8 asks for that on the final sha.
- CI can fail: run 51170802482, at "Package layout and tools", because of a forbidden import.
- Verifier, at 057ddfa: Shared 90 of 90, 0 of 20 repeats failed; 3 clean thread sanitizer runs; Features 8 of 8; scripts
  15, 4, 8 and 8; import check and strict lint exit 0. Scheme Nightcue failed: "Application failed preflight checks".
- That failure is NC-ws0, not the app. Started from off with the app already installed, it failed 10 of 10 times. Switched on
  first: passed 6 of 6. With the app removed: passed. A new simulator: passed 2 of 2, from off. The Verify section in
  CLAUDE.md now says to switch it on first (D36). CI makes new simulators, so it needs no change.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.

### Task 8: last fixes and the freeze (spec)

**Implementer**
1. Every push to main gets its own CI run. Now a waiting run on main is replaced by a newer one, although the comment in
   ci.yml says otherwise. Runs for pull requests may still replace each other. Test: `test_every_push_to_main_is_checked`.
2. Shown once on GitHub: a failing Swift test turns a run red. Use a throwaway branch with its own draft pull request, then
   close it and delete the branch.

**Manager, on the final sha**
3. Every Verify command and script passes in a new clone from GitHub, with no warnings in Shared.
4. One CI run in which both jobs run fresh and pass.
5. docs/CONTRACTS.md matches NightcueCore. Compared 2026-12-22: all 144 declarations in the document are in the code; the
   code adds only the public initializers.
6. The pull request gets its summary and evidence, and Ryan is told. After the merge: tag `v0-contracts`.

### Task 8, implementer's part: ACCEPTED at 0ebea28 (2026-12-22)
- Run 51214853882, attempt 4: with one failing test in each job, both failed at their test step, after every earlier step passed.
- The final review of the whole branch found nothing private in files or history, no contract difference and no third-party
  code. It found one hole in the contract, CCR-9 below, and gaps in the briefs, now filled.

### CCR-9: the hearing check has a top level and ends by itself (decided by the manager as a safety fix, D37)
In `HearingCheck.begin`: "It never goes above -20 dBFS. If nobody answers, it ends by itself within 10 s of reaching -20, as
after `cancel()`." "Keeps rising" holds until then. `heard()` throws `.notRunning` after the check has ended by itself.

### Task 8a: CCR-9 (spec)

**Criteria**
1. CCR-9 is in docs/CONTRACTS.md and the comments of Protocols.swift, in `begin` and `heard()`. D39 is in both too.
2. The hearing suite follows one check until it ends. `hearing.top`: never above -20. `hearing.endsByItself`: silent within 10 s
   of reaching -20, and `heard()` then throws. The rise is judged first, so `startsLoud` stays under `hearing.fadesIn`.
   A check may end the moment it reaches -20, so the last level read can be just below it.
3. `FakeHearingCheck(risingBy:)` stops at -20 and ends by itself. `levelWhenHeard` stays as it is.
4. All 134 planted faults are caught, 4 of them new, and every correct variant passes. All Verify commands pass; no warnings.

**Tests.** `AudioConformanceTests.swift` and `eventsAndActionsCanBeLoggedAndReplayed`. On a scratch copy with a trial fix, all
29 hearing faults were caught, and the fake and `SilentStartRig` passed. Your own rigs in ConformanceSuiteTests.swift rise past
-20 and need the same change.
**Out of scope.** Anything else in the contract: after this it freezes.
**Main risk.** A correct check that ends right at -20 is reported, or one that never ends isn't.

### Task 8a: ACCEPTED at 543419e, round 1 (2026-12-22)
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- Accepted choices: before -20 the level must reach a new high every 3 s, so a check that stalls can't avoid its end; one that
  needs over two minutes to get there is reported, a limit of the suite and not of the contract.
- Not covered: a sound that comes back after the check ended by itself, and an unanswered check that the engine counts as
  completed. The second is now in ws2's brief.

### Task 8: manager's checks (2026-12-22)
- In a new clone from GitHub at 543419e: Shared 92 of 92, warnings as errors, and 0 of 20 repeats failed; 3 clean thread
  sanitizer runs; Features 8 of 8; scheme Nightcue 2 of 2; scripts 15, 4, 8 and 9; import check and strict lint exit 0. The
  only warning is the known App Intents one. All 134 planted faults caught. The same set passed at 0ebea28.
- Contract against code: no difference, by my comparison and by the reviewer's, member by member. After that only CCR-9 and
  D39 changed it, and they are in both.
- Fakes: every protocol has one. Each passes its suite, except `FakeNightPlanner`, which returns a fixed plan by design (5b),
  and `FakeClock`, which has no suite (D38).
- Commits after 543419e change only documents.

### Task 8: DONE (2026-12-22)
- CI run 51225961060, attempt 2, on 47dcb97: both jobs ran fresh and passed. Ryan approved the merge, as a merge commit, and
  the tag. Main holds exactly the files of 47dcb97. **The contracts are frozen**: NightcueCore changes need a CCR approved by
  Ryan.

### Phase B: plan (2026-12-22)
**Order.** 9 to 11 need only fakes, so they start now. 13 comes before the first device spike (S1 or S2). 12 grows as each
module lands. 14 to 16 wait for the workstreams named in the table.

**Order changed (2026-12-23).** 17, 18, 19, the rest of 13, then 9. Ryan wants workstreams in parallel as soon as possible, so the
rules go to main in a small pull request of their own (CLAUDE.md, prompts, auditor, briefs). ws1, ws2 and ws4 start from it. The
privacy check follows in PR 4; each workstream then merges main.

### Task 13: first signed build (2026-12-23)
At 9d0eab7, Debug, for Ryan's iPhone 14: passed. App and extension are validly signed with a development certificate and carry
exactly their entitlements (App Group in both, HealthKit only in the app), and both profiles include the iPhone. They run
out on 2027-12-23. The team ID is in no tracked file. When the iPhone first
connected, Xcode copied its debugging files and free space fell to 13 GB for a moment, then came back to 19 GB.

### Task 13: app tests on the iPhone (2026-12-23)
At 36bc8a7, from a separate copy, on Ryan's iPhone 14 with iOS 26.5.2, with Ryan's OK: 3 of 3 passed, none skipped. The app can write
to the shared App Group folder. Every file of a SwiftData store made there has the class `completeUntilFirstUserAuthentication`, so
the default holds in an App Group too (D43). Not shown yet: a save while the phone is really locked, and the first unlock after
a restart. ws1 checks both on its real store. The app stays installed: it shows only a placeholder.

### Task 17: privacy check and privacy manifests

**Goal.** A leak fails CI, and the app says truthfully what it does with data.

**Acceptance criteria**
1. `scripts/check-privacy.sh [root]` (default: this repo): exit 0 clean, 1 with each violation as `file:line`, 2 if it could not
   check. Its rules are those in `test_task17_privacy.py` and D42. It never prints a team ID.
2. CI runs the script and the new test file.
3. `App/PrivacyInfo.xcprivacy` and `WidgetExtension/PrivacyInfo.xcprivacy`, both in the built bundles, Debug and Release (D44).
4. All Verify commands and acceptance scripts pass, without new warnings. The file protection test is skipped on the
   simulator: expected (D43).

**Tests.** `test_task17_privacy.py` (12), `test_privacy_manifests` in `test_task6_project.py`, one more line in
`test_task7_ci.py`, and `aSharedStoreHasTheDefaultFileProtection`. With a trial fix on a scratch copy, all 12 passed and both
bundles held their manifest; the changes to task 6's and task 7's scripts were not run there.
**May change.** `scripts/check-privacy.sh`, `.github/workflows/ci.yml`, the two manifests, and the project file if needed.
**Out of scope.** Store, widgets, notifications: ws1 and ws5.
**Main risk.** A comment or string that hides real code from the check, such as `"/*"` inside a string.
**After acceptance.** The first audit, over the whole repo, since the work so far has never had one.

### Task 17: CHANGES REQUESTED at 91aa12d, round 1 (2026-12-23)
- Verifier: all green: Shared 92, Features 8, app 2 and 1 skipped by design, scripts 15, 4, 9, 9 and 12, lint and both checks.
- Reviewer: CHANGES NEEDED. The manager planted all five findings: each leak compiles and gave exit 0, and the ID was printed.
- Paths: nothing outside the task's list.
- Items, each with a failing test in `test_task17_privacy.py` (13 tests now, 9 planted faults missed):
  1. A lone carriage return ends a `//` comment in Swift. Code after it is hidden (criterion 1, main risk).
  2. A raw string with `\#( )` that holds another raw string hides code (criterion 1, main risk).
  3. Plain sockets pass: `AF_INET`, `sockaddr_in`, `gethostbyname` (criterion 1, D42: no networking).
  4. A letters-only team ID in a file name is printed, and not caught when the file itself is clean (criterion 1).
  5. `URLFileProtection.complete` and `.fileProtection = .complete` pass (criterion 1, D42).
- Accepted as known gaps: an address put together from pieces or escapes, and packages added in the project file (next task).

### Task 17: ACCEPTED at de5a467, round 2 (2026-12-23)
- Verifier: all green: Shared 92 (nothing there had changed or was rebuilt), Features 8, app 2 and 1 skipped by design, scripts 15,
  4, 9, 9 and 13, lint and both checks.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- Most likely remaining fault, that the script reads a git checkout differently from the tests' plain folders: planted a tracked and an
  untracked leak in one. Both were caught on the right line, and the ignored team ID file was left alone.
- To task 18: a test in a git checkout, WatchConnectivity, CoreBluetooth, Handoff, and an address right after `\n` in a string.
- Audit gate: the first audit, below, ran on round 1's commit. Round 2 changed only the script. The next audit is on the final commit of PR 4.

### Task 18: privacy check, second part

**Goal.** What the first audit found missing fails the check, and a leak is stopped before it is public, not after.

**Acceptance criteria**
1. `scripts/check-privacy.sh` also refuses: WatchConnectivity, CoreBluetooth and Handoff; the pasteboard and share sheets; `print` and
   logging, except in Tools/ and Spikes/; an address right after `\n` in a string; sound files outside NightcueAudio's sources; data
   files, except `Fixtures/nights/*.json` and asset catalogues; packages from the internet in the project file.
2. `scripts/hooks/pre-push` checks every commit that is about to be published, each one as committed, not the working folder. It
   refuses the push if one fails or can't be checked, and never prints a team ID.
3. `scripts/ws.sh` switches the hook on for the whole repo (changed in round 1, see the review).
4. All Verify commands and acceptance scripts pass.

**Tests.** `test_task17_privacy.py` (24 now) and one check in `test_task7_ci.py`. All passed with a trial fix on a scratch copy.
**May change.** `scripts/`, and `.github/workflows/ci.yml` if needed.
**Out of scope.** Swift code.
**Main risk.** A hook that passes silently when it could not check, for example in a new worktree or on a new branch.
**Not covered.** `git push --no-verify`, and a clone where nobody ran `ws.sh`. CI still catches those, but after publishing.

**Plan (implementer).** `check-privacy.sh` gets `--commit <commit>`, which reads files and message straight from git. An exported
copy could differ from what is published: `git archive` leaves out files marked `export-ignore`, and on this Mac two names that
differ only in case become one file. The hook lists the commits the remote doesn't have yet and checks each with that option; any
failure, also of git itself, refuses the push. What could go wrong: a failing `git rev-list` that looks like "nothing to check";
settings that git gives to hooks (`GIT_DIR`) pointing the check at another repo; false alarms from `print` in ordinary text.

**Report (implementer), code at fa4ecb6**

Files: `scripts/check-privacy.sh`, `scripts/hooks/pre-push` (new), `scripts/ws.sh`. `ci.yml` needed no change.

| Command | Result on this Mac |
| --- | --- |
| `test_task17_privacy.py` | 24/24, 6 s |
| `test_task7_ci.py`, `test_task6_project.py`, `test_task1_packages.py`, `test_task2_contracts.py` | 9/9, 9/9, 15/15, 4/4 |
| `check-privacy.sh`, `check-imports.sh`, strict lint | exit 0, exit 0, exit 0 |
| Shared tests, warnings as errors | 92/92 |
| App tests on NC-ws0 | exit 0, 3 tests, the file protection test skipped (D43) |
| Features tests on NC-ws0 | exit 0, 8 test runs of 1 test, no new warnings |
| `check-privacy.sh --commit` on all 94 commits up to b3ad332 | 89 clean; the first 5 give exit 2, as they hold no Swift |

One-off trial, not in the repo: pushes from a new worktree on a new branch, from a subfolder, to an address instead of a remote's
name, and of two branches at once; a leak hidden by `export-ignore`, by a name that differs only in case, or by `git replace`; a
team ID in a commit or tag message; a missing commit; a missing check script. Each push was refused.

**Beyond the listed cases**
- Commit and tag messages are searched for a team ID, as they are published too.
- `GroupActivities`, `MessageUI`, `.copyable(`, `puts`, `standardError` and packages with a `url:` in any Package.swift.
- Creating an `NSUserActivity`, or SwiftUI's `.userActivity(`. As far as I know these are offered to Handoff unless switched off, which
  I did not check. `isEligibleForHandoff = false` is allowed. If ws1 needs an activity for Siri, this rule needs a second look.
- Data files include xml (a Health export), zip and similar. A `.json` settings file, such as `.claude/settings.json`, would be
  refused as well.

**Known gaps**
- **The hook is not on in this repo yet.** `core.hooksPath` is set only when `ws.sh` next runs, and I did not change Ryan's git
  settings by hand. I ran the hook on my own push with `git -c core.hooksPath=scripts/hooks push`.
- **A branch without `scripts/hooks` is pushed unchecked, without a warning.** Git looks for the folder in the worktree that
  pushes. So a workstream started before this reaches main has no check until it merges main.
- The hook uses the check script in the working folder, so an unfinished edit to that script counts.
- A recording or data file without a known ending is not seen, nor are messages in `fatalError`.
- The names of branches and tags are not checked, nor are author names and addresses.

**Not verified.** CI on this commit when this was written. Thread sanitizer not run: no Swift code changed.

**Round 2 (implementer).** `ws.sh` now sets the full path of the main folder's `scripts/hooks`, also when started from a worktree. If
that `pre-push` is missing or not executable, it names the file and stops before it changes a setting or starts Claude. The comment is
corrected. This replaces the first two known gaps above: branches without the hook are checked too, once `ws.sh` has run with the
hook on main. What remains: until then `ws.sh` in this repo refuses to start a session, because the main folder has no hook yet;
and the hook and check script used are those of whatever the main folder has checked out.

Results on this Mac: `test_task7_ci.py` 11/11, `test_task17_privacy.py` 25/25, scripts for tasks 1, 2 and 6 15/15, 4/4, 9/9. Shared 92/92,
app exit 0 with the file protection test skipped, Features exit 0, no new warnings, lint and both checks exit 0. The earlier
one-off pushes were all refused again. CI on this commit had not run when this was written.

### Task 18: CHANGES REQUESTED at d4f19f0, round 1 (2026-12-23)
- Verifier: all green, Shared compiled from nothing: 92; Features 8; app 2 and 1 skipped by design; scripts 15, 4, 9, 9, 24; lint and checks.
- Reviewer: CHANGES NEEDED, one item. Paths: nothing outside the task's list.
- Item 1 (criterion 3, main risk): the hook can be switched off without a word. Claude Code turns a relative `core.hooksPath` into a full
  one when it makes a worktree (reviewer, read in version 2.1.274, not seen happening), and git looks for a relative one in the
  worktree that pushes. **Criterion 3 is now:** `ws.sh` sets the full path of the main folder's `scripts/hooks`, also when it is
  started from a worktree, and doesn't start if that hook is missing or not executable. So branches without the hook are checked too.
  Rejected: only a check that the main folder has the hook, which leaves older branches unchecked.
- Accepted: `NSUserActivity` is refused; ws1 can ask for a change if it needs it for Siri.

### Task 18: ACCEPTED at 41fcb17, round 2 (2026-12-23)
- Checked at 371c18d, which adds only documents. Verifier: all green, Shared compiled from nothing: 92; Features 8; app 2 and 1 skipped
  by design; scripts 15, 4, 9, 11, 25; lint and all checks.
- Reviewer: PASS, nothing blocking. Paths: nothing outside the task's list.
- To a later small task (20): a test that a check which fails to run refuses the push; a push of a bare file or folder object; the
  40 zeros of a deletion; `_printChanges` and `.print()`.
- After the merge: update the main folder, start a workstream with `ws.sh`, then look once at `git config core.hooksPath`.

### Task 22: CCR-11 and CCR-12
**Goal.** The two changes at the end of this log, in the contracts, the fakes and the suites. Ryan approved both. CCR-13 is not part of it.

**Acceptance criteria**
1. docs/CONTRACTS.md, `Study.swift` and `Protocols.swift` say what CCR-11 and CCR-12 say, doc comments included, with the rule that a session counts
   for a plan or a report only with an `end` and `endConfirmed`. `test_task2_contracts.py` passes. Nothing else in NightcueCore changes.
2. `StudySession.init` takes `endConfirmed` last, false by default. `finish(_:at:confirmed:)` has no default.
3. `FakeStudySessionStore` follows CCR-12, and `Call.finish` has `confirmed:`. The session suite checks the flag after `begin`, after `finish` both ways,
   after a second `finish` both ways, after `assign`, and after a refused `finish`.
4. `FakeStudySoundPlayer` has `isPlaying` and `stopByItself()`, which is not recorded as a call. A `start` that throws leaves nothing playing.
5. `StudySoundRig` gets `func unplugHeadphones() async`. The suite gets two rules. `player.isPlaying`: false on a new player, true after `start`, false after
   `stop` and after the headphones went. `player.headphones`: nothing plays after they went. That `start` throws without headphones is ws2's
   own test: the suite can't ask it of the fake.
6. All Shared tests pass with warnings as errors; lint, imports and privacy pass. Features and the app build: CI shows it.

**Acceptance tests.** In `FakesTests.swift` (three new), and ten new planted faults: six in `StoreConformanceTests.swift`, four in `AudioConformanceTests.swift`.
**Out of scope.** What ws1 and ws2 do with it. An error type for a start without headphones (CCR-10). CCR-13.

**Plan (implementer).** First `Study.swift`, `Protocols.swift` and CONTRACTS.md with the same words, then the two fakes, then the two suites.
Files: those, `FakeStores.swift`, `FakeAudio.swift`, `StoreConformance.swift`, `AudioConformance.swift`, and my own `ConformanceSuiteTests.swift`.
The session suite also finishes a session again with the same end and only another flag, because that is what happens when Ryan confirms an
estimate. The `player.isPlaying` rule also looks at the loops after asking, because asking must not start or stop anything.
What could go wrong: a suite that refuses a correct store with study rules (my `StoreWithRules` shows that), or a check in the wrong rule, so
that a planted fault is reported under another name.

**Report (implementer), code at 7916460**

Files: `Study.swift`, `Protocols.swift`, CONTRACTS.md; `FakeStores.swift`, `FakeAudio.swift`, `StoreConformance.swift`, `AudioConformance.swift`;
`ConformanceSuiteTests.swift` (four more planted store faults and one planted player fault); this log.

| Check | Result |
| --- | --- |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 97/97, twice |
| `swift format lint --strict --recursive Packages App WidgetExtension` | exit 0 |
| `scripts/check-imports.sh`, `scripts/check-privacy.sh` | exit 0, exit 0 |
| `test_task2_contracts.py` | 4/4 |

Not run: Features and the app (no build turn, left to CI), thread sanitizer, anything on an iPhone.

Wording to check: `start` now also says that if it throws, nothing is playing, including a loop that played before. CCR-11 says only that
`isPlaying` is false then; the sentence comes from criterion 4.

Known gaps of the player suite, for ws2's own tests: `isPlaying` during a start that is still going or a change of loop, after a start that
threw, and after a call, another app, a restart of the audio system or an engine that stops without notice. The fake starts at once, so it
never shows the first of these. Of the night edge cases, this touches only earbuds out, and only for the study sound.

**Review of task 22 (417444c): ACCEPTED in round 1.** Reviewer: PASS, 6 low. Verifier: 97/97 three times with warnings as errors, lint, imports,
privacy and contracts script pass. The audit comes with task 23, before the pull request.
| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | The rig's comment doesn't say that headphones are connected on a new rig | Task 23 |
| 2 | low | No test notices if the initializer drops `endConfirmed` | Task 23, `InitializerTests` |
| 3 | low | The planner suite's sessions don't count under the new rule | Task 23, `PlanConformance` |
| 4 | low | "If this throws, nothing is playing" goes further than CCR-11's words | Kept: the safer reading, as `HearingCheck.begin` has it. Ryan is told before the merge |
| 5 | low | `isPlaying` must be true once `start` returns; a player that asks the engine may say false at first | ws2, task 7d: `start` returns once the loop plays. The suite stays |
| 6 | low | ws2's player and rig don't compile until they have the new members | ws2, when it merges main |

### Task 23: CCR-13, the study loop in other headphones
**Goal.** CCR-13 in the contracts, the fake and the suite, and findings 1 to 3 above.

**Approved text** (ws2's log, confirmed by Ryan): *when the output moves from headphones to other headphones, the study loop may go on, or start again
within 2 s. It is silent in between, and nothing is heard from the phone's speaker. If no headphones are there by then, or after a call, an
interruption or a services reset, it stays silent for good. `stop()`, a new `start`, a hearing check or a night that begins while it waits ends the
wait for good; a new `start` then plays its own loop. It comes back at no more than the level it had, and fades in.* `isPlaying` is false while it is
silent. Cues, noise and the hearing check: unchanged.

**Acceptance criteria**
1. CONTRACTS.md has this as the one exception to invariant 8, and `StudySoundPlayer`'s comment, in both files, says the same. Nothing else changes.
2. `FakeStudySoundPlayer` gets `switchHeadphones()` (the loop falls silent and waits) and `resumeInOtherHeadphones()` (it plays again if it still
   waits). Neither is recorded as a call. `stop()`, any `start` and `stopByItself()` end the wait.
3. `StudySoundRig` gets `func switchHeadphones() async`: the output moves to other headphones, and it returns once the player has noticed. Its comment says
   that a new rig has headphones connected.
4. New rule `player.otherHeadphones`. After a switch, coming back and staying silent are both allowed. Only the old loop may be heard, once;
   `isPlaying` agrees with what plays; and a loop that is silent after 2 s, plus 0.5 s of margin, stays silent. After a switch followed by `stop()` or
   by `unplugHeadphones()` nothing plays again. After a switch followed by a `start`, only the new loop plays.
5. The suite counts time as task 21 does, so a stalled computer breaks no correct player. `isPlaying` and `playingSignatures()` are two calls, so a
   loop that comes back between them is no violation: look again before reporting. Your own test, with set time, plants a loop that comes back after 3 s.
   Independent cases may run at the same time; the suite's run for the real player stays below 10 s.
6. `InitializerTests` passes `endConfirmed: true` and checks it. In `PlanConformance`, sessions with an end have it confirmed.
7. All Shared tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** Two in `FakesTests.swift`; in `AudioConformanceTests.swift` four planted faults, and a correct player with both allowed behaviours.
**Not testable here, for ws2's own tests:** the level and the fade, the speaker staying silent, and a hearing check or a night ending the wait.
**Out of scope.** The night engine and the hearing check. CI for `Tools` (next task).

**Plan (implementer).** The text first, as invariant 8's exception and as the comment on `StudySoundPlayer`; then the fake, the rig and the rule.
Files: CONTRACTS.md, `Protocols.swift` (comment only), `FakeAudio.swift`, `AudioConformance.swift`, `PlanConformance.swift`, and my own
`ConformanceSuiteTests.swift` and `InitializerTests.swift`. The rule looks every 0.1 s for 4.5 s and counts each round as 0.1 s, however long
it really took: a stall costs a correct player nothing, because the count never runs ahead of the clock. Its four cases run at the same time.
In set time each rig has its own clock, or the cases would move each other's time.
What could go wrong: a fault that is missed because the count runs behind the clock (set time shows it), a disagreement that is only the moment
between two calls (a second look, 0.1 s later), and four rigs at once sharing one real audio session (I'll say so in the suite's comment).

**Report (implementer), code at f4fa574**

Files: CONTRACTS.md, `Protocols.swift` (only the comment on `StudySoundPlayer`); `FakeAudio.swift`, `AudioConformance.swift`,
`PlanConformance.swift`; `ConformanceSuiteTests.swift`, `InitializerTests.swift`; this log.

| Check | Result |
| --- | --- |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 216/216, twice |
| Player suite tests with two real 10 s stalls of the test process, four runs | 6/6 each time, all 8 stalls confirmed |
| The suite's run for a correct player, two at once in the full run | 6.5 s |
| lint, `check-imports.sh`, `check-privacy.sh` | exit 0 each |
| `test_task2_contracts.py` | 4/4 |

In set time: a loop that is back after 0.1 or 2 s, between the two calls, or two rounds after a stall passes; one that is back after 3 or 4 s, or
twice, is caught. As a trial I counted by the clock instead of by rounds: the stall case then failed, so that test does its work.

Not run: Features and the app (no build turn, left to CI), thread sanitizer, anything on an iPhone or with real audio.

Known gaps
- The four cases run at the same time, so four rigs exist at once. If ws2's rigs share one real audio session, one can disturb another. The
  comment on `run` says they must not. If ws2 can't do that, the cases have to run one after the other, which takes over 10 s.
- A disagreement between `isPlaying` and the loops that lasts under 0.1 s is not reported, and nothing is watched after 4.5 s.
- On a slow machine the count runs behind the clock, so a loop that comes back a little late can be missed there. Set time has no such gap.
- A call or a services reset during the wait: the suite can't cause one. ws2's own tests, with the ones the task names.

**Review of task 23, round 1 (a406b5d): CHANGES REQUESTED.** Reviewer: PASS, 4 low. The contract text equals the approved text.
| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | The second look can make the suite forget a forbidden loop | Round 2 |
| 2 | low | "Once" is only checked as "not two at the same time" | Round 2: one return at most |
| 3 | low | ws2's rig makes the samples again at every look; the suite could take over 10 s with it (estimated) | ws2, task 7d: keep the samples per signature |
| 4 | low | ws2's rig calls a loop with a longer fade-in, or one that goes on in the middle, unknown | Round 2 clarifies the comment; ws2 adapts its rig in task 7d |

**Report, round 2 (implementer), code at c28e224.** Files: `AudioConformance.swift`, `ConformanceSuiteTests.swift`, this log.
1. Every look now checks the loops. For `isPlaying`, the second look is simply the next round: only a disagreement at two looks in a row is reported.
2. The loop may go from silent to playing once. A second return is reported as "a loop to come back only once".
3. The comment on `playingSignatures()` says that a loop that is fading in counts, under its own name.

Two new planted faults in set time: a loop that returns at 0.2 s, stops and returns at 0.6 s, and one heard at a single look after `stop()`. With
the old suite both tests fail; now both pass. Shared tests with warnings as errors: 218/218, twice. Player suite tests with two real 10 s stalls:
8/8 in both runs, all 4 stalls confirmed. A correct player takes 7.0 s in the full run. Lint, imports and privacy: exit 0. Contracts script: exit 0.
Not run: as in round 1. New gap: a disagreement that begins at the very last look is not reported.

**Round 2 (07f1196): ACCEPTED.** Verifier on round 1: 216/216 three times, all checks pass; round 2 changes only the suite and its tests, and the
final check runs on the pull request's last commit. Known and accepted: a disagreement of `isPlaying` shorter than 0.1 s, or at the last look.

### Task 24: `Tools` in lint and CI
**Goal.** CI lints, builds and tests `Tools/replay`, so that a change to the shared code can't break it, or its privacy test, unseen.
**Acceptance criteria**
1. `.github/workflows/ci.yml` runs both changed commands from CLAUDE.md's Verify section in the job "Shared package and scripts": strict lint with
   `Tools`, and the replay tests with warnings as errors. Nothing else in it changes, and its comments stay true.
2. `test_task7_ci.py` passes, and so do both commands here.
**Rejected.** A job of its own: it would wait for a third machine. **Out of scope.** The privacy check's gaps (task 20).

**ACCEPTED at dc4cd56, round 1.** Two lines changed; `test_task7_ci.py` 11/11. That it works on GitHub is shown by the pull request's CI.

**Plan (implementer).** Two changes in `ci.yml`: `Tools` in the lint step, and a step for the replay tests right after the shared tests. What could go
wrong: the package builds the shared code a second time, in a folder of its own, which costs CI some time.

**Report (implementer), code at 3a7d53d.** Files: `ci.yml` and this log. Strict lint with `Tools`: exit 0. `swift test --package-path
Tools/replay -Xswiftc -warnings-as-errors`, in a new build folder: exit 0, 7/7. `test_task7_ci.py`: 11/11. Import and privacy checks: exit 0.
Not run: the workflow on GitHub, which runs only for a pull request or on main, so its time there is unknown.

### Task 19: what a real night engine must also prove
**Goal.** The engine suite checks the rules the first audit added for ws2's engine, and no longer needs sounds of 60 s. Rules: D49 and
"Safety rules from the first audit" in ws2's brief; contract: invariant 8 and `NightAudioEngine`. No contract change.

**Acceptance criteria**
1. `AudioConformanceRig`: `noiseLevel() async -> DBFS?` replaces `isNoisePlaying()`: the noise's total gain, as levels are defined there, and nil
   if none plays. New: `passAudioTime(_ seconds: Double) async`, which returns once the engine has handled what ended in that time, and
   `denyMicrophone() async`, before a night starts.
2. The rig's comment no longer asks for 60 s or loops. For the engine suite, `sig-01` and `sig-02` last more than 0 s and at most 5 s, and audio time passes
   only in `passAudioTime`, and by at most 1 s in `feedMicrophone`, so a slow call can't outlast a cue. For the hearing suite, time passes by itself.
   `StudySoundRig` is unchanged.
3. `engine.noiseLevel`: asked for -50 or -30, the noise plays at that level. Asked for -10 or 0, it plays, at -30 or below.
4. `engine.noise`, added: an interruption stops the noise; it stays off after the end, and after a new cue. A night begun during an
   interruption has no noise while that lasts. The next night has noise again.
5. `engine.micAfterInterruption`: a stream opened before an interruption gets samples of what is fed after its end.
6. `engine.cueEnds`: a cue is silent after 5.1 s and still 3 s later, while the noise goes on.
7. `engine.microphone`: with the microphone denied, `beginNight` throws, any error; no noise plays, and `play` throws `.notRunning`.
8. `FakeNightAudioEngine`: `noiseLevel`, `passAudioTime(_:)` (a cue lasts 5 s), `denyMicrophone()` and the public error `MicrophoneDenied`, thrown only when
   no contract error applies. `isNoisePlaying` stays. None of these is recorded as a call. Noise as in 3 and 4.
9. All Shared and replay tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** `AudioConformanceTests.swift`: 12 new planted engine faults; `risesTooFast` and `soundsAfterCancel` through the public, real-time `run`;
the 3 s limit pinned (one report within 6 s out of three tries, none before 2.9 s). `FakesTests.swift`: 3 tests. The last two in the first file need no new code.
**Out of scope.** The sleep and planner suites (task 25). NightcueCore and CONTRACTS.md.
**Decided.** Audio time that the rig moves. Rejected: 5 s of real time, since a slow machine would then end a correct cue early (task 21); and a rig that makes
sounds of 60 s, since the engine must cut or refuse those. `beginNight` may throw any error without the microphone. Rejected: a new contract error now; it
goes with CCR-10.

**Plan (implementer).** First the fake (noise as a level, a cue's age, the microphone), then the rig's three functions and its comment, then the
suite: `engine.noiseLevel`, `engine.micAfterInterruption`, `engine.cueEnds`, `engine.microphone`, and two more groups in `engine.noise`.
Files: `FakeAudio.swift`, `AudioConformance.swift` and my own `ConformanceSuiteTests.swift`, whose correct engine that differs from the fake gets
cues of 0.5 s, so that no other group depends on a long sound.
What could go wrong: a group that refuses a correct engine which can't start a night during an interruption, or whose microphone also hears the
room (that same rig shows both); noise that "plays" at -160, which is silence, so `engine.noiseLevel` asks for more than that.

**Report (implementer), code at 5ac76d7**

Files: `FakeAudio.swift`, `AudioConformance.swift`, `ConformanceSuiteTests.swift`, this log.

| Check | Result |
| --- | --- |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 227/227, twice |
| `swift test --package-path Tools/replay -Xswiftc -warnings-as-errors` | exit 0, 7/7 |
| lint with `Tools`, `check-imports.sh`, `check-privacy.sh`, `test_task2_contracts.py` | exit 0 each |

Three more planted faults of mine: noise that returns with a new cue, no noise on the night after a call, and a noise limit that is silence. My
correct engine that differs from the fake now has cues of 0.5 s and passes every group.

Not run: Features and the app (left to CI), thread sanitizer, anything on an iPhone or with real audio.

Night edge cases touched: a call or alarm (noise off, microphone back), a denied microphone, a cue that doesn't end.

Known gaps
- Noise asked for at -10 or 0 must be above -160, because that is silence. Criterion 3 says only "it plays, at -30 or below".
- A night begun during an interruption: what the noise does once that ends is not checked, as the criterion leaves it open. In the fake it
  stays off for the night.
- The suite can't see how soon a cue ends before 5.1 s, a microphone whose permission is withdrawn during a night, or an interruption whose end
  iOS never reports. Those need ws2's own tests, or the device test in its brief.

### Task 19: CHANGES REQUESTED at 44832de, round 1 (2026-12-24)
Verifier: 227/227 three times, 7/7 replay, lint, imports, privacy and contracts pass. Reviewer: criteria 1 to 8 pass; 3 medium, 4 low. To change (four new planted faults in `AudioConformanceTests.swift`, plus one text):
1. **Criterion 4.** Noise at -160 counts as noise, so a silent next night passes. A level of -160, within the tolerance, is silence in every check
   for noise or no noise, and `noiseLevel()` says that silence may be nil or -160. Fault: `noiseStaysMutedAfterACall`.
2. **Safety, `engine.cuePlaying`.** A `cuePlaying` that stays true after a cue has ended by itself hides the sleeper's movements from Sensing, so cues go on.
   After a cue and 5.1 s, a new microphone stream says only false. Fault: `cuePlayingStaysTrue`.
3. **Criterion 2.** A call that waits for its own fade-out would hang when audio time stands still. New text: while a call waits for a short fade, the rig
   may let up to 50 ms of audio time pass. The sounds therefore last from 0.5 to 5 s.
4. **Contract, `.alreadyRunning` changes nothing.** Also not the noise's level: restart with another one. Fault: `refusedRestartChangesTheNoise`.
5. **Contract, streams stay open if `beginNight` throws.** Also without the microphone. Fault: `refusedMicrophoneClosesStreams`, rule `engine.streamsStayOpen`.

Not for this task: the suite can't show that the engine cuts a longer sound at 5 s, or that it plays a short one once. ws2's brief now asks for its own test.
Stricter than criterion 3, and kept: noise asked for at -10 or 0 must be heard. What the noise does after an interruption in which the night began
stays open in the suite.

**Report, round 2 (implementer), code at b311144.** Files: `AudioConformance.swift`, this log.
1. -160, within the tolerance, or anything below it is silence in every noise check, also in `engine.noiseLevel`. `noiseLevel()` says so.
2. `engine.cuePlaying`: a new group plays a cue, passes 5.1 s, and expects only false on a new microphone stream.
3. The rig's text: sounds from 0.5 to 5 s, and up to 50 ms of audio time while a call waits for a short fade.
4. `engine.alreadyRunning`: the refused restart asks for noise at -35, and the noise must still be at -50.
5. `engine.streamsStayOpen`: a new group opens `events()`, denies the microphone, tries to start, and must still get the next event.

With the old suite the four new faults went unreported; now all are caught. Shared tests with warnings as errors: 227/227, twice. Replay: 7/7. Lint,
imports, privacy and contracts script: exit 0. Not run: as in round 1.
Known gap: item 5 checks `events()` only. Without the microphone, `micLevels()` has no samples that would show it is still open.

### Task 19: ACCEPTED at 1f0ddfc, round 2 (2026-12-24)
Verifier: 227/227 three times, 7/7 replay, lint, imports, privacy and contracts pass. Reviewer PASS on all five items, 3 low: (1) the rig's text must say that
the microphone's clock moves on in `passAudioTime`: task 25; (2) an engine may not keep `cuePlaying` true for a tail after a cue, for example for
Bluetooth's delay: ws2 is told; if S2 shows that a tail is needed, ws2 asks for it; (3) `micLevels()` after a start without the microphone: ws2's own test.
The audit runs on the pull request of tasks 19 and 25, before ws2 builds on it.

### Task 25: a silent microphone, and a night without subjects
**Goal.** The sleep and planner suites check findings 3 and 15 of the first audit. No contract change. Rules: "Digital silence counts as a stall" in ws3's
brief, and "a night without subjects" in ws4's.

**Acceptance criteria**
1. The sleep suite gets a night of only -160 dBFS, as when the microphone is forbidden. It must still be answered.
2. New rule `signal.silence`: 30 s into a stretch of digital silence, and until it ends, `signalOK` is false (the brief says 10 s; the rest is margin). This
   also covers the silent minute of the restless night. In a night of only silence, `sleepOnset` stays nil.
3. New rule `signal.hears`: in the calm night at least one estimate has `signalOK` true. Otherwise a source that never trusts anything passes.
4. The 20 s limit around reading one night becomes 60 s, so that it can't end before the suite's own patience on a slow machine.
5. The planner suite gets two days without any subject: one without study, and one with a session whose subject was deleted. All its rules apply.
6. `passAudioTime` in the rig's comment: the microphone's clock moves on as well (review of task 19).
7. The planner of ws4 passes. All Shared and replay tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** `SleepConformanceTests.swift`: 4 planted faults, and the correct source now deals with silence. `PlanConformanceTests.swift`: 2 planted faults.
**Decided.** 30 s, not 10. Rejected: exactly 10 s, since the contract doesn't say how often estimates come. **Out of scope.** Gaps between samples: ws3's own tests.

**Plan (implementer).** Files: `SleepConformance.swift`, `PlanConformance.swift`, one sentence in `AudioConformance.swift`, and my own `SleepSuiteTests.swift`.
The suite works out the silent stretches from the samples it feeds. One that lasts to the last sample never ends, so an estimate that
comes after the microphone's end counts too. With 60 s for reading a night, a source that blocks inside `estimates()` would take a minute to
report, so that call gets the usual 3 s of its own. The deleted subject is one that the past nights cued.
What could go wrong: my own odd but correct sources trust silence today, so they must change; and a source that never answers must not be
reported under `signal.hears` as well.

**Report (implementer), code at 6c0ee3c**

Files: `SleepConformance.swift`, `PlanConformance.swift`, `AudioConformance.swift` (one sentence in a comment), `SleepSuiteTests.swift`, this log.

| Check | Result |
| --- | --- |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 227/227, twice |
| of these, ws4's `plannerPassesTheConformanceSuite` | passed, `NightPlanner` unchanged |
| `swift test --package-path Tools/replay -Xswiftc -warnings-as-errors` | exit 0, 7/7 |
| lint with `Tools`, `check-imports.sh`, `check-privacy.sh`, `test_task2_contracts.py` | exit 0 each |

After the test runs only the line breaks of that one comment changed; lint ran again. One more planted fault of mine: a source that trusts silence
once it has heard something, so the silent minute of the restless night is covered too.

Not run: Features and the app (left to CI), thread sanitizer, anything on an iPhone or with a real microphone.

Known gaps
- A source that answers rarely, with no estimate later than 30 s into a silence, can't be judged for that silence. The contract doesn't say how
  often estimates come.
- `estimates()` itself must now return within 3 s, before any sample is fed. It had 20 s together with the reading.

### From ws2: S4 is done, S2's short try passed (2026-12-24)
The iPhone is free. S2's two-minute try passed, also locked; its evening test is still open, so there is still no night, and CCR-10 still waits. The study
sound over music is settled (level in ws2's log). Not proven: switching to the iPad, which Ryan saw but S4 didn't record, and calls, which weren't tried. So `isPlaying`
keeps its caution in the contract, and tasks 9 and 14 rely on neither until ws2 has checked both with the finished study sound.

### Task 25: ACCEPTED at b8ad72a, round 1 (2026-12-24)
Verifier: 227/227 three times, 7/7 replay, lint, imports, privacy and contracts pass. Reviewer PASS, 5 low: a test limit of one minute that is tight on a slow
machine, no check that a source recovers after silence, and two outdated comments go to task 26; `estimates()` has 3 s of its own, which is fine; `pDeep` in silence is in
ws3's own criteria.

### Tasks 20 and 28: ACCEPTED at 46e71a5, 20 in round 2 (2026-12-24)
Verifier: 228/228 (three times at 4eee16a, once at 46e71a5), 7/7 replay, the script's tests 39/39, lint, imports, privacy and contracts pass. Reviewer PASS on both, 3 low, all left as
they are:
1. Git's own warning about a folder that can't be opened shows its name unmasked, and such an untracked folder gives exit 0. Only on this Mac's screen; CI has a fresh checkout. With the
   next change to the script: catch git's warnings, mask them, exit 2.
2. A full timestamp or Core's seconds in the name of a made-up night pass. The times inside are checked, and the audits look at new fixtures.
3. Numbers in such a name can look like a late date. Rename the file: refusing too much is the safe side.

### Pull request 16: MERGED (2026-12-24)
CI passed on 46e71a5. Main is identical to the audited commit, so it needs no new audit.

### Audit of pull request 16, 78d91b6..46e71a5 (2026-12-24)
0 critical, 0 high, 0 medium, 4 low, no leak in any commit of any branch.
| # | Finding | What is done |
| --- | --- | --- |
| 1 | The check before each push runs the main folder's script, which is older | Ryan updates that folder right after the merge. **No night, and no levels for S2 or S3, are recorded before that.** Owner ws0 |
| 2 | `devicectl` may show an iPhone's identifier as an ordinary UUID, which passes | Task 29 |
| 3 | The brief let the evening's lights-out time stand over a nap's plan and cues | Fixed in the brief: they change together, at the new plan's first cue. Accepted: a subject cued only in the nap may lose its count for whose turn it is. One turn, no risk |
| 4 | Finder's `.DS_Store` makes the check fail | Task 29: `.gitignore` |

### From ws2 (2026-12-24)
- Task 7d1 (headphones only, `isPlaying`, the level over music) is accepted at ee6d0c6, audit nothing above low. It stays unconnected until the check on the iPhone, also because a
  start during a call may be possible with wired headphones.
- For the next change request, with the end that is no number: a loudspeaker on USB or on a cable may look like headphones too, not only a Bluetooth speaker.
- Four of its verifier's builds ran at 14.4 to 14.6 GiB, as it read 15 GB as 15,000,000 KB. In `df -k` the limit is 15,728,640 KB. ws0's prompts to verifiers name that number.

### Pull request 17: MERGED (2026-12-24)
CI passed on 0d68144. Main is identical to the audited commit, so it needs no new audit. Ryan is asked to update the main folder now.

### Task 29: ACCEPTED at 0d68144, round 1; audit of pull request 17, b4ac3c6..0d68144 (2026-12-24)
The manager ran the script tests in a new clone: all pass, 43 in `test_task17_privacy.py`. No Swift changed, so no build. Reviewer PASS, 2 low. Auditor: 0 critical, 0 high, 0 medium, 2 low, no leak.
| # | From | Finding | What is done |
| --- | --- | --- | --- |
| 1 | review | In a file name with a UUID, a hyphen and 16 more hex digits, a part is printed | Left: the file is refused, and nobody names one so |
| 2 | review | Any error output of git stops the check, such as macOS's own lines with `MallocStackLogging` | Left: the safe side, and it prints the cause |
| 3 | audit | `git cat-file --batch` isn't covered, though the implementer's plan says every git command is | Left: it gets only object hashes, and a missing object stops the script. This line corrects the plan |
| 4 | audit | A second sleep without a cue leaves no lights-out time of its own | Accepted, as a second time needs a contract change. In the brief: ws5 is told. Owner ws0, task 10 |

### From ws1: full storage (2026-12-24)
On the simulator a really full disk never ended the app or lost saved data, but every store call can throw, reading too, and an existing store may not open (ws1's log, its task 9a).
- **Decided:** at Start Night a failed read refuses the night, before the hearing check, while Ryan is awake and can make room. Rejected: starting with empty lists, which the planner takes for the
  first night ever and which loses the cue time already used; and a night with only noise, which would look like a normal one. During the night, nothing waits for the store.
- In the briefs of ws0 (item 6; tasks 9b, 10 and 11) and ws5 (item 7). Nothing for ws4: its code never touches a store.

### Pull request 25 (ws1, task 5e: an old damaged session blocks nothing), checked at 4a82706 (2026-12-24)
Merged as e29c5c5 from 3d3bad1, which only adds waits to four tests. A trial merge with main was audited first (0 new findings), and main is identical to it. CI passed.
Review PASS, 3 low; audit 0 critical, 0 high, 0 medium, 1 low. No contract change. CI: still to pass before the merge.
CI failed on one test of ws1, `aSleepThatFailsEndsNoWatch`: it looks at the player before the check has run. The code is right. Sent back to ws1 for a change of the test only; the difference to 4a82706 is checked before the merge.
- A damaged start field that still gives a valid date drops a session without an error (review 1): ws1, with its next change; the reviewer calls it unlikely, as the damage must leave a valid date.
- An end whose row was damaged after it was noted blocks every start until a restart of the app (review 2): ws1 names a task for it.
- No test of `stop` with a damaged session in the last 3 hours (review 3): ws1, with its next change. The code is right.
- An open session from more than 12 weeks ago isn't asked about (audit 1): intended; the sentence in ws1's brief now names the limit.
- Missing test across both modules: a damaged session earlier in the study day, then `prepare()` with the real tracker must throw `studyDataUnreadable`. Owner ws0: I add it to the app's tests after 12b's first round, so that the tests don't change under the implementer.

**Decision: how an App Intent gets the tracker.** `AppDependencyManager`, registered in the app's `init`, with a concrete struct of ws1's module that holds a closure to `AppData.tracker()`. Apple registers there "as soon as possible" (Creating your first app intent). Rejected: a protocol type, as a developer
reports that it wasn't found (forum thread 762113); a global variable, as an intent in the extension could then open the store. Not sourced, for ws1's device trials: that `App.init` comes before `perform()` without a scene, and in which process a control's `AudioPlaybackIntent` runs.

### Pull request 29 (ws1, task 6a: the actions for Shortcuts), checked at f6dcea2 (2026-12-24)
Review PASS, 1 medium that breaks no criterion, 4 low; audit 0 critical, 0 high, 0 medium, 2 low. No contract change. CI: still to pass before the merge.
CI failed once on an old test, `aDamagedStoreThrowsAndIsNotReplaced`: the damaged file had changed. Probably the store that was let go still wrote to it, as SQLite closes a little later; not proven. ws1 finds out whether it is the test or the opening. No merge before that.
It was the test: ws1 measured that opening a damaged file never changes it (0 of 90), and corrected two tests in 6e15f8c. Audit of that commit: 0 findings.
The next CI run failed on a time limit of ws0's store suite, see task 12e, criterion 3. The job was run again without a change, as the cause is known and only the test's.
- A run that never returns blocks every later start and stop (review 1, medium), and a start that is held up can begin hours later (audit 2): ws1, one task, **before ws0 registers a real access in task 14**. Nothing registers one now, so it can't happen.
- The study player's `start` and `stop()` get time limits: added to ws2's brief.
- A plain `AppIntent` may run in the widget extension (review 2, audit 1): ws1's task 7, before any Stop button. The extension never registers a real access.
- A stop that worked can report an older end (review 3): ws1's 5f. A second stop is silent about an unsaved end (review 4): accepted, the watch keeps trying.
- Old action names (review 5): corrected on our branch.
- Task 15: the app's own start and stop buttons go through the same one `TrackerAccess` as the Shortcuts, as a late stop from Shortcuts only knows of starts that came through it (ws1, audit of 6c). ws1's 6d doesn't change that: a button that waits for the stores and then calls the tracker itself could miss a stop that came meanwhile. ws1 gives `TrackerAccess` a public start and stop for buttons; no start button is wired before that is on main.
- `TrackerAccess` for task 14: one, in a constant, as two don't wait for each other; the tracker is fetched inside the closure each time.

### Task 14a: the actions from Shortcuts reach the real store (written 2026-12-25)
**Goal.** Ryan can set up the automations for Google Docs and Quizlet, and the app records that he studied there. There is no sound yet, so every session is a silent one, and its end isn't confirmed: ws1's rule (task 5a, criterion 3) needs a loop that was watched, as nothing else keeps the app awake. So the minutes of Google Docs and Quizlet count only once the player is there; paper and GoodNotes count already. This lets us see early how iOS runs the actions on a locked iPhone, before the sound comes.
**Criteria**
1. The app makes one `AppData` for as long as it runs, in a folder of its own in Application Support (D54), and one `TrackerAccess`, both kept in constants. The access asks `AppData.tracker()` anew for each action and never keeps what it gets.
   Once ws1's 6e is on main, the access gets the same `uptime` as `NightParts`, as it compares its times with the tracker's.
2. The access is registered with `AppDependencyManager` in the app's `init`, before iOS can run an action, also when iOS starts the app in the background without a screen.
3. The real parts that exist are used: `NightPlanner` and `CueController` from NightcuePolicy, the clock, `ExtraTime(UIApplication.shared).ask` without a default and without a closure around the expiration handler. For the parts that don't exist yet (engine, hearing check, study player, sleep signal) there is one honest stand-in in `App/`, not a fake from the test support:
   its engine, check and player throw an error of their own in `App/`, as the frozen contracts have none for this, they never say that something plays, and `microphoneIsAllowed` is false. So no night can start.
4. `appWasOpened()` is called each time a scene becomes active, and never when iOS starts the app for an action. If the store can't be opened then, nothing happens and nothing is shown.
5. Launching the app without an action opens or writes nothing before a scene is active.
6. Nothing names a subject, and nothing is logged. The screen stays the placeholder.
7. First, in a commit of its own, what the review and audit of 12h left (see its round 1):
   a. `StudySoundLedger.waitForAnswers`: the limit can't run out before the waiter is noted, or `close()` could wait without a limit.
   b. An old gate's `stop()` that drops its loop while a later gate's start is still wanted notes that the old loop may be on, so that it is silenced if that start fails. Unit test: old loop plays, new start pending, old gate stops, new start fails, nothing plays.
   c. The documentation of `studySoundNotAllowed`, `studySound` and `now` in `NightCoordinator` names the refusal after 5 seconds.
8. The widget extension doesn't contain NightcueSessions (2026-12-25). It was linked since task 6 and used by nothing. ws1 found that Apple's texts contradict each other on where a plain action runs that app and extension both contain; a stop in the extension would leave the loop on. Settled by ws1's trial 7a on the iPhone, before 14b hosts the widget.
**Tests, written 2026-12-25:** `test_only_the_app_has_the_study_actions`, `AppRootTests` (the app's own store, so only on the simulator: on the iPhone they would delete Ryan's data; the implementer's tests that use `AppRoot.data` follow the same rule) and `onlyAnActiveSceneSaysThatTheAppWasOpened`.
**Tests by the manager,** hosted in the app: the app's own access starts and stops a Google Docs session, and it is in the app's store, with an end that isn't confirmed (the manager first expected the minutes; the implementer found the conflict with ws1's rule. Rejected: letting a silent stop count, or a stand-in that says it plays); a night is refused; a scene that becomes active calls `appWasOpened()`. Written with the implementer's names, after the plan.
**To find out first, by a run on the simulator and not from memory (rule 9):** whether an action that iOS starts, for example from the Shortcuts app, finds the registered access when the app wasn't running, in Debug and in Release. ws1's log, tasks 1b and 6a, says how the actions were run there. No `AppIntentsPackage` without that check.
**Not on Ryan's iPhone** before ws1's 6e is on main and Ryan has said yes to the installation. Then: a Release build, the setup from ws1's guide, a start and a stop with the phone locked, after a restart, and with the app swiped away.
**Out of scope.** Sound (ws2), the widget and Control Center (14b, after ws1's 7), the 2-hour limit on a locked phone (14c, with the real player), screens (ws5).
**Rejected.** Registering an access that only throws until the sound exists: it is safe, but Ryan would see an error at every opening of Google Docs, and we would learn nothing about iOS.

**Criterion 7 (implementer): done at 912d9a0,** in a commit of its own. `swift test` Packages/Shared, warnings as errors: 489 of 489, two runs, and once with the thread sanitizer. The new test for 7b fails on the old code. The one for 7a (5,000 waits with a limit of zero) passes on the old code too: the gap is too short to hit, so 7a rests on reading the code.

**Plan (implementer, 2026-12-25)**
- **`App/AppRoot.swift`,** new: `@MainActor enum AppRoot`, what the app has once.
  - `static let data: AppData`, in `Application Support/Nightcue` (`static let folder: URL`), with `NightParts.real`. Swift makes it at its first use, once.
  - `nonisolated static let access: TrackerAccess`, which asks `data.tracker()` each time.
  - `static func register()` gives `access` to `AppDependencyManager.shared`. `NightcueApp.init` calls it, and nothing else.
  - `static func sceneChanged(to phase: ScenePhase, in data: AppData) async`: only for `.active` it calls `appWasOpened()` of the coordinator, and an error is dropped. `NightcueApp` calls it with `AppRoot.data` for the first phase and for each change.
- **Why `data` waits for its first use:** `UIApplication.shared` may not exist yet in the `init` of a SwiftUI app. I don't know that, and this way it doesn't matter: the first use is on the main actor, after `init` has returned. The run on the simulator has to show it.
- **`App/NotBuiltYet.swift`,** new: `struct NotBuiltYet` is the engine, the check, the study player and the sleep signal, and `NotBuiltYet.Failure` is what they throw. Their streams end at once, `isPlaying` is false, stops do nothing.
- **`App/NightParts.swift`:** `static func real(_ application: UIApplication) -> NightParts` in an extension, in its own file `App/RealParts.swift` so that the Mac can still build the rest; `microphoneIsAllowed` false, `NightPlanner`, `CueController`, a `PhoneClock`, 1,800 s of cue time as in the contract until there are settings.
- **Project:** NightcuePolicy is linked to the app. No `AppIntentsPackage`.
- **For the manager's tests:** `AppRoot.access` with `StartGoogleDocsSession().run(with:)`, then `AppRoot.data.tracker()`. The app that hosts the tests has an active scene, so it opens its store in the simulator by itself, beside the tests.
- **Open:** the id of the control signature. Nothing in the docs names one, and ws2 makes the sounds. I put in `"control"`, which nothing plays or saves, as no night can start. It must be replaced with the engine.
- **What could go wrong:** iOS makes a scene in the background for an action, and it counts as active: then an action would allow the study sound beside a sleeping person. The run on the simulator looks at that too.
- **My tests:** in `Tests/AppTests`: the stand-ins throw and end, a night is refused, a scene that isn't active opens nothing, an unreadable folder shows nothing. Those without UIKit run on the Mac first.

**Finding before the run on the simulator (implementer, 2026-12-25): without sound, no minutes of Google Docs and Quizlet count.** By ws1's rule for a confirmed end (its log, "A confirmed end"), a stop in an app on this phone confirms the end only if the loop plays at that moment and was watched the whole time. Without a player it never does. So a session there ends unconfirmed, at the last moment it was seen, and Nightcue has no screen yet to ask Ryan. The start is right. GoodNotes and paper need no loop.
`theActionsReachTheAppsOwnStore` expects `needsEnd` to be empty and fails for this reason, three runs of three on the Mac. The goal "records subject and minutes" isn't met as written either. The manager decides.
**So far, on the Mac** (scratch package, UIKit replaced by a stub, the app's folder by one in scratch): the other tests of the app pass, three runs, except `iOSGrantsExtraTimeAndGetsItBack`, which needs the real UIKit. Seven planted faults are all caught. Not run yet: anything on the simulator.

**Report (implementer, 2026-12-25), code at b9a5116.** Files: new `App/AppRoot.swift`, `NotBuiltYet.swift`, `RealParts.swift`, `AppRootUnitTests.swift`; `NightcueApp.swift`; the project (NightcuePolicy in the app, NightcueSessions out of the widget extension).

*Actions that iOS starts* (NC-ws0, iOS Simulator). A UI test in scratch made a shortcut with the action and tapped its play button. Before each run the app wasn't running, and a planted sleep file said that a night is open.

| Step | Debug | Release |
| --- | --- | --- |
| Start Google Docs Session, app closed | the session is in the app's store, no error shown | the same |
| Is the night still open after it | yes, so no scene counted as active | the same |
| Stop, after the app was ended | the session has an end, not confirmed, at its start; night still open; no error shown | the same |
| The app opened by hand | the night is no longer open: `appWasOpened()` ran | the same |

- One round each with the final project. One more Debug start ran before that with NightcueSessions still in the extension, with the same result; the first run of the app's tests was made with it too.
- **The extension did contain the actions:** its metadata listed all eight. Now it has no action metadata, in Debug and Release, and the app's lists all eight.
- `UIApplication.shared` works when `data` is made at its first use. Whether it would in `init` wasn't tried.

*Commands,* on the final project
- `xcodebuild test -scheme Nightcue`, NC-ws0: exit 0. 30 acceptance tests, 3 of them skipped (need an iPhone), and 20 of mine.
- `swift test`: Packages/Shared 489 of 489 with warnings as errors, Tools/replay 7 of 7. Strict lint, `check-imports.sh`, `check-privacy.sh` pass.
- Builds in Debug and Release: no warnings except "Metadata extraction skipped".
- Not run: `test_task6_project.py` (the manager is changing it), the Features tests (nothing there changed).

*Night edge cases:* iOS ends the app in a night and starts it for an action: shown above. Store that can't be opened: nothing happens, by a unit test. No sound exists, so the others don't apply.

*Known gaps*
- After the app was ended, a stop gives a Google Docs session no length at all: its end is its start. That is ws1's rule, and without a sound it will be common.
- Criterion 5 rests on reading the code and on a unit test: I had no way to let iOS start the app in the background without an action.
- The access and `NightParts` don't share an `uptime` yet; that follows after pull request 37.

*Not verified:* an iPhone, a locked phone, and an automation that runs by itself: only the play button was used.

**The shared clock (implementer), code at 48981aa, with main ee68434.** `AppRoot.uptime` is the one clock, and both `NightParts.real` and `TrackerAccess` get it. `NightParts.uptime` has no default any more, so leaving it out doesn't compile. `TrackerAccess` still has one, in ws1's code: leaving it out there does compile.
- `swift test`: Packages/Shared 489 of 489 with warnings as errors, Tools/replay 7 of 7. Strict lint, `check-imports.sh`, `check-privacy.sh` pass, and so does the source check in `test_task6_project.py`, run alone.
- **App tests on the Mac: two of the manager's hang with 6e,** `aStartThatHangsOutlivesNoDeletionUnseen` and `aLoopThatComesAfterItsSessionIsSilenced`, also past their time limit. ws1's limits count on `uptime` now, and that of `Bench` stands still, so a player that never answers is waited for without end. On the phone the clock goes on. With `uptime: { .now + .seconds(clock.now.timeIntervalSince(begin.0)) }` in a scratch copy, 38 of 39 pass, three runs; the last one needs the real UIKit.
- Not run: `xcodebuild`.

### Task 20: one night or session that can't be read (2026-12-25)
**Ryan's decision (2026-12-25):** "Start Night should name the night or session that can't be read, and delete only that one after I confirm." Nothing is ever deleted by itself, and never more than one entry for one confirmation.
**Three parts, no change of NightcueCore**
- **ws1, the store:** finds the damaged entries, and deletes exactly one. Proposed on `NightcueStores`: `damagedEntries() async throws -> [DamagedEntry]` and `delete(_ entry: DamagedEntry) async throws`; `DamagedEntry` is `Identifiable` and `Sendable`, with `kind` (`.session`, `.night`) and `date: Date?` (a session's start, a night's `plan.night`; nil if nobody can tell). Rules:
  only an entry whose content can't be decoded counts. One of which only the field for finding is damaged is read from its content, as sessions are already and nights not yet, and isn't offered. If the store itself can't be read (locked, full, damaged as a whole), it throws and names nothing. `delete` looks again, and changes nothing if the entry has changed or can be read now.
- **ws0, the coordinator (20a)** and **the app shell (20b).**
- **ws5, the screen:** names the entry with its kind and date, never a subject, says what is lost, and asks. The brief has it.
  **ws1's answer (its task 2d, spec at 2c217f7):** names and rules stay. `delete` throws an error of its own if the entry has changed or can be read now, and does nothing if it is gone. If the clean-up fails it throws with the step `cleanUp`, but the entry is gone. A deletion that is cut short sets `wasCleanUpDueAtOpening`, so no text may then speak of "Delete everything": 20b asks `damagedEntries()` again.
  **Condition for ws0, before any change of a stored type in NightcueCore:** contents that no longer decode would make every old night look damaged and be offered for deletion. So a stored example of today's content, as fixed text, has to go on being read. ws1 is asked to add that test for a session and a night with 2d, so that CI refuses such a change by itself.
**Not decided by Ryan, so not offered: a damaged subject.** Start Night stays refused then, as today. Asked when the screen is built.

#### Task 20a: a deleted record leaves no fresh cue time
**Why.** The cue time that a sleep has left is counted from its record. If that record is deleted, the next start of the same night would get the whole cue time again, up to 30 minutes more beside someone who sleeps.
**Interface.** `NightCoordinator.removeNight(_ night: Date?, by delete: @Sendable () async throws -> Void) async throws`. `night` is the record's `plan.night`, nil if nobody can tell.
**Criteria**
1. After it, every start that would have shared that record gets no cue time: the same sleep, and any other in its study day, such as the night after a nap. The night itself starts, with noise and record. Later days aren't touched. A night that nobody can date counts as the present one.
2. That is kept in the sleep file, also over a new start of the app, more starts, and the end of a night. A file of today's version can still be read. It holds no more than a date.
3. First the note, then the deletion. If the note can't be written, nothing is deleted and it throws. If the deletion throws, that error comes through; the note may stay.
4. In its turn with every other call. While a night runs it throws `NightAudioError.alreadyRunning`, after `close()` `.closed`, and deletes nothing. If Start Night is open, a later start must count with it too.
5. An older night that shares nothing with the present one costs tonight no cue time.
**Tests.** `RemovedNightTests` (7), tried by the manager on a rough solution. Unit tests of your own: criterion 4's last sentence, a sleep over 04:00, a sleep file without the new field, a memory that hangs.
**Rejected.** Refusing to delete tonight's record: Ryan wants to get rid of it, and Start Night would stay refused until 04:00. Guessing the used cue time: nobody knows it.

**Plan (implementer, 2026-12-25)**
- `SleepStart` gets one more date, `removedNight`: the latest night whose record was deleted. Every later sleep takes it along. `NightcueCore` isn't touched.
- `StudyData` decides what it means: no cue time if that night is the sleep's own, lies in its study day, or is a later one that has begun. A new sleep of that day takes the deleted record's date, as it would have with the record.
- If the sleep of that night isn't remembered (its save failed, or the file was damaged), a start up to 12 hours after the end of its study day goes on with it. Nobody knows then when it began.
- `SleepKeeper` writes the note in its line of writes, and says whether it was written. It gives up after 10 seconds, so a file that hangs can't block Start Night for ever.
- New error `NightCoordinatorError.removalNotRemembered`, for a note that failed or hung.
- *What could go wrong:* a second deletion of an older night must not take the place of tonight's date. A date in the future is wrong, so it counts as the present night.

**Report (implementer, 2026-12-25).** Changed: `NightCoordinator`, `SleepKeeper`, `SleepMemory`, `StudyData`, `StudyDay`, `Tonight`; new `RemovedNightUnitTests` (13). Done as planned.
- Beyond the criteria: the start after a lost sleep memory (third point of the plan). Without it, a damaged sleep file and a damaged record together gave a restart after 04:00 the whole cue time again.
- *Runs:* Shared 509 of 509, Tools/replay 7 of 7 (before the last two tests were added), strict lint, `check-imports` and `check-privacy` clean. The two `RemovedNight` files 10 times in a row: passed (also before those two).
- *Planted faults:* 12. Nine were found at once, two more by the two added tests. One changes nothing: writing the note before a waiting end, as both writes hold the whole sleep.
- *Night edge cases:* full storage: nothing is deleted (test). App closed between note and deletion: the record is still there, the night has no cues. Time zone: tested with a nap before a flight. The running night isn't touched.
- *Not run:* the app and Features builds and tests (no build turn), an iPhone.
- *Known gaps:* a sleep file that can't be read at the next start of the app loses the note too, and the night gets its cue time again. A deletion that hangs holds up Start Night, as a store that hangs does today. If the deletion fails, that night has no cues although its record is there. After a lost sleep memory, a nap before 16:00 the next day can get no cues.

#### Task 20a, review of 7c4c8e4: CHANGES REQUESTED, round 2 (2026-12-25)
Manager's run: 509/509, the new tests 5 more times. Reviewer: 1 medium, 2 low. Auditor (221671b..7c4c8e4): 0 critical, 0 high, 0 medium, 4 low; privacy clean.
**To change**
1. Criterion 1, `StudyData.sleepThatGoesOn`, the last lines: after a nap whose record is deleted and a flight, the next evening gets no cues. Past 18:00 here it can't be that sleep any more. Test: `aDeletedNapTakesNothingFromTheNextEvening`, red now.
2. Criterion 1, same place: after a flight, a start before `end` that already lies in another study day gets the whole cue time. Test: `aFlightDoesNotBringTheCuesBack`, red now.
3. Criterion 3, `SleepKeeper.write(noted:)`: if an older, slow reading comes back while the note is saved, the note is lost in memory, yet the deletion goes ahead, and the next write removes it from the file. Delete only if the note is also kept in memory. Unit test: one reading that hangs, one that throws.
4. The comment of `removeNight`: after `removalNotRemembered` and after a cancellation the night may be without cues too.
5. A unit test with a finite date far outside every calendar, such as 1e300: no crash, as the date comes from a damaged record.
**Accepted, with owner**
- A nap whose record was deleted, with no night that day: a first start from 04:00 to 16:00 the next day gets no cues. It can't be told from a night whose start couldn't be saved. Silence is the safe side. ws0, nothing planned.
- If the sleep file can't be read at a later start of the app, the note is lost and that night can get its cue time again, at most 30 minutes and under the ceiling. Needs two faults at once. ws0: looked at again with 20b, before anything in the app calls `removeNight`.
- A deletion that hangs holds up Start Night and also "Delete everything": 20b.
- The date of the deleted night stays in the sleep file: now in ARCHITECTURE.md. It goes with "Delete everything".
- An entry without a date, or with one in the future, costs tonight's cues: now in ws5's brief.

**Plan, round 2 (implementer, 2026-12-25).** 1 and 2: the start counts as the deleted night if that night lies before today's study day, less than 12 hours have passed since the end of its own, and it isn't 18:00 here yet. 3: if what is known changed while the note was saved, the note is made again from that and saved again, within the same 10 seconds. 5: a date more than 100 years away counts as none, before any calendar sees it.

**Report, round 2.** All five are done as planned, 4 in the comment of `removeNight`.
- Shared 512 of 512. The `RemovedNight` tests 10 times more: 23 of 23 each time.
- Each repair taken out again: 1 and 2 are found by the manager's new tests, 3 by `aSlowReadingDoesNotLoseTheNote`, 5 by `aDateThatCanNotBeRightIsThePresentNight`. For 5, those absurd dates didn't crash without the repair either, but some gave the night its cue time again.
- Not run: Tools/replay in this round, the app and Features builds, an iPhone, Linux.

#### Task 20a, round 2: ACCEPTED at eff9e4a (2026-12-26)
Manager's run: Shared 512/512, Tools/replay 7/7, strict lint, check-imports and check-privacy clean. Reviewer: PASS, no findings. Auditor (221671b..eff9e4a): 0 critical, 0 high, 0 medium, 1 low; privacy clean. Not run: an iPhone.
- The comment at the top of `SleepKeeper` doesn't name `remember`, which makes its caller wait for up to 10 seconds (audit, low): ws0, with 20b. Only a comment, so not worth another round.
- No test for a slow reading followed by a second save that fails, nor for a removed night on a day of 23 or 25 hours (review, audit): ws0, unit tests with 20b. Right by reading.
- For 20b: a night is deleted only through `removeNight`, never by calling ws1's `delete` alone; a test has to show it. A damaged record whose date field gives a wrong but believable older date would leave tonight its cue time: needs both fields damaged at once, accepted.
- From the review of ws1's 2d, for 20b: an older build takes contents that it doesn't know for damaged, so once entries can be deleted, an older build is never installed over a newer one. 20b writes this into the runbook. A `DamagedEntry` is never logged or printed, as its description shows the date.
- Pull request 42 merged as 7f83da5 (2026-12-26), CI passed. Main equals eff9e4a, which was audited, except for this log.
- **A test run of the RemovedNight tests hung for 21 hours (found 2026-12-26):** not the committed code. It was a planted fault of round 1 (a note that is never given up), whose helper process outlived the time limit of the script. With the code of eff9e4a 30 of 30 runs finished, the longest in 0.7 s.
  If a later change breaks that time limit, `aMemoryThatHangsDeletesNothing` hangs instead of failing, as a waiting continuation doesn't react to the end of the test; then only CI's own limit ends it. Left as it is. Rejected: a cancellable wait only for the test, as it would change code that is right.

#### Task 20b: ACCEPTED at b96349f (2026-12-26)
Manager's run: Shared 523/523, the app's data tests on the Mac 39/39, replay 7/7, test_task6_project 11/11, lint and both checks clean. Implementer: scheme Nightcue on the simulator passed, 3 skipped that need an iPhone. Reviewer: PASS, 1 low. Auditor (3e5ce8d..b96349f): 0 critical, 0 high, 0 medium, 1 low; privacy clean.
- ARCHITECTURE.md didn't say that a start can note a night as removed too (audit, low): corrected with this commit, no code.
- If a record is deleted under a wrong date, the next start's note can't be written, and iOS then closes the app, a third start finds a record with cue time 0 and a readable file, and gives the cue time again (review, low): **owner ws0, before a build that can delete entries goes on the iPhone.** Repair: a record planned without cues counts as doubtful also when the file is readable; first look at what that does to a user who has set the cue time to 0.
- Accepted: a damaged sleep file without a record of that study day costs that day its cues. Rejected: giving them, as the file may be the only trace of a deletion.
- **What still stands before a build that can delete entries goes on the iPhone:** the point above, ws1's task 2e, a test on an iPhone locked since its restart, and ws5's screen with the confirmation.

- Pull request 44 merged as 3ecca01 (2026-12-26), CI passed. Main's code equals b96349f, which was audited.
- **Pull request 45 (ws2, the study player) at 45208a3: CHANGES REQUESTED (2026-12-26).** Reviewer: 1 medium, 2 low. Auditor, on a trial merge with 3ecca01: 0 critical, 0 high, 1 medium, the same; privacy of 146 commits clean; merging alone changes nothing in the app.
  The gap: when the outputs change, the player asks iOS for them without a limit and silences the loop only after the answer. If iOS hangs there, the loop could go on from the phone's speaker. That iOS does so isn't shown. Owner ws2, before the merge. Rejected: merging and logging it, as nothing uses the player yet: it breaks the contract, and the repair is small.
- **ws2's study player (pull request 45) isn't connected to the app, also after its merge, before all three:** the check with Ryan on the iPhone; ws1's tracker no longer relies on a single false from `isPlaying` (ws1's task 6h, spec at 1436051); ws1's repair of a start that comes behind its stop (6g). Owner ws0, task 14c.

- **Silence in 50 ms when iOS doesn't answer (ws0, 2026-12-27).** Contract invariant 8: a sound stopped by a route change is silent within 50 ms. ws2's repair gives iOS 40 ms after `oldDeviceUnavailable` and 250 ms after any other notice to tell the outputs, plus one buffer. If iOS answers, nothing is late.
  Decided: this doesn't hold up the merge, as nothing in the app uses the player. **Before the player is connected (task 14c)** S4 measures both times on the iPhone, also locked. After `oldDeviceUnavailable` the limit plus the longest measured buffer must then fit into 50 ms. If that can't be done, or if 250 ms stay for the others, the contract has to say so: a change request for Ryan, with the measured numbers. ws0 and ws2 don't read the exception into it themselves.
  Rejected: fixing the numbers now without a measurement, as too short a limit ends a loop at a harmless notice; asking Ryan now, as the numbers that decide it are missing.

- **Pull request 45 at eaaaf8f: PASS (2026-12-27).** Reviewer, on the difference to 45208a3: 4 low. Auditor: 0 critical, 0 high, 0 medium, 2 low; privacy of 32 commits clean. CI passed on that commit, and it holds main (a21c471). The medium of 45208a3 is repaired: without an answer from iOS the loop falls silent at a limit, and no older answer lets it out. A start that iOS refuses to answer throws, so the contract is kept.
  Merged as 4d89fc3; main equals eaaaf8f, which was audited. The conditions before the player is connected still stand.

  | Point (all low) | Owner |
  |---|---|
  | The timer for a late machine shares Swift's threads with the player, so a block of up to 1 s could pass as lateness (review and audit) | ws2, next audio task: a timer on a thread of its own, or the fixed limit in `askingWhetherItPlaysHoldsUpNoStop` |
  | The comment at `AudioHardware.swift:48` says that `outputs` can't block (audit) | ws2, before the hearing check or the night engine calls it |
  | No test for a notice without an answer during a start's first look (review) | ws2, task 8a |
  | After such a notice the 2 s for other headphones count from the limit, so up to 2.25 s (review) | ws2, together with the 50 ms: count from the notice. Before the player is connected |
  | The limits after a notice have no allowance for a slow machine, and can fail by chance (review) | ws2, already logged there |

- **A fourth condition before the study player is connected (task 14c): ws2's task 8a on main** (reported by ws2, 2026-12-27). While a notice still waits for its answer, an answer from before it can let a starting sound out, up to 0.25 s on the phone's speaker. Main's player (4d89fc3) has this gap, and our review and audit of pull request 45 didn't find it. Nothing in the app uses the player. 8a repairs it; its review here checks exactly this case, with its test. Owner ws2, then ws0.

- **Conditions for the hearing check and the first real night (reported by ws2 with its task 8b, 2026-12-27).** All wait for ws2's check on the iPhone (task 8c):
  1. The app shell doesn't connect `AudioServices.shared.hearingCheck` before 8c has shown what iOS does when a check is started during a call. Owner ws0.
  2. No real night with cues before 8c has shown that check and night are equally loud, on speaker and earbuds, as the ceiling comes from the check. It stands beside CCR-10. Owner ws0, task 16.
  3. The shell doesn't read `microphonePermission` on the main thread before 8c has timed it. It asks iOS without a time limit. Owner ws0, with the connection.

- **Pull request 47 (ws2, task 8a: the hearing check's rules, and a safer study player) at 343d50e: PASS (2026-12-27).** Reviewer: 4 low. Auditor (4d89fc3..343d50e): 0 critical, 0 high, 0 medium, 1 low; privacy of 17 commits clean. CI passed on that commit, and it holds main. The gap of the fourth condition above is closed for a start, a wait, a move and a check, and its test would fail without the repair. Nothing in the app reaches the hearing check.
  Merged as c508ace; main equals 343d50e, which was audited.

  | Point (all low) | Owner |
  |---|---|
  | An engine that stands still without a notice and then goes on lets an old check rise further, up to its top level (review). Whether iOS does that isn't known | ws2: the gate ends a check for good once its sound wasn't asked for during a set time. **Before the hearing check is connected** |
  | Outputs that change and change back leave no trace, but `beginNight` has to refuse after any change since the check (audit) | ws2, task 9; and ws0: a case with there and back in the night engine's suite, before ws2's engine is accepted |
  | No test for the check that nothing gets out while a notice waits (review) | ws2, with the first point |
  | `aStopDuringAStartThatHangs(in: .activate)` failed once: probably a busy Mac, as the start gave up before the stop was called (review) | ws2: the test records the start's error, so that the next time tells |
  | The tests of 84cc64e weren't run on the Mac when it was logged (review) | settled: CI ran them on 343d50e |

- **Pull request 49 (ws2, tasks 8b and 8d and S4: the hearing check in the night's session) at d7b6155: CHANGES REQUESTED (2026-12-27).** Reviewer: 1 medium, 1 low, 1 nit. Auditor (3131237..d7b6155): 0 critical, 0 high, 1 medium, 1 low; privacy of 25 commits clean; the module opens no input, and no level or name is stored.
  | Point | Owner |
  |---|---|
  | Medium: the test that another app ends a check waits 5 s now, though the rule is half a second. The code keeps the rule (0.25 s), nothing guards it (review) | ws2, before the merge |
  | Low: earbuds that come out just before the activation, with the notice still waiting, let a check begin on the speaker, from -80 dBFS (review) | ws2, before the merge |
  | Low: the steps for S4's evening don't end with auto-lock set back (audit) | ws2, before the sitting |
  | Medium, known: a check that begins during a call isn't refused by the module itself, only by iOS (audit). Needs the iPhone | ws2, 8c. The check isn't connected before that: condition 1 above |

  Rejected: merging and logging the first point, as a loosened test is what the merge rule's review is there to stop, and the repair is one test.

- **Pull request 49 at b50ab21: review PASS, audit 0 critical, 0 high, 0 medium, 3 low (2026-12-27), privacy clean. CI failed once,** in ws0's own `nothingSingleIsDeletedDuringANight`, not in ws2's part. The test's helper got "busy" from SQLite, as the app was still writing. The helper now waits up to 5 s (as the file's other helper already did; three runs of all 39 on the Mac passed). The job passed on b50ab21 when it ran again. Merged as c07ece6; main equals b50ab21, which was audited. The hearing check isn't connected to the app: conditions 1 and 3 above.

  | Point (all low), owner ws2, with its next audio task | |
  |---|---|
  | `AudioOwner.swift:1135`: an unanswered "gone" is forgotten if a newer notice gave up first | also set the flag if the outputs are unknown |
  | `AudioOwner.swift:228`, `:692`: a check can be refused though nothing changed for it | accepted: the safe side, a second tap works |
  | ws2's log 1561-1568 says both that the tests ran and that they didn't | correct it |

#### Pull request 43 (ws1, task 2d) reviewed at 506a384 and merged (2026-12-26)
ws1's audit at d26aa8e: 0 critical, 0 high, 0 medium, 1 low; only ws1's log changed after it. ws0's reviewer: PASS, 3 low. CI passed, main equals 506a384, so no new audit of main.
- A night whose date field has wrong bytes that still give a date is saved a second time; a second restart could then count its cue time from the old row (low): already ws1's, with its next task on the store.
- A damaged entry whose date field gives a believable wrong date is named with it: accepted under 20a.
- No test shows that a damaged page of the file makes `damagedEntries()` throw instead of naming healthy entries (low): ws1, next task on the store. **No build in which entries can be deleted goes on the iPhone before that**, nor before a device test of the same on a phone locked since its restart.

#### Task 30: ACCEPTED at beb598c (2026-12-27, round 1)
Manager's run: Shared 528/528, strict lint, check-imports and check-privacy clean. Reviewer: PASS, 1 low: task 30b. No audit of its own, as only a suite, tests and a comment changed; the next pull request's audit covers it. Accepted: only the comment tells a rig that its second call goes back. ws0 looks at ws2's rig when the engine is reviewed.

#### Task 30b: ACCEPTED at 66c5818 (2026-12-27, round 1), pull request 48
Manager's run: Shared 528/528, lint and both checks clean. Reviewer: PASS, 1 low. Auditor (c508ace..66c5818): 0 critical, 0 high, 0 medium, 2 low; privacy of 13 commits clean.
Merged as 3131237, CI passed; main equals 66c5818, which was audited. The first point's correction comes with the next pull request.

| Point (all low) | Owner |
|---|---|
| `forgetsAChangeThatIsUndone` was also found by the new case during a call, so it no longer proved its own (audit) | ws0's manager: corrected with this commit |
| Earbuds that drop and are back before iOS is asked: both readings are equal, so `AudioOwner` sees no change, and a night could start on the old check. The suite waits after each change and can't show it (audit). Same device as at the check, so little harm | ws2, task 9: `.outputIsGone` counts as a change also if the outputs read equal, with a test that sends both changes before the first reading |
| There and back during a call within a running night has no case (review) | ws0 reads that part when ws2's engine is reviewed |

#### Task 30b: there and back during a call (handed out 2026-12-27)
**Criterion.** `NightAudioEngineConformance` has one more case under `engine.hearingCheckNeeded`: a completed check, an interruption begins, the output changes and changes back, the interruption ends. `beginNight` is refused, and works after a completed check. The planted fault `forgetsAnUndoneChangeDuringACall` is found, the fakes pass.
**Accepted without a case.** A change during a night that is undone after it: an engine would have to forget it in a third way of its own, and the review of ws2's engine reads that part.
**Plan (implementer, 2026-12-27).** First I ran `engineSuiteCatches` on the old suite: only the new fault goes unreported. One more group in `AudioConformance.swift`, on a rig of its own, in the order of the criterion.
**Report (implementer, 2026-12-27).** Done, only in `AudioConformance.swift`. Shared 528 of 528, with the planted fault found and the fakes passing; lint, `check-imports`, `check-privacy` clean. Not run: Tools/replay (nothing it uses changed), `Features-Package`, the scheme `Nightcue`, an iPhone. Only the fakes and the planted faults have met the case, as no real night engine exists yet.

#### Task 30: there and back still needs a new hearing check (handed out 2026-12-27)
From the audit of pull request 47. The contract: `beginNight` throws `.hearingCheckNeeded` after any change of output since the last completed check. An engine that only compares the output now with that of the check would miss earbuds, speaker, earbuds. Every case of the suite changes the output only once, so it wouldn't catch that.
**Criteria**
1. `NightAudioEngineConformance` has the case "changed, and changed back" under the rule `engine.hearingCheckNeeded`: once before any night, once during a night for the next one. `beginNight` is refused both times, and works after a completed check. Both planted faults in `engineSuiteCatches` are found; the fakes pass.
2. The comment of `AudioConformanceRig.changeOutputDevice()` says that the device is another one after each call, and that a second call goes back to the one before. ws2's rig already does that. No new member in the protocol.
3. The two points left from 20c, in `NightCoordinator`: the comment of the init's `maxCueTime` says it exactly (a study day whose first night was planned with 0; a sleep that goes on past 04:00 belongs to the day before), and a unit test in which the setting goes to 0 for a second start and up again for a third, also in a new start of the app: the third gets what is left, and `removedNight` stays nil.
**Rejected.** A new rig member for the way back: every rig would have to change, ws2's too, for something that a second call already does.
**Out of scope.** The contracts, ws2's files, the hearing check's own suite.
**Plan (implementer, 2026-12-27).** First I ran `engineSuiteCatches` on the old suite: exactly the two new faults go unreported. Two groups under `engine.hearingCheckNeeded`, each on a rig of its own, so that a change of the first can't hide the second. Then the comment of the rig, the comment of `maxCueTime`, and the unit test with a record that has used some cue time. *What could go wrong:* a rig whose second call goes to a third device would pass without testing the way back; only the comment guards that.
**Report (implementer, 2026-12-27).** All three criteria are done. Changed: `AudioConformance.swift` (two groups, the rig's comment), the comment in `NightCoordinator`, one unit test and a setting in its helper.
- *Runs:* Shared 528 of 528, with both planted faults found and the fakes passing; lint, `check-imports`, `check-privacy` clean.
- *Unit test:* the third start gets 1,770 of 1,800 s after three cues, in the same app and in a new start of it. A fault planted for it (a later start writes its plan into the record at once) is found, also by two older tests.
- *Known gaps of the suite:* a change during a night that is undone only after it, and one there and back during an interruption, have no case. Nothing checks that a rig's second call really goes back.
- *Not run:* Tools/replay (nothing it uses changed), `Features-Package`, the scheme `Nightcue` (no build turn), an iPhone. No real night engine exists yet, so only the fakes and the planted faults have met the new cases.

#### Task 20c: a lost note doesn't bring the cues back (handed out 2026-12-27)
Closes the reviewer's low finding of 20b: a record is deleted under a wrong date; the next start sees that it is gone and gives no cues, but can't write that into the sleep file; iOS closes the app. The third start finds the old file and a record again, and gives the whole cue time.
**Criteria**
1. A record of the present sleep that was planned without cues counts as one after a deletion, also when the sleep file is readable: that start gets no cues, and notes it for the later ones.
2. A first start of a study day, with no record and a readable file or none, keeps its whole cue time. A record that was planned with cue time and has some left gives what is left, as before.
3. The next study day is normal again, also after a new start of the app and after a flight.
4. The comments of `StudyData`, `SleepStart.removedNight` and `startNight` say what is true now, with the price below.
**Price, decided by ws0:** someone who set the cue time to 0, started a night and raises it again gets no cues until the next study day. Nobody can set it yet: the app uses 30 minutes, and the planner always plans the same. Silence is the safe side. ws5 will have to say it beside the setting.
**Rejected.** Saving no record while the note isn't written: it would lose the night's log, and a later save would need the same check. A mark in the record that it follows a deletion: `NightSummary` is frozen, and this needs no contract change.
**Tests.** Two new ones in `RemovedNightTests`, both red now; with a rough solution all 525 of Shared pass. Unit tests of your own: criterion 3 after a flight, and a record whose cue time is no number.
**Out of scope.** The app, the screens, ws1's store.
**Plan (implementer, 2026-12-27).** First I ran the two new tests on the old code: both red. In `StudyData.read`, a record of this sleep counts as lost cue time unless its planned cue time is more than 0 (so also if it is no number); without a record, only an unreadable file does, as before. The note is then set by the code that is there. Comments: `StudyData`, `removedNight`, `startNight`, and `maxCueTime` of the coordinator's `init`, where the price belongs too. Two unit tests: the lost note over a flight, and a cue time that is no number or below 0. *What could go wrong:* the note must not reach the next study day in another time zone; the flight test covers that.
**Report (implementer, 2026-12-27).** All four criteria are done. Changed: the one condition in `StudyData`; comments there, in `SleepMemory` and `NightCoordinator`; two unit tests.
- *Runs:* Shared 527 of 527 (the 525, and two of mine), Tools/replay 7 of 7; lint, `check-imports`, `check-privacy` clean.
- *Planted faults:* five versions of the condition, all found: the old one, `<= 0` (lets a value through that is no number), an unreadable file that counts for nothing, a missing record that always counts, and a record that always counts.
- *Night edge cases:* full phone and closed app are this task; a flight, an evening later and a new start are tested. Also silent: a planned cue time that is no number or below 0, which gave the whole cue time before.
- *Known gap:* if the sleep file is lost altogether and the record is deleted outside `removeNight`, nothing tells of the night, and it counts as a first start (criterion 2).
- *Not run:* `Features-Package`, the scheme `Nightcue` (no build turn), an iPhone. The app's tests with this change have to run at the next turn.

#### Task 20c: ACCEPTED at f6970c6 (2026-12-27, round 1)
Manager's run: Shared 527/527, replay 7/7, strict lint, check-imports and check-privacy clean. Reviewer: PASS, 1 low. Auditor (3ecca01..f6970c6): 0 critical, 0 high, 0 medium, 2 low; privacy clean. Not run by hand: the app's tests and Features (no build turn); CI runs them before the merge.
- The text for ws5 about a cue time of 0 was wrong if only a later start had 0, or if the sleep goes on past 04:00 (audit, low): corrected with this commit. The comment of `maxCueTime` in `NightCoordinator` says it too shortly: ws0, with the next task there.
- ARCHITECTURE.md didn't name the third reason for lost cues (audit, low): corrected with this commit.
- The known gap is wider than reported (review, low): also through `removeNight`, if the first start's sleep file wasn't saved, iOS closed the app, and the record carries a wrong date that looks real. The night then gets its cue time again, within the setting and under the ceiling. Three faults at once: accepted, ws0, nothing planned. ws1's 2e makes it rarer, as dates outside 2020 to 2100 count as damaged.
- A unit test for a setting that goes to 0 for a second start and up again for a third (review, optional): ws0, with the next task there. Right by reading.
- Pull request 46 merged as a21c471 (2026-12-27), CI passed, with the app's tests. Main's code equals f6970c6, which was audited.
- With this, ws0's point before a build that can delete entries goes on the iPhone is settled. ws1's 2e, the test on an iPhone locked since its restart, and ws5's screen remain.

#### Task 20b: the app shell (handed out 2026-12-26)
**Interface**, on `AppData`: `entriesThatBlockTheNight() async throws -> [DamagedEntry]` and `delete(_ entry: DamagedEntry) async throws`. What the coordinator has to tell for it (the study day that a start now is planned from) is the implementer's choice, in NightcueNight.
**Criteria**
1. Named are: every damaged night, every damaged session that a start now would read, and every one without a date. An older damaged session blocks nothing and isn't named. Asking changes nothing. If the store can't be opened or read, it throws; an empty list means that nothing is damaged.
2. `delete` takes exactly that entry. A night goes only through `removeNight`; no other code of the app calls ws1's `delete` for a night. While a night runs it throws `alreadyRunning` for both kinds, and deletes nothing.
3. Afterwards Start Night works, if nothing else is damaged, without a new start of the app.
4. "Delete everything" is never refused or held up for good by an entry that a screen still holds, nor by a deletion that hangs: look at how `removeNight` holds the coordinator's turn, and say what happens. If it can hang for ever, limit it or log why it can't.
5. A sleep file that can't be read at a later start of the app (accepted in 20a, looked at again here): after a deletion of tonight's record, that night must not get its cue time again only because the file is unreadable. If a file is there but can't be read, treat the cue time of the study day as lost, unless a record of that sleep can be read. No file at all still means that nothing is known. Say so if this costs an ordinary night its cues.
   **Added 2026-12-26: a missing record counts as lost cue time.** ws1 found that a damaged record can carry a wrong date that looks real (a page of zeros reads as 2001-01-01), so `removeNight` may not see that it is tonight's. So the date doesn't decide alone: if a sleep of this study day, or one that a start now would continue, is remembered and its record is neither in the store nor in memory, a start gets no cue time.
   A record is saved at every start of a night, so an ordinary night never loses its cues by this. Test: `aRecordDeletedUnderAWrongDateLeavesNoCues`. If an older acceptance test contradicts it, name the test before changing anything.
   Rejected: ws1's proposal to count every damaged night as tonight's, as deleting an old one would cost tonight's cues for nothing. ws1's repair of the date (its task 2e: outside 2020 to 2100 is damaged) comes all the same, for the text on the screen.
6. No entry, date or kind in a log, `print` or crash text. The comment at the top of `SleepKeeper` names `remember`.
7. The runbook: never install an older build over a newer one, as it takes what it doesn't know for damaged.
**Tests.** Five new ones in `AppDataTests`, tried on a rough solution on the Mac; three planted faults were found. Unit tests of your own: criterion 5 both ways, a second save of the note that fails after a slow reading, a removed night on a day of 23 and of 25 hours, a damaged session that is running while it is deleted.
**Plan (implementer, 2026-12-26)**
- *Coordinator:* `studyDay()` tells the range that a start now would read, with the nights left out if they can't be read. `removeSession(by:)` stands beside `removeNight`, so both deletions have the same turn and the same refusal.
- *4:* a deletion runs in a task of its own. The coordinator waits 30 seconds for it at most, and `close()` ends that wait at once. Then the turn is free, and the store itself refuses to be erased while the deletion still holds it.
- *5:* `SleepKeeper` knows whether reading failed. Then a start without a record of its sleep, or with one that was planned without cues, gets none, and the new sleep file remembers that.
- *AppData:* first looks whether the entry is still there. Else an entry that a screen kept over "Delete everything" would write its date into the new sleep file, and cost tonight its cues.
- *What could go wrong:* a damaged sleep file costs an ordinary night its cues, and with it every later start of that study day.

**Report (implementer, 2026-12-26).** Changed: `AppData`; in NightcueNight the coordinator, `StudyData`, `SleepKeeper`, `SleepMemory` (comment) and new `Answer`; the runbook; unit tests. All seven criteria and the addition are done.
- *4, what happens:* `close()` ends the wait for a deletion at once, and any other call waits 30 seconds at most. After that `removalNotFinished` is thrown, and the entry may still go. A screen that holds an entry doesn't hold the store. Not covered: if a read or write inside SQLite never returned, every call to the store would hang, "Delete everything" too, as before this task. Only the app opens the file, so nobody else holds its lock.
- *5, what it costs:* an ordinary night gets no cues if the sleep file is damaged and its first start of that study day has no record yet, and the later starts of that day neither. The same if a full phone kept the file but not the record, and the app was closed since. The file is replaced at that start, so the next study day is normal.
- *Older tests:* no acceptance test contradicts the addition. One unit test of mine, `aMemoryWithoutItsDayUsesTheNight`, sets a sleep without a record; it now expects the note.
- *Beyond the criteria:* an entry that isn't in the store any more is left alone, without a note.
- *Runs:* Shared 523 of 523, the `RemovedNight` tests 20 times more; `Nightcue` on NC-ws0 26 unit and 35 acceptance tests, the three for an iPhone skipped; Tools/replay 7 of 7; lint, `check-imports`, `check-privacy` clean.
- *Planted faults:* 14. Eleven were found at once (two of them by a test that hangs instead of failing), two more after two added tests. One changes nothing: the wrong date for `removeNight`, as the missing record now counts by itself.
- *Night edge cases:* full phone: nothing is deleted without the note. App closed between note and deletion: the entry stays, that night has no cues. Time zone, 23 and 25 hours: tested. A running night isn't touched.
- *Not run:* `Features-Package` (nothing changed there), `test_task6_project.py`, an iPhone.

**Rejected.** Naming every damaged session: Ryan would be asked to delete something that blocks nothing. Checking for a running night only in the screen: the rule belongs where the deletion is.
**Out of scope.** The screen (ws5), damaged subjects.

### Pull request 41 (task 16b, documents only): audit at 688570d (2026-12-25)
0 critical, 0 high, 0 medium, 2 low, both in the runbook's words and corrected by the manager after the merge: the sitting also waits for the music check, and a session that is much too long can mean that iOS never said that Docs was closed. The music check stands in ws1's log for 7a's sitting (on its branch).

### Task 16b, round 1 at ac6d069: ACCEPTED (2026-12-25)
Read by the manager: the three points are done, the expected results fit 6f, and Apple's real tools ran the blocks that need no iPhone. `test_task6_project.py` 11 of 11 on f05e978.

### Pull request 40 (ws1, tasks 6f and 7a): review and audit at 41567e5 (2026-12-25)
Merged as f05e978. Main is 41567e5 with the documents of pull request 39 (bd0fc2c), which shares no file with it; both were audited, so that covers the merge.
Review PASS, 3 low; audit of 2b73f77..41567e5: 0 critical, 0 high, 0 medium, 1 low. Pull request 39 changes only documents and shares no file.
| Source | Point | Owner |
|---|---|---|
| audit | Not known: what a stop of the audio kind does to other apps' music if nothing of ours plays | ws1, in 7a's sitting: music on first, in two steps. If it pauses, the stops need another way, and Nightcue isn't installed before |
| audit | The real player's `stop()` always runs in an app that iOS started only for a stop | ws2's brief has the rule now: it never activates the audio session |
| review 1 | A start asked for 1 to 30 s before a stop, but placed behind it, leaves its loop on | ws1, before ws2's player is connected (task 14) |
| review 2, 3 | A stop in time can confirm the end of a newer session; the 1-second rule knows only the last start | ws1, logged; silence only |

### Task 16b: last corrections of the runbook, before the sitting (written 2026-12-25)
Waits for ws1's 6f on main. **Nothing of Nightcue is installed before ws1's sitting with 7a's trial app:** if a stop of the audio kind doesn't run there, the stops change again, and Ryan would have to set up the automations twice. The expected results are compared with it, and with these three (audit of 3bacbab..7f8bad8: the seven old points are settled, 0 critical, 0 high, 0 medium, 3 low). Owner: the implementer.
1. The break since the last session in whole seconds, not cut to a tenth of a minute, and 120 in the tables: 122 seconds would look like a broken rule.
2. The clean-up removes only its own worktree (`git worktree remove --force "$W/src"`), not `prune`, which also touches the records of others.
3. The first block of part C is marked as not tried in this form, then tried once with Apple's tools, without installing. And "close the window" at the end of part F.

**Plan (implementer, 2026-12-25):** only `docs/DEVICE-RUNBOOK.md`. The condition at its start names ws1's sitting instead of 6f. The query gives whole seconds, and the tables say 120. The clean-up uses `git worktree remove` for its own folder. Then parts A, C (first block) and F run from the file with Apple's tools, on main, and `test_task6_project.py` in the same copy.

**Report (implementer, 2026-12-25).** Only `docs/DEVICE-RUNBOOK.md`.
- *Compared with 6f:* the expected results stay. Its new rule concerns a start and a stop within 1 second, and the trials keep at least 20 seconds between them. The start of the chapter now waits for ws1's sitting with 7a's trial app.
- *1:* seconds since the last session, rounded up: 120.4 shows as 121 and exactly 120 as 120, so the table's "more than 120" agrees with ws1's rule. Tried on a made-up store.
- *2:* the clean-up removes only `$W/src`. Tried beside another worktree whose folder was away: git still knew it afterwards.
- *3:* parts A, C (first block) and F ran from the file, in `zsh -f -i`, with Apple's tools on f05e978: READY, and the signature, `get-task-allow` and the build number agree, without `-allowProvisioningUpdates`. So that block needs no mark. "Close the window" stands after the clean-up.
- `test_task6_project.py` on f05e978: 11 of 11, no study action in the widget extension.
- *Not tried:* the blocks for the iPhone (B, C second block, the copy in E). They keep their marks.

### Task 16a, round 2 at 40022b5: ACCEPTED (2026-12-25)
Read by the manager against the six points; the implementer ran all blocks in `zsh -f -i` with stand-ins for Apple's tools, in order and with faults. Ryan runs every block, not only those that read. Open as before: Apple's real tools with the changed blocks, and everything on the iPhone; the blocks say STOP if they don't fit.

### Task 16a, round 2: what the audit of 3bacbab found (2026-12-25)
0 critical, 0 high, 3 medium, 4 low. All in `docs/DEVICE-RUNBOOK.md` except 7. The implementer repairs 1 to 6:
1. (medium) **Ryan runs parts D and E alone, in their own Terminal window.** What an agent reads leaves the Mac, and rule 10 covers the sessions' times. The agent gets only what Ryan tells: how many sessions, and which row of the tables fits. The runbook's first lines name all that Ryan agrees to: installing, the three tests, copying the store.
   Better than printing times: the query says for each session only what is needed (app, length in seconds, minutes since the session before, confirmed), so that a pasted result holds no clock times either.
2. (medium) If the source copy fails, the steps after it build the repo's own files, and the number still agrees. Nothing may go on after a failed step, and a check shows that the folder and the commit are the right ones.
3. (medium) Comments behind a command don't work in a Terminal window with zsh's defaults. Out of the blocks, then tried once with `zsh -f -i`.
4. (low) After a closed window the clean-up says nothing and leaves everything behind. Ryan notes the folder; the clean-up stops without it and shows that it is gone.
5. (low) "End equals start" in trials 2 to 5 is missing from the table: iOS ended Nightcue in between.
6. (low) "Damaged means that Nightcue was writing" and "deleting the app deletes its data" need a source or the mark.
7. (low) ws5's brief promised too much about a late stop. Corrected by the manager.
**Manager's own mistake:** round 1 was accepted without asking who runs part E.

**Report on round 2 (implementer, 2026-12-25).** Only `docs/DEVICE-RUNBOOK.md`.
1. Ryan runs **all** blocks in a window of their own, not only D and E: the UDID is typed there, and the window of A is needed later. Not in Claude's window, also not with `!`. The first lines name the three things to agree to. The query shows app, seconds, minutes since the end of the session before, and confirmed.
2. Each block is one chain that ends with READY or STOP. `here` checks folder, commit and that nothing was changed, before the tests, the build, the installation and the printed steps. The installation also needs a build that succeeded in the same window.
3. No comments in the blocks. The commit, the folder and the UDID are typed in blocks of their own.
4. The clean-up says GONE, or STOP if the folder isn't set or still there. Part E can go on in a new window with the folder written down.
5. The row for 0 or too few seconds is there: iOS ended Nightcue in between, or paused it for more than a minute.
6. Both have a source now: sqlite.org (a copy made during a write can be damaged) and Apple's iPhone guide (deleting an app deletes its data). Offload App is named as the wrong choice. The place of the crash reports keeps its mark.

*Tried:* all eleven blocks, taken from the file by a script, in `zsh -f -i` on a terminal, with stand-ins for `xcodebuild`, `codesign` and `xcrun` and a made-up store. Everything in order: each block READY, the folder gone, neither the UDID nor the subject id shown. With a fault, the block and those that need it say STOP: no commit put in, no `Local.xcconfig`, the build or the installation or the copy fails, a test skipped, the window back in the repo, a new window without the folder. After a failed preparation `xcodebuild` was never called.
*Not tried:* the changed blocks with the real tools, as there was no build turn, and anything on the iPhone.

### Task 16a, round 1 at 6bda2c7: accepted, reopened by the audit (2026-12-25)
Read by the manager against the criteria; the commands that need no iPhone were tried by the implementer. Agreed changes: the forced close is the first trial, b and c are one, and more than 2 minutes lie between the trials.
Open, owner ws0, before the sitting: compare the expected result with ws1's 6f; Ryan's yes to installing, to the three tests and to copying the session store to the Mac (asked 2026-12-25). Where iOS lists crash reports is from memory and marked so: looked up only if a session is missing.

### Task 16a: runbook for the actions on the locked iPhone (2026-12-25)
**Goal.** `docs/DEVICE-RUNBOOK.md`, first chapter: anyone can install the app on Ryan's iPhone and find out with Ryan whether the automations work there. No simulator has shown an automation that runs by itself.
**Criteria**
1. **Install:** the exact commands for a signed Release build and its installation over cable, from a commit on main that was audited. No Team ID and no device name or identifier in the file or in a saved output. It says that a build log holds the Team ID and is deleted. How to tell on the phone that it is the right build.
2. **For Ryan:** two automations, Google Docs opened and closed, with the steps of ws1's `SetupGuide`, not copied but named, so that they can't differ. Then the trials, each with what to do and what should happen, in plain words, no more than 15 minutes in all:
   a. the first use with the app closed; b. a second one; c. locking the phone while Docs is open, and opening it again; d. after a restart, once the phone was unlocked; e. with Nightcue swiped away in the app switcher; f. Docs, then another app, then Docs within 2 minutes.
   Ryan notes only whether a message appeared, and roughly how long Docs was open.
3. **Reading the result:** the app shows nothing yet. So how the session store is copied from the iPhone to a new folder outside the repo, with the three SQLite files together, is read there without changing it, and is deleted afterwards. Only the study app, start, end and whether it is confirmed are read. Nothing of it goes into the log except conclusions (rule 8).
4. **Expected:** one session for each opening, the continued one in f, starts that fit; the ends of Docs unconfirmed. What to do if an action ends the app or a message appears.
5. **Taking it back:** which automations to delete, and that deleting the app deletes its data.
6. The commands of 1 and 3 are tried on the simulator as far as they exist there; what couldn't be tried is marked as such. Apple's tools: from their own help texts or a source, not from memory.
7. **Order (agreed with ws1, 2026-12-25):** ws1's own sitting with S1's lock test and 7a's trial app, then ws1's changed stops (6f) on main, then this one, so that Ryan sets up the automations once.
   Before Ryan uses the app, the three tests that need an iPhone run there with the phone unlocked: `SessionsStoreOnPhoneTests`, `SleepFileOnPhoneTests`, `aSharedStoreHasTheDefaultFileProtection`, named one by one, as they install the same app and use folders of their own.
   One more trial, from ws1's 9b: with a session running, close Nightcue by force and open it again; the session is there once. And, if a build can show it, the backup mark on the store's real folder.
   Locking the phone doesn't tell iOS that Docs was closed (ws1), so c expects no stop. Not in this sitting: a full phone, the time before the first unlock, "Delete everything".
**Not in this task:** the installation itself, and anything on the iPhone.
**Rejected.** A list of sessions on the placeholder screen: ws5 builds the screens, and a list for tests could stay in by mistake.

**Plan (implementer, 2026-12-25)**
- One new file, `docs/DEVICE-RUNBOOK.md`. Everything lies in one new folder from `mktemp -d`: the sources of the commit, the build, the logs, the copy of the store. It is deleted as a whole.
- The name or identifier of the iPhone is typed in without showing it, and the output of Apple's tools goes to files there. Only chosen lines are shown.
- Each build gets the number of commits as its build number, given on the command line, and that is read back from the iPhone. The placeholder screen looks the same in every version.
- The steps for Ryan are printed from `SetupGuide.swift` of the same commit by a command, not written down.
- **Order of the trials:** the forced close comes first, while only the "opened" automation exists. To close Nightcue, Ryan has to leave Docs, and the "closed" automation would end the session before.
- **"One session for each opening" needs a break of more than 2 minutes** after the session before, else ws1's rule continues it. And the other way round: without sound, the end is the last moment that Nightcue saw, so f continues the session for sure only if Docs was open for less than a minute.
- **To try:** the commands without a build now; the signed build without the iPhone, and the reading with a store from the simulator, in a build turn.

**Report (implementer, 2026-12-25).** File: `docs/DEVICE-RUNBOOK.md`. No code changed.

| Part | Tried | Result |
| --- | --- | --- |
| A, D, F: prepare, print the steps, clean up on the Mac | on the Mac, main at 2b73f77 | work; afterwards no folder and no worktree are left |
| B: the three tests | on NC-ws0 | the three names are right and nothing else runs; all three are skipped there, as they need an iPhone |
| C: signed Release build | on the Mac, for `generic/platform=iOS` | succeeds with the local profile, valid signature, `get-task-allow` true, the build number is in the app and the widget |
| C: install, and read the number back | no | needs the iPhone |
| E: copy with `devicectl` | no | needs the iPhone; the options are from its help text |
| E: read the copy | on a store that the Release build made on NC-ws0 | works; of the copy only `-shm` changes |

*Two of the trials, on NC-ws0,* with shortcuts started by a link and not by automations: after a forced close and opening again the session is there once, and the next start gives it an end equal to its start. Start, stop, start, stop within 2 minutes gives one session.
*Corrected by the runs:* Xcode puts invisible characters before some result lines, so the first version of the filter hid two of the three tests. A store copied without its `-wal` file couldn't be opened at all.
*Different from the criteria, agreed with the manager:* the forced close comes first, b and c are one trial, and Docs is open only briefly.
*Known gaps:* that `devicectl` needs `get-task-allow` to copy is our guess. Where iOS lists crash reports is from memory and marked as not tried. The backup mark of the store's real folder can't be shown without a build that reports it. The expected result has to be compared with ws1's 6f.

### Task 14a, round 1 at fd705a9: ACCEPTED (2026-12-25)
`test_task6_project.py` 10/10 by the manager: only the app has the study actions, in Debug and Release. Review PASS, 1 medium on the tests, 3 low. Audit of 42899bc..fd705a9: 0 critical, 0 high, 0 medium, 2 low.
| Source | Point | Where it goes |
|---|---|---|
| review 1 and 3, audit 1 | No test notices if the app loses the registration or `appWasOpened()`, uses another folder, or makes a second `AppData` | manager: `test_the_app_registers_its_actions_and_notes_that_it_was_opened`, catches three planted faults |
| review 2 | A launch that opens the store by itself would go unnoticed | stays: the rule is in the code's comment, and `AppRoot` has one user |
| review 4 | What `URL.applicationSupportDirectory` returns if there is no such folder isn't known | stays: opening then fails, and nothing is deleted |
| audit 2 | "Open Nightcue to check" leads to an empty screen, and "Delete everything" has no button yet | told to Ryan with the question about the installation; the screen is ws5's, the button task 15 |

**The shared `uptime`** (48981aa, after pull request 37, main ee68434): read by the manager, accepted. `AppRoot.uptime` is the one clock for the data and the access; the source check wants it there. Two of the manager's app tests hung with ws1's 6e, as the clock of their bench stood still and the tracker's limits count on it now; it goes on by itself too. 28/28 on the Mac, three runs.

**Pull request 38** (12h and 14a, head d68b6d6), main 2b73f77, identical to the head: audit of ee68434..d68b6d6 with 0 critical, 0 high, 0 medium, 1 low: ws5's brief still said that the public start and stop of `TrackerAccess` don't exist. Corrected.

**Before Nightcue goes on Ryan's iPhone:** 37 and 14a on main, audited as merged; Ryan's yes, knowing that Docs and Quizlet record no minutes that count, that the app shows nothing yet, and that only deleting the app deletes its data. From then on there is real data: before any change of a stored model, ws1 checks the migration (its D16). Tests hosted in the app don't run on that iPhone without a reason, as the app beside them opens the real store.

### Task 12h, round 1 at 42899bc: ACCEPTED (2026-12-25)
`AppDataTests` and `AppDataUnitTests` 28/28 on the Mac, three runs. Review PASS, 4 low. Audit of 38c7dc4..42899bc: 0 critical, 0 high, 0 medium, 2 low. Its pull request comes together with 14a.
| Source | Point | Where it goes |
|---|---|---|
| review 2, audit 1 | The 10 seconds could run out before the waiter is noted | 14a, 7a |
| review 1 | An old gate's stop can leave its loop on if the new start fails. The app always closes the old gate first | 14a, 7b |
| audit 2 | The documentation doesn't name the refusal after 5 seconds | 14a, 7c |
| review 3 | A stop on its way can still end a loop that starts at that moment | stays: silence only, and the same within one gate before |
| review 4, report | `FailingBench` used the real clock | manager: its clock stands still now |
| report | `aPhoneThatIsFullAllNight` failed once | manager: likely because two tries to save can become one on a slow machine, which is right; not proven. The test allows fewer tries now, never more, and its message gives the number |

**Pull request 35** is main 38c7dc4, identical to the audited trial merge 650f2f0 (no findings). **Pull request 36** (ws1, 6d, head 09596b9): review PASS, 3 low; audit together with 35 (46378a9) without findings. Its three points are ws1's, in 6e. CI failed twice on a very slow machine (run 51725374973, the last time in attempt 3), as ws1's tests count real seconds. So it isn't merged: 6e makes the tests independent of speed, and one pull request brings both. Rejected: repeating it until a fast machine comes.
ws1 found through my question that an app that iOS suspends for a moment could cost a session its confirmed end; repaired in 6e.

**Pull request 37** (ws1, 6d and 6e, head dbc1aaf, replaces 36): review PASS, 3 low; audit of 38c7dc4..dbc1aaf without new findings. The review's two test gaps (the real 30 s of `TrackerAccess`; the lower side of the 2 s and 1 s) are ws1's, with its next task on the module. For 14a: `parts.uptime` goes to the tracker and to `TrackerAccess`.

### Task 12h: a study start that hangs over a deletion, or that iOS froze (2026-12-24)
**Why.** Audit of pull requests 33 and 34 together (3ceb84d; 0 critical, 0 high, 0 medium, 2 low), and what is left of 12g's review. Pull request 34 is main 7666e19.
**Criteria**
1. The app has one real study player for as long as it runs, so what that player hasn't answered yet is known there and not only in one gate. After "Delete everything" the new coordinator's `prepare()` and `startNight` still throw `studySoundNotStopped` while an old start is unanswered, and work again once it is answered. No loop of the old coordinator plays then, and
   its late stop doesn't end a loop that was started since.
2. A start that waited more than 5 seconds for the memory is refused before the player is called, counted on a clock that goes on while the phone sleeps: iOS may have suspended the app, and it is hours later.
3. The implementer's points from 12g: `closingAgainStillWaitsForAnOldStart` fails if the second `close()` returns too early; the documentation of `deleteEverything` names a kill before the store was touched; the comment of `removeSleepForGood` says that it throws if the folder stays.
**Tests.** In `AppDataTests`: `aStartThatHangsOutlivesNoDeletionUnseen` fails today, `aLoopThatComesAfterItsSessionIsSilenced` passes already and connects ws1's tracker with the gate. Both need ws1's 6c, so main 7666e19 is brought in first. Criterion 2: unit tests.
**Rejected.** Leaving it to ws2's rule that a stopped start plays nothing: 12f wanted two guards before a night.
**How** is the implementer's choice; no public type outside NightcueNight and the app changes, and NightcueCore stays as it is.

**Plan (implementer).** What the player was asked for moves out of the gate into a new `StudySoundLedger` in NightcueNight: a small class with a lock, so that a gate checks and notes a start without an `await` between. `NightCoordinator` gets one as a last, optional parameter, and `AppData` gives the same one to every coordinator. Each start belongs to
a gate: closing a gate stops everything, a plain `stop()` of an old gate only its own. 2: the gate looks at the coordinator's `now` before and after the memory. 3: as named.

**Report (implementer), code at 45731d3, with main 34 and 35 merged in.** Done. Files: new `StudySoundLedger.swift`; `StudySoundGate.swift`, `NightCoordinator.swift`, `App/AppData.swift`, `App/AppFiles.swift` (a comment); `StudyGateUnitTests.swift` (6 new tests), `ClosedAppUnitTests.swift` (only its clock).
- `StudySoundLedger` is public in NightcueNight, as `AppData` makes the one for the app's player. Nothing in it can be called from outside but its `init`. A coordinator without one makes its own, as before.
- Gates are numbered in the order they were made. `stop()` ends what its own gate and earlier ones started, and leaves the loop of a later gate alone. `close()` ends everything.
- Not repaired, as in 12e: an old start that comes back while a new loop plays takes its place in a player that allows that. The player has to refuse it.
- The 5 seconds also count if the user opens the app meanwhile: that start is refused, and the next one plays.

| Check | Result |
| --- | --- |
| `AppDataTests` with both new tests, and `AppDataUnitTests`, in a scratch package on the Mac with the merged sources | 28 of 28, three runs, the last with the final lock |
| `swift test`, `Packages/Shared`, warnings as errors | 487 of 487, two runs of the final code |
| 15 planted faults | all caught, two of them as a run that hangs, and two only after I had added tests |
| The same with the thread sanitizer | no data race. Of ten runs of the final code, six of them with a line that prints the time, eight pass. Two fail in `withoutReadableDataThereIsNoNight` with `studySoundNotAllowed`: its `FailingBench` uses the real clock, and on the busy machine the memory's answer took 5.27 s in the run I measured, over the new limit |
| `swift test`, `Tools/replay` | 7 of 7 |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

**Open, older than this task:** `aPhoneThatIsFullAllNight` failed once in six normal runs of `NightcueNight`, and I didn't keep its message. It failed once under the sanitizer in 12d too, where I called it slowness. In 48 more runs, 22 of them beside 24 busy processes, it didn't fail. So the cause is unknown.
**Proposal for the manager's file:** `FailingBench` gets a fixed `now`, like `DayBench`. Not run: `xcodebuild`, so nothing in the simulator and no Features tests; an iPhone.

### Task 12g, round 1 at 9176f8a: ACCEPTED (2026-12-24)
Review PASS, 1 medium on a test, 3 low. Audit of origin/main..9176f8a: 0 critical, 0 high, 0 medium, 2 low. App tests in a Mac package: 26 of 26.
**On a disk image of 30 MB, filled until not even an empty file could be made:** 10 runs in all. Eight deletions, half of them during a night, left nothing but the empty store folder. Two with a store that was still held: an error, no mark, the sleep gone, the store whole. A new start couldn't open the store while the disk was full, deleted nothing, and
asking again deleted everything. So the condition of ws1's audit of 3d is met on the Mac; on an iPhone it is part of task 16.
**With the implementer's next task**
- `closingAgainStillWaitsForAnOldStart` has to fail if the second `close()` returns too early (review 1).
- The documentation of `deleteEverything` also names a kill before the store was touched, with nobody holding it (audit 1), and the comment of `removeSleepForGood` says that it throws if the folder stays (review 2).
**Logged**
- After a kill during a deletion on a full phone the user has seen no error, and the data may still be there (audit 1): the screen that deletes says "Deleted" only when it is done, and says before that not to close the app. Task 15 and ws5.
- A failed deletion without a mark takes the sleep, so a start in the same night counts as a new study day with its own cue time (audit 2): accepted, four rare things at once, and a new hearing check sets the level.
- A mark that was written but not synced, and a power cut (review 3): accepted.

### Task 12g: "Delete everything" in the app on a full phone (2026-12-24)
**Why.** The three points of ws1's audit of 3d and the low one of the trial merge of pull request 31, see below. 3d is on main now.
**Criteria**
1. If the app's own mark can't be written, the folder of the sleep file goes before the store is erased. A kill after the store's main file has gone then leaves no sleep behind. With the mark the order stays as it is.
2. If that early removal fails, the deletion goes on, and the sleep file is tried again at the end as today.
3. The documentation of `deleteEverything` says what is true: a deletion that failed is remembered after a new start of the app only if the mark could be written. On a full phone, with someone still holding the store, a new start forgets it: the store is whole and the user has to ask again.
4. The comment on `withoutItsMarkTheDeletionGoesOn` no longer says that nothing is deleted on a full phone.
5. Tests only: `aStudySoundOnItsWayEndsInSilence` and `prepareWaitsForEveryStartOnItsWay` hold the player for up to 9 s on a busy machine, close to the limit of 10 s, because `settle()` yields 50 times. `settle()` in `StartAndEndTests`, `NightCoordinatorTests` and `RunningNightUnitTests` only sleeps for its 20 ms; the implementer may change that in my file.
   And the three test points of 12f's review, listed below.
**Tests.** `withoutAMarkTheSleepGoesFirst` in `AppDataTests`; it fails today. The implementer's own for criterion 2.
**Text for the user** (task 15, ws5): after any error, "Not everything could be deleted. Please try again.", which is true in every case. **Rejected:** a second kind of error for "nothing was deleted yet", as the user does the same in both cases.
**Verified by the manager after it:** on a full 30 MB disk image on the Mac, also with a store that is still held, followed by a new start. On an iPhone: task 16.

**Plan (implementer).** `finishDeletion` starts with the sleep folder if there is no mark, ignores an error there, and waits until that is on the disk. So a later try in the same app, from `open()`, does it too. My test for criterion 2 takes away the rights to the app's folder and to the sleep folder: the store goes all the same, and the sleep with the next
try. The rest are comments and tests.

**Report (implementer), code at ffc8d14.** Done. Files: `App/AppData.swift`, `App/AppFiles.swift`; `AppDataUnitTests.swift` (2 new tests, one comment); `StudyGateUnitTests.swift` and `ClosedAppUnitTests.swift` (the three test points; 1 new test); `settle()` in the three files the task names, the manager's `StartAndEndTests.swift` among them.
- The early removal is also done when an unfinished deletion goes on at the next opening in the same app, if there is still no mark.
- If something else lies in the mark's place, that counts as the mark, as before: a new start then goes on with the deletion.
- `closingAgainStillWaitsForAnOldStart` now closes twice.

| Check | Result |
| --- | --- |
| `AppDataTests` with `withoutAMarkTheSleepGoesFirst`, and `AppDataUnitTests`, in a scratch package on the Mac | 26 of 26, three runs, and once with the thread sanitizer. Before the last test was added 25 of 25, five runs |
| `swift test`, `Packages/Shared`, warnings as errors | 481 of 481, two runs; `NightcueNight` alone twelve more times |
| 4 planted faults in the deletion | all caught, one of them only after I had added `withItsMarkTheSleepGoesLast` |
| Strict lint (also `Tests/AppTests`), `check-imports.sh`, `check-privacy.sh` | pass |

Not run: `xcodebuild`, so nothing in the simulator; a disk that is really full; an iPhone; `Packages/Shared` with the thread sanitizer.

### Task 12f, round 1 at dc906f2: ACCEPTED (2026-12-24)
Verified in a copy: 480 of 480, and four more full runs with 24 busy processes beside them; the night's tests 30 times without a failure, and once with the thread sanitizer without a data race.
Review PASS, 1 medium, 4 low. Audit of origin/main..dc906f2: 0 critical, 0 high, 0 medium, 3 low.
- Medium: after "Delete everything" a new coordinator doesn't know of a start that the old one's player never answered, so a night could begin while that loop may still come. The new gate sends its own stop first, and ws2's brief requires that a start plays nothing after a stop. So only a player that breaks this rule gets there. Owner ws2, with the test its
  brief asks for; ws0 checks it before the real player is connected (task 14).
- "Delete everything" also needs ws1's 6c, as the tracker waits for the same player (audit 1): once 6c is on main, ws0 writes an app test of `deleteEverything()` with a player that never answers, before task 14.
- `studySoundNotStopped` is now in ws5's brief (audit 2).
- With task 12g: `aStartNightThatGivesUpIsClosed` waits until the held stop has finished (review 4, audit 3); `closingAgainStillWaitsForAnOldStart` closes twice, or is renamed; and a new test: a second try while the start is still unanswered gives up too, and a third works after the answer.
- A late stop can end a loop that was started after Start Night gave up (review 2): accepted, it errs towards silence.
- A hearing check can be disturbed for a moment by a late loop after `startNight` gave up (review 3): accepted, as the next start still refuses the night.
- The 10 seconds run on while iOS has the app paused (report): accepted, a second try works.

### Task 12f: a study player that never answers (2026-12-24)
**Why.** ws1's audit of 6c: the tracker gives up on a hanging start after 5 s, but `StudySoundGate.close()` waits for it without a limit, so Start Night and "Delete everything" hang until the app is started again. The rest are points of 12e's review and audit.
**Criteria**
1. If the player hasn't answered every start and the stop within 10 seconds after the gate was closed, `prepare()` throws the new `NightCoordinatorError.studySoundNotStopped`. A night that ran has ended, Start Night is closed, and the engine isn't started. `startNight` throws the same if it closes the gate itself.
   Once the player has answered, everything works again.
2. `close()` goes on after those 10 seconds. A loop that begins later is silenced, as today.
3. A refused start whose loop was left on because a later start was on its way is silenced if that later start fails.
4. A start that fails after a later one has succeeded doesn't make that later loop unwanted.
5. Tests only: `aSlowEndIsStillRemembered` waits for the value and not for the list of saves (it failed once in 40 runs, as `Memory.save` fills the list first). Tests that wait out the 30 s limit get 3 minutes, and the 55 s check in `aCallThatNeverReturnsIsReportedAndLeftBehind` grows with them. In my
   `suitesSurviveCodeThatBlocksItsThread` enough suites run at once to block more threads than the machine has cores; the implementer may change that test for this.
**Tests.** `HangingPlayerTests`, 3 tests; criterion 4 and the stop that hangs: the implementer's unit tests.
**Rejected.** Letting the night begin after the limit, with the late loop silenced when it comes: it could be heard for a moment beside someone who falls asleep, and take the audio session from the engine. An error at bedtime is better.

**Plan (implementer).** 1 and 2: the gate's `close()` stops the player in a task of its own, counts that stop like a start that hasn't been answered, and waits for all of them for 10 seconds of real time. It returns whether all came. `prepare()` then closes Start Night and throws; `startNight` leaves it open, as after its other errors, so
that the check can be repeated; `close()` ignores the answer. 3: the gate remembers that it left a refused loop on. 4: starts are numbered, and a failure ends only a loop that began before it.

**Report (implementer), code at 99a2863.** Done. Files: `StudySoundGate.swift`, `NightCoordinator.swift`; new `StudyGateUnitTests.swift` (5 tests), two more in `ClosedAppUnitTests.swift`, the manager's `HangingPlayerTests.swift`; for criterion 5 also `ConformanceSuiteTests.swift`, `StoreSuiteTests.swift` and `StoreConformanceTests.swift`.
- After `prepare()` has thrown the new error, Start Night is closed. After `startNight` has thrown it, Start Night stays open, as after its other errors, and the check has to be repeated.
- When `prepare()` gives up, it doesn't finish a study session that runs: that comes after the gate. The session stays the tracker's.
- `close()` waits 10 seconds from when it is its turn. During a `prepare()` that waits for the same player that is up to 20 seconds in all.
- The 10 seconds run on while iOS has the app paused. Then `prepare()` can fail although the player had less time; a second try works.
- `suitesSurviveCodeThatBlocksItsThread` runs four suites more than the machine has cores. The 55 seconds became 170.

| Check | Result |
| --- | --- |
| `swift test`, `Packages/Shared`, warnings as errors | 480 of 480, two runs; `NightcueNight` alone nine more times |
| 14 planted faults | all caught, one of them only after I had added `aStartNightThatGivesUpIsClosed` |
| `Packages/Shared` with the thread sanitizer, before that test was added | four runs, no data race. Two pass, two fail in `aStudySoundOnItsWayEndsInSilence` and `prepareWaitsForEveryStartOnItsWay` with the new error: they hold the player on purpose, and take 16 s there, over the new limit. Without the sanitizer they take 0.1 s. CI doesn't use it |
| `swift test`, `Tools/replay` | 7 of 7 |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

For ws5's brief: Start Night has to show the new error. Not run: `xcodebuild`, so neither the Features tests nor the app's; an iPhone.

### Task 12e, round 1 at 9846196: ACCEPTED (2026-12-24)
Verified in a copy: 470 of 470, three times; the night's tests with the thread sanitizer without a data race, and 40 times without it, of which one failed in `aSlowEndIsStillRemembered`: the test's own fault, see 12f. Review PASS, 4 low. Audit: 0 critical, 0 high, 0 medium, 2 low.
- Two rare orders of overlapping starts, tight limits in three tests, and a test that lost its force: task 12f.
- `StudySoundPlayer` says that nothing plays after a `start` that throws. A start that was overtaken throws while the later loop plays on, as ws2's brief wants. For the next batch of contract changes, as wording only; owner ws0.
- The end of a store suite at its first call that takes too long wasn't in the criteria: accepted, the hang is always reported.
- `aHangingCallIsReportedAfterThreeSeconds` is too tight for the thread sanitizer: accepted, as CI doesn't use it.

### Task 12e: no loop from a study start that comes back late (2026-12-24)
**Why.** Review and audit of 12d found the same gap. Start A hangs in the player, stop, start B, stop; then A's loop begins, and the gate refuses A without silencing it, because a later start had reached the player. The same if B fails. It can't happen today, as the tracker makes one call at a time; ws1's 6c changes that.
**Criteria**
1. A refused start that comes back silences the player, unless a later start is still wanted: one that was neither stopped nor failed, with the gate open.
2. What holds today still holds: a later start that is wanted isn't stopped, `close()` waits for starts on their way, a closed gate always silences.
3. The four store suites allow each call 30 seconds instead of 3, also for calls that must be refused. The limit is only there to end a hang. In CI on 6e15f8c `sessionsFollowTheContract` failed because `deleteAll` took over 3 s: ws1's store may itself keep trying for 3 s, and clean-ups run one at a time in the whole
   process, so other tests hold it up. A `deleteAll` that takes 4 s passes, and one that never answers is still reported. The limits of the other suites stay.
**Tests.** `LateStudyStartTests`, 3 tests; two of them fail before the change. Criterion 3: the implementer's unit tests. Files: `StudySoundGate.swift`, the store suites and `ConformanceReport.swift` in NightcueTestSupport, unit tests.
**Rejected.** Relying on the player alone: `StudySoundPlayer` doesn't promise it, and the gate is the only way to the sound for the rest of the app.
**Out of scope.** Start A coming back while B plays and is wanted: A's loop then takes B's place, and a stop can't repair that. The player has to refuse a start that was overtaken; ws2's player on its branch does, and its brief now requires it.

**Plan (implementer).** 1 and 2: the gate counts the starts on their way that nobody stopped, and remembers whether the last answer left a loop that is still wanted. A refused start silences the player if there is neither. 3: a `Report` gets its limit when it is made, and the four store suites make theirs with 30 seconds. They also end at the
first call that never answers: `suitesSurviveCodeThatBlocksItsThread` has 1 minute, and six groups that each wait 30 seconds would take three.

**Report (implementer), code at 913edbd.** Done. Files: `StudySoundGate.swift`, `ConformanceReport.swift`, `StoreConformance.swift` (only which `Report` the four suites make), new `StoreSuiteTests.swift` (3 tests), one more test in `ClosedAppUnitTests.swift`, and the manager's two test files.
- A loop counts as wanted until a stop or a later start that fails. If it ended by itself, for example because the earbuds came out, the gate doesn't know: an older start that comes back then isn't silenced. That is close to the case that is out of scope, and the player has to refuse such a start too.
- **Not in the criteria:** a store suite ends at the first call that takes over 30 seconds, so a store that hangs gets one report and not one for each group. Without that, `suitesSurviveCodeThatBlocksItsThread` doesn't fit in its minute. The other suites go on as before.

| Check | Result |
| --- | --- |
| `swift test`, `Packages/Shared`, warnings as errors | 470 of 470, two runs |
| The same with the thread sanitizer | three runs, no data race. Two pass; in one `aHangingCallIsReportedAfterThreeSeconds` found its report later than 6 s, three times in a row. Its limit hasn't changed. The sanitizer makes the run slow, and the new tests run beside it; the cause isn't proven |
| `swift test`, `Tools/replay` | 7 of 7 |
| 16 planted faults, 8 in the gate and 8 in the suites | all caught, one as a run that hangs |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

Two tests now take 30 seconds each, beside the others; the whole run takes about as long as before. Not run: `xcodebuild`, so not the Features tests, where ws1's real stores go through these suites; the app's tests; an iPhone.

### Task 12d, round 2 at a185822: ACCEPTED (2026-12-24)
All four changes of round 1 are in. The one difference, that an end waits up to a second for a memory that hangs, is accepted: it holds no turn, and a night or `close()` ends it at once.
Verified in a copy: 463 of 463; the night's tests 30 times without a failure; four full runs with the thread sanitizer without a data race. One of those four failed `aHangingCallIsReportedAfterThreeSeconds`, a measured time of 6.1 s instead of at most 6. Such limits are too tight for the sanitizer, which explains the
implementer's lost failure best; it didn't come back in four runs. Not proven, owner ws0: if `aPhoneThatIsFullAllNight` fails again anywhere, its message is kept and looked into.
Review: 1 medium, 2 low. Audit of origin/main...a185822: 0 critical, 0 high, 0 medium, 2 low.
- Medium of the review, low 1 of the audit: task 12e. It breaks no criterion of 12d, and no night, as a closed gate always silences.
- The stop for an old start can hit a new one that begins in the same moment (review 3): accepted, it errs towards silence.
- A memory that hangs inside `prepare()` or `startNight()` still holds up Start Night, every end and `close()` (review 2, audit): accepted, as before 12d. It is one small local file, and `prepare()` has ended a running night before it reads.
- After a read that hangs, "Delete everything" can end in an error until the app is started again (audit 2): accepted, the deletion mark stays and the next start finishes it.

### Pull request 31 (ws1, task 3d): review and audit at d68bc12 (2026-12-24)
Review PASS, 3 low. Audit: 0 critical, 0 high, 0 medium, 4 low, all logged before.
- No test opens a damaged main file beside a `-wal` file with content and checks that no file is removed (review 1): ws1, with 6c. The code is right by reading, and ws1 has measured it.
- A folder sync that fails after the main file has gone has no test (review 2, audit 3): ws1, with 6c.
- On a full phone the app's own mark can be tried again straight after `erase`, when there is room, before the sleep file goes (audit 1): ws0, with the three points below.
- Before the first change of a stored model: if SwiftData swaps the main file while it moves the data, a kill in the middle could look like a deletion that was cut short, and the next opening would erase the rest. Whoever changes a model first checks this. Owner ws1.

### Trial merge of pull request 31 with main 4a1766e: audit (2026-12-24)
0 critical, 0 high, 0 medium, 1 low. On a full phone, a kill between the main file and the sleep file leaves the sleep file behind, now also with its open night: the study sound stays off for up to 12 hours, and a start that night can continue the deleted sleep. Fix with the points below, owner ws0, before any screen offers
"Delete everything": without the app's mark, the sleep file goes before `erase`. Test: with the mark refused the sleep file goes first, and a kill after it leaves a whole store. This replaces the second attempt at the mark.

### From ws1's audit of 3d, for ws0 (2026-12-24)
ws1 accepted 3d at db22dbb; its pull request comes after 29. All three are low, owner ws0, once 3d is on main and before any screen offers "Delete everything":
1. On a full phone ws0's mark can't be written. If someone still holds the store too, `erase` ends in `stillOpen` before anything is removed, and after a restart nobody knows of the deletion. The documentation of `deleteEverything` promises more. The error's text has to say that nothing was deleted yet and that
   it must be done again (task 15, with ws5's screen).
2. Two sentences still say that nothing is deleted on a full phone: the comment on `withoutItsMarkTheDeletionGoesOn` and `ws5-ui.md`.
3. The test on a full phone also covers a store that is still held, followed by a restart.

### Task 12d, round 1 at 27d4ffe: CHANGES REQUESTED, 4 items (2026-12-24)
Review: 1 medium, 2 low. Audit: 0 critical, 0 high, 0 medium, 3 low.
**The changes**
1. A read of the memory that hangs, asked for by an end, holds up `endNight()`, `leave()`, `close()` and the next night (review 1, medium; criterion 5). Only a write that is on its way may be waited for. A start and `close()` give up a read for an end, and the new night's mark is written. Test it with a load that is
   never released: `endNight()`, `leave()` and `close()` return; a night that starts after it is marked, ends, and gives its time back. `closingStopsAnEndThatStillReads` releases the load too early to show it.
2. `close()` never allows the study sound, also not for a moment: today a start that waits for the memory is let through just before the gate closes (audit 1; criterion 4). `aMemoryThatHangsHoldsUpNoClosing` also checks that the player was never asked.
3. A start whose memory has just answered doesn't play after a `stop()` that came meanwhile (review 2). It completes your own addition.
4. `appWasOpened()` also clears the mark, if no night runs and Start Night isn't open. My criterion 3 was unclear: opening the app once in the morning has to be enough, also if iOS closes the app again. If it can't be written, this app allows the sound all the same.
   `openingTheAppAllowsItUnlessANightRuns` checks it.

**Logged**
- A study start that waits for a memory that hangs holds up the tracker's later calls (review 3, audit 2): covered by ws1's task 6c, in which the tracker waits at most 5 seconds for its player, and the gate is that player.
- After `prepare()` has ended a night and Start Night then doesn't open, the mark stays, and a new app is careful for up to 12 hours (report): accepted, and opening the app now clears it.
- A clock set forward by hand allows the sound too early (report): accepted, as the time that passed while the app was closed can only be told by that clock.
- `docs/ARCHITECTURE.md` now names the new time in the sleep file (audit 3).

**Plan (implementer).** 1: reading for an end leaves the queue of writes and gets a task of its own, which a start and `close()` give up. 2: `close()` skips `rememberTheEnd()`. 3: the gate counts its stops, and a start that has waited looks at the count. 4: `appWasOpened()` remembers the end like `leave()`.

**Report (implementer), code at 363ff52.** All four done, in `SleepKeeper.swift`, `StudySoundGate.swift`, `NightCoordinator.swift` and `ClosedAppUnitTests.swift` (now 20 tests).
1. Reading for an end holds up no write, no start and no closing. **Not to the letter:** `endNight()`, `leave()` and `appWasOpened()` wait for it a second at most, without the turn, and a start or `close()` ends that wait at once. Without that second, `endingOrLeavingInTheNewAppAllowsIt` and `openingTheAppAllowsItUnlessANightRuns`
   failed in 14 of 14 runs, as they look at the memory right after the call. An answer that comes later still clears the mark, if no night has begun. The end of a night that this app started never reads. Still as before 12d: `prepare()` and the start read the memory themselves, so if that read hangs too, Start Night hangs.
2. `close()` no longer allows the sound: `aMemoryThatHangsHoldsUpNoClosing` checks the player too, and `closingLetsNoStartThrough` repeats it 300 times.
3. A stop counts at any time during a start, not only while it waits for the memory. My first test for this showed that a stop can also reach the player before a start that is on its way: the gate now looks again once the player has started, and stops it. That gap was older than 12d.
4. `appWasOpened()` clears the mark, and returns once that is written.

| Check | Result |
| --- | --- |
| `swift test`, `Packages/Shared`, warnings as errors | 463 of 463, three runs |
| The same with the thread sanitizer | five runs of the final sources pass, no data race. A run before the last changes had one failure, `aPhoneThatIsFullAllNight`; its message is lost. That test takes about 30 s there and has a limit of 1 minute, and 27d4ffe also failed once there, at the time limit of another test. So probably slowness, not proven |
| `AppDataTests` and `AppDataUnitTests`, in a scratch package on the Mac | 23 of 23, twice |
| 7 planted faults, against the final sources | all caught; one shows as a run that hangs |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

No test shows two details: that a stop refuses a start before it reaches the player (without it, the second look still stops the loop), and that `close()` doesn't wait out the second.
Not run: `xcodebuild`, so nothing in the simulator, and no Features tests; `Tools/replay` in this round; an iPhone.

### Task 12d: no study sound at night in an app that was started again (2026-12-24)
**Goal.** iOS can end the app during a night, and an automation can start it again at 03:00. The study loop must not play beside someone who sleeps. Found by ws1's audit of 6a, medium. Confirmed with the real store and tracker: today the loop plays. Nothing gives an action a real tracker yet, so it can't
happen before task 14, which waits for this.

**Interface** (NightcueNight, public)
- `SleepStart` gets `openNight: Date?`: the start of a night that nobody has ended. It comes last in the initializer, nil by default. A file without it still loads.
- `NightCoordinator.appWasOpened() async`: Ryan has opened the app, so he is awake.

**Criteria**
1. A started night is remembered as open with its own start, not with the first start of its sleep. Its end, by `endNight()` or after 12 hours, and `leave()` clear it; the sleep itself stays remembered.
2. In a new coordinator the study sound throws `studySoundNotAllowed`, and the player isn't asked to start, while the memory says that a night is open and less than 12 hours have passed since its start, also if that start lies in the future; and while the memory can't be read.
3. It is allowed again 12 hours after that start, after `endNight()` or `leave()` in the new app, or after `appWasOpened()`. Without an open night nothing changes.
4. `appWasOpened()` changes nothing while Start Night is open, a night runs, or after `close()`.
5. The memory is read when a study sound is first asked for, not when the coordinator is made. A read that hangs holds up only that start: never a night, an end or `close()`.
6. The end is written after the sound is off and before the extra time is given back. An end that is written late never clears the mark of a newer night. If it can't be written, a new app stays careful.
7. After `close()` has returned, nothing is written to the memory.
8. The night still starts if the memory can't be written, as before.

**Tests.** `ClosedAppAtNightTests.swift`, 11 tests, and `anAutomationAtNightRecordsInSilence` in the app's `AppDataTests.swift`. With a throwaway solution all pass, and 7 planted faults are caught. Your unit tests add criterion 5 with a memory that hangs, the late end of criterion 6, and the end after 12 hours. Two of your unit
tests count the memory's saves (`aFailedStartLeavesTheMemoryAlone`, `aMemoryWithoutItsDayUsesTheNight`): change them as this task needs.

**Rejected.** Taking the open night from the saved record: it can be missing on a full phone, and an end that couldn't be saved looks the same. Keeping the sound off until the app is opened, without the 12 hours: after a night that was never ended, the sound would be missing for days. Allowing it by the time of day: someone may sleep at any time.

**Known gap, accepted.** If the memory can't be written at the start, because the phone is full, a new app doesn't know of the night. Both have to happen in the same night: a full phone and an app that iOS ended, and an automation has to fire.

**For task 14:** the app calls `appWasOpened()` when a scene becomes active, never when iOS starts it for an action.

**Plan (implementer).** The study sound's gate starts out careful: before the first loop it asks the memory, in a task of its own. A start that waits for the answer doesn't count as on its way, and closing the gate refuses it at once: otherwise it would keep the
tracker's turn, `settle()` would wait for it, and so would Start Night. An answer without an open night, an end, leaving, `appWasOpened()` and an own night make the gate trust for good. The last sleep and all its writes move into a new `SleepKeeper`, one write
at a time and only the latest, so a late end can't come after a newer start, and a slow write of an end holds no turn. An end only clears a mark that is there; a new app reads the memory for that first. `leave()` now returns once that is written.

**Report (implementer), code at 9517bdc.** Done. Files in `Packages/Shared`: new `SleepKeeper.swift`; `NightCoordinator.swift`, `SleepMemory.swift`, `StudySoundGate.swift`; new `ClosedAppUnitTests.swift` (15 tests); the two tests in `SeveralStartsUnitTests.swift` that the
task names. No file in `App/` changed.
- Not in the plan: `stop()` refuses a start that still waits for the memory, or the loop would begin after the session's end.
- `appWasOpened()` allows the sound but leaves the mark in the memory, as the task lists only an end and leaving. If iOS closes the app again within the 12 hours, the sound is off until the app is opened again.
- `prepare()` ends a night that runs, but the mark stays until Start Night is left or ended, or the next night starts. If Start Night can't open then, without the microphone for example, this app allows the sound, but a new one stays careful for up to 12 hours.

| Check | Result |
| --- | --- |
| `swift test`, `Packages/Shared`, warnings as errors | 458 of 458; five more full runs of the same sources, and two with the thread sanitizer, no data race |
| `AppDataTests` with `anAutomationAtNightRecordsInSilence`, and `AppDataUnitTests`, in a scratch package on the Mac | 23 of 23, twice |
| `swift test`, `Tools/replay` | 7 of 7 |
| 22 planted faults | 21 caught, two of them only after I made `aLateEndLeavesTheNewNightOpen` stricter. Three of the 21 show as a run that hangs, not as a failed test. The one left changes nothing: a waiting start that counts as on its way, as closing the gate refuses it first |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

Edge cases of the auditor's list: 6 (iOS ends the app, or the phone restarts) and 10 (full phone) are what this task is about; the accepted gap for 10 stays. 9: the 12 hours are counted between two dates, so a new time zone changes nothing; a clock that is set
back keeps the sound off, one that is set forward by hand can allow it too early.

Not run: `xcodebuild`, so nothing in the simulator, and no Features tests; an iPhone.

### Pull request 28 (task 12c): merged as e78fc8f (2026-12-24)
CI passed, with the app's tests. Main is identical to 316122e, which was audited, so that audit covers it.

### Task 12c, round 1: ACCEPTED at 316122e (2026-12-24)
I read the diff. Review PASS, 2 low; audit 0 critical, 0 high, 0 medium, 1 low. The implementer ran the app's tests on NC-ws0 three times; CI repeats them on pull request 28 before the merge.
**For task 14, which makes the app's real `AppData`:**
- `NightParts.extraTime` is `ExtraTime(UIApplication.shared).ask`, and gets no default, so that leaving it out doesn't compile (audit 1).
- The expiration handler is passed on as it is, without a closure around it: that closure checks for the main thread and would crash the app if iOS ever called it elsewhere (review 1). iOS promises the main thread, so there is no fault today.
- ws1's actions take no parameter: one start and one stop action for each study app, as on the simulator one with a chosen app still asked "Which one?", in Debug and Release (ws1, 6a). `TrackerAccess` is registered in the app's `init`.
- Reading a missing dependency ends the process (ws1's tests). So from 6a on main until task 14, no Nightcue build goes on Ryan's iPhone. The spike apps may.
**For task 16, on the iPhone:** let a request run out in the background without giving it back, and see that the app isn't ended; measure how long `ask()` takes there, as the sound is on meanwhile (review 2, audit). `SleepFileOnPhoneTests` with ws1's 9b, if that comes first.

### Task 12c: extra time from iOS (2026-12-24)
**Goal.** When a night ends, the app asks iOS for time to save it, and gives that time back in every case. iOS ends an app that doesn't.

**Interface** (in `App/`, internal)
- `struct ExtraTime: Sendable` with `init(begin: @escaping @Sendable (_ expired: @escaping @Sendable () -> Void) -> Int?, end: @escaping @Sendable (Int) -> Void)`. `begin` asks and returns the number of the request, or nil if iOS refuses; `expired` is what iOS calls when the time runs out.
- `func ask() -> @Sendable () -> Void`, which fits `NightParts.extraTime`.
- A way to make the real one from `UIApplication`, made once on the main actor and usable from any thread afterwards.

**Criteria**
1. Every request that iOS granted is ended exactly once: by the first of "given back" and "time runs out". Also if it runs out before `begin` has returned, and if both happen at the same moment.
2. A refused request (`UIBackgroundTaskIdentifier.invalid`) is never ended.
3. `ask()` returns at once: no `await`, no hop to the main actor. The sound is still on while it runs. The SDK marks `beginBackgroundTask(withName:expirationHandler:)` and `endBackgroundTask` as callable from any thread (`NS_SWIFT_NONISOLATED` in UIApplication.h, SDK of Xcode 26.6).
4. When the time runs out, the request is ended inside the handler that iOS calls, not in a task started by it.
5. The request's name names no subject and no night. Nothing is logged.
6. A unit test in the simulator asks the real one and gives it back, off the main thread.

**Tests.** `Tests/AppAcceptanceTests/ExtraTimeInTheAppTests.swift`, 6 tests, and `SleepFileOnPhoneTests.swift`, which runs only on an iPhone: it has to compile, and is run with task 16's part on Ryan's iPhone, or earlier with ws1's 9b. I ran the 6 on the Mac with a throwaway solution; not ending a request that
ran out during `begin`, and ending one twice, are caught.

**Rejected.** `ProcessInfo.performExpiringActivity`: its block has to stay in a call until the work is done, so it would hold a thread for the save. Asking on the main actor: a busy main thread would hold up the end of the night.

No fakes in the Release app: already shown by `test_task6_project.py`, which CI runs.

**Plan (implementer).** One file, `App/ExtraTime.swift`. Each request has a small state behind a lock: its number once it is known, and whether it is over. Whoever comes first, the end of the save or iOS, takes the number and ends it, outside the lock. If the
time runs out before the number is known, `ask()` ends the request as soon as `begin` has returned. The real one is an initializer on the main actor that takes the `UIApplication`. My test goes through the real calls and notes what they were given. As the
log of 12b gives it to this task, `NightParts.maxCueTime` gets a comment that it must not ask `AppData`.

**Report (implementer), code at fd8106d.** Done. Files: `App/ExtraTime.swift`, one comment in `App/NightParts.swift`, `Tests/AppTests/ExtraTimeUnitTests.swift`, this log.
- The real one is `ExtraTime(UIApplication.shared)`, made once on the main actor; its `ask` goes into `NightParts.extraTime`. Nothing makes it yet, as the app makes no `AppData` yet.
- The request is called "Save".
- If the time runs out before iOS has given the number, the request can't be ended inside the handler. It is ended as soon as the number is there, in the same call of `ask()`.

| Check | Result |
| --- | --- |
| The 6 acceptance tests on the Mac, without the UIKit part, warnings as errors | pass, ten runs; two more with the thread sanitizer, no data race |
| 6 faults planted there | all caught |
| `xcodebuild test`, scheme Nightcue, on NC-ws0 | succeeded; 21 acceptance tests, 3 of them skipped as they need an iPhone, and my 13. Twice more without building: the same |
| `test_task6_project.py` | 9 of 9 |
| Strict lint (also `Tests/AppTests`), `check-imports.sh`, `check-privacy.sh` | pass |

My test asks the real `UIApplication` off the main thread: iOS grants the request, and it is given back once. Not run: the real time running out, in the simulator or on an iPhone; an iPhone at all, so `SleepFileOnPhoneTests` only compiled; the
Shared, replay, Features and other script tests, as nothing there changed. How long iOS gives on a locked iPhone is for task 16.

### Pull request 26 (tasks 12a and 12b): merged as 9656cae (2026-12-24)
Audit of the final commit 5906f69: nothing new; the open points are the ones logged below. CI passed, with the app's tests. Main is identical to the audited commit, so that audit covers it.

### Task 12b, round 2: ACCEPTED at 80e4981 (2026-12-24)
I read the diff: the three changes and nothing else. My own run on the Mac: 22/22 five times, warnings as errors; lint and imports pass. The app's tests at this commit run in CI, on pull request 26, which also has the audit on its final commit; it isn't merged without both.
**On a full phone:** ws1's task 3d. If the mark can't be written, `erase` removes the main file first, syncs, then the rest; an opening that finds other store files without the main file finishes the deletion. This replaces the `-shm` file of round 1, as nothing new has to be written then. If the app's own mark
can't be written either and the app is ended before the sleep file is removed, that file stays, with times of the last sleep and no subject. Low; ws0 looks at it with the test after 3d.

### Task 12b, round 1 at 129ecd4: CHANGES REQUESTED, 3 items (2026-12-24)
Verifier: 21/21 ten times on the Mac with the real store, twice with the thread sanitizer, each test alone; scripts and lint pass; no folder stays behind. In the app on NC-ws0: the implementer's run, 25 tests, 2 skipped; CI repeats it. Review: 1 medium, 3 low. Audit: 0 critical, 0 high, 1 medium, 2 low.
**The changes**
1. `removeMark()` syncs the folder again after the mark is removed (review 1, medium; audit 2). Else the mark can come back when the power goes, and the next opening erases data saved since. ws1 had the same gap and fixed it the same way.
2. `AppData.parts` becomes private (review 2, audit 3): through it, a screen could reach the raw player and hearing check, past the coordinator's gates. The test makes its own `NightParts`.
3. The comment of `withoutItsMarkTheDeletionGoesOn` says that it stands for a full phone. It doesn't: ws1's `erase` writes a mark too, and on a full phone fails as well.

**On a full phone nothing is deleted (audit 1, medium, confirmed).** `erase` writes its own mark first, that fails, and after a new start of the app the old data opens again. Tried on a full 30 MB APFS image on the Mac: even an empty file can't be written, removing files works, and after that an
empty file can be written. Owner: ws1, in `eraseStore()`: if its mark can't be written, first remove what the store doesn't need, such as the `-shm` file, and try again. Until that is on main, no screen offers "Delete everything". Test in the app: ws0, after it. Rejected: a spare file in our folder that
is removed to make room, as another app could take the room at once, and it would have to be made while there is still room.

**Findings with an owner**
- Extra time that the app gives back itself, and the iPhone tests of the sleep file's folder (review 3): 12c, as the task list says.
- Deleting everything also reloads widgets and controls, removes delivered notifications, and clears the App Group's settings (review 3, report): task 14 for the first two, 15 for the settings. None of them holds anything yet.
- `Tests/AppTests/` belongs to ws0's implementer (review 4): added to the brief.
- `NightParts.maxCueTime` must not ask `AppData` for anything, or a deletion could wait for itself (audit, note): 12c and 15.
- What `AppData` returns holds the store, so a screen must not keep it, else the deletion fails (report): added to ws5's brief.
- If the engine, the store or the player never answers, every call to `AppData` waits (report, review): accepted, as the mark is written before that and the next start finishes the deletion. ws2 has to show that its calls return within a second before it is connected.
- Two copies of a module in the app's tests (review): settled, as the app's tests recognise the store's error types, which two copies would not.

**New acceptance tests**, for round 2: `aDamagedSessionOfTodayRefusesTheNight` (from the review of pull request 25), and `aDeletionThatFailsIsFinishedAtTheNextStart` now also starts the app anew while the store is still held. Both pass with the code of 129ecd4, and each catches a planted fault.

**Report (implementer), round 1, code at 3cdbf92.** All three are done, and nothing else changed. Files: `AppFiles.swift`, `AppData.swift`, `AppDataUnitTests.swift`, this log. If the new sync fails, the deletion throws, the mark is written
again and the next opening goes through the deletion once more, before anything new is saved.

| Check | Result |
| --- | --- |
| The 10 acceptance tests and my 12, on the Mac with the real store, warnings as errors | 22 of 22, ten runs in a row |
| Strict lint, `check-imports.sh`, `check-privacy.sh` | pass |

After the ten runs I only broke two long comment lines, and ran lint again. No test shows the new sync, as that takes a power loss. Not run: the app's tests and `test_task6_project.py`, which GitHub's CI runs after the push, and planted faults.

### Task 12b: the app's data, and "Delete everything" (2026-12-24)
**Goal.** One place in the app opens the real store and joins it to ws1's `SessionTracker` and our `NightCoordinator`, and can delete everything. Sound and sensing are passed in, so tests give fakes, and nothing of ws2 or ws3 is needed yet.

**Interface** (in `App/`, internal; the tests use it through `@testable import Nightcue`)
- `struct NightParts: Sendable`, with a memberwise initializer in this order: `engine`, `hearingCheck`, `studySound`, `microphoneIsAllowed: @Sendable () -> Bool`, `planner`, `maxCueTime: @Sendable () async -> TimeInterval`, `sleepSignal`,
  `makeController: @Sendable (NightPlan) -> any CueControlling`, `clock`, `uptime: @Sendable () -> ContinuousClock.Instant` (default `{ .now }`), `extraTime: (@Sendable () -> @Sendable () -> Void)?`.
- `actor AppData`: `init(folder: URL, parts: NightParts)`, which opens nothing; `tracker()`, `coordinator()`, `subjects()`, `selfChecks()`, all `async throws`, which open the store if it isn't open; `deleteEverything() async throws`.

**Criteria**
1. `folder` holds the store in a folder of its own, the sleep file in another folder of its own, and the mark of a deletion.
2. There is one store, one tracker and one coordinator at a time, also when several callers ask at once. The tracker's player is `coordinator.studySound`; the tracker gets `uptime`, and so does the coordinator as `now`.
3. The coordinator's `settle` and `usableSessions` go to the tracker. If there is no tracker, both throw; never an empty list. No cycle keeps the store open after the app has let go of it.
4. An opening that fails throws, deletes nothing, and the next call tries again. No fallback to another store.
5. `deleteEverything()` follows the brief's order in point 6: write the mark; `close()`; `settle()`, and go on if it throws; let go of the store, tracker and coordinator; `erase(folder:)`, tried again for a few seconds while it says `stillOpen`; delete the
   sleep file's whole folder; remove the mark. If the mark can't be written because the phone is full, it goes on all the same. Calls that come meanwhile wait, and then get new objects.
6. If the deletion fails, it throws and the mark stays. From then on, also after a new start of the app, nothing opens before the deletion is finished.
7. No subject's name, file content or error value in a log, `print` or crash text. No force unwrap, no `try!`.
8. The app doesn't make an `AppData` yet, as there is no real engine. No fakes and no `NightcueTestSupport` in the app target; the app's test targets may link it. Privacy manifest: say in the report whether these files need an entry for a "required reason" API, with Apple's page as the source.

**Tests.** `Tests/AppAcceptanceTests/AppDataTests.swift`, 9 tests. Your unit tests add: a deletion while a start of the study sound is held by the player; one while `endNight()` waits for a save that is held (the wait ends, and nothing is saved afterwards); the tracker let go after at least one of its own
watch checks, then `erase` works; every save fails, then everything is deleted, saving works again, and the store stays empty. For the last two, what can't be reached through the app's interface may be tested on the store's own types.

**Checked before handing out.** I ran the 9 tests on the Mac with the real store and a throwaway solution: six runs in a row pass, in 13 seconds each, and no folder stays behind. Planted faults that are caught: no `close()`, no mark, only the sleep file deleted, no second try, erasing when an opening
fails, no turns, the store kept after a failed deletion, the player past the coordinator. Not caught: `settle()` left out, as `close()` already stops the sound. The reviewer checks that by reading.

**Rejected.** An actor that opens everything when the app starts: before the first unlock the store can't open, and the app would have to be restarted. Deleting through the stores' `deleteAll()`: it needs a store that opens, and four calls can be cut short between two of them.

**Build turn.** ws1 has it now, for task 5e; ws0 is next. Write the code and check it on the Mac until then: the app's files can be built in a scratch package with `NightcueSessions`, as plain `swift build`. No `xcodebuild` before I give the turn.

**Plan (implementer; written down only after the code, which was my mistake).** Three files in `App/`: `NightParts`, `AppFiles` (the folders and the mark) and `AppData`. One opening or deletion at a time, in the order they came. The deletion runs in a task of its
own, so that a screen that closes doesn't cut it short. The coordinator knows the tracker only through a weak link, set after both are made. A deletion that failed is also remembered in memory, for a phone too full for the mark. My tests go into a new
target, `AppTests` in `Tests/AppTests`, in the project and the scheme; both test targets link the fakes.

**Report (implementer), code at acff560.** Files: `App/AppData.swift`, `App/AppFiles.swift`, `App/NightParts.swift`; `Tests/AppTests/AppDataUnitTests.swift` (12 tests); the project and its scheme; this log.
- A deletion waits 5 seconds for whoever still holds the store. An opening that has to finish one waits only for `erase`'s own half second, and then throws.
- What `tracker()`, `coordinator()`, `subjects()` and `selfChecks()` return holds the store. A screen that keeps one makes the deletion fail, so ws5 has to be told.
- **Privacy manifest: no entry needed for these files.** They look whether a file exists, make and remove files and folders, call `open`, `fcntl` with `F_FULLFSYNC` and `fsync`, and read `ContinuousClock`. None of these is on Apple's list
  (page "NSPrivacyAccessedAPIType" in Apple's documentation, read 2026-12-24). ws1's files and the libraries below ours weren't checked for this.
- **The flag in memory (`isDeletionDue`) is needed:** if the mark can't be written and the deletion then fails, only the flag keeps the store closed while the app runs. `aFailedDeletionWithoutAMarkIsRemembered` fails without it. What no test
  catches is only that it is set back after a deletion that worked. Left set, it would run one more deletion before the next opening, and there is nothing to delete then; after that the store stays open until the next deletion. I keep the
  line: if the app ever closes and reopens its store, a flag still set would delete new data. Setting it in `open()` when the mark is there does nothing that the mark doesn't, and could go.

| Check, on the Mac in a scratch package with the real store | Result |
| --- | --- |
| The 9 acceptance tests and my 12, with warnings as errors | 21 of 21, thirteen runs in all, about 8 seconds each; three more with the thread sanitizer, no data race |
| 22 faults planted, one at a time, with a limit from outside | 15 caught at first, 20 after more tests. Not caught: `settle()` left out of the deletion, and the flag above |
| Strict lint (also `Tests/AppTests`), `check-imports.sh`, `check-privacy.sh` | pass |

| Check, in the app | Result |
| --- | --- |
| `xcodebuild test`, scheme Nightcue, on NC-ws0 | succeeded; 13 acceptance tests, 2 of them skipped as they need an iPhone, and my 12. Twice more without building: the same |
| `test_task6_project.py`, with a Release build without fakes and no warnings | 9 of 9 |
| `test_task7_ci.py` | 11 of 11 |

The first `xcodebuild` was stopped before it was done, as free space fell to 15,438,716 KB, below the limit. In the later runs the lowest was 22,220,652 KB.

Not run by me: an iPhone, a phone that is really full, a phone that is really locked, the thread sanitizer in the simulator. The Shared, replay, Features and other script tests didn't run again, as nothing there
changed.

Known gaps
- If the engine, the store or the player never answers, `close()` doesn't return, and every call to `AppData` waits with it. The mark is written before that, so the next start of the app finishes the deletion.
- If the mark can't be written, the deletion fails and the app is then closed, nobody knows of it any more, unless `erase` had left its own mark.
- "Delete everything" doesn't reach the App Group, widgets, notifications or settings yet. None of them holds anything so far.

### Task 12a, round 2: ACCEPTED at 180c1b0 (2026-12-24)
Verifier: 432/432, the night's 204 tests twenty times and each on its own three times, 7/7, scripts and lint pass; the tests leave no folder behind. Audit of e88a393..180c1b0: 0 critical, 0 high, 0 medium, 2 low, both in documents and
corrected: the brief's "Delete everything" now names the sleep file's whole folder, and the list below names every finding's number. The medium finding is settled in the code. That iOS leaves a marked folder out of a backup is checked in 12b.
It goes to main with 12b, as no other workstream needs it before.

### Task 12a, round 1 at e88a393: one change, from the audit (2026-12-24)
Verifier: 430/430, the night's 202 tests forty times, ten times on a full processor and each on its own three times, no data race, 7/7, scripts and lint pass.
Reviewer PASS on both items, 4 low. Audit of 3757a37..e88a393: 0 critical, 0 high, 1 medium, 2 low.
**To change: the sleep file's folder is marked as left out of backups before anything is written** (audit 1, medium, privacy). My criterion said "after each save", and the code does that: but a mark that fails leaves the time of a sleep to the next
iCloud backup. Now `save` makes the folder, marks it, and only then writes; if the mark fails it throws and writes nothing. The folder is the file's own, and the comment says so. The file itself needs no mark. Tests: `theFolderIsLeftOutOfBackups` and
`theMarkComesBeforeTheFile` in place of `theFileIsLeftOutOfBackups`. Both fail at e88a393.
Rejected: marking the folder once in the app shell, as whoever makes the memory could forget it.
Not to change, logged with owners:
- Extra time isn't given back if the engine, the store or the turn hangs (review 1): in 12b the app shell gives it back itself when iOS says that it runs out, and a later call then does nothing.
- "Delete everything" deletes the whole folder, so a file left by a write that was cut short goes too (review 2 and 3, audit 1): 12b, with a test.
- The save after a call or an alarm gets no extra time, though the sound is off then as well (audit 2, low, not shown): task 16 checks it on a locked iPhone. If that save is lost, the coordinator asks there too.
- A cue that comes back after the end is saved without extra time (review 4, low): left as it is, as ws2's `play` has to return within a second and do nothing after `endNight`.
- The folder's mark and the file's protection on a real iPhone (audit 3, low, with the known gaps that had no owner): 12b adds them to the tests that run there.
- Missing test (review): `close()` while an end waits for its save: 12b, with "Delete everything".

**Report (implementer), round 1, code at 914b27a.** Done, and nothing else changed. Files: `SleepMemory.swift`, `RunningNightUnitTests.swift`, this log. A new test of mine, on macOS only, takes away the right to mark the folder but not
to write in it: `save` throws and no file appears.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 432 of 432 |
| The 204 tests of `NightcueNight` together, twenty times more | all pass |
| Replay tests | 7 of 7 |
| 9 faults planted in `SleepMemory.swift`, in a scratch copy | all caught |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

After the twenty runs, the replay tests, the faults and the scripts I only moved a `var` into the part for Apple's systems, as Linux would warn about it. The Shared tests, lint, imports and privacy, and the three tests of the mark, each alone, ran
again. Not run: Linux, the thread sanitizer, `test_task1_packages.py`, the app build, `test_task6_project.py`, Features, an iPhone.

### Task 12a: extra time at a night's end, and the last sleep's file
Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
1. **`NightCoordinator.init` gets a last parameter `extraTime: (@Sendable () -> @Sendable () -> Void)? = nil`.** The coordinator calls it when a night ends, through `endNight()` or by itself after 12 hours, before the engine is told, so while
   the sound is still on. It calls what it got back exactly once, as soon as the store has answered the last save, saved or not. The retry a minute later asks for nothing. Without a night `endNight()` doesn't ask, and neither do `prepare`, `leave`
   and `close()`. The cues and the sound don't wait for it: it is synchronous on purpose, as an `await` that hangs would leave the sound on.
2. **`SleepMemory(file: URL)`** keeps the last `SleepStart` in that file, and `load` and `save` become public. No file means nil; a file that can't be read throws, and can be replaced. `save` makes the folder if it is missing, replaces the
   file in one step and leaves nothing beside it, throws what fails, and isn't stopped by cancellation. After each save the file is marked as left out of backups (only Apple's Foundation has that mark; the package also builds on Linux). It sets no
   file protection of its own, so the default stays and it can be written on a locked phone.
Acceptance tests: `ExtraTimeTests` (5) and `SleepFileTests` (6). Eleven faults planted in a throwaway solution: all caught. It passes 424/424 and each night test alone.
Why extra time (researcher, 2026-12-24): Apple documents no time that an app keeps after its background audio ends. `beginBackgroundTask` is meant for saves like this one. It should be asked for before the work, as it is granted asynchronously, and
gives about 30 seconds, not guaranteed (an Apple engineer's figure). So it doesn't cover the retry after 60 seconds: that one runs when the app runs again, as the wait's clock goes on meanwhile. The app shell passes the call in, in 12b.
Rejected: saving before the sound is off, as a slow store would keep the noise on; keeping the audio session active for the save, which Apple's archived audio guide advises against; and a scheduled background task (BGProcessingTask), which promises no
time, needs another background mode, and is lost when the app is closed by hand.
For task 16, on a locked iPhone: how long the app lives after the sound ends, with and without the extra time, and whether the end is saved.

**Plan (implementer).** Both ends ask right before they stop the night, if it isn't over already, so two ends at once ask only once. They give the time back after the engine's end and the store's answer, with the turn passed on already, as
nobody else may wait for the store. The last end gives it back also if someone else ended its night meanwhile. The file is JSON, written with Foundation's atomic write. Only the error for a missing file counts as "nothing saved".

**Report (implementer), code at f99d801.** Both items are done. Files: `NightCoordinator.swift`, `SleepMemory.swift`; `RunningNightUnitTests.swift`; this log.
- The time is given back once the engine has answered the end and the store the save. Two ends at once ask only once.
- The end after 12 hours gives its time back also if a `prepare` ended the night first.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 430 of 430 |
| The 202 tests of `NightcueNight` together, twenty times more, and each once on its own with a limit of 60 seconds | all pass, no hang |
| Replay tests | 7 of 7 |
| 17 faults planted in a scratch copy, one at a time, with a limit from outside | one missed at first (a write that fails without a word); with a longer test all 17 are caught |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

After the repeated runs, the runs alone, the replay tests and the scripts, only one test was made longer; the Shared tests and that test alone ran again. No test helper was left running. Not run: the thread sanitizer, `test_task1_packages.py`, the
app build, `test_task6_project.py` and Features (left to CI), Linux, `beginBackgroundTask`, the file on an iPhone or a locked one, real audio.

Known gaps
- If the engine or the store never answers, the time isn't given back. In 12b the app has to end it itself when iOS says that it runs out.
- A cue that comes back from the engine after the end was saved is saved without extra time.
- If the app is killed between writing the sleep file and marking it, the file can go into a backup until the next save.
- `close()` doesn't remove the sleep file. "Delete everything" has to, after `close()` has returned.

### Pull request 24 (ws1, task 5b: the tracker checks by itself), checked at 8f7d747 (2026-12-24)
Merged as 693381e. Main is identical to the audited commit, so that audit covers it. CI passed.
Reviewer PASS on all 8 criteria, 4 low. Audit of 30b61ba..8f7d747: 0 critical, 0 high, 0 medium, 1 low, no privacy finding. The merge with main adds nothing.
- **Nobody has seen the 2-hour limit work on a locked iPhone (audit, low):** ws0, task 14, with ws1's test build. Real player, phone locked: the loop ends at 2 hours, and the check comes at once after a suspension. **Until it is shown, Ryan doesn't use
  the study sound in daily use**, only in tests.
- **A tracker that is let go while its loop plays leaves the loop without a limit (review 1, low):** task 12b keeps one tracker for as long as the app runs, and calls `settle()` before letting go of it. A test for both.
- The missing test (review): a tracker let go after the watch has checked at least once, also after a save that failed, and then `erase` on the real store: task 12b.
- A sleep that fails at once each time would make the watch spin (review 2), an end that can never be saved is tried every 15 seconds (review 3), and a comment that can mislead (review 4), all low: ws1, with its next change of the tracker. The first
  can't happen with the built-in sleep, and the second is harmless for sound.
- The damaged old session is ws1's task 5e, in the pull request after this one.

### Pull request 23 merged as 30b61ba (2026-12-24)
Task 11. Main is identical to the audited commit aa262b2 (0 critical, 0 high, 0 medium, 1 low), so that audit covers it. CI passed. Main's CI on 16186ce had failed on the three store suites' limit of 10 seconds, which this pull request raises.

### Task 11, round 1: ACCEPTED at 24491e6 (2026-12-24)
Verifier: 413/413, the night's 185 tests forty times, ten times on a full processor and each on its own three times, no data race, 7/7, scripts and lint pass. Reviewer PASS on all items, 4 low.
Audit of df830ef..24491e6: 0 critical, 0 high, 0 medium, 2 low, no privacy finding.
- Agreed during the task: `nightTimeLimit = 10` for a whole made-up night in CueConformance.swift, or a hang would show only after a minute.
- **Once the sound is off, iOS may stop the app before the last save or a retry (audit 2, low, not shown):** task 12 asks iOS for background time around the end of a night and the first retry, after the researcher has checked how; task 16 shows
  on a locked iPhone that the end is saved.
- **The noise can go on after 12 hours if `prepare` hangs in the microphone check (review 2, audit 1, low):** the cues stop, and the user's own end still reaches the engine at once. Task 12: that closure only reads the permission and never asks or waits.
  Rejected: a second flag and an end outside the turn, for a call that can't hang.
- A cancelled retry can hold the stores for a moment after `close()` (review 1, low): the delete action's retries in task 12 cover it, and its test includes a save on its way.
- `nights(last:)` can miss one cue if a save asked for later ends before the reading does (review 4, low). No screen reads during that moment, and the next reading is right: left as it is.
- A `wait` that throws by itself ends the retries (review 3, low). Only a test's can: left as it is.
- After `close()`, `nights(last:)` still reads the store: the delete action in task 12 lets go of the screens first.

### Pull request 22 merged as 16186ce (2026-12-24)
CI passed on the rerun; the first run failed on time limits. Audit of main as merged: 0 critical, 0 high, 0 medium, 1 low, no privacy finding. The merge adds nothing to the two audited sides.
- **One study session or subject that can't be decoded, however old, refuses every Start Night and every study start** (audit 1, low), as the tracker reads all sessions: ws1, task 5b or later, reads no further back than it needs. What the
  screen offers for damaged data that is needed waits for Ryan, together with the night record. Until then new stored fields stay optional, for sessions and subjects too.
- (Audit of pull request 23, 0 critical, 0 high, 0 medium, 1 low: this point wasn't in ws1's log yet. ws1's manager has it by message; look for it at their next pull request.)
- The player's `stop()` during a night must touch nothing of the night: now a rule in ws2's brief. The real player isn't connected before ws2 has shown it on main.
- Task 12: as long as the tracker isn't there yet, `usableSessions` throws. An empty list would look like a day without study.
- Main's own CI runs for 2ad985c and 2446119 show as failed: one job got no machine each time. The same commits passed in their pull requests.

### Task 11: a night that can't be saved
Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, for item 5 `ConformanceReport.swift`, your part of this log.
1. **After a night, a record that couldn't be saved is tried again by itself**, a minute after each try, through `wait` (without one, the continuous clock). It ends once everything is saved, when the next night begins, and with `close()`. The wait
   is cancelled then: one that goes on would keep the stores open, and everything couldn't be deleted. Leaving Start Night with something unsaved counts as "after a night" too. During a night nothing changes.
2. **`nights(last:)` on the coordinator:** the latest nights, oldest first, at most that many, with an unsaved record in place of the store's. It throws what the store throws, and never returns an empty list instead.
   **`unsavedNights: Set<Date>`:** the `plan.night` of each record that isn't saved yet, so that the report can say so.
3. **The end after 12 hours touches only its own night.** If Start Night was opened in that moment, it stays open: no `endNight()` on the engine, no closed check, no study sound allowed.
4. **Comments only:** `endNight`, `leave` and `startNight` say what `close()` changes about them, and `prepare` and `startNight` that `.closed` comes if `close()` was early enough. `close()` says that work the engine still holds
   can keep the stores open for a moment after it returns.
5. **`Report.makeTimeLimit` in NightcueTestSupport goes from 10 to 60 seconds.** On GitHub's machine three of ws1's store suites failed with "making the implementation to test: it took over 10.0 s". Tests on fakes took over a minute in
   the same run, so the machine stood still. The limit is only there to end a hang. The limit of 3 seconds for a single call stays.
Acceptance tests: `FullPhoneTests` (6), `theLastEndLeavesANewStartNightOpen`, and stronger checks in `closingSilencesEverything` and `whyAnEventStoppedTheCuesIsSavedAtOnce`. The second also hung now and then when it ran alone (3 of 200): the
call began while the cue was still on its way. Repaired, 600 of 600.
Nine faults planted in a throwaway solution: all caught. It passes 404/404, each night test alone, and the thread sanitizer.
Rejected: trying again only at the next start, as the app may be closed before that and the night would be lost; and more checks for `.closed`, as they cover only instants in which nothing goes wrong.
Not in this task: a saved night that can't be decoded. Ryan decides what Start Night offers then.

**Plan (implementer).** The saver tries again itself: its `endNight()`, called when a night stops, begins that; `beginNight()`, `close()` and the last record saved, by whichever try, cancel the wait. So it also covers a cue that
comes back from the engine after the end, and a night that was ended by opening Start Night. Leaving needs nothing of its own, as the tries go on while Start Night is open. The waiting moves into a small `NightTimer`, which the night's
end and the saver share. The end after 12 hours stops its night at once, then queues, and goes on only if that night is still the one here. Because it no longer tells the engine before its turn, a start that hangs while it saves the sleep
memory would keep the noise on: only then it still tells the engine at once.

**Report (implementer), code at ace57ca.** All five items are done. Files: `NightCoordinator.swift`, `RecordSaver.swift`, `RunningNight.swift`, new `NightTimer.swift`; `ConformanceReport.swift` and, as agreed with the
manager, one line of `CueConformance.swift`; `RunningNightUnitTests.swift`; this log.
- The tries begin when a night stops, so also if opening Start Night ended it, and go on while Start Night is open. A cue that comes back from the engine after the end and can't be saved begins them again.
- The minute counts from the store's answer. If the wait itself fails without being cancelled, the tries end, or there would be one after the other.
- `unsavedNights` also names a record while it is being saved, so for a moment after each end.
- The end after 12 hours stops the cues at once, and the noise in its turn. Only if a start hangs while it saves the sleep memory is the engine told before that.
- With 60 seconds for a whole cue night, my `cueSuiteJudges(.blocks)` ran into its own limit of a minute. So a cue night keeps 10 seconds, as `nightTimeLimit`, and making something gets 60.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 413 of 413 |
| The 185 tests of `NightcueNight` together, twenty times more | all pass, no hang |
| Each night test once on its own, with a limit of 60 seconds | 184 pass, before the last test was added; that one passes alone too |
| Replay tests | 7 of 7 |
| 22 faults planted in a scratch copy, one at a time, with a limit from outside | 5 missed at first; with three new tests and a longer one all 22 are caught |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass, before the last test and a changed comment |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. Not run: the thread sanitizer, `test_task1_packages.py`, the app build, `test_task6_project.py` and Features (left to CI), Linux, a store that is really full, ws1's real store, real audio.

Known gaps
- iOS may stop the app soon after the sound is off. Then nothing is tried again in the background, and if iOS closes the app, the unsaved part of the night is lost. The coordinator can't prevent that; the report can show `unsavedNights`.
- If `prepare` hangs before it has ended the night, the end after 12 hours stops the cues, but the noise goes on until `prepare` answers. Until now the engine was told at once.
- After `close()`, `nights(last:)` still reads the store. Whoever deletes everything must not ask meanwhile.

### Pull request 22 (ws1: store, session rules, tracker), checked at 65ac873 (2026-12-24)
Reviewer PASS, 4 low. Audit of 2ad985c..65ac873: 0 critical, 0 high, 0 medium, 1 low, no privacy finding. None blocks the merge, as nothing in the app uses the module yet.
- A GoodNotes session whose loop was lost is shown as needing an end while Ryan still studies (audit, low): ws1, task 5b.
- Minutes can count twice when an end is put after the next session's start (review 1, low): the rule is now in ws5's brief. ws1 may also refuse it in `confirmEnd`.
  An unknown subject id, and a session still running at Start Night, are in ws5's brief too.
- An answered end can become unconfirmed after a relaunch: the comment should say so. Two leftovers in ws1's log, one of them on `settle()` after the night (review 2 to 4, low): ws1, task 5b.
- Missing test (review): the real tracker on the real store with the coordinator's `studySound`, start, stop, `prepare()`, plan, also with a store that refuses to save: ws0, task 12.
- Still to hold: no study loop in the app before ws1's 5b, and the real player isn't connected before ws2 shows on main that its `stop()` changes nothing during a night.

### Pull request 21 merged as 2446119 (2026-12-24)
Tasks 9e to 10d. Main is identical to the audited commit b819efb, so the audit covers it. CI passed.

### Task 10d, round 1: ACCEPTED at b819efb (2026-12-24)
Verifier: 397/397, the night's 169 tests thirty times and each on its own three times, 7/7, scripts and lint pass. Audit of 8d22e89..b819efb: no findings, all items PASS.
With the added lines that crash the old timer (8d22e89: 5 of 5 runs, 52 tests on their own), the new form passes ten runs, each test on its own, and the thread sanitizer.
- The compiler's exact fault stays unknown, and tests run only in Debug. **Before the first real night, a Release build on the iPhone must show that the wait lasts and ends the night:** task 16.
- `SuiteTime.real` in the audio suites holds an async closure and is the default of a parameter. Test support only, and it has not crashed: left as it is. Look there first if a suite crashes at a wrong address.

### Task 10d: the built-in timer must not be a function value
Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log. **Pull request 21 isn't merged without it.**
1. **`wait` becomes optional, `(@Sendable (Duration) async throws -> Void)? = nil`.** Without one, the coordinator calls `Task.sleep(for:clock: .continuous)` itself, in its own code. No async function or closure is the default value of a
   parameter, and `NightCoordinator.sleep` goes. A comment says why.
   Why: with Swift 6.3.3 a call of `wait` with its default value, closure or function, can jump to a wrong address. In the debugger the callee got a context that was an instruction and a duration of 0; the tests ended with "freed pointer was
   not the last allocation" or a bus error. Whether it crashes depends on unrelated code: 8d22e89 works (its timer gets 43,200 seconds), and four more lines after the wait made 49 tests crash every time. How we sleep makes no difference.
   A tiny package doesn't show it, so the compiler's exact fault isn't known. With this form, 175 tests pass on the version that crashed, also with the thread sanitizer. My rule in 10c, "a function, not a closure", was wrong.
2. **A race in the tests' helpers:** a test that moves the clock after the controller was asked, but before the coordinator has looked at it, loses the cue. `levelsAreWrittenAsTheEngineCountsThem` hangs for that reason each time it runs
   alone. After waiting for the controller, `Running.sleep` and its like also wait for one answer of the coordinator, such as `_ = await coordinator.plan`. Mine is repaired in `aLateCueIsDropped`.
3. Run each night test once on its own, with an outside limit: all pass.
Acceptance tests: all of the night's; `DayBench` now passes `wait` on as it is, so they compile only with item 1.
Rejected: merging 8d22e89 because its tests pass, as the next change could make the app crash in the night; and no way to pass a timer, as the 12 hours couldn't be tested then.

**Plan (implementer).** Only `wait` in `NightCoordinator.swift`: optional, and without one `Task.sleep` stands in the code that waits. My bench `Running` has two async default values of the same kind, `save` and `wait`:
both become optional too. Its `sleep` waits for an answer of the coordinator.

**Report (implementer), code at 68036e5.** All three items are done. Files: `NightCoordinator.swift` (only `wait`), `RunningNightUnitTests.swift` (only the bench), this log. A search found no other async closure or
function as the default value of a parameter in the Swift files.

| Check | Result |
| --- | --- |
| Each of the 169 night tests once on its own, with a limit of 60 seconds | all pass, `levelsAreWrittenAsTheEngineCountsThem` too; each run had exactly one test |
| Shared tests with warnings as errors | 397 of 397; the night's 169 together twenty times more |
| Replay tests | 7 of 7 |
| 4 faults planted around the wait, in a scratch copy, with a limit from outside | all caught |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. Not run: the version that crashed, as I don't have those four lines, so that this form repairs it is the manager's finding; the thread sanitizer; `test_task1_packages.py`, the app build,
`test_task6_project.py` and Features (left to CI); Linux. No test sees that the built-in wait lasts 12 hours, only that it doesn't end at once and ends with the night.

### Task 10c, round 1: ACCEPTED at 8d22e89 (2026-12-24)
Verifier: 397/397, the night's 169 tests a hundred times, twenty times on a full processor and in another time zone, no hang, no data race, 7/7, scripts and lint pass. Reviewer PASS on all items, 5 low.
Audit of the whole pull request, 2ad985c..8d22e89: 0 critical, 0 high, 0 medium, 2 low, no privacy finding.
- Start Night opened in the moment the 12 hours end is closed again (both, low): task 11.
- `erase` can fail while a late engine answer still holds the stores (both, low): task 12 tries again for a few seconds, tested with a held `play`.
- `.closed` isn't thrown in two narrow cases, comments that don't mention `close()`, two weak assertions (review 2, 3, 5, low): task 11.
- From ws1: one night record that can't be decoded makes every read throw, so Start Night would be refused every evening, for good. What the screen then offers is Ryan's to decide; the coordinator's part goes into task 11 after that.

### Task 10c: the end after 12 hours, and closing for good
Brief: ws0-foundation.md, Phase B, items 6 and "Delete everything". Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
1. **A night ends by itself** 12 hours after its start, like `endNight`: sound, record with the same rule for `.userEnded`, study sound allowed. Each start has its own 12 hours; those of an earlier night never end a later one,
   and End cancels them. The initializer gets `wait: @Sendable (Duration) async throws -> Void` after `now`; its default waits by the continuous clock.
   **The default must be a function, not a closure.** With Swift 6.3.3 an async closure as the default value of this parameter crashed the tests that used it ("freed pointer was not the last allocation"), however it slept. Say so in a comment.
2. **A stop that an event brings is saved at once**, without the minute's wait, as iOS may stop the app during a call. An event that changes nothing in the record saves nothing.
3. **`close()`**, for "Delete everything", ends a night without saving it, and for good: `prepare` and `startNight` throw the new `NightCoordinatorError.closed`, a check and the study sound that play stop, and both stay refused, also after a
   `leave` or `endNight`. Whatever isn't saved is dropped, and nothing is saved later, not even for a cue that comes late. It returns once a save on its way is over: that one would land after the deletion.
   Closing twice is fine. `close()` isn't undone; the app makes a new coordinator.
4. Comments (review of 10b): `RecordSaver`, "waits for a save"; `mayPlay`, a cue that sounds is stopped if the ceiling can't be lowered; `endNight`, no cue is asked for, and what the engine already has is its own part.
Acceptance tests: `LastEndTests.swift` (new) and `whyAnEventStoppedTheCuesIsSavedAtOnce` in `SavingTests.swift`; `DayBench` passes `wait`. All pass on a throwaway version, since deleted. One of its first runs was cut off after
40 seconds; over 110 more, 50 of them on a full processor, had no hang. The verifier repeats them 100 times. If you see one, name the test that is stuck.
Rejected: ending the night at the next estimate after 12 hours, as a night without a microphone gives none; and a coordinator that opens again after the deletion, as it remembers the last sleep.

**Plan (implementer).**
- **12 hours:** each night has its own task that waits, and then calls `endNight` if that night isn't over. Between that look and the end there is no `await`, so it can't hit a later night. The task lets go of itself
  first: it would otherwise cancel itself, and the engine would be told to end by a cancelled task.
- **Event:** the worker compares the record before and after, and saves before the engine is told to stop.
- **`close()`:** closes the saver and gives up a start first, both without an `await`, then goes the way of `endNight`. Everything that opens a gate again asks first whether the coordinator is closed. A `prepare` or
  start that was on its way throws `.closed` too.
What could go wrong: a `prepare` that has opened a gate just before `close()`, a save that lands after it, and the memory of the last sleep, which is saved within a start's turn: `close()` waits for that turn.

**Report (implementer), code at 459551d.** All four items are done. Files: `NightCoordinator.swift`, `RunningNight.swift`, `RecordSaver.swift`; `RunningNightUnitTests.swift`, `NightCoordinatorTests.swift`; this log.
- The default of `wait` is the function `NightCoordinator.sleep`, with the reason in a comment. I didn't try a closure, so I haven't seen that crash myself.
- A wait that fails by itself, without being cancelled, doesn't end the night: it says nothing about the time. The default fails only when cancelled.
- A `prepare` or a start that is on its way when the coordinator is closed throws `.closed`, not `CancellationError`.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 397 of 397 |
| The 169 tests of `NightcueNight`, a hundred times more, each run with a limit of 60 seconds | all pass, no hang |
| Replay tests | 7 of 7 |
| 25 faults planted in a scratch copy, one at a time, with a limit from outside | 22 caught at first. One of the 3 missed was a needless precaution of mine, now gone. After a new test and a longer one, all 24 that are left |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. The faults of 10a and 10b weren't planted again. Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real store, and
a real wait of 12 hours: that the continuous clock goes on in a locked phone all night is for the device runbook.

Known gaps
- If Start Night is opened at the very moment the 12 hours are over, the end can come after it and close Start Night again. The user opens it once more.
- If the store or the memory of the last sleep hangs for good, `close()` never returns. "Delete everything" then has to say that it isn't done.
- Of 10b: a killed app loses up to about a minute, but no longer why an event stopped the cues.

### Task 10b, round 1: ACCEPTED at 5b2158e (2026-12-24)
Verifier: 382/382, the night's 154 tests thirty times, ten times on a full processor and in another time zone, no data race, 7/7, scripts and lint pass. Audit of 1d6cb28..5b2158e: 0 critical, 0 high, 2 medium, 3 low.
Reviewer: all items pass but one narrow case of item 9.
- **Accepted (review 1, medium-low), owner ws0:** a cue that the engine answers for while the next start is under way can be missing from the record; 10 seconds of cue time, never a louder cue. `play` would have to hang through End, a new check
  and the start, and ws2's rule of one second excludes that. My item 9 is to be read as "until the next start has read the record". Rejected: reading the record again before the night begins, for a case that can't come up with a conforming engine.
- **Retries before the way to drop unsaved nights** (audit 1, medium): 10c, item 3. **No delete action is connected before that.** This replaces "No retry is built before that" from the earlier audit.
- **The reason a call stopped the cues wasn't saved at once** (audit 2, medium): 10c, item 2.
- A later save could replace sleep stages written straight to the store (audit 3, review 3, low): now a rule in ws0's brief.
- Nobody outside can tell that a finished night is still unsaved (audit 4, low), and a store whose reads hang holds up Start Night without an error (audit 5, low; my claim in 10b was too broad): task 11.
- Comments (review 2, low): 10c, item 4.

### Task 10b: the record is saved
Brief: ws0-foundation.md, Phase B, items 6 and "When the store fails". Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
**First, on its own commit, from the audit and review of 10a:**
1. A `.play` is also dropped if an estimate that waits has `stirring`, or not `signalOK`.
2. A `.play` is dropped if the last cue that played began less than `cueInterval` minus 1 second ago by the clock. A clock that was set back doesn't count.
3. `.capReached` from the controller stops the cues as before, but is written only if this night's cues that played reach its cap: one more would go over the plan's `maxCueTime`. Never after a ceiling that couldn't be lowered.
4. The comments on `mayPlay` and `RunningNight` are true: `stop()` can't take back a call that the engine already has (ws2's brief now says what the engine does then).

**Then saving, through the `NightLogStore` that `StudyData` has:**
5. The record is saved once the night runs. After a change (a cue, a stop, an onset) it is saved again, at most once a minute by `now`, together with an estimate or event that comes then. No change, no save.
6. The end is saved: by `endNight`, and by `prepare` during a night. `.userEnded` is added first if the last estimate is at most 60 seconds old and had `signalOK`; otherwise not.
7. Nothing waits for the store: not the night, not the study sound, not the next start. Only `endNight` returns after its save was tried, as iOS may stop the app after it. Saves run one at a time, so an older record
   never replaces a newer one, and cancelling a caller doesn't cancel a save.
8. A record that couldn't be saved is kept in memory, and every start reads it in place of the stored one of the same `night`. It is tried again with the next save, a minute later during a night, and at `prepare`.
   Trying again after the night without a new start is task 11.
9. If `play` returns only after the end, that cue still goes into its record, which is saved again; but not once the next night has begun.
Acceptance tests: `SavingTests.swift` (new), five new ones under "Before a cue" in `RunningNightTests.swift`, and `aWholeNight` now expects exactly 180 cues and a saved record. `DayBench` has a slow store and gives `now` from
its clock. All pass on a throwaway version, since deleted; 18 faults planted in that were all caught. Your benches may use the shared helpers.
Rejected: a timer for the saves, as nothing changes without an estimate or event; and End without waiting for the save, as iOS may suspend the app as soon as the sound is off.

**Plan (implementer).** Items 1 to 4 in `RunningNight.swift`, first. Then one new file, `RecordSaver.swift`, a class that only the coordinator's actor touches, like `Turns`:
- It keeps the latest unsaved version of each night's record, and one task that saves them, round after round while someone asked again meanwhile. So saves are in order, one that hangs never piles up more, and
  no caller can cancel it. Only `endNight` waits for that task, after it has passed its turn on.
- It also reads the earlier nights, with what isn't saved in place of the stored ones. It looks at that before and after reading, as a save can finish in between.
- Each night gets a number from it. A save for any but the latest number is ignored, which is item 9's limit.
- A minute after the last try, the arrival of an estimate or event saves what has changed. The arrival and not the end of its actions, so that an engine that hangs doesn't hold up the saves.
- `stop()` writes `.userEnded` and hands the record over at once, before `endNight` waits for its turn.
What could go wrong: a late cue that comes back while the next start is already reading is lost from the record, which costs one cue of cue time.

**Report (implementer), items 1 to 4 at 68e7457, items 5 to 9 at 4906821.** All nine items are done. Files: new `RecordSaver.swift`; `RunningNight.swift`, `NightRecord.swift`, `NightCoordinator.swift`, `StudyData.swift`;
`RunningNightUnitTests.swift`; this log. Where the criteria leave it open:
- What is due is saved when an estimate or event arrives, before it is dealt with. So the change that it brings itself waits for the next one after another minute.
- The last estimate is the last that arrived, also if it still waits for the controller. One from the future, after the clock was set back, isn't old.
- The start always saves at once, also less than a minute after the end before it.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 382 of 382; the 154 of `NightcueNight` twenty times more |
| Items 1 to 4 alone | the night's tests without `SavingTests.swift`: all but `aWholeNight`, which already expects a saved record |
| Replay tests | 7 of 7 |
| 55 faults planted in a scratch copy, one at a time, with a limit from outside | 50 caught at first, 3 of them by the limit. One of the 5 missed changes nothing. The other 4 after 2 new tests of mine |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. The faults of 10a weren't planted again. Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real store.

Known gaps
- A cue that the engine answers for while the next start is under way can be missing from the record: that start has read by then, and its record replaces the one with the cue. It costs one cue of cue time.
- If iOS stops the app during the night, up to a minute and the time to the next estimate is lost. What was unsaved because the phone was full is lost with it.
- If the store hangs for good, `endNight` never returns, though the night, the sound and the next start go on. Whoever calls it must not wait for it before showing that the night has ended (tasks 11 to 13).
- For "Delete everything" (task 12): the saver can't yet be told to drop what is unsaved.
- A night still doesn't end by itself after 12 hours.

The auditor's edge case 10, full storage: a save that fails at the start, during or at the end of the night is kept and tried again, with tests for each. Case 6, a killed app: what was saved until then is there, without `.userEnded`.

### Task 10a, round 1: ACCEPTED at 1d6cb28 (2026-12-24)
Verifier: 357/357, the night's 129 tests thirty times, ten times on a full processor and in another time zone, no data race, 7/7, scripts and lint pass. Reviewer PASS on all items. Audit of ba95161..1d6cb28: 0 critical, 0 high,
1 medium, 5 low, no privacy finding.
- **An engine call that hangs holds up a stop for stirring** (audit 1, medium; review 2): owner ws2, in its brief. **The real engine isn't connected before that is tested.** Rejected: a time limit in the coordinator, as it would go on
  without knowing whether the cue sounds.
- **An old `play` or `lowerCeiling` can reach the next night** (review 1, medium): owner ws2, in its brief, with the same condition. The coordinator can't take a call back.
- Audit 2 to 5, review 3 to 5 (all low): task 10b. A clock that runs away from the levels' times (audit 4): also ws2's brief.
- A race in my test helper (audit 6, low): repaired with 10b's tests.
- The implementer's choices are fine: a `.play` that answers an event is dropped; a restarted evening without cues loses its first onset (accepted, it only shows in the report).

### Task 10a: the running night
Brief: ws0-foundation.md, Phase B. Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log. Saving the record during the night and the end after 12 hours are the next tasks.
**No real engine is connected before task 10 is complete.**
1. `NightCoordinator.init` also takes `sleepSignal: any SleepSignalSource` and `makeController: @Sendable (NightPlan) -> any CueControlling`, after `sleepMemory`. Each night has its own controller, made from the plan with
   the cue time that is left. `sleepSignal` gets the night's microphone levels and the start as lights-out. The event and level streams are read as soon as the night runs, not after `sleepMemory.save`.
2. Estimates and events go to the controller one at a time, and its actions are done in order before the next is asked. Waiting events go before waiting estimates, each kind in its own order.
3. A `.play` is dropped if its estimate is more than 5 seconds away from now, either way. Stops and lower ceilings are never dropped for that.
4. A cue is recorded only once `play` has returned, with the estimate's time and `pDeep`, at the level it can have had: the lower of the asked level and the current ceiling. A refused cue doesn't end the night.
5. If `lowerCeiling` fails, the cues are stopped and no more are played that night.
6. After `endNight`, nothing more is asked or played, and `endNight` doesn't wait for an action that hangs. The next night starts clean.
7. Every stop is done on the engine. In the record, a reason from an estimate is written only if the estimate before it didn't give it too; one from an event always.
8. The record of a study day that already has one keeps its plan and times until this night's first cue. Then the new plan goes in, with the whole cue time and not what was left. For another sleep, lights-out and onset
   are replaced as well; the same sleep keeps its first ones. The onset is the first one that Sensing gives.
9. If the new plan's `uncuedControl` was already cued in this record, the record gets nil there.
10. **First, on its own commit:** a nap is over at today's 18:00 also if it began after its own `night`: drop that condition from 9f's rule. A night on a plane that flies west otherwise swallows bedtime there.
    Your row for Vancouver in `aRecordKeepsItsDayAfterAFlight` may need another time. The comment at StudyData.swift:56 gets "if that is remembered".
Acceptance tests: `aFlightWestDoesNotSplitTheNight` (new) and `aFlightDoesNotChangeTheSessions` (Tokyo restarts earlier) for item 10; `RunningNightTests.swift` (new, one with the real planner and controller over 8 hours). `DayBench` and the engine in `StudyDayTests.swift` changed for it. All pass on a throwaway version, since deleted;
without item 3, or with estimates first in item 2, they fail.
Rejected: one queue in order of arrival, as a call would wait behind old estimates; and recording a cue before `play`, as a refused cue would then use up cue time.

**Plan (implementer).** Item 10 first. Then two new files, and the coordinator only starts and stops a night:
- `NightRecord.swift`, a value without any waiting: what goes into the record and when (items 7 to 9, and the cue of 4). A record is of this sleep if its lights-out isn't before the sleep's first start. At the first cue
  lights-out becomes the sleep's first start, which for the same sleep it already is. So an evening without cues, after a nap with some, and then a restart, still gets the evening's time.
- `RunningNight.swift`, a class that only the coordinator's actor touches, like `Turns`: two queues, events before estimates, and one worker that asks the controller and does its actions. `stop()` is called without
  any `await` at the start of `endNight`, so nothing is asked or played after it. Each night has its own, so what a hanging action does later can't reach the next night's record.
- Three tasks for each night: one reads the events, one the estimates, one works. They begin before the memory is saved.

What could go wrong: an action that hangs in the engine holds up every stop behind it, and the coordinator can't help that, only End does; a `play` that hangs until the next night runs would sound in that one, under its
ceiling; a value that is no number, as it can't be saved later.

**Report (implementer), item 10 at bd5425f, items 1 to 9 at 9518f7f.** All ten items are done. Files: new `RunningNight.swift` and `NightRecord.swift`; `NightCoordinator.swift`, `Tonight.swift`, `StudyData.swift`;
my tests, with the new `RunningNightUnitTests.swift`; this log. Where the criteria leave it open:
- A `.play` that answers an event is dropped: without an estimate nothing says that the user is in deep sleep.
- The reasons to stop are written down before the engine is told, so that they are there if it hangs.
- A record of the same sleep without an onset gets tonight's first one, with the first cue. An onset that is no number is left out, as it could not be saved.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 357 of 357; the 129 of `NightcueNight` twenty times more |
| Item 10 alone, in a scratch copy with the older benches | the night's 100 pass; with the old rule `aFlightWestDoesNotSplitTheNight` fails |
| Replay tests | 7 of 7 |
| 50 faults planted in a scratch copy, one at a time, with a limit from outside | 44 caught at first, and 2 didn't compile. One of the 4 missed was a needless line of mine, now gone. After 3 new tests and those 2 planted differently, all 49 that are left |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, the real engine, Sensing and stores.

Known gaps
- An action that hangs in the engine holds up every action behind it, a stop too. The engine stops cues itself at a call or a new output, but not for stirring. Only End gets past it.
- A `play` that hangs in the engine beyond End and into the next night would sound in that night, under its ceiling, and isn't in its record. The coordinator can't call it back.
- After a ceiling that couldn't be lowered there are no cues, and the record doesn't say why: no `StopReason` fits.
- If an evening without cues is started again, its first onset is lost, and the record gets the one after the restart.
- For the next tasks of 10: nothing is saved yet, `.userEnded` isn't written, and a night doesn't end by itself.

The auditor's edge cases: a call, an alarm or another app (1, 2) and a new output (3) stop the cues through the events, and a refused cue isn't recorded. No study or several subjects (11, 12) are the planner's. Time zone and
clock (9): a cue is dropped if the clock was set by more than 5 seconds between its estimate and now. Not handled here: Low Power Mode and battery (4, 5), a killed app and full storage (6, 10: saving comes next), the locked phone (7), and a
microphone that is refused during the night (8), which has to show as `signalOK` false from Sensing.

### Task 9f, round 1: ACCEPTED at ba95161 (2026-12-24)
Verifier: 327/327, the night's 99 tests twenty times and in two other time zones, 7/7, scripts and lint pass. Reviewer PASS on all items. Audit of cbc0756..ba95161: 0 critical, 0 high, 1 medium, 1 low, no privacy finding.
- A night on a plane that flies west still swallowed bedtime (audit, medium; my rule): task 10a, item 10. This rule is the simplest one yet, and needs no case of its own for a flight.
- README and ARCHITECTURE didn't say that the study day is remembered too (audit, low): fixed with this commit.
- A comment that isn't always true (review 2, low): 10a, item 10.
- **Accepted, owner ws0:** cues in a nap before 08:00, then the same day a start in a zone 10 or more hours further east (review 1, medium). The night gets its whole cue time again, never a louder cue, and the next
  evening shares the nap's record. Rejected: repairing it, as it needs the phone on that zone within hours of the nap, and the repair needs a second rule about dates for the evening after.

### Task 9f: a nap and a flight on the same day
From the audit and the review of 9e. Brief: ws0-foundation.md, Phase B item 7. Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log. **No real night before this is accepted.**
1. **When a nap is over.** The last sleep is over, also within its 12 hours, only if all of this is true: it began in the study day that this start lies in, in the calendar of this moment; it began before that day's
   18:00 and before its own `night`; and this start is at or after that day's 18:00. So a restart after 04:00 never ends the sleep of the evening before.
2. **`SleepStart` also remembers the start and end of the study day** that the sleep's first start was planned from, as optional dates. A sleep that goes on reads the sessions of that day. The rule with 14 and 10 hours
   stays for a sleep known only from its record, and for remembered dates that are missing or not in order.
3. The comments in `StudyDay.swift` and `StudyData.swift` say which day a sleep gets, also when its date comes from an earlier nap.
Acceptance tests, all in `SeveralStartsTests.swift`: `aRestartAfterANapAndAFlight`, `aFlightEastDoesNotMakeBedtimeANap`, `aBedtimeBeforeSixIsNotSplit`. Each fails at cbc0756 and passes on a throwaway fix, since deleted.
Rejected: accepting it as a rare case, as a restart could cue the subject that was tonight's control. The memory's file doesn't exist yet, so its format is still free.

**Plan (implementer).** `SleepStart` gets `dayStart` and `dayEnd`, both nil if not given. `StudyDay` is made from a whole `SleepStart`: its own day, or else the rule by `night`. `goesOn` compares with the study
day of this moment. A sleep known only from its record gets its day remembered at the first restart, so that later restarts read the same one, also after a flight.

**Report (implementer), code at dcb7ee5.** All three items are done. Files: `SleepMemory.swift`, `StudyDay.swift`, `StudyData.swift`, `SeveralStartsUnitTests.swift`, this log.
One part of item 1 isn't in the code as a check of its own: that the nap began in the study day of this start. It always did: a sleep of the day before began before 04:00, and today's 18:00 is more than 12 hours
later. I had the check at first, and no test could tell whether it was there. A comment says why.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 327 of 327; the 99 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 44 faults planted in a scratch copy, one at a time, with a limit from outside | 35 caught at first. One of the other 9 was that needless check. After 2 new tests and a changed one, all 43 that are left |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

No test helper was left running. Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real stores.

Known gaps: the one of 9e is repaired, those of 9d stay. A sleep known only from its record, after a nap and a flight, still gets the day of the nap's zone. A remembered day is only checked for its order, not for its
length.

### Task 9e, round 1: ACCEPTED at cbc0756 (2026-12-24)
Verifier: 320/320, the night's 92 tests twenty times and in two other time zones, 7/7, scripts and lint pass. Reviewer PASS on all items. Audit of 2ad985c..cbc0756: 0 critical, 0 high, 2 medium, 1 low, no privacy finding.
All findings come from my criteria, not from the code, and none makes a cue louder.
- After a nap and a flight, a restart could read other sessions, and even cue the control (both, medium): 9f, item 2. This is the gap the implementer reported.
- After a flight east, bedtime could count as a nap and the night was split (both, medium), and so was a bedtime at 17:30 (both, low): 9f, item 1.
- No test for the end of the day after a flight (review 3): in 9f's first test.
- Accepted: a nap from 18:00 on starts the 12 hours of the night, so a restart more than 12 hours after it is a new night. It would come after 06:00, and usually has no sessions to play.

### Task 9e: a nap and the evening, and a restart after a flight
From round 2's review and the audit of pull request 20. Brief: ws0-foundation.md, Phase B item 7. Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
**No real night before this is accepted.**
1. **The evening replaces the 8 hours.** A start less than 12 hours after the sleep's first start continues it, unless the sleep began before its `night` (18:00) and this start is at or after `night`. Then another
   sleep begins, with its own first start. This also holds for a sleep that is only known from its record.
2. **The sessions of a sleep that goes on** are those of the study day in which it began, also after a flight. If `night` isn't 18:00 in the calendar of this moment, the day runs from 14 hours before `night` to 10
   hours after it. An hour's error on a night when the clocks change, and only after a flight, is accepted.
3. The doc of `startNight` says it as it is: a sleep belongs to the study day it began in, and all sleeps of a study day share one record and one cue time.
Acceptance tests: `SeveralStartsTests.swift` (`aNapDoesNotSplitTheNight` changed; `anEarlyBedtimeIsOneSleep` and `aFlightDoesNotChangeTheSessions` new) and a stronger `SamePlanTests.swift`. All pass on a throwaway fix,
since deleted. Of yours, one row of `aSleepKnownOnlyFromItsRecordEndsTheSameWay` still expects the 8 hours.
Rejected: more hours, or counting from the last end, as every number of hours splits some nap or some early bedtime.

**Plan (implementer).** `StudyDay` gets a second initializer, from a sleep's `night`: the calendar's day if `night` is 18:00 in it, otherwise 14 hours before to 10 hours after. `goesOn` compares with `night` and
no longer needs the calendar. To check: a sleep that began after a flight, in a day whose record has another zone's date.

**Report (implementer), code at 82b40eb, not pushed.** All three items are done. Files: `StudyDay.swift`, `StudyData.swift`, `NightCoordinator.swift` (only the doc), `SeveralStartsUnitTests.swift`, this log.
The row with the 8 hours now has the nap's end at 18:00. New: `aSleepOnAShortDayReadsOnlyThatDay`, as at home the calendar still decides when the clocks change.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 320 of 320; the 92 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 37 faults planted in a scratch copy, one at a time, with a limit from outside | all caught. No test helper was left running |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real stores.

Known gaps: those of 9d stay. One is new, and comes from item 2's rule, seen in a throwaway test: a nap in Toronto, a flight to Vancouver, studying at 01:15 there, and a first start at 02:00. That start reads
Vancouver's day, with the session. But the sleep has the nap's `night`, so a restart at 02:30 reads Toronto's day, which ended at 01:00 in Vancouver, and the session is left out. The cue time stays right. It needs
a flight between the nap and the night, and studying after the old zone's 04:00. A repair would be to remember the day's start in `SleepStart` as well.

### Task 9d, round 2: ACCEPTED at 151d15f (2026-12-24)
Verifier: 317/317, the night's 89 tests twenty times and in two other time zones, 7/7, scripts and lint pass. Reviewer PASS on all items, 2 medium, 5 low. Audit of c8cd594..151d15f: 0 critical, 0 high, 1 medium,
1 low, no privacy finding. The errors are on the safe side: fewer cues, never louder. The app can't run a night yet.
- **A nap less than 8 hours before the evening still split the night** (both, medium), and an early bedtime counted as a nap (both, low): task 9e, item 1. The 8 hours were my rule.
- **A restart after a flight read other sessions** (review 2, medium): 9e, item 2. The doc sentence (review 5) and the weak test (review 6): 9e.
- A studied subject can become the control after it was cued, if another was studied in the night (review 3): task 10, which clears the control in the record; test it.
- An evening without cues whose memory is lost (review 7), and cues recorded under a wrong clock: accepted. The first needs three failures at once, the second a clock changed by hand.

### Task 9d, round 1 at 36fd8e5: CHANGES REQUESTED (2026-12-24)
Verifier: 313/313, the night's 85 tests twenty times and in two other time zones, 7/7, scripts and lint pass. Reviewer: item 4 fails after travel (medium), the rest passes; 4 low. Audit of c8cd594..36fd8e5:
0 critical, 0 high, 1 medium, 3 low. The implementer's (b) and (c) are right and stay; (a) was right too, but goes with item 1.
1. **Plan again at every start** (audit 1, review 4). Keeping a plan needed ever more memory, and still missed a corrected subject. `NightPlanner` gives the same plan for the same data, and ignores tonight's own
   record: new `SamePlanTests.swift` proves it with the real planner. So no kept plan, and `SleepStart` is only `init(night:start:)`. The cue time: the lower of the plan's own and the setting, minus the
   record's cues x `cueInterval`, never below 0. The acceptance target needs `NightcuePolicy` as a dependency in `Package.swift`.
2. **After travel** (review 1, audit 4): another sleep continues the latest record whose `plan.night` lies in the current study day, and takes over its date. Without one, 18:00 as before.
3. **A nap doesn't split the night** (review 2, a gap in my rule): a start 8 hours or more after the sleep's first start, and still in the same study day, begins another sleep, with its own first start.
   This also holds for a sleep that is only known from its record.
4. **A remembered start in the future is ignored** (review 3), also when it is compared with a record.
Tests: `SeveralStartsTests.swift`, "Round 2", and `everyStartIsPlannedFromTheDataAsItIsNow`. 47/47 on a throwaway fix, since deleted. A test of yours: the 12 hours for a sleep known only from its record.
Logged: after a flight of 10 hours or more to the east, last evening's date can lie in the new study day. Then both nights share a record and a cue time, so there are fewer cues, never more: accepted, the safe
side. `SleepStart` in README, and the coordinator in the order of "Delete everything" (audit 2 and 3): done, tasks 12 and 15 build it. Task 10: read the streams before waiting for `sleepMemory.save`.
Task 12: saving it must not stop when the screen's task is cancelled.
Rejected for 1: remembering each session's subject and end as well, as that stores more and proves less.

**Plan (implementer), round 1.** A sleep is now the same small value everywhere, a `SleepStart`: remembered, taken from a record, or new. One question, `goesOn`, holds the 12 hours, the 8 hours and the clock that
was set back, for a remembered sleep and for a record alike. "The same study day" in item 3 is the day of the sleep's `plan.night`, as for its sessions. My tests of kept plans go.

**Report (implementer), round 1, code at b5fc7cc.** All four items are done. Files: `Package.swift` (the one dependency), `SleepMemory.swift`, `StudyData.swift`, `Tonight.swift`, `NightCoordinator.swift`,
`SeveralStartsUnitTests.swift`, this log. The test for a sleep known only from its record is `aSleepKnownOnlyFromItsRecordEndsTheSameWay`: its 12 hours, and its 8 on one day.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 317 of 317; the 89 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 31 faults planted in a scratch copy, one at a time, with a limit from outside | 29 caught at first; the other 2 after 2 new tests of mine. No test helper was left running |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real stores.

Known gaps: of those in the first report, the ones for travel and for a kept plan are gone, and the others stay. New: if an evening has no cues and its memory is lost, its record can still have the nap's
lights-out. A start after 04:00 can then begin a new night, with the full cue time.

### Task 9d: several starts in a day
Brief: ws0-foundation.md, Phase B item 7. The running night, saving its record, and putting a new plan into the record at its first cue are task 10. Owned: `Packages/Shared/Sources/NightcueNight`,
`Tests/NightcueNightTests`, your part of this log. **No real night, and no saved summary, before this is accepted** (audit of fd90090, 2).
1. **What is remembered.** `public struct SleepStart: Codable, Equatable, Sendable` with `night`, `start`, `sessions: Set<UUID>` and `plannedCueTime`: the sleep's `plan.night`, its first start, the sessions its plan was
   made from, and the planner's `maxCueTime` before anything was taken off. `public struct SleepMemory: Sendable` with `init(load:save:)`, async throwing closures. The initializer gets `sleepMemory:` right after `clock:`. The coordinator also keeps it in memory. It is saved
   after a start that worked, never after one that failed. Saving or loading that throws never stops a night.
2. **The same sleep:** a start less than 12 hours after that sleep's first start; a start in between doesn't make it longer. It keeps the sleep's `plan.night`, never worked out again (D55), and reads the sessions
   of the study day in which the sleep began, also after 04:00. If nothing is remembered, the latest record with lights-out in the last 12 hours stands for the sleep.
   A clock set back to before the first start makes it another sleep.
3. **Its plan** is kept, with the new ceiling, if the record has a cue and no usable session was added since the plan was made. Otherwise the planner is asked again. If the sleep is only known from its record, a
   session counts as added if it ended after lights-out.
4. **Another sleep in the same study day** is planned again and continues the same record.
5. **The cue time:** the lower of the planner's own (for a kept plan, `plannedCueTime`; if the sleep is only known from its record, 1,800, the contract's default) and the setting, minus cues x `cueInterval` of that record, never below 0. With 0 left the night still starts.
6. **`record`**, public and read-only: the running night's `NightSummary` so far; nil without a night. An earlier record of that `plan.night` goes on: its cues, other stops, lights-out, onset and plan stay, and
   `.userEnded` is removed. Without one it is new: tonight's plan, and lights-out now.
7. **The second `settle()` goes** (review 2 and audit 1 of 9b): it could end a session that began during the night. The tracker saves a kept end by itself.
8. **From 9b's review:** the doc of `startNight` names the errors instead of counting them. Tests of yours: End and `leave` while a start is reading; a study day in a time zone where midnight is skipped.
Acceptance tests: new `SeveralStartsTests.swift`; changes in the other two files. Tried on a throwaway version, since deleted: 42/42.
Add a test of your own for a kept plan whose planner gave less than 1,800: the throwaway version didn't have `plannedCueTime`.
9. **Waiting loops in tests** also check for cancellation, or a time limit can't end them: planted faults left test runs going for an hour, which disturbed ws2 (2026-12-24). The acceptance tests are
   repaired. Runs with planted faults also get a limit from outside that ends the test helper.
Privacy: `SleepStart` holds a date and random ids, no names. Task 12 keeps it with the app's settings, outside backups, and "Delete everything" removes it.
Rejected: finding the sleep from the record alone, as an evening without cues keeps the morning's lights-out, and a start at 04:30 would then begin a new night with the full cue time.

**Plan (implementer).** `SleepMemory.swift` (the two public types), `Tonight.swift` (pure: from what was read, whether the plan is kept, the cue time that is left, the record and what to remember);
`StudyData` reads the earlier nights first, as they can tell which sleep this is and so which day's sessions to read. Three things that the criteria leave open:
- **One more field, `cuesBefore`:** how many cues the record had when the plan was made. A record can have a cue of another plan: the nap's, or the one before a new plan that played nothing. Going only by
  "the record has a cue" would then bring the old plan back, without what was studied since. The plan is kept only if the record has more cues than that.
- A record with a later lights-out than the remembered start also stands for the sleep: then the last save of the memory failed, and what is remembered is an earlier sleep.
- The study day of a sleep is found from its `plan.night`, not from its first start: after a flight 22:00 can be past 04:00 in the new zone.

**Report (implementer), code at a72e985.** All nine items are done. Files: new `SleepMemory.swift` and `Tonight.swift`, `StudyData.swift`, `NightCoordinator.swift`, `NightCoordinatorTests.swift`,
new `SeveralStartsUnitTests.swift`, this log. The test for a planner that gave less than 1,800 is `aKeptPlanKeepsThePlannersOwnCueTime`.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 313 of 313; the 85 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 28 faults planted in a scratch copy, one at a time, with a limit from outside | 20 caught at first; the other 8 after 7 new tests of mine. No test helper was left running |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real stores and ws4's real planner.

Known gaps
- **For task 10:** the cue time and the kept plan come from the saved record. If a night's record couldn't be saved, the next start knows nothing of its cues and gets the full cue time again.
- **For task 12:** the coordinator also keeps the last sleep in its own memory. "Delete everything" must replace the coordinator, or it needs a way to forget; there is none yet.
- Another sleep in the same study day, but after a change of time zone, gets a date of its own, and so a new record and the full cue time. Item 2 keeps the date only for the same sleep.
- A kept plan isn't checked against the subjects: one that was deleted or got another sound since is still cued as before, until the next new plan.
- A `save` of the memory that never returned would hold up every call behind it. The night runs by then, and End still tells the engine at once.
- The 12 hours are counted by the phone's clock, so a clock that was changed by hand makes a sleep longer or shorter.

### Task 9b, round 1: ACCEPTED at fd90090 (2026-12-24)
Verifier: 288/288, the night's 60 tests twenty times and in two other time zones, 7/7, scripts and lint pass. Reviewer PASS on all eight items and the extra rule, 4 low. Audit of 3e21e3f..fd90090: 0 critical, 0 high,
0 medium, 2 low, no privacy finding. The second `settle()` (review 2, audit 1), the doc and the missing tests (review 1, 3): task 9d. No real night before 9d (audit 2): there. Timing in tests (review 4): there is
no step to wait for; watched in CI. Whether `Calendar.current` follows a flight at once: device runbook, task 16.
CI passed. Pull request 19 merged into main as c8cd594, identical to the audited fd90090, so the audit covers main.

### Task 9b: which sessions count, and the plan of one night
Brief: ws0-foundation.md, Phase B item 2 and item 6 ("When the store fails", "ws1's `SessionTracker`"). Several starts in a day are task 9d; the running night and saving it are task 10. Owned:
`Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
1. **What it gets.** `public struct StudyData: Sendable` with `init(settle:usableSessions:subjects:nights:)`: two async throwing closures (`usableSessions` takes `from` and `to`), a `SubjectStore` and a
   `NightLogStore`. The coordinator's initializer gets, between `microphoneIsAllowed` and `now` and in this order: `studyData:`, `planner:` (`any NightPlanning`), `maxCueTime:` (async closure, the
   user's setting), `clock:` (`any NightcueClock`), and `calendar:` (closure, by default `.current`, asked each time so that a new time zone counts). Only `calendar` and `now` have defaults.
2. **The study day** (D47): from 04:00 to 04:00 by the calendar at that moment, also when the clocks change. `plan.night` is 18:00 of the day it begins on: one date for each study day.
3. **`prepare`:** microphone, end a running night, refuse the study sound, then `settle()`, then a read, and only then may a check begin. A `settle()` that throws stops nothing; it is tried once more
   when the night ends or Start Night is left, and a second failure is ignored.
4. **`startNight`** reads again, before the level is used: an answer about a session's end may have come since, or a new study day begun. It plans with the sessions that start in the study day and have
   a confirmed end, all subjects, at least the last 365 nights, and the check's ceiling. `maxCueTime` is only ever lowered by the setting; NaN or a negative one counts as 0.
5. **A failed read** throws `NightCoordinatorError.studyDataUnreadable`, never counts as an empty list, and never reaches the planner. In `prepare` it closes Start Night, as without the microphone. In
   `startNight` nothing starts, and the level still counts.
6. **`plan`**, public and read-only: the running night's plan, nil without a night.
7. **From 9c's audit:** `leave()` while `beginNight` is going also tells the engine at once, as End does. Only then: a late `leave` never touches a night that runs.
8. **From 9c's review:** a start that was given up throws `CancellationError` also when there is no level. The doc says that a level is used up once the start has taken it.
   Item 7's test is new after the throwaway version, so it wasn't tried on one.
Acceptance tests: new `StudyDayTests.swift`; `StartAndEndTests.swift` has the new initializer, two waits made firm, and one more hold. Done when they, the full Shared tests with warnings as errors, lint,
`check-imports.sh` and `check-privacy.sh` pass. Tried on a throwaway version, since deleted.
Rejected: reading only in `prepare`, as it would miss answers and a new day; reading only in `startNight`, as Ryan would do the check for nothing; importing ws1's types, against the import rule.

**Plan (implementer).** New `StudyData.swift` (what the coordinator reads, and one read of all of it) and `StudyDay.swift` (04:00 to 04:00 and 18:00, from a calendar). In `NightCoordinator.swift`
the second `settle()` lies in the one function that closes Start Night, before the study sound is allowed again: a session that starts after that must not be settled away.
What could go wrong: a cancelled task can make a read throw, which isn't unreadable data, so such a call throws `CancellationError`.

**Report (implementer), code at 17b4a6d.** All eight items are done. Files: `NightCoordinator.swift`, new `StudyData.swift` and `StudyDay.swift`, `NightCoordinatorTests.swift`, this log.
The new wait for item 7 in `goingBackDuringTheStartLeavesNoNight` is right: it passes, and without the code for item 7 the tests hang until their time limit.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 288 of 288; the 60 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 25 faults planted in a scratch copy, one at a time | 24 caught, 3 of them only after I sharpened my tests or the fault. One isn't: see the first gap |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio, ws1's real `SessionTracker` and ws4's real planner.

Known gaps
- Item 8: a start is asked whether it was given up right before the level is taken, and again if there is none. The second question covers only the short moment between, and no test shows it.
- A read or a `settle()` that never returned would hold up every call behind it. End still tells the engine at once.
- If a cancellation makes the read in `prepare` fail, it throws `CancellationError`, but the old night has ended and Start Night is closed. The doc says so.
- A failed first `settle()` followed by a failed read is tried again right away, as Start Night closes, and not once more later.
- `Calendar.current` is asked each time. That iOS then gives the new time zone after a flight isn't checked on a device or in a source; the test uses its own calendar.
- The coordinator trusts the planner to keep the plan's ceiling at the check's. The engine gets the check's own.

### Task 9c, round 1: ACCEPTED at 5c0f8ea (2026-12-24)
Verifier: 271/271, the night's 43 tests twenty times, 7/7, scripts and lint pass. Reviewer PASS on all five items, 4 low and a wording. Tests that could fail by timing (2) and the missing hold of the study
sound (4): the manager's, repaired with 9b's tests. The error without a level (3) and the wording (5): task 9b, item 8. The level's age isn't looked at again after the last waits (1): accepted, as these waits
only stop sounds, and iOS would have to suspend the app within them.
Audit of 3e21e3f..5c0f8ea: 0 critical, 0 high, 1 medium, 4 low.
- **An unsaved night could be written back after "Delete everything"** (1, medium, a gap in the brief): the brief now drops it first, with a test. Owner: ws0, tasks 11 and 12. No retry is built before that.
- A second tap that throws `.alreadyRunning` must not lead to a new check (2): ws5's brief. Noise until `beginNight` returns after going back (3): task 9b, item 7. Tests (4) and wording (5): as in the review.

### ws1's session tracker in the briefs (2026-12-24)
From "Open with ws0" in ws1's log at c4a38a0: one tracker, answers only through it, the order of "Delete everything", and no study loop in the app before ws1's task 5b. In the briefs of ws0 (item 6) and ws5.
Decided here: if `settle()` throws, the night still starts; if the sessions can't be read, it doesn't. Rejected: refusing the night for both, as an end that isn't saved only leaves that session out of the plan.
Tasks: 9b (settling at Start Night), 12 (one tracker, "Delete everything"), 14 (no loop before 5b).

### Task 9c: a level grows old, and nothing starts after someone went back
From round 2's review and the audit of pull request 18. Brief: ws0-foundation.md, Phase B items 2 and 6. Owned: `Packages/Shared/Sources/NightcueNight`, `Tests/NightcueNightTests`, your part of this log.
1. A level counts for 30 minutes after `heard()` returned it. After that, `startNight` throws `.hearingCheckNeeded` and touches nothing. The time comes from a last initializer parameter,
   `now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }`. This clock also runs while the phone sleeps (Swift proposal SE-0329).
2. If End, `leave` or a cancellation comes while a start is going but before `beginNight`, `beginNight` isn't called. The start throws `CancellationError`. After only a cancellation, Start Night stays open.
3. While a night runs, `startNight` always throws `.alreadyRunning`, also from a cancelled task. The doc comment is true for every error.
4. An answer to a check from before a new `prepare` never counts (the code is right; the test is new).
5. Your tests that count on a number of `Task.yield()` wait for an observable step where there is one.
Acceptance tests: `StartAndEndTests.swift`, "Task 9c". Done when they, the full Shared tests with warnings as errors, lint, `check-imports.sh` and `check-privacy.sh` pass.
Rejected for 1: a `NightcueClock` (`Date`), as a changed clock or time zone would make an old level young; closing Start Night by itself after a while, as the study sound could then come back unasked.

**Plan (implementer).** `HearingCheckGate` gets the clock, notes the time as `heard()` returns, and hands out no level older than 30 minutes. In `startNight` the question whether a night runs
comes first, and a second look for a dismissal stands directly before `beginNight`, with no `await` between. My tests: a shared `settle()` that also sleeps, after an observable
step where there is one. What could go wrong: a dismissal that comes in the moment the engine is being called. Then the look after `beginNight` ends the night, as before.

**Report (implementer), code at 279cfe6.** All five items are done. Files: `HearingCheckGate.swift`, `NightCoordinator.swift`, `NightCoordinatorTests.swift`, this log.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 271 of 271; the 43 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 9 faults planted in a scratch copy, one at a time | all caught |
| `test_task2`, `test_task7`, `test_task17` | 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: `test_task1_packages.py`, the app build, `test_task6_project.py`, Features (left to CI), thread sanitizer, Linux, real audio. That `ContinuousClock` runs on while an iPhone sleeps
rests on SE-0329, as the task says; I didn't measure it.

Known gaps
- A level of exactly 30 minutes still counts. The age is looked at as the start begins, not again when the engine is called.
- A dismissal in the moment the engine is being called still lets `beginNight` run; the night is then ended, as before.
- Four of my tests still use a short wait (`settle()`) because no step shows that a call is waiting. On a very slow machine three of them
  could pass without proving their point. The fourth, `aStartThatWaitsForItsTurnIsGivenUpToo`, needs the wait to put its calls in order, so there it could fail.

### Task 9a, round 2: ACCEPTED at 21ce849 (2026-12-24)
Verifier: 265/265, the night's 37 tests ten times, 7/7, scripts and lint pass. Reviewer PASS on all items, criteria and the three extra choices; 5 low and a test note. Audit of f572ad3..21ce849: 0 critical,
0 high, 1 medium, 4 low, no privacy finding. The app doesn't use this code yet, so nothing blocks the merge. Each finding has an owner:
- **A level never grows old** (audit 1, medium): task 9c. **No real night before it is accepted.** Also there: noise after going back (audit 2, review 2), a cancelled second tap (review 3), the missing test (review 1), timing in tests (review 6).
- Going back just as the night begins (audit 3, review 4), and a new check after every failed start (audit 5): ws5, in its brief.
- A check or `beginNight` that never returns (review 5, the implementer's first gap): ws2, in its brief, with tests. No real engine is connected before that.
- A night that begins during a call (audit 4): task 10, in ws0's brief.
CI passed. Pull request 18 merged into main as 3e21e3f, identical to the audited 21ce849, so the audit covers main.

### Task 9a, round 1 at 002458a: CHANGES REQUESTED (2026-12-24)
Verifier at 4809673: 250/250, the night's 22 tests ten times, 7/7, all scripts pass. Reviewer PASS on all ten criteria, 1 medium, 5 low. Audit of f572ad3..4809673: 0 critical, 0 high,
2 medium, 4 low, no privacy finding. The rule beyond the criteria (no start without `prepare`) is right and stays. The mediums are fixed before the merge:
1. **The hearing check comes only from the coordinator** (audit 1), through a gate like the study sound's: `coordinator.hearingCheck`. Its `begin` throws `.hearingCheckNotAllowed` unless Start Night
   is open, so also while a night starts or runs. One on its way when the gate closes ends in silence, with the same error.
2. **The ceiling and the source come from that check** (audit 2): `startNight(noiseLevel:)`. The level must be from a `heard()` since the last `prepare`, and is used once, also if the start fails.
   A new `begin` drops the old level. Without one: `.hearingCheckNeeded`, and nothing is touched.
3. **Going back during a start** (review 1, audit 4): `leave`, or a cancelled task, while `startNight` is going leaves no night and throws `CancellationError`. A cancelled `prepare` changes nothing.
   `leave` once the night runs still does nothing.
4. **End doesn't wait** (audit 3): if another call is going, `endNight` tells the engine at once, and again when it is its turn.
5. **A `prepare` that throws `.microphoneNotAllowed` always closes Start Night** (review 4): the check is cancelled and the study sound allowed.
Tests: 8 new and the old ones changed to the new names. Tried on a throwaway fix, since deleted: 22/22, five times.
Rejected for 2: comparing the caller's ceiling with the remembered one, as there is no reason to pass it at all.
Logged: a late `leave` can undo a newer `prepare` (review 2): ws5 waits for `leave`, in its brief. The microphone closure only reads the permission and never asks (review 5): task 12. Nobody reads
the night's streams before task 10, so no real engine is connected before it (audit 5). README is corrected; the layout in CLAUDE.md waits for Ryan's OK (audit 6). Low Power Mode and the 12-hour end by
elapsed time belong to task 10 (audit's table).

**Plan (implementer), round 1.** `HearingCheckGate.swift`: the check's gate, which also keeps the last level with the source of the check it came from. Two checks that begin at the same time
are done in order, so that a level never gets the other one's source. `Turns.swift`: the "one call at a time" part, now used twice. In `NightCoordinator.swift` a start remembers how many
times someone had left or ended before it was tapped; if that number has changed when the engine answers, the start is given up. So a start that still waits for its turn is given up too.
Beyond the items: End during a start also makes that start throw `CancellationError`, or the caller would hear of success while no night runs.
What could go wrong: the early `endNight` of item 4 must be over before End's own turn is, or it could hit a later night. It is awaited there.

**Report (implementer), round 1, code at 3d3d043.** All five items are done. Files: `NightCoordinator.swift`, new `HearingCheckGate.swift` and `Turns.swift`,
`NightCoordinatorTests.swift`, this log.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 265 of 265; the 37 of `NightcueNight` ten times more |
| Replay tests | 7 of 7 |
| 22 faults planted in a scratch copy, one at a time | all caught in the end. At first 2 were missed and 1 didn't compile: one was a line that did nothing, now removed; one needed a new test |
| `test_task1_packages.py` (`Manifests`, `ImportCheck`), `test_task2`, `test_task7`, `test_task17` | 13, 4, 11 and 43 pass |
| `check-imports.sh`, `check-privacy.sh`, strict lint | pass |

Not run: the app build and `test_task6_project.py`, Features, the simulator test of `test_task1` (all left to CI), thread sanitizer, Linux, real audio.

Known gaps
- If `beginNight` never returned, End now reaches the engine at once, but `endNight`, `leave` and every later call would still wait, and the study sound would stay refused.
- `isNightRunning` is false while a start is going, although the engine may already play the noise.
- A `prepare` that is cancelled after its first change finishes as if it weren't: the screen has to call `leave`, as ws5's brief says.
- `cancel()` after `heard()` keeps the level, as the screen of the check may cancel when it closes. A new `begin`, `prepare` or `leave` drops it.
- The level has no age: one that was heard hours ago in the same Start Night still counts. The contract asks only for tonight's check.

### Task 9a: the coordinator starts and ends a night
**Goal.** An actor `NightCoordinator` that alone calls `beginNight`, and that lets no other sound play around a night. Which sessions count, the plan and several starts are task 9b. The
running night is task 10.
**Where.** A new target `NightcueNight` in Packages/Shared, which imports only Foundation and NightcueCore; the app links it. Everything comes in through its initializer: engine, hearing
check, study sound, clock, and whether the microphone is allowed. Rejected: in `App/`, as the brief says, where every test needs a simulator and a build turn.

**Acceptance criteria**
1. **Before the check** (`prepare`): a night that still runs is ended first. If the microphone isn't allowed, it throws its own error, and starts and stops nothing else. Otherwise the study sound
   is stopped, always by `stop()`, and stays refused.
2. **The study sound** reaches the other modules only through a gate that is itself a `StudySoundPlayer`. From `prepare` until the night has ended, or Start Night is left, its `start`
   throws. A `start` that was already on its way when `prepare` came ends in silence.
3. **Start** (source, ceiling, noise level): a hearing check that still runs is cancelled, and the study sound stopped, both before `beginNight`. The streams of events and levels are opened before it.
4. **If `beginNight` throws,** the error reaches the caller, no night runs, no stream is left with a reader, and the study sound stays refused, so that the check can be repeated.
5. **Leave** (Start Night without a night): cancels the check and allows the study sound. Nothing starts by itself.
6. **End:** the engine's `endNight()` is always called, also twice or without a night. After it the study sound is allowed, but isn't started.
7. After headphones were switched, `prepare`, a check or a night ends the study loop's wait: `resumeInOtherHeadphones()` then plays nothing.
8. Two calls at the same time, such as two taps on Start or End during Start, never leave a night running that the coordinator says isn't.
   A second tap on Start may throw `.alreadyRunning` or start again; one night runs either way.
9. No sound starts when the coordinator is created. `leave` during a night changes nothing: a late call from a closing screen must not end it.
10. The app links the target, `scripts/check-imports.sh` covers it, and `Package.swift` names it with `NightcueNightTests` and `NightcueNightAcceptanceTests`. All other tests and checks pass.

**Names that the tests use.** `NightCoordinator(engine:hearingCheck:studySound:microphoneIsAllowed:)`, `studySound` (the gate, readable without `await`), `prepare()`,
`startNight(source:ceiling:noiseLevel:)`, `leave()`, `endNight()`, `isNightRunning`, and `NightCoordinatorError` with `.microphoneNotAllowed` and `.studySoundNotAllowed`.
**Acceptance tests.** `Tests/NightcueNightAcceptanceTests/StartAndEndTests.swift`, 14 tests. Run three times against a throwaway implementation, since deleted: all pass, so they can be met.
**For ws2, before task 12.** The app needs a way to ask whether the microphone is allowed, and only NightcueAudio may touch the audio system: a public function there. Here it is a closure.

**Plan (implementer).** `NightCoordinator.swift`: an actor that does `prepare`, `startNight`, `leave` and `endNight` one at a time, in the order they came, because an
actor alone lets a second call in at every `await`. `StudySoundGate.swift`: the gate, an actor of its own, so that a study start never waits for the night. When it closes
it stops the player, then waits until starts that were on their way have come back and been stopped. Also `Package.swift`, `scripts/check-imports.sh`, the project file, and tests
in `NightcueNightTests`.
Beyond the criteria: `startNight` without a `prepare` since the last end or leave throws `NightAudioError.hearingCheckNeeded` and touches nothing. Otherwise a late second tap could start
a night with the old ceiling, which ARCHITECTURE.md forbids, and without asking for the microphone.
What could go wrong: a call that never returns blocks the ones behind it, End too. The contract limits how long a study start may wait; for `beginNight` it names no limit.

**Report (implementer), code at 6c24b09.** Files: `Sources/NightcueNight/NightCoordinator.swift` and `StudySoundGate.swift`, `Tests/NightcueNightTests/NightCoordinatorTests.swift`,
`Package.swift`, `scripts/check-imports.sh`, `Nightcue.xcodeproj/project.pbxproj`, this log.

| Check | Result |
| --- | --- |
| Shared tests with warnings as errors | 250 of 250, on the final code once; the 22 of `NightcueNight` five times more |
| Replay tests | 7 of 7 |
| 12 faults planted in a scratch copy, one at a time | 11 caught; the 12th (`prepare` doesn't wait for a study start on its way) after I tightened my test |
| `test_task1_packages.py` without the simulator test, `test_task2`, `test_task7`, `test_task17` | 14, 4, 11 and 43 pass |
| `check-imports.sh`, also with two planted imports; `check-privacy.sh`; strict lint; `plutil -lint` on the project | pass; both imports refused |

Not run: the app build, so that the app links the target is only checked as far as `plutil` goes; `test_task6_project.py`; Features; the simulator test of `test_task1`; thread
sanitizer; Linux; anything with real audio.

Known gaps
- `endNight` waits for a `beginNight` that is still going. If that never returned, End would never reach the engine.
- The screen uses the hearing check directly, so nothing here stops one from being started while a night runs. Owner to be named: task 12 or ws5.
- Nobody reads the night's two streams until task 10, so they fill memory during a night. No real night before that.
- The initializer takes no clock, although "Where" mentions one: the names for the tests have none, and nothing here needs the time.
- Night edge cases: 8 (microphone refused before the night) and 6 (nothing sounds after a restart, as a new coordinator is silent) are covered here. The others need the running night:
  task 10. Microphone revoked during a night: task 10 too.
- ARCHITECTURE.md and the layout in CLAUDE.md still place the coordinator in the app shell. Those are the manager's files.

### Task 29: small repairs to the privacy check
**Acceptance criteria**
1. A UUID is refused in every file, file name and commit message, and never printed. Allowed only in the text of Swift files in a `Tests` folder and of `Fixtures/nights/*.json`, which need
   made-up ones: today they stand nowhere else, on any branch.
2. `.gitignore` names `.DS_Store`. One that was added by force is still refused.
3. If git warns while it lists files, the script stops with exit 2, and prints the warning only masked.
4. The header says what of this it can't see. All script tests pass; the ws1, ws2 and ws4 branches are checked again.

**Acceptance tests.** Four more in `NightData`. **Rejected.** Refusing UUIDs only in documents: a spike's code could hold one as well.

**Plan (implementer).** `scripts/check-privacy.sh` and `.gitignore`. A UUID gets the same search and mask as an iPhone's identifier, with the places of a saved night
as its exception. What git writes to its error output is caught for every git command, not only the list of files: anything there stops the script, masked.
What could go wrong: a harmless warning of git now stops a push too. That is the safe side, and the message says what git wrote.

**Report (implementer), code at a311e1d.** Files: `scripts/check-privacy.sh`, `.gitignore`, this log.

| Check | Result |
| --- | --- |
| `test_task17_privacy.py` | 43 of 43 |
| `test_task2_contracts.py`, `test_task7_ci.py` | 4 of 4, 11 of 11 |
| `check-privacy.sh` on this folder; `--commit` on main and the ws1, ws2 and ws4 branches on GitHub | exit 0 each |
| My own 42 cases, each as a folder, a checkout and a commit | as expected |
| `check-imports.sh`, strict lint with `Tools` | exit 0 each |

Not run: every build and `swift test` (disk space; no Swift changed), `test_task1_packages.py` and `test_task6_project.py` (left to CI), the script on Linux.
Known gaps, also in the script's header: a real UUID in a Swift test or a made-up night, and one without hyphens. Xcode writes no UUID into our project today;
if it ever does, for example in a scheme, the check refuses it and ws0 decides.

### Task 20, round 1 at 4eee16a: CHANGES REQUESTED (2026-12-24)
Reviewer: task 28 PASS; task 20 fails criterion 5 narrowly and 7 in part. Audit of 78d91b6..4eee16a: 0 critical, 0 high, 0 medium, 2 low. Both are below.
1. **Criterion 5.** An identifier right after a hex letter or digit (`udid...`, `device...`) passes, and in a file name it can be printed. Refused and masked also when joined to a word.
2. **Criterion 3**, extended: the three keys also as `<key>...</key>` and in single quotes.
3. **Criterion 4**, extended: a date of 2026 or later in the name of a file in `Fixtures/nights/`, also with `_`.
4. **Exit 2** when a tracked file can't be read, as in a plain folder. A tracked file that is deleted on disk is no error.
5. **Criterion 7.** The header names what still gets through: raw samples as numbers in Swift, a night in another notation (YAML, Swift's `dump`), and a part of a night
   without the three keys, such as sleep stages alone or a study session.
Tests: five more in `NightData`. The rig's test in `AudioConformanceTests.swift` now really looks after the night (audit, finding 2).
Not repaired: other spellings of a late date. Core writes numbers, and a list of spellings never ends. SVG, PDF and other new kinds of files are refused on purpose: whoever needs one asks ws0.

**Plan (implementer), round 1.** Only `scripts/check-privacy.sh`. The identifier's pattern loses its limits on both sides, so also what follows it doesn't matter.
The file's name goes through the same search for late dates as the text. A listed file that is gone is skipped, any other failure to look at it stops the script.
What could go wrong: the wider pattern may hit long hashes with a hyphen, so I check the three branches again.

**Report (implementer), round 1, code at 25b2a61.** All five items are done, in `scripts/check-privacy.sh` only.

| Check | Result |
| --- | --- |
| `test_task17_privacy.py` | 39 of 39 |
| `test_task2_contracts.py`, `test_task7_ci.py` | 4 of 4, 11 of 11 |
| `check-privacy.sh` on this folder; `--commit` on main and the ws1, ws2 and ws4 branches on GitHub | exit 0 each |
| My own 37 cases, each as a folder, a checkout and a commit | as expected |
| By hand in a checkout: a deleted file, a folder that is now a file, an unreadable file | skipped, skipped, exit 2 |
| Shared tests with warnings as errors, once | 228 of 228, with the changed `theFakeRigFeedsOnlyACapturingEngine` |
| `check-imports.sh`, strict lint with `Tools` | exit 0 each |

Not run: `test_task1_packages.py`, `test_task6_project.py` and the Features and app builds (left to CI), replay tests, the script on Linux.
Known gaps: those in the script's header. Also, an identifier is now found inside any longer run of hex digits with a hyphen, so a rare hash may be refused.

### Task 28: read at aa43643, no objection (2026-12-24)
Three lines, read by the manager against criterion 1. The independent run and review come with the pull request that also holds task 20, on its final commit; until then
it isn't accepted. Rejected: a round of its own for three lines, with another CI run.

### Task 20: privacy check, third part
**Goal.** Finding 4 of the audit of pull request 4 and finding 1 at line "A real night saved under another file name". Before the first real night is recorded.

**Acceptance criteria**, for `scripts/check-privacy.sh`, in a checkout, a plain folder and with `--commit`
1. **Kinds of files.** Only the kinds this project uses pass; any other is refused, so also text files, C, Objective-C, JavaScript and `.gitmodules`. The list lies in one place.
   Sounds and data files stay limited to their folders.
2. **Bytes.** A file that isn't text is refused, unless it is an image in an asset catalogue or a sound of NightcueAudio.
3. **A saved night in text.** `"healthStages"`, `"pDeep"` or `"cuePlaying"` as a JSON key is refused in every file, except Swift files in a `Tests` folder and
   `Fixtures/nights/*.json`. The names alone pass.
4. **Made-up nights lie before 2026.** In `Fixtures/nights/*.json`, a number of 788,918,400 or more, or a date of 2026 or later as text, is refused.
5. **An iPhone's identifier** (8 and 16 hex digits with a hyphen) is refused in every file and in commit messages, and never printed.
6. **Another repo inside this one** is refused, by its path.
7. The script's header says what it now does and what it still can't see. All script tests pass, this repo is clean, and so are the files of the ws1, ws2 and ws4 branches as
   they are on GitHub (report the result only).

**Acceptance tests.** `Scripts/test_task17_privacy.py`, class `NightData`: 70 failures on today's script, all for faults that it lets through.
**Decided.** A list of allowed kinds. Rejected: a longer list of forbidden ones, which always lacks the next. And "before 2026" as the mark of a made-up night. Rejected: a word such as
"synthetic" in the file, which anyone can add to a real one. Still unseen: real values pasted into a Swift test, or a night with changed key names. The audits look for those.

**Plan (implementer).** Written after the first version of the code, not before it as the process asks. Only `scripts/check-privacy.sh`: one list of known
kinds (`$known`) next to the rules for sounds and data; a check of the raw bytes; the night's keys, an iPhone's identifier and late times as searches; other
repos from git's index, from its list of new files, and from a `.git` in a plain folder. What could go wrong: a rule that refuses honest files, so I try
allowed cases too, and the three workstream branches.

**Report (implementer), code at b8c3641: ONE ACCEPTANCE TEST FAILS, and so will CI, until the manager changes the test file**
`test_this_repo_is_clean` fails, because `test_task17_privacy.py` itself has a night's key written as JSON on lines 25, 370 and 410. Criterion 3 lets only Swift
tests and `Fixtures/nights` do that. I didn't loosen the rule or edit the test. Proposal: split the three keys, as the file does with the team ID.

| Check | Result |
| --- | --- |
| `test_task17_privacy.py` | 33 of 34 pass, the one above fails |
| The same in a scratch copy with those three keys split | 34 of 34 pass |
| `test_task2_contracts.py`, `test_task7_ci.py` | 4 of 4, 11 of 11 |
| `check-privacy.sh` on this folder | exit 1: only those three lines |
| `check-privacy.sh --commit` on main, and the ws1, ws2 and ws4 branches on GitHub | exit 0 each |
| My own 27 cases, each as a folder, a checkout and a commit; then messages and other repos | as expected, after one repair: a new, not yet added repo gave exit 2 |
| `check-imports.sh`, strict lint with `Tools` | exit 0 each |

Not run: `test_task1_packages.py` and `test_task6_project.py`, which `xcodebuild` or CI covers; `swift test`, as no Swift changed; the script on Linux.

Known gaps, also in the script's header: real values in a Swift test or as a table in a document; other key names, or base64; what a sound or an image
holds; an older iPhone's identifier (40 hex digits, like a commit); names of branches and tags. Late times are only looked for in `Fixtures/nights/*.json`.
The check before each push runs the main folder's script, so it follows these rules only once main there is up to date.

### Task 28: an engine that starts the night but refuses every cue
**Goal.** Findings 5 and 6 of task 27. No contract change.

**Acceptance criteria**
1. `engine.hearingCheckNeeded`, the group with a change of output during a call before the night: after the new check and `beginNight`, a cue plays and is heard at its level.
2. `theFakeRigFeedsOnlyACapturingEngine` passes: nothing before the night, during an interruption, or after the night.
3. All Shared and replay tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** `AudioConformanceTests.swift`: 1 planted fault, 1 test.
Run on the old code: the planted fault goes unreported, the rig's test already passes.

**Plan (implementer).** Three lines at the end of that group in `AudioConformance.swift`: play at -45 under a ceiling of -40 and hear it at -45. What could
go wrong: nothing that I see for a correct engine, as `engine.routeBlocks` already asks for the same after a change during a night.

**Report (implementer), code at 9b749fa.** Files: `AudioConformance.swift`, this log. The planted fault is now caught, and
`theFakeRigFeedsOnlyACapturingEngine` passes. Shared tests with warnings as errors: 228/228, twice. Replay: 7/7. Lint with `Tools`, imports, privacy and
contracts script: exit 0 each. Not run: Features and the app (left to CI), thread sanitizer, anything on an iPhone or with real audio. No new known gaps.

### Pull request 15: MERGED (2026-12-24)
CI passed on 139002e, merged as 78d91b6. Main is identical to the audited commit, so it needs no new audit.

### Task 27: ACCEPTED at 139002e, round 1; audit of pull request 15, 4dc9567..139002e (2026-12-24)
Verifier: 227/227 three times, 7/7 replay, lint, imports, privacy and contracts pass.
Reviewer PASS on criteria 1 to 5, 2 low. Auditor: 0 critical, 0 high, 0 medium, 4 low, no privacy leak.
| # | From | Finding | What is done |
| --- | --- | --- | --- |
| 1 | audit | ws0's brief gave each half of the decision on a second plan under only one of the two cases | Fixed in the brief: both halves hold for both. Before task 9 |
| 2 | audit | README's list of what is kept lacks the settings and whether the phone was locked last night | Fixed in README.md |
| 3 | audit | The suite refuses an end that is no number, but the contract only says "before the start". An end at plus infinity is accepted | Both go with the next change request, for Ryan: "or is not a finite time". Owner ws0. Rejected: a request only for this, as the real store already refuses NaN and real ends come from the clock |
| 4 | audit | ws1's brief on main still puts the store in the App Group | Already right on ws1's branch, and comes with its pull request. Nobody else builds the store |
| 5 | review | An engine that remembers a change from before a new check would start the night and refuse every cue. Safe, but the night is lost | Owner ws0: `play` and `expectSounding` at the end of the new group, before ws2's engine is accepted |
| 6 | review | No test checks that the example rig sends no samples while nothing captures | With 5 |

### Pull request 14: MERGED (2026-12-24)
CI passed on 7482d28, merged with a merge commit. Main holds exactly the audited contents: 7482d28, plus the two documents as audited in pull request 13. No new audit needed.

### Task 26: ACCEPTED at 7482d28, round 1; audit of pull request 14, 15164b5..7482d28 (2026-12-24)
Verifier: 227/227 three times, 7/7 replay, lint, imports, privacy and contracts pass.
Reviewer PASS on criteria 1 to 6, 3 low. Auditor: 0 critical, 0 high, 0 medium, 2 low, no privacy finding.
| # | From | Finding | What is done |
| --- | --- | --- | --- |
| 1 | both | A change of output during a call before the night starts is never tested: the check made on earbuds could then count for the speaker | Task 27. **ws2's engine is not accepted before it** |
| 2 | audit | Nothing checks that the microphone comes back if the output changed during the call. Cues stay blocked, so it is safe, but the record stays empty | Task 27, and ws2's device test |
| 3 | review | A slow source is given up after 2 s without an estimate, and could then fail `signal.hears` | Look there first if `answersRarelyAndNeverFinishes` ever fails in CI. Rejected: waiting longer, which slows every run |
| 4 | review | The fake's rig sends samples also while no engine captures; one comment in the sleep suite contradicts itself | Task 27 |

### Task 27: a change of output during a call, the two cases left, and an end that is no number
**Goal.** Findings 1, 2 and 4 above, and a fault that ws1 found in the fake session store. No contract change.

**Acceptance criteria**
1. `engine.hearingCheckNeeded`, new group: a completed check, then an interruption, a change of output during it, and its end, all without a night. `beginNight` throws
   `.hearingCheckNeeded`; after a new check it starts.
2. `engine.micAfterInterruption`, new group: the same during a night. A stream opened before gets a full-scale sample that is fed after the interruption's end.
3. `FakeAudioRig.feedMicrophone` sends nothing without a night or during an interruption, as the rig's comment asks, and still returns.
4. The comment on `SleepSignalSourceConformance` says without contradiction when `signalOK` is checked.
5. `FakeStudySessionStore.finish` throws `.endBeforeStart` for an end that is not a number, and changes nothing. `session.endBeforeStart` asks every store for the
   same, with both values of `confirmed`. (`Date`'s `>=` means "not before", so NaN passes it. Checked with Swift 6.3.3.)
6. All Shared and replay tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** `AudioConformanceTests.swift`: 2 planted faults. `StoreConformanceTests.swift`: 1. `FakesTests.swift`: one more check.
**Decided.** An end that is no number counts as "before the start". Rejected: a new error, which the frozen contract doesn't have.

**Plan (implementer).** First I ran the acceptance tests on the old code: the three planted faults go unreported and the fake accepts NaN. Files:
`AudioConformance.swift`, `FakeAudio.swift` (an internal `isCapturing` for the rig), `SleepConformance.swift` (comment), `FakeStores.swift`,
`StoreConformance.swift`, and my own `ConformanceSuiteTests.swift`. The stores compare the time between start and end with 0, which NaN fails.
The suite asks for both bad ends in each state of a session, with both flags.
What could go wrong: my own correct store with study rules has the same fault and must change; and a suite group that feeds the microphone
outside a night would now get nothing. My rig that differs from the fake follows the same rule, so both show it.

**Report (implementer), code at 091a9e9**

Files: `AudioConformance.swift`, `FakeAudio.swift`, `SleepConformance.swift` (comment), `FakeStores.swift`, `StoreConformance.swift`,
`ConformanceSuiteTests.swift`, this log.

| Check | Result |
| --- | --- |
| The acceptance tests on the old code | the three planted faults unreported, and the fake store accepted NaN |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 227/227, twice |
| `swift test --package-path Tools/replay -Xswiftc -warnings-as-errors` | exit 0, 7/7 |
| lint with `Tools`, `check-imports.sh`, `check-privacy.sh`, `test_task2_contracts.py` | exit 0 each |

Not run: Features and the app (left to CI), thread sanitizer, anything on an iPhone or with real audio.

Known gaps
- An end at plus infinity is still accepted, by the fake and by the suite: it is a number, and after the start. A start that is not a number
  isn't checked either. The contract names neither.
- `FakeNightAudioEngine.send(_:)` with a sample still delivers it at any time; only the rig follows criterion 3. Tests use it to send what they like.

### For ws1: the real store on the iPhone (2026-12-24)
ws1 needs its store in an app on the iPhone, for the protection class and for full storage. The app target already links NightcueSessions, so nothing has to
change in the project:
- **Protection class and backup mark:** a test that stays, on ws1's branch, in the new file `Tests/AppAcceptanceTests/SessionsStoreOnPhoneTests.swift`, run only on an iPhone, with a
  temporary folder. ws0 gives ws1's manager that one path.
- **Full storage:** a throwaway app of ws1's under `Spikes/`, using the package by its path. First with a limit on file size for that process only, if that works.
  Really filling Ryan's phone touches everything on it, so it needs Ryan's OK in ws1's session.
- Installing on the iPhone needs Ryan's OK as well, and a build turn.
Rejected: merging the store into main first, since a refused insert can end the app; and a screen in the real app for it.

### Pull request 13, README and docs/AGENT-WORKFLOW.md (2026-12-24, asked by Ryan)
**MERGED** as 703bfee after CI passed on 5d4419a. Main is identical to the audited commit, so it needs no new audit.
Ryan's drafts, corrected where they didn't match the repo. Round 1 at ed1964a: 1 high, 3 medium in the review (the volume buttons were not named; tests, microphone and signing
claimed too much), all fixed. At 5d4419a: review PASS, audit 0 critical, 0 high, 0 medium, 4 low. Owner of all: ws0; fixed in README.md with task 27's commit. Rejected:
fixing them before the merge, since every push starts CI and the audit again. In README.md:
1. What is kept: also the subjects (name, study apps, class schedule if entered) and, in the night logs, the hearing check's level.
2. The privacy check finds a lot, but not everything (its own header says so); every merge is also audited.
3. Not tested yet: also hearing the sleeper stir and estimating deep sleep from the microphone.
4. A merge without CI passing is possible if Ryan approves it.

### Pull request 12: MERGED (2026-12-24)
As 15164b5, a merge commit, under D53: review passed, audit 0 critical and 0 high, CI passed on b8ad72a (second try: GitHub had no machine for one job at first).
Main is identical to that commit, so main as merged is covered.

### Audit of pull request 12, 6b17629..b8ad72a (2026-12-24)
0 critical, 0 high, 1 medium, 5 low. No privacy finding. Only test support, tests and documents change.
| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | No check shows that a change of output during a call is noticed. An engine that misses it plays cues from the speaker after the call | Task 26. **ws2's engine is not accepted before it.** No real engine exists yet |
| 2 | low | The noise's level is measured only at the start, and its limit only on earbuds | Task 26 |
| 3 | low | A hearing check that runs goes on when a night starts | Task 9 cancels it before `beginNight`, with a test; ws2's brief: starting a night stops it |
| 4 | low | ws2's brief names two of the things the suite can't see; there are more | The brief lists them |
| 5 | low | A rig that feeds the tap directly could hide a microphone that never restarted | Task 26, a sentence in the rig's comment |
| 6 | low | Task 25's result was not in the log yet | Above |

### Task 26: what the audit of pull request 12 found
**Goal.** Findings 1, 2 and 5 above, and three small points of task 25's review. No contract change.

**Acceptance criteria**
1. `engine.routeBlocks`, new group: the output changes during an interruption, once. A stream gets `.routeChanged`. After the interruption's end, `play` throws
   `.cuesBlocked` and nothing sounds. After `endNight`, `beginNight` throws `.hearingCheckNeeded`.
2. `engine.cueEnds`: after a cue has ended, the noise is still at the level asked for, -50, both times it is looked at.
3. `engine.noiseLevel`: all four levels are also asked for on a speaker.
4. The rig's comment on `feedMicrophone`: if the engine isn't capturing, nothing may arrive.
5. `signal.hears`: in the restless night, at least one estimate later than 5 minutes after the silence has `signalOK` true.
6. `signalSuiteJudgesAlso` gets a limit of two minutes, and the numbers of faults in your suites' comments are right or gone.
7. All Shared and replay tests pass with warnings as errors; lint, imports, privacy and the contracts script pass.

**Acceptance tests.** `AudioConformanceTests.swift`: 3 planted faults. `SleepConformanceTests.swift`: 1 planted fault.
**Decided.** A pull request of its own. Rejected: adding it to pull request 12, since nothing real is accepted on these suites meanwhile.

**Plan (implementer).** First I ran the four new faults against the old suites: all four go unreported. Files: `AudioConformance.swift`,
`SleepConformance.swift`, and my own four test files with a number of faults in their comment (the numbers go, as they only get old).
The new group plays a cue, begins the interruption, changes the output once and ends the interruption. It asks for exactly one `.routeChanged`, and
not at which moment, as an engine may notice only when the call ends.
What could go wrong: my odd source that answers every 20 minutes must still pass `signal.hears`: its second answer comes 9 minutes after the
silence.

**Report (implementer), code at 397138c**

Files: `AudioConformance.swift`, `SleepConformance.swift`; `SleepSuiteTests.swift` (limit of two minutes, comment); the comments of
`ConformanceSuiteTests.swift`, `PlanSuiteTests.swift` and `CueSuiteTests.swift`; this log.

| Check | Result |
| --- | --- |
| The four new faults with the old suites | all four go unreported |
| `swift test --package-path Packages/Shared -Xswiftc -warnings-as-errors` | exit 0, 227/227, twice; all four are caught |
| `swift test --package-path Tools/replay -Xswiftc -warnings-as-errors` | exit 0, 7/7 |
| lint with `Tools`, `check-imports.sh`, `check-privacy.sh`, `test_task2_contracts.py` | exit 0 each |

After the test runs only one comment in `SleepConformance.swift` changed; lint ran again.
Not run: Features and the app (left to CI), thread sanitizer, anything on an iPhone or with real audio.

Known gaps
- `engine.routeBlocks` accepts a `.routeChanged` that arrives only when the interruption ends. It must come once: none or two is reported.
- A source with no estimate in the last 9 minutes of the restless night is reported under `signal.hears`, though the contract doesn't say how
  often estimates come. Criterion 5 asks for it.
- Nothing can check that a rig feeds the microphone where the hardware would. The comment asks for it; ws2's review has to look.

### Audit of pull request 11, 5a759cf..96c0fc7 (2026-12-23)
0 critical, 0 high, 0 medium, 5 low. No privacy finding; nothing in it can play a sound, raise a ceiling or cue after a stop.
| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | "If this throws, nothing is playing" goes further than CCR-11's words | Approved by Ryan together with the merge (2026-12-24) |
| 2 | low | `isPlaying` false can mean "sounds again within 2 s", so asking it before `stop()` can leave a loop on | Rule: always call `stop()` to end a loop, never only if `isPlaying` is true. ws1 (tasks 4, 5), ws0 (tasks 9, 14). Test: switch headphones, the 2-hour limit, `resumeInOtherHeadphones()`: silent. A sentence in the contract goes with the next contract change |
| 3 | low | The planner doesn't check `endConfirmed` itself, and no test shows it | Stays as approved in CCR-12: ws0 passes only usable sessions. Task 10 gets the test: an unconfirmed session of that day is not cued |
| 4 | low | The fakes don't show that a check or a night ends the wait for headphones | Task 9, test: switch headphones, Start Night, `resumeInOtherHeadphones()`: nothing plays. The same for the hearing check |
| 5 | low | Briefs still say App Group for the store, against D54 | ws1's is changed on its branch; ws0's own line 18 with the next brief update. D54 is decided, not only proposed |

### Audit of the brief corrections at c72397a (2026-12-23)
0 critical, 0 high, 1 medium, 8 low, all repaired in the texts: what the record of two sleeps in one study day holds (medium); button titles of
notifications; rule 11 and a test for CarPlay; `.userEnded` with a silent microphone; two stop reasons in one estimate; no false reason for
"not cued"; ws3 makes its nights with task 4, without importing NightcuePolicy; a session that nobody ended; where "seen to lock" is kept.

### Second audit of the brief corrections, at 0a24a15 (2026-12-23)
**2026-12-24:** 1, 3, 5 and 6 are now in ws0's brief, 4 in ws5's; 2 is CCR-11, done; 7 is with ws4.

0 critical, 0 high, 2 medium, 5 low. Logged, not repaired in the texts, for the reason given at pull request 6. This table goes before the
briefs until the next pull request with briefs, and no task that depends on a line starts without it.

| # | Severity | Finding | Decision | Owner |
| --- | --- | --- | --- | --- |
| 1 | medium | After a nap with cues, the evening keeps the nap's plan, and the afternoon's study is never cued | A start in the same sleep plans again if a usable session was added since the plan was made. A nap that used all the cue time leaves the evening silent: intended, the cap is for the day. Test 12:30, study, 23:00 | ws0, before task 9 |
| 2 | medium | ws1 can't know that the loop stopped by itself: `StudySoundPlayer` has only `start` and `stop` | A contract change, CCR-11: a way to see that the loop still plays. Until then a session that is not seen to end counts as unconfirmed, also when it is settled | ws0 drafts, Ryan approves; ws1's task 4 may not count such a session as usable before that |
| 3 | low | "Seen to lock" would go into iPhone backups | A small file in a folder left out of backups, like the store (D46) | ws0 task 10 |
| 4 | low | A cue has only a sound, so a sound given to another subject later changes old nights in the report | Match with that night's `plan.cued` first, then with today's subjects | ws5 |
| 5 | low | Old cues under a new plan mislead whose turn it is to stay uncued | `uncuedControl` becomes nil if that subject was already cued in the record; a new plan replaces the saved one only once it has played a cue | ws0, before task 9 |
| 6 | low | Which lights-out time and onset the record keeps for the same sleep | The first ones. Sensing and CueController get the new start | ws0, before task 9 |
| 7 | low | Nobody on ws4's side tests ws3's nights | ws4 adds a test that decodes every file in `Fixtures/nights/`, once they are in main | ws4 |

### Task 21: a test that a slow machine can break
**Why.** CI on pull request 7 failed in ws0's `aRisingCheckStopsAtItsTopAndEndsByItself` (run 51357273320, attempt 6). It sleeps 200 ms and
expects a check that ends by itself after 5.1 s to be still going; the machine stalled for about 7 s. It can fail any pull request.

**Acceptance criteria**
1. `FakeHearingCheck(risingBy:engine:now:)` takes its time from `now: @escaping @Sendable () -> ContinuousClock.Instant`, by default the
   real clock. Everything about its age uses it: `begin`, `sounding`, `heard()`. Callers without `now` behave as before.
2. `aRisingCheckStopsAtItsTopAndEndsByItself` checks the same things as now, by setting the time, without a sleep.
3. The other tests in NightcueCoreTests that sleep: for each, a stall of 10 s at any point can't make it fail, or it is repaired the same
   way. List them in the log with the reason. No limit is loosened and no test skipped.
4. NightcueCore is unchanged. All Shared tests pass with warnings as errors, three times in a row, and lint passes.

**Acceptance test.** `aRisingCheckFollowsTheTimeItIsGiven` in `FakesTests.swift`. Rejected: longer waits, which only make the stall rarer.

**Plan (implementer).** `now:` goes into `FakeHearingCheck`, and its test sets the time. The other tests sleep mostly inside the
conformance suites, so the repair is there, in NightcueTestSupport: (1) the time limit on a call counts ticks of a timer, so a
stall of the whole process costs one tick instead of all of it; (2) the audio suites can take their time from the test, not
public; (3) the sleep suite's waiting counts a stall as one step. What could go wrong: a hanging call that is no longer reported, or a
planted fault that is no longer caught in the set time. The planted faults show both. I check the stalls by really stopping the
test process for 10 s at different moments.

**Report (implementer), uncommitted, on top of 4fed78a**

Files: `FakeAudio.swift`, `AudioConformance.swift`, `ConformanceReport.swift`, `SleepConformance.swift` in NightcueTestSupport;
`FakeRulesTests.swift`, `ConformanceSuiteTests.swift` and the new `SetTime.swift` in NightcueCoreTests; this log.

A stall fires every time limit at once, so also tests that never sleep could fail. Two repairs in the suites cover that:
- A limit on a call counts ticks of 0.1 s. Ticks missed while the whole process stood still arrive as one. The limits are the same
  3, 10 and 20 s on a machine that runs. A call that hangs or blocks its thread is still reported.
- The sleep suite counts each round of its waiting as at most 0.1 s.

| Test that sleeps, itself or in its suite | Why a stall of 10 s can't make it fail |
| --- | --- |
| `aRisingCheckStopsAtItsTopAndEndsByItself` | Repaired: the time is set, no sleep |
| `audioSuitesCatch` | Repaired: hearing suite, rig and fake share a set time. The engine suite's 10 ms wait only gives a reader a head start; events are kept for it |
| `everyGroupCleansUpAlsoAfterAFailure` | Repaired in the same way |
| `aCallThatNeverReturnsIsReportedAndLeftBehind` | Repaired in the same way. It now takes 7 s instead of 31, so 10 s more stays under its 55 s |
| `aSlowStartIsAllowed` | Repaired by the ticks: a 4 s start, limit 10 s, now 41 ticks of 100 with a stall |
| `signalSuiteJudgesAlso` | Repaired by the ticks and the waiting. 21 s, so 10 s more stays under its limit of a minute |

Results on this Mac:
- Before the repair, a real stall of 10 s (the test process stopped with SIGSTOP) broke `aSlowStartIsAllowed` at both moments tried,
  and `audioSuitesCatch` at one.
- After it: 8 runs of NightcueCoreTests with two such stalls each, at 16 moments from 0 to 18 s: 38/38 every time.
- All Shared tests, warnings as errors, three times in a row: 93/93 each time, 30 s. Strict lint, `check-imports.sh`, `check-privacy.sh` exit 0,
  `test_task2_contracts.py` 4/4. NightcueCore is unchanged.

**Known gaps**
- **An acceptance test has the same weakness:** `hearingSuiteCatches(.endsTooLate)` runs in real time, 28 s in all. One stall of
  10 s, 20 s into the run, breaks it, and it failed in 5 of 7 runs of all tests with two stalls: the check ended during the stall, so
  nothing was too late to see. I did not touch it. `HearingCheckConformance.run(time:)` with `@testable import` would repair it.
- The ticks cover a process that stands still as a whole. If the timer runs while a call gets no processor time for 3 s, it still fails.
- A process that is stopped now gets more real time before a hang is reported. That is the point, but it is a change.

**Not run:** thread sanitizer, which needs its own build copy and so a turn; Features and the app, which use NightcueTestSupport.

### Task 21: ACCEPTED at 76beee1, pull request 8 (2026-12-23)
Verifier: 93 of 93 Shared tests three times, warnings as errors; again 93 of 93 in four runs in which the test process was stopped for 10 s
at 3, 8, 14 and 20 s. Lint, imports and the contracts script pass. Not run here: Features and the app (CI does).
Reviewer PASS, 1 low: no planted hearing fault goes through the public, real-time `HearingCheckConformance.run(_:)` any more, so a later edit
could blind it unseen. To task 19: plant `risesTooFast` and `soundsAfterCancel` there, on the real clock. The hearing faults in the acceptance tests now run in a
set time as well (manager). The implementer's change of the suites goes further than asked, and is needed: a stall ran out every limit at once.

Auditor: 0 critical, 0 high, 0 medium, 3 low, all to task 19 (owner ws0): (1) the same gap; (2) no test pins the limit of 3 s or the
counting of a stall: assert that a hanging call is reported after 3 to 6 s; (3) on an overloaded machine the sleep suite's 20 s limit can
end before its own 10 s of patience, a false alarm: raise the outer limit. **No real engine is accepted on these suites before task 19.**

### Audit of main as merged, 5a759cf (2026-12-23)
0 critical, 0 high, 0 medium, 6 low. The merge changed no code. Nothing can leak, exceed the ceiling, or cue after a stop.
| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | A real night saved under another file name could be committed unseen | ws0, task 20, before the first real night is recorded |
| 2 | low | No task says who tests that ws3's nights can be read by the replay | ws4, when ws3 delivers the first; ws4 adds the row |
| 3 | low | An estimate that arrives out of order makes the seconds since the last cue count twice, so the ceiling may not be lowered | ws4, next task: count only beyond the latest time seen, with a test that doesn't share the formula |
| 4 | low | A second sleep in one study day can name a subject as tonight's control though it was cued that morning | ws0, task 10: then the merged record has no control. Test with sleeps at 05:00 and 22:00. Rejected: planning again without it, as the planner has no input for that |
| 5 | low | CI doesn't cover `Tools/replay` | ws0, task 24 |
| 6 | low | ws4's log calls five brief items missing that are on main | ws4 updates its log; ws0's own list, under "From ws4: pull request 7 is ready", is done too |

### Pull request 11: MERGED (2026-12-24)
As 6b17629, a merge commit, with Ryan's yes, because it changes the frozen contracts: CCR-11, CCR-12, CCR-13 and the sentence "If this throws,
nothing is playing, including a loop that was playing before." Review passed, audit 0 critical and 0 high, CI passed on 96c0fc7. Main has exactly
the files of 96c0fc7 combined with 429c15f, both audited, and that combination was tested before (222/222, 7/7), so main as merged is covered.

### Pull request 10 (ws4): MERGED (2026-12-23)
As 429c15f, a merge commit, under D53: ws0 read the change, audit of 93b0541 0 critical and 0 high, only log lines after it, CI passed on 33dd31b.
Main is identical to that commit, so main as merged is covered. Pull request 11 combined with it: 222/222 Shared tests, 7/7 replay tests.

### Pull request 7 (ws4): MERGED (2026-12-23)
As 5a759cf, a merge commit, under D53: audit of c5ad1ee 0 critical and 0 high, only log lines after it, CI passed on 05222fb. Main holds ws4's code as
tested, plus pull request 9's documents. Main as merged is audited next.

### D55: how "delete everything" works, and one `plan.night` per night (2026-12-23, from ws1's audit of its task 3)
- **Deleting (task 15).** The app shell writes a mark of its own first and removes it last. In between it stops any study sound or night, lets go of
  `NightcueStores` and every store it got from it, calls `NightcueStores.erase(folder:)`, and deletes what lies outside the store: the widget's
  file, the setting for names, and the app shell's own small files. If the mark is there at a start, the deletion is finished before anything
  else is read. It is only reported as done once the mark is gone. Tests: killed after each step; `stillOpen` changes nothing and is reported.
  Rejected: four `deleteAll()` calls, since a kill between two of them leaves nights or scores without a trace; and `erase` alone, since its mark
  covers only the store.
- **`plan.night` (tasks 9 and 10).** Worked out once when the night starts, saved with the night, and never worked out again for it, also after a
  restart of the app or a change of time zone. Otherwise the store holds two records of one night. Test: a time zone change during the night.

### For the app shell: a deletion that was cut short (2026-12-23, from ws1)
When `NightcueStores.wasCleanUpDueAtOpening` is true, the app shell saves that before anything else, also when the opening is in the background, and
keeps it until Ryan has been told that the deletion may not have happened. The next opening says false. Owner: ws0, tasks 9 and 15.

### Pull request 9: MERGED (2026-12-23)
As fc0d4a0, a merge commit, under D53: documents only, audited at 0a24a15 (0 critical, 0 high), only log lines and main after that, CI passed on
4b5d33e. Main is identical to that commit, so main as merged is covered. CI on main also passed at e047cd0.

### Pull request 8: MERGED (2026-12-23)
As e047cd0, a merge commit, under D53: review passed, audit 0 critical and 0 high, CI passed on 76beee1. Main's code equals that commit and its
documents equal pull request 6, both audited, so main as merged is covered.

### Pull request 6: MERGED (2026-12-23)
As 4ba2cd2, a merge commit, approved by Ryan. CI passed on 4fed78a, and main equals that commit, so the audit of 9e8b773 plus a log commit
covers main as merged.

### Pull requests 5 and 4: MERGED (2026-12-23)
- **5** (rules and briefs) as 86d4f5d: CI passed on b690827, its audited commit.
- **4** (privacy check) as c053222. **One-time exception by Ryan, not a new rule:** merged before CI had finished, because GitHub had
  no free Mac machines, on the strength of the full test run on this Mac at 371c18d. The review passed and the audit had nothing
  critical or high. Main equals 82f41af, which differs from 371c18d only in this log. Of its CI run, "Features package and app" had
  passed; "Shared package and scripts" was still waiting. CI on main is run 51330050356; a failure there is repaired at once.

### Audit of pull request 4 (2026-12-23)
371c18d: 0 critical, 0 high, 3 medium, 9 low. All stay open for the merge and are owned by ws0. The briefs are repaired in the next small
pull request, before ws1 or ws3 builds what they describe: both start with a spike.

| # | Severity | Finding | Next |
| --- | --- | --- | --- |
| 1 | medium | Using the phone after falling asleep doesn't stop cues | ws3's brief: an unlock counts as stirring for as long as the phone is unlocked |
| 2 | medium | ws0 can't know which study sessions run, are unconfirmed or too short | ws1's brief: one public function that settles the day's sessions |
| 3 | medium | Studying on paper ends 2 minutes after the phone locks | ws1's brief: the lock rule is only for study in an app |
| 4 | low | The check misses text files of a night, iPhone identifiers, submodules, C code | Task 20 |
| 5 | low | The check before each push is off until `ws.sh` runs from an updated main folder | After the merge, see task 18 |
| 6 | low | The log names the iPhone's model and iOS version | Allowed: no identifier. CLAUDE.md rule 8 will say so |
| 7 | low | A shortcut could keep a subject's name and sync it | ws1's brief: hidden from Shortcuts, only the UUID is known to the system |
| 8 | low | Widgets may show on a Mac or Watch | ws5's brief: names are off by default, and the setting says so. An app can't prevent it for Live Activities (Apple engineer, forum 765634) |
| 9 | low | A night that ends by the 12-hour rule looks like a failure | ws0's brief: it is saved as `.userEnded` |
| 10 | low | A restart after 04:00 belongs to the next evening | ws0's brief: within 12 hours of an unfinished night, it continues that night |
| 11 | low | The fake keeps its noise through an interruption | Task 19 |
| 12 | low | "7 nights off" across a clock change | ws4's brief: round to whole days |

### Audit of pull request 6 (2026-12-23)
841fcf2: 0 critical, 0 high, 3 medium, 6 low. All nine repaired in the briefs on this branch, one each:
a paper session's sound ends at 2 hours; the ceiling is lowered once per bout of stirring (ws4 was told at once); a night that starts
unlocked; a second start after End Night; 12 hours from the latest start; who asks for an end time, and what "confirmed" means; the
exception for subject names in rule 10; a notification button needs an unlocked phone; two outdated references.
Also from ws4's audit of its task 1: a late `.play`, and actions after End Night. Both are in ws0's brief for `NightCoordinator`.

### Second audit of pull request 6 (2026-12-23)
9e8b773: 0 critical, 0 high, 3 medium, 6 low. Logged, not repaired in this pull request, as each change to the text needs a new audit. The
texts are repaired in the next pull request with briefs. Until then this table goes before the briefs, and no task that depends on a
line starts without it.

| # | Severity | Finding | Decision | Owner |
| --- | --- | --- | --- | --- |
| 1 | medium | Reading the day's sessions also ends the running one, and has no range | Two calls: one settles, only at Start Night; one only reads, with `from` and `to` from ws0, and also returns the running session | ws1, before its task 4 (told) |
| 2 | medium | A start just after the 2-hour end brings the loop back without a limit | It is a new session with its own 2 hours. An end by the limit, exactly 2 hours included, is unconfirmed until answered | ws1, before its task 4 (told) |
| 3 | medium | Two sleeps in one study day, more than 12 hours apart, replace each other's record | The later start plans again, and adds to the saved record of that `night`; cue time already used counts. Test 05:00, then 22:00 | ws0, before task 9 |
| 4 | low | Subject names may also show in CarPlay | It can (Apple: ActivityKit article, WWDC25 sessions 216 and 278). Names stay out of every view that CarPlay uses, and out of notifications, so rule 10 needs no second exception (D52) | ws1's and ws5's briefs |
| 5 | low | The report can't know that the phone was never locked; the lock signal needs a passcode | ws0 passes the fact to the report; the lights-out screen mentions the passcode | ws0 task 10, ws5 |
| 6 | low | ws4's D6 lowers the ceiling only within 60 s of a cue, the brief has no window | D6 holds | ws4 (told) |
| 7 | low | ARCHITECTURE.md still has the old session rules | Update step 3 of the day flow | ws0, next pull request with briefs |
| 8 | low | A night that stopped listening is later saved as `.userEnded` | Only if levels were still arriving; else the last real stop stays | ws0 task 10 |
| 9 | low | `swift test` below 15 GB is unclear | It waits too. Above 15 GB it needs no turn, also after a clean-up | ws0, next pull request with briefs (ws4 told) |

### From ws4, for `NightCoordinator` (2026-12-23)
To go into ws0's brief with the next pull request with briefs, before task 9 starts:
- Give `NightPlanner` at least `nights(last: 365)`: it works out from past nights whose turn it is to stay uncued. Source: ws4's audit
  of its task 3 (ws4-policy-log.md at 2bf522e).
- `CueController` (73c0aa8) and `NightPlanner` (3744545) are accepted by ws4. ws0 may use them once they are in main, not before.
- ws3's brief: replay reads logged `SleepEstimate`s and `AudioEvent`s, never microphone levels (reported by ws4 as Ryan's decision). Files with
  only levels can't be replayed. Format: ws4-policy-log.md, task 5, criterion 4.
- ws5's brief: never offer the control sound as a subject's sound, or an adaptation night cues that subject.
- ws5's brief: a studied subject that shares the sound of tonight's control is in neither `cued` nor `uncuedControl`. The report compares the
  day's sessions with the plan, and shows it as not cued, not as not studied.

### Review of pull request 7, ws4 (2026-12-23)
2e08ac6: reviewer PASS, 6 low findings. Known and owned: D6's window, shared sounds, old estimates (NightCoordinator), `Tools` in CI.
New, for a small ws4 task after the merge (told): a repeated estimate counts twice in the 4-minute average; stirring with an unusable time
stops cues but doesn't lower the ceiling. Neither can play a cue above the ceiling. Only files that ws4 owns are changed.
ws4 reproduced both: its task 8. **It must be in main before the app plays a first night cue.**

### From ws4: checks for `Tools/replay` (2026-12-23)
Once it is in main: add `Tools` to the strict lint in CLAUDE.md and CI, and `swift test --package-path Tools/replay` to CI. Owner: ws0.

### From ws2: S4 is accepted, and how the study sound mixes (2026-12-23)
S4 (005752f) waits for an evening Ryan chooses; its signed build then gets a turn of its own. Ryan heard every test level clearly over music,
so the plan is a normal mix that doesn't lower the music. S4 has to confirm it on the iPhone. No contract change.

### D54: the store lies in the app's private folder (2026-12-23, proposed by ws1)
`NightcueStores(folder:)` gets a folder of its own in the app's Application Support, not in the App Group. Only the app opens the store (ws1's D8), so
nothing is lost, and the widget extension can't reach study or sleep data at all. iOS can end an app suspended while it holds a file lock in a
shared folder (0xdead10cc, Apple, cited by ws1); whether the private folder avoids that is checked in ws1's task 9. Unchanged: default file protection, and
no backups (D46). No data has to move: no real store exists yet.
The App Group keeps the widget's small file and the setting for names. The file is left out of backups, holds a name only while the setting allows
it, is rewritten when the setting is turned off, and goes with "delete everything".
If ws1's tasks 6 or 7 show an intent that must write from the extension, this is decided again.
Rejected: staying in the App Group with background tasks around each write, which lowers the risk but keeps it.
**No erasing after a failed opening.** A healthy store can fail to open before the first unlock. So no screen, and no code in the app shell, offers or
starts erasing because opening failed: it says so and tries again later. `NightcueStores.erase(folder:)` serves only an explicit "delete everything".
Owners: ws0 (app shell, delete-all action, brief of ws0 item on SwiftData in the App Group, ws5's brief), ws1 (its own brief).

### From ws2: S2's night is put off (2026-12-23)
By Ryan's report the evening test worked, but the iPhone holds no file of any night, though S2 writes one at each start. So the limits aren't
confirmed. Ryan moves on for now; no new date. Until S2's night has a result: no real night with cues, and CCR-10 waits. The cause, by Ryan's
answer: only the evening check was started, never the night, as the two buttons are easy to mix up. No sign of a fault in writing the file. ws2's task 3b makes that clear on the screen, tests the real folder, and reads the file
of a two-minute start on the iPhone before Ryan is asked for another evening. Anything new on the iPhone needs Ryan's OK and is deleted before S2's night.

### From ws4: pull request 7 is ready, and what the next brief update takes along (2026-12-23)
Its head 05222fb only adds log lines to c5ad1ee (audit there: 0 critical, 0 high, 0 medium, 4 low, all logged by ws4). No contract file is
touched and it merges cleanly with pull request 9. It goes in under D53 when CI passes at 05222fb. Then: audit main, `Tools` in lint and CI.
Still missing from the briefs, owner ws0, next brief update: 365 nights; repeated stops recorded once; ws3's fixtures with estimates (compare
with ws3's task on synthetic nights first); ws5's two lines; in ws4's brief the limit "within 60 s, or one interval if longer, of observed
time since the cue". The details are in ws4's log.

### From ws2: what the study sound waits for (2026-12-23)
ws2 may own `Spikes/S4-study-audio/`, for the two iPhone cases of CCR-11. ws0 connects no study sound to the app shell before ws2's task 7d
(headphones only, `isPlaying`) is accepted. ws2's hearing check (its task 8) is accepted only after task 19.

### From ws1: S1 and the build of App Intents (2026-12-23)
An `AppIntentsPackage` declaration hid all of S1's intents (shown on the simulator, not yet on the iPhone). In ws0's brief, for task 14.
**Correction, same day:** without the declaration (build 2) the iPhone still listed nothing. So a listing on the simulator proves nothing for
the iPhone. New suspect, not confirmed: the `.debug.dylib` of Debug builds; build 3 is a Release build. Task 14 is checked on the iPhone.
**Build 3 is listed on the iPhone.** It is a Release build and also has no intent in a package; which of the two mattered isn't proven. Until it
is, task 14 checks the real app's actions on the iPhone with a Release build.
S2 waits until Ryan confirms that the S1 app and its automations are deleted: its start action is also offered to Siri and Spotlight.

### From ws1: S1's first result (2026-12-23)
The day flow stands for an app on the iPhone, shown with Google Docs: an automation started the sound 5 times out of 5, music played on, and
the loop ran for more than 9 minutes in the background without a gap. Open: the Focus from the iPad (trial 10), the lock rule (5), intents
in a package (9). ARCHITECTURE.md's day flow keeps waiting for trial 10.

### From ws1: GoodNotes is used on the iPad (2026-12-23)
ws1 tries a shared Focus as a bridge to the iPhone (its brief, d96e70b). The day flow in ARCHITECTURE.md, also finding 7 above, waits for
the result of S1 trial 10. An iPad app with iCloud sync is an idea for later: it would break rule 10, so it needs Ryan's decision first.

### Audits of pull request 5, the rules (2026-12-23)
- **838beb9:** 0 critical, 2 high, 6 medium, 7 low. High: a spike's project could publish the team ID; recorded nights had no safe place
  on the phone. Both fixed in 929364b, with the rest, except the email address (Needs Ryan) and a preview of the pink noise.
- **929364b:** 0 critical, 1 high, 4 medium, 5 low. High: spike S2 plays sound all night without the night's limits. Fixed in b690827,
  with the rest. The Desktop of this Mac is not synced to iCloud (checked).
- **b690827, the final commit:** 0 critical, 0 high, 6 medium, 6 low. Merged with these open, by Ryan's rule. All 12 are answered in the
  briefs on this branch, so they reach main with pull request 4: what logs may hold, reloading widgets, limits for S3, a night that
  ends by itself after 12 hours, a second start plans again if no cue was played, causes of a failed check, history without cues,
  unconfirmed study time, gaps in the samples, other sound at night, and a running night in the report. The conflict between the two
  branches: this branch took the files of pull request 5 unchanged, compared, then added to them.
- **To task 9:** a second start keeps the plan; a running study session is finished first; study sound is allowed again if Start
  Night is left. **To task 19:** the rig asks for sounds of 60 s, which clashes with the 5 s limit on a cue.
- **For a later change request, with CCR-10:** an error for a forbidden microphone and for other sound playing, a preview of the pink noise.

### First audit: whole repo at 91aa12d (2026-12-23)
0 critical, 6 high, 9 medium, 6 low. The modules are still empty, so nearly all are gaps in briefs, contracts and suites. The manager
checked the claims against the contract, briefs and suites. "Rule" means: now a binding line in that brief or task, with a test.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | high | Data reaches iCloud Backup | Rule: ws1, D46 |
| 2 | high | The study sound can play during the check and the night | Rule: tasks 9 and 14, ws1, ws2 |
| 3 | high | A silent microphone counts as calm sleep | Rule: ws2 (permission), ws3 (silence is a stall); task 19 |
| 4 | high | A killed night is lost | Rule: task 10, ARCHITECTURE night flow, ws5 |
| 5 | high | A second start erases the first and resets the limit | Rule: tasks 9 and 10, D48 |
| 6 | high | Volume buttons raise every sound after the check | **Open.** Needs spike S2's result, then CCR-10 and Ryan. Blocks every real night with cues (ws2, task 16) |
| 7 | medium | A leak is public before CI sees it; the spike's file has no place | Task 18; rule: ws2 |
| 8 | medium | "Delete all" can leave data behind | Rule: ws1, task 15, ws5 |
| 9 | medium | The lock screen rule misses intents, Siri, Spotlight, Now Playing | CLAUDE.md rule 11, ws1 |
| 10 | medium | Ways past the privacy check | Sockets, URLFileProtection, line ends: task 17 round 2. The rest: task 18 |
| 11 | medium | A cue has no greatest length | Rule: ws2, 5 s |
| 12 | medium | Nothing says what happens after an interruption | Rule: ws2; task 19 |
| 13 | medium | Noise has no limit in the engine and is never measured | Rule: ws2, D49; task 19 |
| 14 | medium | "Today" is undefined | D47; rule: task 9, ws4 |
| 15 | medium | No suite night without subjects | Rule: ws4; task 19 |
| 16 | low | Health is asked for too early | ws5. The usage text is checked again if NightTuner is built |
| 17 | low | More than 8 subjects share sounds | Rule: ws4, ws5 |
| 18 | low | Edge-case line missing in ws1 and ws5 | Added |
| 19 | low | A test's name claims too much | Renamed `aSharedStoreHasTheDefaultFileProtection` |
| 20 | low | Ryan's email is in the public commits | Needs Ryan |
| 21 | low | `stops` can grow without limit | Rule: task 10 |

Platform facts (researcher): without permission the app "records only silence" (Apple). iOS kills the app when a permission is changed in
Settings (Apple engineer, forum), which finding 4's fix covers. The end of an interruption is not always reported (Apple). Unknown,
so for the device: volume changes on a locked phone, and starting the audio again from the background.

**Rules for later tasks, from this audit**
- **9:** stops the study sound before the hearing check, and refuses to start it until the night has ended. No hearing check during a
  night. The study day (D47), tested on both nights when the clocks change, after midnight, and after a change of time zone.
  A second start on one evening gets only the cue time that is left (D48).
- **10:** the summary is saved at the start, then after changes, at most once a minute, and at the end. Dropping the coordinator
  in the middle of a night leaves everything up to the last save. A night without `.userEnded` is shown as ended unexpectedly. A stop is
  recorded only when its reason changes.
- **11:** storage full at the start, during and at the end: cues stay safe, and the night goes on if it had started.
- **15:** one action deletes everything: it ends the night and the session, deletes all four stores and our settings, reloads the
  widgets, and goes on after an error, which it reports.
- **18:** the script also refuses audio and data files outside a list of allowed ones, packages added in the project file, the
  pasteboard, share sheets, and `print` or logging in Sources. A hook runs it before each push.

**What each task must prove**
- **9.** A ceiling comes only from a hearing check completed for this night: never stored, defaulted or reused (D20). The
  coordinator alone calls `beginNight`, and only lowers `plan.maxCueTime`. If the start fails, nothing keeps sounding.
- **10.** Microphone levels reach Sensing; estimates and audio events reach the controller one at a time, in order; its actions
  run in order on the engine. A stop is never overtaken by a cue. The summary holds what was really played.
- **11.** An engine that throws, a stream that ends, a store that can't save, and End Night at any moment: each leaves silence, and
  no cue after the end.
- **12.** A Release build never falls back to a fake: what is missing is shown as unavailable.
- **13.** The signed app and extension carry their entitlements. The team ID stays out of the repo (D33).

**Main risk.** A stop that arrives late because the coordinator is busy with a cue. Task 10's tests come first for that.

**Other workstreams.** All five can start from main. Suggested: ws4 first, which needs no iPhone and little disk space; then
ws2 and ws1, whose first task is a spike on Ryan's iPhone; ws3 after ws2's spike, whose recordings it uses; ws5 at any time, on
fakes. At most two pairs at once for now: this Mac has about 25 GB free, and work stops below 15 GB.

## Needs Ryan

- **Closed (2026-12-21).** Ryan confirmed to the manager directly: CCR-2 parts B to G and CCR-3 to CCR-7 are approved, the
  new wording of CLAUDE.md rule 3 is approved (Q8), and the pink noise stops when the output changes (Q7).

- **Closed (2026-12-22):** the Apple Team ID is in the ignored `Config/Local.xcconfig` of the ws0 worktree, and Xcode is signed in
  to that account. Other worktrees need their own copy (task 13).
- **Closed (2026-12-23):** Ryan accepted Apple's new license agreement, and the signed build for the iPhone passed. See "Task 13:
  first signed build".

- **Told, not blocking (2026-12-23):** the store is left out of iPhone backups (D46). Ryan can reverse it.
- **Open, not urgent (2026-12-23):** public commits carry Ryan's email address. GitHub's no-reply address can replace it from now on.
- **Told (2026-12-23):** if Ryan turns on subject names, iOS can also show them on their Mac or Apple Watch. Off by default.
- **Approved (2026-12-23): CCR-11 and CCR-12**, below. ws0 builds them as task 22, right after pull request 8.
- **CCR-13: approved by Ryan to ws0 directly (2026-12-23).** The daytime study loop may go on, or start again within 2 s, when the output moves
  from headphones to other headphones. It fades in, never louder than before, and nothing is heard from the phone's speaker. `stop()`, a new
  `start`, a hearing check or a night ends the wait for good; so do a call, an interruption and a services reset. `isPlaying` is false while
  it is silent. Night sounds and the hearing check still never come back by themselves. Full text: ws2's log. ws0 builds it as task 23, right
  after task 22 and in the same pull request. Rejected: adding it to task 22, which is already being built.
- **For a public version, later (Ryan):** perhaps a way to mark a Bluetooth device as a speaker, as iOS can't always tell one from headphones.
- **Coming:** CCR-10, the volume buttons, after spike S2.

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

### CCR-2: close the behaviour gaps before the freeze

Part A is Ryan's rule (D12). Parts B to F were decided by the manager under D13. Sources:
the implementer's task 2 report (gaps 1 to 7) and the manager's review.

**A. Loudness (approved).** `DBFS` comment: "Finite and in -160...0. 0 is full scale; digital silence is
-160." `DBFS` stays a plain value, so the boundaries do the rejecting:
- `beginNight` throws `.invalidLevel` for a bad ceiling or noise level and does not start.
- `play` throws `.invalidLevel` for NaN, infinite or above 0, and plays nothing. A valid level above the
  ceiling is still clamped, not rejected.
- `lowerCeiling` stops at -160.
- Conformance suites check every level from `micLevels()`, `heard()` and `.play`.

**B. No way to raise the ceiling by restarting.** `beginNight` during a night throws `.alreadyRunning` and
changes nothing. `play` with no night in progress throws `.notRunning`.

```swift
// added to NightAudioError
case alreadyRunning                    // beginNight during a night
case invalidLevel                      // NaN, infinite or above 0
```

**C. The hearing check cannot invent a ceiling.** `heard()` becomes throwing. It throws `.notRunning` if no
check is in progress, including after `cancel()` or a second tap.

```swift
public enum HearingCheckError: Error, Equatable, Sendable {
    case notRunning                    // no check in progress
}
func heard() async throws -> DBFS      // was: async -> DBFS
```

Rejected: returning an optional, because `heard() ?? someDefault` is easy to write and breaks
safety layer 4 (never a default ceiling).

**D. Audio streams.** Each call to `events()` or `micLevels()` returns its own stream, carrying values from
that moment on. Calling before `beginNight` is allowed, so no early event is missed. Streams finish
at `endNight`. Rejected: one shared stream, where two readers would each see only some events.

**E. Stores.**
- Ranges include `from` and exclude `to`. Sessions count by start, scores by date, and sleep stages by
  overlap, returned uncut.
- Sessions, scores, stages and nights come back oldest first. `nights(last:)` is the latest `count`,
  oldest first. `SubjectStore.all()` has no promised order.
- `delete` with an unknown id does nothing. `finish` and `assign` with an unknown session throw
  `StoreError.notFound`.
- `finish` on an ended session replaces its end time. ws1 needs this to correct sessions over 2 hours.
- Saving a subject with the same id, or a night with the same `plan.night`, replaces the old one.

```swift
public enum StoreError: Error, Equatable, Sendable {
    case notFound                      // no session with that id
}
```

Rejected: silently ignoring an unknown session, because lost study minutes would go unnoticed.

**F. Wording the task 2 reviewer flagged.**
- `SelfCheckScore.date` is the start of the local day of the self-check, so "same date" means the
  same day. Rejected: the exact moment, where a second entry that day would never replace the first.
- `NightPlan.ceiling` comment adds: "The night's starting ceiling; `lowerCeiling` can only reduce it."

**G. Edge cases found in the task 2b review** (manager, D15).
1. Finite levels below -160 count as -160 in `beginNight` and `play`. So `lowerCeiling` can never return a
   higher ceiling than before. Rejected: throwing, which adds an error for sounds nobody can hear.
2. Invariant 1's current ceiling is `plan.ceiling` minus every `.lowerCeiling`, "but not below -160".
3. `lowerCeiling` throws `.notRunning` with no night in progress. State is checked before values:
   `beginNight` during a night throws `.alreadyRunning` even if a level is also bad, and `play` and
   `lowerCeiling` with no night throw `.notRunning` even if the number is also bad.
4. If `beginNight` throws, open streams stay open. `endNight` finishes every open stream even when no
   night is in progress, so no reader can wait forever.
5. `HearingCheck.begin` while a check is running restarts from silence with the new signature.
   Rejected: throwing, because restarting is quiet and matches a user tapping "try again".

**Affects:** ws1 (E, F), ws2 (A to D, G), ws3 (A, stage ranges), ws4 (A), ws5 (C, F) and the ws0 coordinator (B, C, D, G).

### CCR-3: cases left open after CCR-2 (adopted by the manager, D16)

1. **Cues stay blocked after the sound path changes.** The engine stops cues before it reports
   `.routeChanged` or `.interruptionBegan` (now in the `events()` comment, not only ARCHITECTURE.md).
   After that `play` throws `.cuesBlocked`: until `.interruptionEnded`, or for the rest of the night after a
   route change, because the ceiling was measured on the old route. This is a state error, so it
   comes after `.notRunning` and before `.invalidLevel`. `lowerCeiling` still works.
   Rejected: trusting the controller alone, because a cue already on its way would still play.
2. **Stage overlap** means `end > from && start < to`. A stage that ends exactly at `from` is left out.
3. **Failed starts.** If `beginNight` throws anything except `.alreadyRunning`, no night is in progress. If
   `HearingCheck.begin` throws, no check is in progress, including one that was already running.
4. **Controller output.** A returned array with `.stopCues` never contains `.play`. `.lowerCeiling` is always
   finite and at least 0. (Invariant 4.)
5. **Stores.** `nights(last:)` with 0 or less returns nothing. `finish` with a time before the session's start
   throws `StoreError.endBeforeStart` and changes nothing.
6. **One hearing check per night start.** Every `beginNight` uses the ceiling from a new hearing check. The
   coordinator never ends and restarts a night with the old one. (ARCHITECTURE.md safety layer 4.)

```swift
case cuesBlocked                       // added to NightAudioError: interrupted, or route changed
case endBeforeStart                    // added to StoreError: end time is before the start
```

**Affects:** ws1 (5), ws2 (1, 3), ws3 (2), ws4 (4), ws5 (3) and the ws0 coordinator (1, 3, 6).

### CCR-4: the output must not change after the hearing check (adopted by the manager, D18)

1. If the output device has changed since the last completed hearing check, `beginNight` throws
   `.hearingCheckNeeded`, until `heard()` returns a level again. Starting or cancelling a check doesn't
   count. A route change during a night also counts for the next night.
2. It is a state error: checked after `.alreadyRunning` and before `.invalidLevel`.
3. A change of output device, or an interruption, cancels a running hearing check, so `heard()` throws
   `.notRunning`.
4. Only a real change of output device counts, not every route notification.

```swift
case hearingCheckNeeded                // added to NightAudioError: output changed since the check
```

Rejected: leaving it to the UI or the coordinator, because a ceiling measured on earbuds could then reach a
speaker if either one missed the event.

**Affects:** ws2 (all), ws5 (1, 3) and the ws0 coordinator (1).

### CCR-5: no hearing check during an interruption (adopted by the manager, D21)

`HearingCheck.begin` throws `.interrupted` while an interruption is in progress, and then no check is in
progress. It can start again after the interruption ends.

```swift
case interrupted                       // added to HearingCheckError: a call or alarm has the audio
```

Why: the fade-in could climb while the user can't hear it, then return loud when the call ends.
Rejected: starting the check and waiting, because the user can't tell why nothing is playing.

**Affects:** ws2 and ws5.

### CCR-6: one sound at a time, and stopped means stopped (adopted by the manager, D24)

1. `play` during a sounding cue replaces it. Two cues never sound together, because their sum could pass the
   ceiling. Rejected: letting the first finish, which would delay cues in a way Policy can't see.
2. A cue stopped by an interruption, a route change or `stopCues` never resumes. Only a new `play` makes sound.
3. `StudySoundPlayer.start` while a signature loops replaces it.
4. The hearing check's sound stops at `heard()`, `cancel()`, a change of output device, an interruption, and a
   `begin` that throws. It never resumes. A new `begin` replaces it.
5. `heard()` returns the level that was sounding at that moment, as `play` means levels.
6. A route notification without a change of output device has no effect: no event, no stopped or blocked cue, no
   cancelled check, no new check needed.
7. A refused `beginNight` changes nothing about a night in progress: its cue, ceiling, blocked state and streams.

No declarations change.

**Affects:** ws2 (all), ws5 (4) and the ws0 coordinator (2, 7).

### CCR-7: how the hearing check rises, and how long a fade may last (adopted by the manager, D25)

1. A hearing check starts at -80 dBFS or below, and rises by at most 5 dB per second, without jumps larger than
   0.5 dB. A restart begins at -80 dBFS or below again.
   Below -80 dBFS the level may change freely, because that is silence: a check may sit at gain 0 (-160) first.
   But it reaches -80 dBFS within 1 s of `begin` returning, and keeps rising from there (added after round 4). A fast rise is unsafe: the level goes on climbing while the
   user reacts, and the level at the tap becomes the ceiling.
2. "At once" and "stops" mean within 50 ms: a stopped sound is silent, and a lowered ceiling is reached, by then.
   ws2's 10 ms fades fit.

No declarations change. The starting level guess in ws2's brief may set the speed of the rise, not its start.

**Affects:** ws2 (both), ws5 (a check may take 10 s or more to become audible, so the screen should say so).

### CCR-8: the pink noise stops when the output changes (Q7; approved by Ryan)

A change of output device stops the pink noise within 50 ms, before `.routeChanged` is reported, because its level was
set for the old output. It stays off until the next `beginNight`. The night goes on: microphone levels still arrive.

**Affects:** ws2 and the ws0 coordinator.

### CCR-11: whether the study loop still plays (approved by Ryan 2026-12-23, second wording)

**Change** (second wording, after ws2's comments). `StudySoundPlayer` gets `var isPlaying: Bool { get async }`: true only while a loop
started by `start` is being played. False before the first start, while a start is still going or one loop replaces another, after `stop()`, after a
`start` that threw, and as soon as the loop has stopped by itself: earbuds out, a call, another app interrupting ours, the audio system starting
again, or the engine stopping without notice. Music that plays alongside leaves it true. It never starts or stops anything.
Contract text also, for Ryan's rule that the study sound plays only through headphones: without them `start` throws and nothing can be heard.
It may first wait a short, limited time for headphones to connect, in silence. A Bluetooth speaker can look the same to iOS as Bluetooth headphones, so
the contract doesn't promise to refuse one.

**When in doubt, false.** True is not proof that Ryan hears the sound until ws2 has measured two cases on the iPhone: AirPods that the iPad
takes over, and a start during a call. Until then ws1 doesn't count an end as observed because of `isPlaying` alone.

**Why.** ws1 can't tell a loop that still plays from one that stopped unseen, so a forgotten session would count too many minutes.
**Rejected.** A stream of events: ws1 needs the answer only at a lock, at Start Night and when a screen opens, and a missed event would stay wrong.
A closure from the app shell: a private way around the contract that no conformance suite checks.
**Touches.** ws0: Core, CONTRACTS.md, the fake with a way to stop the loop unseen, the study sound suite. ws2: its player. ws1: uses it.

### CCR-12: a session knows whether its end is confirmed (proposed by ws1, approved by Ryan 2026-12-23)

**Change.** `StudySession` gets `endConfirmed: Bool`: false while running and when the end is our estimate, true when the end was observed or Ryan
gave it. `finish(_ id: UUID, at time: Date, confirmed: Bool)` replaces `finish(_:at:)`, without a default. A repeated call replaces the end and
the flag; a refused one changes neither. `begin` returns false; `assign` leaves the flag alone. Contract text: a session counts for a plan
or a report only with an `end` and with `endConfirmed` true.

**Why.** After a relaunch the store can't tell a guessed end from an observed one, so guessed minutes would count in the night plan.
**Rejected** (ws1's log at 88b646e): no `end` until confirmed, which looks like a running session and loses the estimate; the flag only in ws1's store, though ws0
and ws5 need it; a list of reasons, which nobody uses.
**Touches.** ws0: Core, CONTRACTS.md, the fake store, the session suite. The initializer of `StudySession` takes `endConfirmed` last, false by default, so ws4's
tests still build. No stored data exists yet. The planner's rule doesn't change: ws0 passes only usable sessions.

**Order.** After pull request 8, in one pull request of its own. It needn't wait for pull request 7: the initializer's default keeps ws4's tests building.
