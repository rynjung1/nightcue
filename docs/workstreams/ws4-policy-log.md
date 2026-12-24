# ws4-policy log

## Tasks

Ryan gave the go on 2026-12-23.

| # | Task | Status |
| --- | --- | --- |
| 1 | CueController: when to cue, rotation by weight, cap and window end, a stop on all four causes, silence after a route change | accepted at d17cce9 |
| 2 | CueController: lower the ceiling on stirring, 5 calm minutes before cues return, property tests over generated nights | accepted at 6709b37 |
| 2b | CueController: only observed minutes count towards the 5 calm minutes | accepted at 73c0aa8 |
| 3 | NightPlanner, an ordinary night: who qualifies, minutes, weights, defaults, whose turn it is as the control | accepted at 40433d2 |
| 4 | NightPlanner: adaptation nights, shared signatures, history with a wrong date | accepted at 3744545 |
| 5 | ReplaySimulator: a logged night through CueController, share of cues in Health-deep sleep | accepted at 48e9cc3 |
| 6 | `Tools/replay`: a thin command-line runner around task 5 | accepted at 2ce665c |
| 7 | Milestone: edge-case table, final audit, pull request to main | merged as 5a759cf, pull request 7 |
| 8 | CueController: repeated estimates count once; stirring at an unclear time still lowers the ceiling | accepted at bea3861 |
| 9 | CueController: an estimate out of order doesn't count the same seconds twice | accepted at 93b0541 |
| - | NightTuner | parked: optional, and Ryan has no sleep tracker |

Baseline at c053222: `swift test --package-path Packages/Shared`, 92 tests passed.

### Task 1: CueController, when to cue

**Goal.** `public struct CueController: CueControlling` with `public init(plan: NightPlan)`, in `Sources/NightcuePolicy/`.

**Acceptance criteria.** Every time is `estimate.time`; "calm run" is defined in D2.
1. It passes `CueControllingConformance`.
2. It cues only when onset is known, inside `cueWindow` (both ends included), at least `cueInterval` after the last cue, with the
   average `pDeep` of the last 4 minutes at least 0.9 and the latest at least 0.85. A steady 0.9 cues: allow for rounding.
3. There is no cue in the first 4 minutes of a calm run (D2). A `pDeep` that is NaN or outside 0...1 never cues.
4. At most `maxCueTime / cueInterval` cues. At the cap or the window's end it stops for good, with one `.stopCues` (D3).
5. Every stirring, signal loss, route change and interruption gives its `.stopCues` in the same call, at any time and on every
   repeat; stirring together with signal loss gives both reasons. No `.play` beside a stop.
6. No `.play` after a route change for the rest of the night, nor between an interruption's beginning and its end. The end
   itself returns nothing. If it never comes, the night stays silent.
7. Each cue plays the sound furthest behind its weight's share; plan order breaks ties. Weights that are not finite and above 0
   never play. An adaptation night plays only the control sound. Any other night without subjects plays nothing.
8. The level is `plan.ceiling`, or -160 if it is lower. A plan whose ceiling is not finite or is above 0, whose interval is not
   finite or not above 0, or whose cap is not finite or is too small for one cue, plays nothing and doesn't crash; causes still stop.
9. No randomness, clock, I/O, logging, force unwraps or shared state. Tests, strict lint, import and privacy checks pass.

**Acceptance tests.** `CueTimingTests.swift` (13), `CueStopTests.swift` (4), `CueSoundTests.swift` (7), with `NightRig.swift`. The test
target doesn't compile until `CueController` exists. On a scratch copy a trial controller passed all 24, and 16 of 17 planted
faults were caught. The other, dropping the check that an estimate is newer, changes nothing: the interval already covers it.

**Out of scope.** Lowering the ceiling, and the 5 calm minutes after stirring or an interruption (task 2). The planner. Test support.
**Main risk.** State that survives a stop when it shouldn't, so that a cue comes too soon after a gap or a lost signal.

**Night edge cases** (numbers from `.claude/agents/auditor.md`)

| Case | Here |
| --- | --- |
| 1, 2 interruptions | Criteria 5 and 6; the 5 minutes in task 2 |
| 3 earbuds drop and return | Criterion 6 |
| 4, 5, 6 power, battery, killed app | No state is kept outside the struct. Nothing starts by itself; a second start by Ryan gets only the cue time that is left (ws0's D48) |
| 7, 10 locked phone, full storage | No I/O here: ws1 and ws0 |
| 8 microphone denied | ws3 reports a lost signal; criterion 5 |
| 9 time changes | Only differences between `Date`s count. An estimate that goes back in time starts the calm run again |
| 11 no study | Criterion 7 |
| 12 several subjects | Criterion 7 |

**Implementer's plan.**
- Files: `CueController.swift` (the rules) and `CalmRun.swift` (the 4 minutes of `pDeep`) replace `Placeholder.swift`;
  `CueControllerTests.swift` replaces my placeholder test. No contract change, nothing outside my paths.
- Each estimate: update the calm run, collect the causes to stop, add the final stop if it is due, and only if there is no stop at
  all, check whether a cue may play. So a `.play` can't stand beside a stop.
- Readings of the spec: the average is a plain mean of the estimates in the last 4 minutes. A stirring estimate with a usable
  `pDeep` stays in the calm run, as D2 doesn't list stirring. A final stop that is due with a cause is returned in the same array,
  after the cause. If cap and window end come due with the same estimate, it is `.capReached`. A window that starts before 0
  still gives no cue before onset (brief). Any plan, silent or not, gets its `.windowEnded`.
- What could go wrong: rounding (average, ties between shares, cap), times that are NaN or go back, and state kept over a gap.
  Checks are written so that NaN fails them, and rounding may only delay or drop a cue, except for the tolerance on 0.9.

**Implementer's report (code at 3e16a79).**
- Files: `CueController.swift` and `CalmRun.swift` added, `Placeholder.swift` removed; `CueControllerTests.swift` (10 tests) replaces my
  placeholder test.
- `swift test`, run as two halves, each a clean build: `--filter NightcueCore` 90 passed, `--filter NightcuePolicy` 34 passed (24 acceptance,
  10 mine). 0 failures, 0 compiler warnings. Strict lint, `check-imports.sh` and `check-privacy.sh`: no violations.
- Not run: the two `xcodebuild` commands (nothing in Features or the app changed), Linux, a device.
- Edge cases: 1, 2, 3, 8, 11 and 12 have tests here. 9 has only the test for a time that goes back. 4 to 7 and 10 are not this
  module's, as the table says.
- Known gaps: (a) until task 2, a cue can come with the first calm estimate after stirring or an interruption, and the ceiling is
  not lowered. (b) The average is a plain mean, so estimates that come unevenly weigh their busy moments more. (c) If the clock
  jumps back after a cue, there are no cues until it has passed that cue again; one estimate dated past the window ends the night.
  Both are silent, so safe. (d) If the control has the same signature as a cued subject, it plays: the plan names only the
  control's subject, so task 4 must prevent it.

### Task 2: CueController, recovery after a disturbance

**Goal.** A disturbance makes the rest of the night quieter, and cues return only after 5 calm minutes.

**Acceptance criteria.** Every time is `estimate.time`. Task 1's criteria still hold.
1. A stirring estimate at most 60 s after the last cue, or at most one `cueInterval` if that is longer, also returns
   `.lowerCeiling(byDecibels: 3)`, after every stop in the array. Once per cue: it needs a cue newer than the last lowering (D6).
   This holds also once the cues are over for the night. Nothing else lowers the ceiling.
2. Every later cue plays at `plan.ceiling` minus all lowerings so far, never below -160.
3. No cue comes in the 5 minutes after a stirring estimate, wherever it falls in the night. At 5 minutes exactly it may.
4. After `.interruptionEnded` the same 5 minutes count from the next estimate, as the event has no time (D7). Stirring starts them
   again. A lost signal during the interruption doesn't end it.
5. Waits only add up: an earlier time after a clock jump never shortens one. Cap, interval and rotation go on across disturbances.
6. The generated nights give exactly the expected answers, the same from two controllers. All checks of task 1's criterion 9 pass.

**Acceptance tests.** `CueRecoveryTests.swift` (14) and `GeneratedNightTests.swift` (2,000 nights in 8 parts), beside task 1's. On a scratch copy
a trial version passed all 38 at 1486c27, and all 13 planted faults were caught. Added after that, not tried there:
10 minutes of unbroken stirring lower the ceiling once. Two of task 1's tests changed: a silent ceiling must now
really cue, and stirring after a clock jump may come with a lowering.

**Out of scope.** The planner, replay, time-weighted averages.
**Main risk.** A wait that ends too early when stirring, an interruption and a lost signal overlap.
**Night edge cases.** 1 and 2: criteria 3 to 5. 9: criterion 5. The others are as in task 1.

**Implementer's plan.**
- Files: `CueController.swift` and `CueControllerTests.swift`. No contract change, nothing outside my paths.
- New state: the current level, whether a cue has played since the last lowering, the latest start of a wait, and whether a wait still has to
  start at the next estimate (after an interruption). A wait's start only ever moves later. The calm run stays as it is.
- Order in one answer: causes, the final stop if due, then the lowering. A lowering always comes with a stop, so never with a cue.
- My reading: stirring in an estimate whose time is not a finite number starts its wait at the next estimate that has one.
- What could go wrong: waits that overlap or are replaced by an earlier one, and a lowering counted twice or missed after the last cue.

**Implementer's report (code at e1edff1).**
- Files: `CueController.swift`; `CueControllerTests.swift` (6 new tests, 16 in all; one of task 1's now also expects the lowering).
- `swift test --package-path Packages/Shared`, in the existing build folder: 145 passed, 0 failed (39 acceptance, 16 mine, 90 core). No
  compiler warnings for what was rebuilt; not a clean build, to save disk space. Strict lint, `check-imports.sh` and
  `check-privacy.sh`: no violations.
- Not run: `xcodebuild` (nothing in Features or the app changed), Linux, a device.
- Edge cases: 1 and 2 are now complete here, with tests for a second interruption, stirring during one, and a clock that goes back
  around one. 9: a clock that goes back can only make a wait longer.
- Known gaps: a clock that jumps forward ends a wait early, because `estimate.time` is the only time known here; over 60 s it also
  breaks the calm run, so at least 4 minutes of estimates still follow. Task 1's gaps (b) to (d) remain; (a) is closed.

### Task 2b: only observed minutes count

**Goal.** The 5 calm minutes after a disturbance are 5 minutes that were really observed.

**Acceptance criteria**
1. Once there has been stirring or an ended interruption, a cue also needs the calm run (D2) to be at least 5 minutes old. Before the
   first disturbance of the night, 4 minutes stay enough.
2. Everything in tasks 1 and 2 still holds.

**Acceptance tests.** `aSignalLostAfterStirringStartsTheFiveMinutesAgain`, `anOldEstimateAfterACallDoesNotShortenTheWait`, and
`generatedNightsFollowEveryRule`, which now also has this rule and clocks that go back. All three fail at 6709b37. A trial version followed
the generated rules on 40,000 heavily disturbed nights.
**Out of scope.** A clock that jumps forward by up to 60 s, which still shortens a wait by that much.
**Main risk.** Waiting 5 minutes also on a night without any disturbance.

**Implementer's plan.** `CalmRun` tells how long it is, and the controller's one check for a wait also asks for 5 minutes of it once a wait has
ever begun. Files: `CalmRun.swift`, `CueController.swift` and my unit tests. What could go wrong: the rule reaching a calm night, so I test
that a signal lost without any disturbance still costs 4 minutes.

**Implementer's report (code at 7b38f24).**
- Files: `CalmRun.swift`, `CueController.swift`, `CueControllerTests.swift` (1 new test, 17 in all: a lost signal costs 4 minutes on an
  undisturbed night and 5 after a disturbance).
- `swift test --package-path Packages/Shared`, in the existing build folder: 148 passed, 0 failed (41 acceptance, 17 mine, 90 core), no
  compiler warnings for what was rebuilt. Strict lint, `check-imports.sh` and `check-privacy.sh`: no violations.
- Not run: a clean build (disk limit), `xcodebuild`, Linux, a device.
- Edge cases: 1, 2 and 8, a signal lost during a wait no longer shortens it. The others are unchanged.
- Known gap: a clock that jumps forward by up to 60 s still shortens a wait by that much, as the task says.

### Task 3: NightPlanner, an ordinary night

**Goal.** `public struct NightPlanner: NightPlanning` with `public init(controlSignature: SignatureID)`, in `Sources/NightcuePolicy/`.

**Acceptance criteria**
1. It passes `NightPlanningConformance`.
2. A subject qualifies with at least 600 s of study in total over the sessions given, whatever their dates. A session counts if it has ended,
   its length is finite and above 0, and its subject is in `subjects`. The planner takes the sessions as "today" and never cuts at midnight.
3. History that counts: nights with at least one cue, without the record whose `night` equals the one being planned, in order of `night`.
4. With one qualifying subject it is cued, without a control. With two or more, exactly one is the control: the one cued on the most
   nights that count since it last was the control (D9). Equal: the one whose turn is longest ago, never having had one first. Still
   equal: the lowest `uuidString`.
5. The others are cued, weighted by minutes and summing to 1, most studied first, equal ones by `uuidString`.
6. Window 900...10,800, interval 10, cap 1,800. The control sound comes from the initializer; night and ceiling are passed on unchanged.
7. The order of sessions, subjects and history changes nothing. A subject listed twice, or odd dates, never crash it.
8. No randomness, clock, calendar, I/O, logging or force unwraps. Tests, strict lint, import and privacy checks pass.

**Acceptance tests.** `PlannerTests.swift` (13). A trial planner passed them in a small program outside the package, and all 12 planted faults were
caught. The test target doesn't compile until `NightPlanner` exists. Also new: `estimatesThatStopAfterStirringStartTheFiveMinutesAgain`,
which the reviewer of task 2b suggested and which the current code should pass.

**Out of scope, task 4.** Adaptation nights: here `isAdaptationNight` is always false. Subjects that share a signature.
**Main risk.** An order that comes from a `Set` or `Dictionary` and so changes at each launch.
**Night edge cases.** 9: criterion 2; ws0 cuts the study day. 11: nobody qualifies, so the plan is empty. 12: criteria 4 and 5; subjects beyond the
cap are left to the rotation. The others don't reach the planner.

**Implementer's plan.**
- Files: `NightPlanner.swift` and `NightPlannerTests.swift`, both new. No contract change, nothing outside my paths.
- Steps: add up study per subject, keep those with 600 s, choose the control, weight and sort the rest. Every sort ends on `uuidString`,
  which is unique, so no order can come from a `Dictionary`.
- Study is added in whole milliseconds, which `Double` adds exactly: the order of the sessions can't change a sum, and 4 + 6 minutes
  can't fall just short of 10 because `Date` rounds. A single session counts for at most 10^12 ms (31 years), so that sums stay finite.
- History isn't sorted: a subject's last turn is the latest night it was the control, and its wait is the number of later nights that
  cued it. Nights whose date is not finite are left out.
- My reading: a subject listed twice with different sounds gets the one with the lowest `rawValue`, so the order can't matter.
- What could go wrong: an order that differs between launches, rounding, and odd dates that give weights that are not numbers.

**Implementer's report (code at 3bdd47d).**
- Files: `NightPlanner.swift` and `NightPlannerTests.swift` (5 tests), both new.
- `swift test`, existing build folder: `--filter NightcuePolicy` 77 passed (55 acceptance, 22 mine), 0 failed. `--filter NightcueCore` 90 passed, 0
  failed; that half ran just before my last fix in `NightPlanner.swift`, which no core target depends on. No compiler warnings for
  what was rebuilt. The 18 planner tests also passed in 10 more launches. Strict lint, `check-imports.sh` and `check-privacy.sh`: no violations.
- Not run: a clean build (disk limit), `xcodebuild`, Linux, a device.
- That fix: a finite but absurd session length overflowed and was dropped. My own test caught it.
- Edge cases: 9, 11 and 12 as in the task. The others don't reach the planner.
- Known gaps: `isAdaptationNight` is always false and a shared signature isn't handled (task 4). A session that is given twice, or two that
  overlap, count twice: the planner trusts ws1's sessions. Tonight's own record is found by an exactly equal `night`, so ws0 must pass
  the same `Date` again after a restart or a change of time zone.

### Task 4: NightPlanner, adaptation nights and shared sounds

**Goal.** The planner follows every rule of the brief, and can be used for real nights.

**Acceptance criteria.** Task 3's criteria still hold, apart from "always false" for `isAdaptationNight`.
1. History that counts: nights with at least one cue whose `night` is before the one being planned. A record with a later date decides
   nothing, neither the control nor adaptation.
2. Tonight is an adaptation night if no night counts, or if the latest one that counts is 8 or more days ago (7 nights off). Days are the
   difference in seconds divided by 86,400, rounded to the nearest whole number, so 23 and 25 hour days are right (pull request 6).
3. On an adaptation night `cued` is empty and there is no control, whatever was studied, also after a day without study. Window, interval,
   cap and control sound are as always. An adaptation night with a cue counts as history; it changes no one's wait.
4. Choose the control as in task 3. A qualifying subject with the same signature as the control is not cued either, and the rest share the
   night by minutes. If all that qualify share one signature, all are cued and there is no control (D10).
5. The doc comment of `plan` says that `history` must hold all nights, or at least the last 365.

**Acceptance tests.** `PlannerHistoryTests.swift` (9). A trial planner passed them in a small program outside the package, and all 13 planted
faults were caught. The implementer's own tests that plan without history will now see an adaptation night: adjust them.
**Out of scope.** Choosing another control because of a shared sound. Finding tonight's record under a different `Date`.
**Main risk.** Nights off counted one too many or too few around a clock change.
**Night edge cases.** 9: criteria 1 and 2. 11: criterion 3. 12: criterion 4. The others don't reach the planner.

**Implementer's plan.**
- Files: `NightPlanner.swift` and `NightPlannerTests.swift`. No contract change, nothing outside my paths.
- One filter decides which past nights count, for both the adaptation night and the control: a cue, a finite date, before tonight. An
  adaptation night is settled before any subject is looked at.
- After the control is chosen, every subject with its sound is left out. If nobody remains, all share one sound: cue all, no control.
- My own tests plan without history, so their default becomes one recent night.
- What could go wrong: 7 or 8 days around a clock change, checked on both sides; and a control kept on a night when all are cued.

**Implementer's report (code at 51390b5).**
- Files: `NightPlanner.swift`; `NightPlannerTests.swift` (3 new tests, 8 in all; the default history is now one recent night).
- `swift test`, one build in the existing folder: `--filter NightcuePolicy` 89 passed (64 acceptance, 25 mine), `--filter NightcueCore` 90
  passed, 0 failed. No compiler warnings for what was rebuilt. The planner tests also passed in 10 more launches. Strict lint,
  `check-imports.sh` and `check-privacy.sh`: no violations.
- Not run: a clean build (disk limit), `xcodebuild`, Linux, a device.
- Edge cases: 9, 11 and 12 as in the task, with 7 days plus 11 and 13 hours tested too. The others don't reach the planner.
- Known gaps: a subject that sits out because it shares the control's sound is neither cued nor the control, and the plan has no field
  for that, so a report can't tell it from one not studied. A subject given the adaptation sound itself as its signature isn't caught here.

### Task 5: ReplaySimulator

**Goal.** A logged night runs through the real `CueController`, and the result says what it would have done and how many cues met deep sleep.
In `Sources/NightcuePolicy/`, all public:
- `struct RecordedNight: Codable, Sendable` with `plan`, `steps` and `healthStages: [SleepStageInterval]`, and an initializer in that order.
  `RecordedNight.Step` is `.estimate(SleepEstimate)` or `.event(AudioEvent)`, in the order in which they arrived (D5).
- `struct ReplayResult: Sendable` with `cues: [CueEvent]`, `stops` (each a `time: Date?` and a `reason`), `finalCeiling`,
  `cuesInDeepSleep: Int`, `cuesWithKnownStage: Int` and `shareInDeepSleep: Double?`.
- `enum ReplaySimulator` with `static func run(_ night: RecordedNight) -> ReplayResult`.

**Acceptance criteria**
1. The controller gets every step once, in order. Every `.play` becomes a `CueEvent` with that estimate's time and `pDeep`, every
   `.stopCues` a stop. A stop from an event has the time of the estimate before it, or nil if there was none.
2. `finalCeiling` is the plan's ceiling minus all lowerings, not below -160.
3. A stage covers a cue from its start up to, but not including, its end. `.unknown` counts as no stage. A cue is in deep sleep if every
   known stage that covers it is deep (D11). `shareInDeepSleep` is deep cues divided by cues with a known stage, nil if there are none.
4. JSON: a step is `{"estimate": {...}}` or `{"event": {...}}`, with Core's own coding inside, so that files in `Fixtures/nights/` stay readable.
   Broken JSON throws, and never crashes.
5. It is pure: no I/O, clock, randomness, logging or force unwraps. Reading files is task 6. All checks pass.

**Acceptance tests.** `ReplayTests.swift` (10). A trial version passed them in a small program outside the package, and all 8 planted faults were
caught. Also new: `aBreakDoesNotChangeWhoseTurnItIs`, which the reviewer of task 4 suggested and which the current code should pass.
**Out of scope.** The command-line tool (task 6). Microphone levels (D5). Recording nights on the phone.
**Main risk.** A share that looks like proof although no tracker recorded the night.
**Night edge cases.** None of its own: it runs after the night.

**Implementer's plan.**
- Files, all new: `RecordedNight.swift` (the logged night and its JSON), `ReplaySimulator.swift` (the run and its result) and
  `ReplaySimulatorTests.swift`. No contract change, nothing outside my paths.
- One pass over the steps with a real `CueController`. The simulator keeps the ceiling only from the actions it gets back, so it can't
  hide a fault of the controller.
- A step's JSON is written by hand, because Swift's own form for enums adds a `_0` level. My reading: a step with both keys, or
  neither, throws, as a guess at the order could change the night.
- What could go wrong: a share without its count looks like proof, so the doc comments say what nil and few known stages mean.

**Implementer's report (code at c91c1ba).**
- Files, all new: `RecordedNight.swift`, `ReplaySimulator.swift`, `ReplaySimulatorTests.swift` (5 tests).
- `swift test`, existing build folder: `--filter NightcuePolicy` 105 passed (75 acceptance, 30 mine), `--filter NightcueCore` 90 passed, 0 failed.
  Between the two only a long line in my test file was split, for lint. No compiler warnings for what was rebuilt. Strict lint,
  `check-imports.sh` and `check-privacy.sh`: no violations.
- Not run: a clean build (disk limit), `xcodebuild`, Linux, a device.
- Edge cases: none of its own, as in the task.
- Known gaps: a replay can't show how the sleeper would have responded to other cues; the doc comment says so. JSON has no NaN, so
  a night with one can't be saved by a plain `JSONEncoder`: it throws. Whoever records nights must handle that (nobody does yet).

### Task 6: `Tools/replay`

**Goal.** `swift run --package-path Tools/replay replay <file>...` shows what the controller would have done on recorded nights.

**Acceptance criteria**
1. `Tools/replay/` is a Swift package of its own (tools 6.0, macOS 15) that depends only on `../../Packages/Shared`, with an executable `replay`. The
   text is made by a function that can be tested without files. Its tests are in `Tools/replay/Tests/`, with nights made in code: the
   privacy check allows no data file outside `Fixtures/nights/`.
2. For each file, in the order given, standard output has exactly these lines, then an empty line:
   ```
   Night 1
   cues: 10, from 15.0 to 16.5 min after the first estimate
   stops: stirring 2, routeChanged 1
   ceiling: lowered by 3.0 dB
   deep sleep: 3 of 10 cues with a known stage (30%)
   ```
   `Night` is followed by the position among the arguments. Without cues: `cues: 0`. Stops are counted by reason, in order of first appearance;
   without any: `stops: none`. Not lowered: `ceiling: not lowered`. No cue with a known stage: `deep sleep: unverified`. Minutes and
   decibels have one decimal, the percentage none, always with a point as the decimal sign.
3. A file that can't be read or decoded gives one line on standard error, `Night 2: not a recorded night`, and the others are still shown. Exit
   code 0 if all files were shown, 1 if any was not, 2 with a line on how to use it if there are no arguments.
4. It never prints a path, a date, a clock time, a subject, a sound, an absolute level or the text of a decoding error, and it writes no file.
5. Doc comments in `Sources/NightcuePolicy/`, from the audit of task 5: `RecordedNight` says that a real night belongs only in
   `Fixtures/private/`, and that a second start on one evening is a recording of its own, never joined. `ReplaySimulator.run` says that its cues are
   the controller's decisions, not proof of what sounded.
6. No force unwraps, no dependency from outside the repo. `swift test` for both packages, strict lint of `Packages`, `App`, `WidgetExtension` and
   `Tools`, and the import and privacy checks pass.

**Acceptance tests.** No acceptance folder is in reach of this package, so the manager runs the tool on made-up nights and compares output, errors and
exit codes with criteria 2 to 4. In the package: `everyLoweringCountsInTheFinalCeiling`, which the reviewer of task 5 suggested and which
the current code should pass.
**Out of scope.** Options, lists of single cues, other controller settings, CI for `Tools` (asked of ws0).
**Main risk.** Private data of a real night on screen, from where it is copied into a log.
**Night edge cases.** None of its own.

**Implementer's plan.**
- Files, new in `Tools/replay/`: `Package.swift`, `Sources/ReplayReport/ReplayReport.swift` (text, errors and exit code, without files or
  printing), `Sources/replay/main.swift` (arguments, reading, printing, exit) and `Tests/ReplayReportTests/`. In `Packages/Shared` only the doc
  comments of criterion 5.
- Reading and printing are passed in as functions, so the tests cover every line and exit code without a file.
- My readings: "lowered by" is how far the ceiling really dropped, so at most down to -160. Rounding is that of `%.1f` and `%.0f`.
- What could go wrong: private text in an error. The cause of a failure is dropped where it happens and never reaches the printing.
- Until ws0 gives a turn for the extra build folder: only a type-check against the modules already built, which writes nothing.

**Implementer's report (code at 5625dd3).**
- Files, new in `Tools/replay/`: `Package.swift`, `Sources/ReplayReport/ReplayReport.swift`, `Sources/replay/main.swift`,
  `Tests/ReplayReportTests/ReplayReportTests.swift` (7 tests). In `Packages/Shared` only doc comments: `RecordedNight.swift`, `ReplaySimulator.swift`.
- `swift test --package-path Tools/replay` with warnings as errors, a clean build: 7 passed, 0 failed. `Packages/Shared`, existing build folder:
  `--filter NightcuePolicy` 106 passed (76 acceptance, 30 mine), `--filter NightcueCore` 90 passed, 0 failed. Strict lint with `Tools`,
  `check-imports.sh` (it doesn't read `Tools`) and `check-privacy.sh`: no violations.
- The tool itself, on made-up files outside the repo: two good nights gave the lines of criterion 2 and exit code 0. A good one among broken JSON,
  a missing file, a window that ends before it starts and a folder: the good one shown, four error lines, 1. No arguments: 2. German number
  settings: still a decimal point.
- Not run: `xcodebuild`, Linux, a real night.
- Edge cases: none of its own.
- Known gaps: `swift run` adds its own build lines to standard error, before the tool's. If the ceiling reaches -160, the drop shown
  (for example 2.0 dB) gives away how loud the night started; that is nearly silent, so I left it.

### Task 7: milestone

**Night edge cases, the whole module** (numbers from `.claude/agents/auditor.md`). Tests are in `NightcuePolicyAcceptanceTests`.

| # | Case | What this module does, and the test | What others must do |
| --- | --- | --- | --- |
| 1 | Call or alarm | Stop at once, silent until it ends, then 5 observed calm minutes; silent all night if no end is reported. `cuesReturnFiveMinutesAfterAnInterruptionEnds`, `anInterruptionThatNeverEndsKeepsTheNightSilent` | ws2 reports it |
| 2 | Another app takes the audio | As 1, if reported as an interruption | ws2 reports it |
| 3 | Earbuds drop and return | Silent for the rest of the night. `aRouteChangeSilencesTheRestOfTheNight` | ws2 reports it |
| 4 | Low Power Mode | Nothing reads it. Estimates more than 60 s apart restart the 4 minutes. `missingEstimatesStartTheFourMinutesAgain` | ws2, ws3 |
| 5 | Battery | Keeps nothing that could be lost | ws0 saves through the night |
| 6 | Killed app, restart | Keeps nothing and starts nothing by itself | ws0: a second start gets the cue time that is left |
| 7 | Locked phone | No reading or writing | ws1, ws0 |
| 8 | Permission denied | A lost signal stops cues. `aLostSignalStartsTheFourMinutesAgain`. Without stages a replay says "unverified". `aNightWithoutStagesIsUnverified` | ws3 reports silence as a lost signal |
| 9 | Clock and time zone | Only differences between dates count. `nightsOffAreWholeDaysWhenTheClocksChange`, `aClockThatGoesBackDoesNotShortenTheWait`, `aRecordFromTheFutureDoesNotDecideWhoseTurnItIs` | ws0 cuts the study day |
| 10 | Full storage | No writing | ws1, ws0 |
| 11 | No study | Silent, or the control sound on an adaptation night. `aNightWithoutSubjectsIsSilent`, `theFirstNightEverIsForAdaptation` | |
| 12 | Several subjects | Shares by minutes, within the cap. `soundsFollowTheirWeightsAllNight`, `subjectsTakeEqualTurnsAsTheControl`, `theCapCountsAcrossDisturbances`. With more subjects than cues, the smallest shares get none | |

**Open, for others.** None of it can happen before the app uses this module.

| Point | Owner | Where it stands on 2026-12-24 |
| --- | --- | --- |
| Drop a cue whose estimate is old; ignore actions after End Night | ws0 | In its brief on main |
| Pass the planner at least 365 nights | ws0 | In the brief on main since pull request 9 |
| Fixtures with estimates, which replay can read | ws3's brief, edited by ws0 | In the brief on main since pull request 9 |
| Never offer the control sound for a subject; show who sat out because of a shared sound | ws5's brief, edited by ws0 | In the brief on main since pull request 9 |
| Turn a gap of more than 10 s into a lost signal | ws3 | In its brief on main |
| Execute every stop, but record one only when its reason differs from the stop of the previous estimate: a lost microphone repeats it all night | ws0 | In the brief on main since pull request 9 |
| Name the time limit of D6 and D14 in this module's brief | ws0 | Done, pull request 9 |
| Lint and CI for `Tools` | ws0 | Done, pull request 11 |
| Pass the planner only sessions whose end is confirmed: it checks for an `end`, not for `endConfirmed` | ws0 | In its brief on main; CCR-12 |
| Test that the replay reads ws3's files in `Fixtures/nights/` | ws4 manager | When ws3 delivers the first file |
| Recording real nights for replay | Ryan | Not to be built without their OK |

**Known limits, accepted.** A clock that jumps forward by up to 60 s shortens a wait by as much, and the
gap between two cues. After a gap of up to 60 s, stirring may not be blamed on the cue before it. The 4-minute average counts estimates, not time:
ws3 paces them by its samples. A flight across about 12 time zones can shift the count of nights off by one. The thresholds for deep sleep
are SleepStim's and unproven for `pDeep` from a phone.

### Task 8: estimates with repeated or unclear times

ws0's review of pull request 7 at 2e08ac6 found two low faults; the manager reproduced both. With ws0's agreement the fixes go into the same pull
request.

**Acceptance criteria**
1. An estimate with the same time as the one before replaces it in the 4-minute average, so each moment counts once (D13). A lost signal or an
   unusable `pDeep` still ends the calm run, also at a repeated time.
2. Stirring lowers the ceiling if a cue is unanswered and at most max(60 s, `cueInterval`) have been **observed** since the last one (D14). Observed
   time is the sum of the steps between estimates. A step back, a step of more than 60 s and an estimate whose time isn't finite add nothing.
   Everything else in D6 stays: once per disturbance, 3 dB, after the stops.
3. Nothing else changes: cap, interval, window and the waits still use the estimates' own times.
4. Only `CalmRun.swift`, `CueController.swift`, `CueControllerTests.swift` and this log change. All tests pass, with no source warnings; strict lint,
   import and privacy checks pass.

**Acceptance tests.** `CueUnclearTimeTests.swift`: `aRepeatedEstimateCountsOnce`, `theNewestOfTwoEstimatesForOneMomentCounts`,
`stirringAtAnUnclearTimeAfterACueLowersTheCeiling`, `calmAfterAJumpStillCountsTowardsTheMinute`. `generatedNightsFollowEveryRule` now has repeated
times and long jumps, and its rules follow D13 and D14. All but the unclear times that lie in the past fail on the code of 2e08ac6.
**Out of scope.** Weighting the average by time.
**Main risk.** The observed time isn't set back to zero at every cue, so a long night stops lowering.
**Pushing.** Not until the manager has accepted: ws0 asked for that.

**Implementer's plan.**
- `CalmRun.add`: once the estimate has been found usable and to follow on, remove the last entry if it has the same time, then append. The
  run's start stays. An unusable estimate still ends the run before that point.
- `CueController`: keep the time of the last estimate and the seconds observed since the last cue. Each estimate adds its step if that is 0...60 s;
  a cue sets the sum to 0. `mayBlameCue` compares the sum, no longer the cue's own time. The step after an estimate without a finite time can't
  be measured either, so it adds nothing: the cue stays to blame a little longer, which is the quiet side.
- Files: `CalmRun.swift`, `CueController.swift`, `CueControllerTests.swift`.
- What could go wrong: the sum isn't reset at every cue; it is added after the blame check instead of before; estimates that can't be used for
  the average (lost signal) are left out of the observed time, though the spec counts them.

**Implementer's report, code at 39f1468.** Committed locally, not pushed.
- Changed: `CalmRun.swift`, `CueController.swift`, `CueControllerTests.swift` (5 new tests), this log.
- `swift build --package-path Packages/Shared --build-tests`: complete, no warnings printed. Incremental, not a clean build.
- `swift test --package-path Packages/Shared --skip-build --filter NightcuePolicy`: 115 tests passed, acceptance tests included.
- The same with `--filter NightcueCore`: 90 tests passed.
- `swift format lint --strict --recursive Packages App WidgetExtension Tools`: exit 0. `check-imports.sh`: 26 files, no violations.
  `check-privacy.sh`: 34 files, no violations.
- Not run: `xcodebuild`, Linux, a device, `Tools/replay` (its code didn't change).
- Night edge cases: only line 9 (time changes) is touched. Repeated, backward, jumping and non-finite times are covered by tests.
- Reading to check: the step after an estimate without a finite time adds nothing either, because it can't be measured from that estimate.
- Known gap, follows from D14: if estimates come more than 60 s apart, nothing is observed, so stirring hours after the last cue still lowers
  the ceiling, once for that cue.

### Task 9: estimates out of order

Found by ws0's audit of main at 5a759cf (low), reproduced by the manager. An estimate that arrives late moves the last time back, and the next step
counts seconds again that were already counted. So stirring soon after a cue can stop the cues without lowering the ceiling.

**Acceptance criteria**
1. Of a step that counts as observed (D14), only the part beyond the latest time seen since the last cue is added (D15). That latest time starts
   at the cue's own time, so one estimate far ahead doesn't stop the count for later cues.
2. The rest of D14 stays: a step back, a step of more than 60 s, and a step to or from a time that isn't finite add nothing.
3. Nothing else changes: when cues play, stops, waits, cap and levels stay as they are.
4. Only `CueController.swift`, `CueControllerTests.swift` and this log change. All tests pass, with no source warnings; strict lint, import and privacy
   checks pass.

**Acceptance tests.** `CueUnclearTimeTests.swift`: `anEstimateOutOfOrderDoesNotCountTheSameSecondsTwice` with fixed numbers (fails on 5a759cf) and
`aNewCueCountsFromItsOwnTimeAfterOneEstimateFarAhead` (guards criterion 1's second half, passes on 5a759cf). `generatedNightsFollowEveryRule` works out
the observed time from the full list of times instead of the code's running sum, and fails on 5a759cf.
**Out of scope.** Sorting estimates, or ignoring late ones for anything else.
**Main risk.** The latest time isn't set back at a cue, so a later cue stays to blame too long.

**Implementer's plan.**
- `CueController`: keep the latest time seen since the last cue. A step that counts as observed adds only what lies beyond that time; then the
  latest time moves on, also after a step that didn't count. A cue sets it to the cue's own time. A time that isn't finite never becomes the
  latest: +infinity would stop the count until the next cue.
- Files: `CueController.swift`, `CueControllerTests.swift`.
- What could go wrong: the latest time isn't set back at a cue; it moves before the step is added, so nothing ever counts.

**Implementer's report, code at 79702a7.**
- Changed: `CueController.swift`, `CueControllerTests.swift` (2 new tests), this log.
- `swift build --package-path Packages/Shared --build-tests`: complete, no warnings printed. Incremental, not a clean build.
- `swift test --package-path Packages/Shared --skip-build --filter NightcuePolicy`: 120 tests passed, acceptance tests included.
- The same with `--filter NightcueCore`: 91 tests passed.
- `swift format lint --strict --recursive Packages App WidgetExtension Tools`: exit 0. `check-imports.sh`: 26 files, no violations.
  `check-privacy.sh`: 34 files, no violations.
- Not run: `xcodebuild`, Linux, a device, `Tools/replay` (its code didn't change).
- Night edge cases: only line 9 (time changes) is touched; the tests cover late, far-ahead and non-finite times.
- Reading to check: an infinite time never becomes the latest time. Otherwise it would stop the count until the next cue.
- Known gap, follows from D15: after one estimate far ahead, nothing is counted until the times catch up with it or a new cue plays. Until then
  stirring still lowers the ceiling, once for the last cue.

## Decisions

- **D1. The manager decides technical details, safety tightenings and test design, and logs them** (Ryan, 2026-12-23, by the go for
  task 1). Rejected: asking each time. Product changes, privacy, dependencies and contract changes still go to Ryan.
- **D2. The 4-minute average needs 4 minutes of estimates.** A calm run starts at the first usable estimate, and starts again after a
  lost signal, an unusable `pDeep`, more than 60 s without an estimate, or a time that goes back. Rejected: averaging whatever
  there is, because a single high estimate after a gap would then cue. The 60 s is a judgement: no contract sets the pace.
- **D3. One final stop.** `.capReached` comes with the first estimate at least `cueInterval` after the last cue, so that the last cue
  can finish; `.windowEnded` with the first estimate past the window. Neither repeats, only the first of them is sent, and later
  estimates can't reopen the night. Rejected: stopping on the next estimate after the last cue, which would cut it off.
- **D4. One uncued control a night, the qualifying subject that has waited longest** (Ryan, 2026-12-23). With three or more subjects each is
  uncued less than half its nights. Rejected: leaving out half the subjects, which needs a contract change to record them.
- **D5. Replay reads only logged `SleepEstimate`s and `AudioEvent`s, never microphone levels** (Ryan, 2026-12-23). Rejected: reading
  `MicLevelSample`, because only ws3's code turns those into estimates, and this module may not import it.
- **D6. "Stirring while cueing" means a cue in the last 60 s, and costs 3 dB once.** Several stirring estimates in a row are one
  disturbance. Rejected: 3 dB per estimate, which would silence the night after one turn in bed; and lowering for a cue long ago,
  which didn't cause the stirring. The 60 s is a judgement; replay can test it. ws0's brief change in pull request 6 also asks
  for once per bout, because ws3 keeps `stirring` true for as long as the phone is unlocked, but it doesn't name the 60 s. ws0 is asked to add it.
- **D7. The wait after an interruption starts at the first estimate after its end,** because `AudioEvent` has no time. Rejected: a
  change to the contract. The audit showed that an old estimate could still shorten the wait: D8 closes that.
- **D8. After a disturbance the calm run must be 5 minutes old too.** Movement can't be seen while the signal is lost, so that time proves
  nothing. It applies for the rest of the night, so a later signal loss also costs 5 minutes instead of 4. Rejected: going back to 4
  after the first full wait, which needs more state to save one minute.
- **D9. "Waited longest" counts the nights on which the subject was cued since its last turn as the control.** So a new subject doesn't take the
  first turn, and a holiday changes nothing. Turns come out equal, not shares: with one subject studied daily and two on alternate days, the
  daily one is uncued on a third of its nights and the others on two thirds. Ryan was told on 2026-12-23; the rule stays unless they
  change it. Rejected: balancing each subject towards half its own nights, which is not what Ryan chose.
- **D10. The turn decides the control first, and subjects that share its sound sit the night out.** Cueing the sound would cue the control too. If
  that leaves nobody, there is no control. Rejected: preferring a control with a sound of its own, because the same subject would then be uncued
  every night; and cueing nothing, which would waste the night.
- **D11. Stages that disagree are not deep sleep.** With two trackers, a cue counts as deep only if both say so. Rejected: believing the
  first one, which would depend on the order of the file.
- **D12. The tool prints times since the first estimate and the lowering, never clock times or levels.** CLAUDE.md rule 8 keeps both of a real
  night out of logs, and terminal output gets pasted. Rejected: clock times, which are easier to compare with memory.
- **D13. A repeated time replaces the last estimate.** Rejected: ignoring the repeat, which would also ignore a newer and lower `pDeep`.
- **D14. Blame for stirring uses observed time.** After a jump or a gap nobody knows how long ago the cue was, so it stays to blame: a cue too
  quiet costs little, one too loud wakes the user. Rejected: comparing clock times, which let a jump clear the cue, and lowering at every
  unclear time, also long after the last cue.
- **D15. No second counts twice towards blame.** Rejected: ignoring late estimates altogether, as they can carry a stirring or a lost signal, which must
  stop cues in the same call.

## Reviews

### Task 1: ACCEPTED at d17cce9 (2026-12-23), round 1
- **Verifier**, clean clone: 124 of 124 tests, warnings as errors, strict lint, import and privacy checks all exit 0.
- **Reviewer:** PASS, nothing blocking. It suggested the signal lost during a call: now a test in task 2.
- **Paths:** only owned ones. The brief's change in 652d2c7 is the manager's own.
- **Own check**, a cue too soon after a gap or lost signal: 3,000 generated nights against separately written rules, 115,226 cues, no
  difference. A version of it is now an acceptance test.
- **The implementer's readings of the spec** are all right.

**Audit of eaf16e0..d17cce9:** 0 critical, 1 high, 1 medium, 3 low. No privacy findings.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | high | Cues can return seconds after stirring or a call, at the full ceiling | Task 2, next. **Until it is accepted: no merge to main, and no use in NightCoordinator** |
| 2 | medium | A backlog of old estimates could play as a burst | Open, owner ws0 (task 10): the controller has no clock, so the coordinator must drop a cue whose estimate is old. Sent to ws0's manager |
| 3 | low | The 4-minute average counts estimates, not time | Open, owner ws4's manager: ws3 paces estimates by its samples, so they come evenly. Checked again at the milestone |
| 4 | low | A test passed without any cue | Fixed with task 2's tests |
| 5 | low | The edge-case table could be read as sound restarting by itself | Fixed in the table |

Also for ws0: the controller doesn't know that the night has ended, so the coordinator must stop feeding it then.

### Task 2: ACCEPTED at 6709b37 (2026-12-23), round 1
- **Verifier**, in the existing build folder because of the disk limit: 145 of 145 tests, strict lint, import and privacy checks all exit 0.
  Core and Policy sources type-check with warnings as errors. Warnings in the tests are left to CI.
- **Reviewer:** PASS. It suggested clock jumps in the generated nights: added with task 2b.
- **Paths:** only owned ones.
- **Own check**, overlapping waits: 40,000 heavily disturbed nights with clock jumps against separately written rules, 704,584 cues and
  12,366 lowerings, no difference.
- **The implementer's reading** (stirring without a usable time waits from the next usable one) is right: it only makes the wait longer.

**Audit of d17cce9..6709b37:** 0 critical, 0 high, 0 medium, 1 low. No privacy findings. The high finding of task 1's audit is fixed at
e1edff1, so CueController may now be used and merged.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | Minutes without a signal count towards the 5 calm minutes | Task 2b. A forward clock jump of up to 60 s stays open, owner ws4's manager: it costs at most a minute |

### Task 2b: ACCEPTED at 73c0aa8 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 148 of 148 tests, strict lint, import and privacy checks all exit 0. Core and Policy
  sources type-check with warnings as errors.
- **Reviewer:** PASS. It suggested a named test for estimates that stop: added with task 3.
- **Paths:** only owned ones.
- **Own check:** 40,000 new disturbed nights against the separate rules, 669,832 cues, no difference.

**Audit of 6709b37..73c0aa8:** 0 critical, 0 high, 0 medium, 1 low. No privacy findings.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | Up to 60 s without any estimate still count as calm, also when the first estimate after a call is old | Open, owner ws3: its brief already turns a gap of more than 10 s into a lost signal, which restarts the run. Checked at the milestone. Rejected: a shorter limit here, as no contract sets the pace of estimates |

### Task 3: ACCEPTED at 40433d2 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 167 of 167 tests, strict lint, import and privacy checks all exit 0. The source type-checks with
  warnings as errors.
- **Reviewer:** PASS. "Cued" in D9 means planned to be cued, also if the night stopped before the subject's first cue: the tests in
  `PlannerTests.swift` already fix that, as their nights have one cue.
- **Paths:** only owned ones.
- **Own check**, order or odd history changing the turn: 40,000 random days against a separately written planner, and again with all inputs
  shuffled, no difference.
- **The implementer's readings** (whole milliseconds, 31 years at most, lowest `rawValue`, no nights without a finite date) are right.
  Tonight's record under another `Date` is harmless: after a cue ws0 keeps the plan (its brief), and without one the record doesn't count.

**Audit of 73c0aa8..40433d2:** 0 critical, 0 high, 2 medium, 1 low. No privacy findings.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | medium | One record with a wrong, later date can keep a subject uncued every night | Task 4, criterion 1 |
| 2 | medium | Adaptation nights and shared sounds are missing | Task 4. **Until it is accepted: no merge of NightPlanner to main, and no use in NightCoordinator** |
| 3 | low | Nobody says how much history the planner needs | Task 4, criterion 5; ws0's manager is told to pass at least 365 nights |

### Task 4: ACCEPTED at 3744545 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 179 of 179 tests, strict lint, import and privacy checks all exit 0. The source type-checks with
  warnings as errors.
- **Reviewer:** PASS. It suggested a test for turns across a break: added with task 5.
- **Paths:** only owned ones.
- **Own check:** 40,000 random days with shared sounds, clock changes and records from the future, against a separately written planner and with
  shuffled inputs, no difference.

**Audit of 40433d2..3744545:** 0 critical, 0 high, 0 medium, 3 low. No privacy findings. Both medium findings of task 3's audit are fixed, so
NightPlanner may now be used and merged.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | ws0's brief doesn't say yet that the planner needs 365 nights | Open, owner ws0: sent to its manager. Checked at the milestone |
| 2 | low | After a flight across about 12 time zones, nights off can be one too many or too few | Accepted: one night gets the other kind of sound, below the ceiling. An exact count needs the local date in the contract |
| 3a | low | A subject that sat out because of a shared sound can't be told from one that wasn't studied | Open, owner ws5: the report can compare the day's sessions with the plan |
| 3b | low | A subject with the adaptation sound would be cued on an adaptation night | Open, owner ws5: that sound is never offered for a subject. ws0 passes the list |

### Task 5: ACCEPTED at 48e9cc3 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 195 of 195 tests, strict lint, import and privacy checks all exit 0. The sources type-check with
  warnings as errors.
- **Reviewer:** PASS. It suggested a test with two lowerings: added with task 6.
- **Paths:** only owned ones.
- **Own check:** 400 random nights of 8 hours, saved as JSON and read again, against the controller fed by hand: 68,722 cues, no difference in cues,
  stops, ceiling or deep sleep counts.
- **The implementer's reading** (a step with both keys or neither throws) is right.

**Audit of 3744545..48e9cc3:** 0 critical, 0 high, 0 medium, 4 low. No privacy leak.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | Nobody owns recording a real night on the phone | **Not to be built without Ryan's OK**, as it would store new sleep data. Then ws0 settles storage, deletion, backup and values that aren't finite first. The doc comment: task 6 |
| 2 | low | ws3's brief promises level files that replay can't read | Open, owner ws0, which edits that brief: sent to its manager with task 4. Checked at the milestone |
| 3 | low | A second start doesn't fit in one recording | Doc comment, task 6 |
| 4 | low | A replayed cue may never have sounded | Doc comment, task 6 |

### Task 6: ACCEPTED at 2ce665c (2026-12-23), round 1
- **Verifier**, in the existing build folders: 196 of 196 tests in Shared and 7 of 7 in `Tools/replay`, strict lint with `Tools`, import and
  privacy checks all exit 0.
- **Reviewer:** PASS. It suggested a test in `Tools/replay` for a night with cues but no stages; the manager saw the right output, "unverified".
- **Paths:** only owned ones.
- **Own check**, private data on screen: the tool on 10 made-up files, good and broken. Output, errors and exit codes match criteria 2 to 4, and no
  file name or content was shown.
- **The implementer's readings** (the real drop at -160, rounding of an exact half) are right.
- **Audit:** part of the milestone's audit, which follows at once.

### Task 7: milestone, checked at f4048e9 (2026-12-23)
- **Verifier**, in the existing build folders: 196 of 196 tests in Shared, 7 of 7 in `Tools/replay`, strict lint with `Tools`, import, privacy and
  contract checks all exit 0. No changed path outside this workstream's. Nothing was recompiled in this run; the pull request's CI builds
  Shared from scratch with warnings as errors.
- **Not run:** xcodebuild, a simulator, a device, Linux.
- **Audit of c053222..f4048e9:** 0 critical, 0 high, 0 medium, 3 low. No privacy findings.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | A lost microphone or an unlocked phone repeats its stop at every estimate, which could fill the night's record | The controller stays: the contract asks for the repeated stop. Owner ws0, in the open table |
| 2 | low | The brief change in pull request 6 has no time limit for lowering the ceiling, the code has | D6 stays, its text is corrected here. Owner ws0, in the open table |
| 3 | low | No CI for `Tools/replay` | Owner ws0, already in the open table |

The commit after f4048e9 only logs this, so it needs no new audit. After the merge, main is audited again.

### Task 8: ACCEPTED at bea3861 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 205 of 205 tests, strict lint with `Tools`, import and privacy checks all exit 0. The sources of the
  controller type-check with warnings as errors.
- **Reviewer:** PASS. It suggested a test with a calm estimate without a usable time: added as `observingGoesOnAfterAnEstimateWithoutATime`.
- **Paths:** only the four files of criterion 4.
- **Own check:** 40,000 new generated nights against separately written rules, with repeats, gaps and clock jumps: 1,255,782 cues, 6,760
  lowerings, no difference.
- **The implementer's reading** (the step after an estimate without a finite time adds nothing either) is right.
- **Known limit, accepted:** with estimates more than 60 s apart nothing is observed, so much later stirring still lowers the ceiling, once. That is the
  quiet side, and such estimates never lead to cues.
- **Audit:** once, on the final commit with ws0's repair of main merged in, as agreed with ws0. Nothing is merged to main before it.

**CI of pull request 7 at 2e08ac6:** never green in one attempt. The Shared job passed once and failed twice in ws0's timing test
`aRisingCheckStopsAtItsTopAndEndsByItself`; the app job never got a machine. ws0 repairs the test.

### Task 7: final check at c5ad1ee, with main merged in (2026-12-23)
- **Verifier:** 207 of 207 tests in Shared, 7 of 7 in `Tools/replay`, strict lint with `Tools`, import, privacy and contract checks all exit 0.
  The policy sources were built from scratch with warnings as errors. No changed path outside this workstream's.
- **CI at c5ad1ee:** the Shared job passed, with ws0's repaired test. The app job had no machine yet when this was written.
- **ws0's review** of task 8: no changes asked.
- **Audit of e047cd0..c5ad1ee:** 0 critical, 0 high, 0 medium, 4 low. No privacy findings.

| # | Severity | Finding | Outcome |
| --- | --- | --- | --- |
| 1 | low | The brief has no time limit for lowering the ceiling, the code has | The code stays (D6, D14). Owner of the brief's line: ws0, in the open table |
| 2 | low | Four hand-offs are still missing from the briefs on main | Owner ws0, before NightCoordinator, ws3's fixtures and ws5's subject screen start. The open table is up to date again |
| 3 | low | A clock step or gap of up to 60 s counts as observed time, also for blame and between cues | Accepted, added to the known limits. It can't exceed the ceiling, and ws3 is to report a stall of more than 10 s as a lost signal |
| 4 | low | No CI for `Tools/replay` | Owner ws0, in the open table; before the tool is used on a real night |

The commit after c5ad1ee only logs this.

**Merged** as 5a759cf (2026-12-23), after CI passed at 05222fb. Not started and not needed for the merge: NightTuner.

**ws0's audit of main at 5a759cf:** 0 critical, 0 high, 0 medium, 6 low, of which 3 are this workstream's.

| Severity | Finding | Outcome |
| --- | --- | --- |
| low | An estimate out of order counts the same seconds twice | Reproduced. Task 9 |
| low | Nobody owns the test that the replay reads ws3's files | In the open table, owner ws4 manager |
| low | The open table calls five brief items missing | Checked in the briefs on main: all there. Table updated |

### Task 9: ACCEPTED at 93b0541 (2026-12-23), round 1
- **Verifier**, in the existing build folder: 211 of 211 tests, strict lint with `Tools`, import and privacy checks all exit 0. The sources of the
  controller type-check with warnings as errors.
- **Reviewer:** PASS. With the next change to this module, owner ws4 manager: a test with one estimate far ahead and no new cue after it, and
  "already counted or skipped" in the last comment of `observe`.
- **Paths:** only the three files of criterion 4.
- **Own check:** 40,000 new generated nights against separately written rules: 1,259,357 cues, 6,659 lowerings, no difference.
- **The implementer's reading** (an infinite time never becomes the latest time) is right.
- **Known limit, accepted:** after an estimate far ahead, or when the clock goes back, nothing is counted until the times catch up or a new cue
  plays. Until then stirring still lowers the ceiling, once: the quiet side.
- **Audit of 5a759cf..93b0541:** 0 critical, 0 high, 0 medium, 1 low: the log didn't show this acceptance yet. Fixed by this entry. No privacy
  findings.

The commit after 93b0541 only logs this.

**After the merge (2026-12-24).** Pull request 10 is in main as 429c15f. Main at 6b17629, with CCR-11 to CCR-13, is merged into this branch: 222 of 222
tests pass with this module unchanged.

## Needs Ryan

- **Q1, closed (2026-12-23).** One uncued control a night, also with three or more subjects: D4.
- **Q2, closed (2026-12-23).** Ryan confirmed the decision authority: D1.
- **Q3, closed (2026-12-23).** Replay reads estimates and audio events only: D5. Ryan also confirmed D1 to D3.

## Contract Change Requests

None.
