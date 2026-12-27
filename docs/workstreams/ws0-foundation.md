# ws0-foundation: Foundation, contracts, then integration

**Runs first, alone.** Every other workstream starts from the `v0-contracts` tag this produces.
After that tag, ws0 becomes the integrator.

## Owns
- `Nightcue.xcodeproj`, `App/`, `WidgetExtension/`
- `Packages/Shared/Package.swift`, `Packages/Features/Package.swift`
- `Packages/Shared/Sources/NightcueCore/`, `Packages/Shared/Sources/NightcueTestSupport/`
- `Packages/Shared/Tests/NightcueCoreTests/`, `.github/`, `scripts/`
- `Packages/Shared/Sources/NightcueNight/`, `Packages/Shared/Tests/NightcueNightTests/`
- `CLAUDE.md`, `docs/ARCHITECTURE.md`, `docs/CONTRACTS.md`
- The implementer's tests of the app: `Tests/AppTests/`
- Manager also owns: `Tests/AppAcceptanceTests/`, `docs/workstreams/ws0-foundation-log.md`

Simulator: `NC-ws0`

## Phase A: foundation (target: about a week of part-time work)
1. **Repo and project.** Xcode project with the app target and a widget extension. Capabilities:
   App Group (only the widget's small file and the setting for names; the store lies in the app's private folder, D54), Background Modes → Audio, HealthKit (read sleep),
   microphone usage string, Health usage string. iOS 26.5 deployment target, Swift 6 language mode.
2. **Packages.** `Packages/Shared` (platforms iOS 26.5, macOS 15; targets NightcueCore,
   NightcueTestSupport, NightcuePolicy as an empty target for ws4) and `Packages/Features`
   (iOS 26.5; empty targets NightcueSessions, NightcueAudio, NightcueSensing, NightcueUI, each
   depending only on NightcueCore, except that NightcueUI also depends on NightcueTestSupport for
   `#if DEBUG` previews). Matching unit and acceptance test targets.
3. **Contracts.** Implement docs/CONTRACTS.md exactly, with public inits and doc comments.
4. **Test support.** A fake for every protocol (scriptable, records calls), `FakeClock`, and a
   conformance test suite per protocol that real implementations can run (for example
   `NightAudioEngineConformance.run(makeEngine:)`). Suites check the invariants in CONTRACTS.md.
5. **Tooling.** `swift format` config; `scripts/make-simulators.sh` (creates NC-ws0 ... NC-ws5 from
   an installed iPhone device type); `scripts/ws.sh` (already in the kit; test it); make the
   Verify commands in CLAUDE.md exact (confirm scheme names with `xcodebuild -list`).
6. **CI.** GitHub Actions: `swift test` for Shared; `xcodebuild test` for Features and the app on a
   macOS runner; format lint. Pin the Xcode version the runner offers.
7. **Tag.** Push main, tag `v0-contracts`, announce to Ryan.

### Acceptance criteria (Phase A)
- Fresh clone → every Verify command passes with zero warnings in Shared.
- `docs/CONTRACTS.md` and NightcueCore match (manager diffs them line by line).
- Every protocol has a fake and a conformance suite; the fakes pass their own suites.
- A Features module that imports another Features module fails the build or a CI check.

## Phase B: integration (runs alongside the other workstreams)
1. Composition root in `App/`: real implementations behind the protocols, fakes in previews.
2. `NightCoordinator`, in the target `NightcueNight`: start night → feed mic levels to Sensing → feed estimates and audio events
   to CueController → execute actions on the audio engine → save NightSummary. All dependencies
   injected; an end-to-end test runs a whole night with fakes and FakeClock in under a second.
   It alone calls `beginNight`, and lowers `plan.maxCueTime` to the user's setting. It passes the signature IDs, the start and
   stop actions and the Shortcuts content between modules, which can't import each other.
   CueController has no clock: drop a `.play` whose estimate is more than 5 seconds old, or a held-up app could play a burst of cues.
   A cue is recorded as played only if `play` returned: a night can begin during a call, and the event for that call came before the streams. Test it.
   At End Night stop feeding it, and ignore any action that arrives later. Test both.
   A lost microphone or an unlocked phone repeats `.stopCues` at every estimate, thousands a night. Execute each one, but add it to
   `NightSummary.stops` only if the estimate before didn't give the same reason. Test an estimate that gives two reasons each time.
   Give `NightPlanner` at least `nights(last: 365)`: it works out from them whose turn it is to stay uncued. Use ws4's modules only once
   they are in main.
3. Wire App Intents dependencies so ws1's start and stop actions, two for each study app, can reach the real `StudySoundPlayer`: register ws1's `TrackerAccess`
   in the app's `init` with `AppDependencyManager`. Without it, an action ends the app, so no build with the actions goes on Ryan's iPhone before that.
   Add no `AppIntentsPackage` declaration for NightcueSessions without checking what the system really lists: in S1 it made iOS on the
   simulator refuse the intents of the whole app, while the built metadata looked complete (ws1-sessions-log.md, task 1b).
4. Host ws1's widget and Control Center control in the extension.
5. Process Contract Change Requests; review and merge workstream PRs; keep main green.
6. Promises the other briefs rely on: the microphone permission is checked before the hearing check; a check that still runs is cancelled before `beginNight`; to end a study loop, `stop()` is
   always called, never only if `isPlaying` is true; the study sound is stopped before
   the check and refused until the night has ended, or Start Night is left without a night; a running study session is finished before the
   night is planned, and one whose end is unconfirmed is asked about first or left out of the plan; the study day runs from 04:00 to 04:00 local time; ws1's reading call gives the day's sessions, never the store alone, and its settling call is used only at Start Night; starts that belong together follow the
   rules in 7; ws5 is told whether the phone was seen to lock during the last night: yes, no or unknown, kept with the app's settings so that it
   survives a killed app, in a file left out of backups, and deleted with all data; the summary is saved at the start and through the night; a full phone never makes
   a night unsafe; one action deletes all data (D55), and nothing offers or starts erasing because opening the store failed, since a healthy store can fail before the first unlock; the setting that shows subject names has one place in the App Group, and is off if missing.
   Changing that setting, or deleting everything, reloads widgets and controls and removes delivered notifications. A night ends by itself
   12 hours (elapsed time) after its latest start, and Start Night first ends a night that is still running;
   both are saved as `.userEnded` if the last estimate was recent and had `signalOK`; otherwise the last real stop stays, so that the report can say so. After a restart the app never starts sound by itself, and an automation can't start the study sound while a night that nobody ended is less than 12 hours old, until Ryan opens the app. ws5 can
   ask whether a night is running.
   Each night edge case in `.claude/agents/auditor.md` has a test in the coordinator, or a line in the log saying who handles it.
   **When the store fails** (with full storage every call can throw, reading too, and an existing store may not open; it all works again once there is room):
   - At Start Night, if the subjects, the sessions or the earlier nights can't be read, `prepare` throws its own error before the hearing check, and no night starts. A failed read is
     never passed on as an empty list: `NightPlanner` would take it for the first night ever, and the cue time already used today would be lost.
   - Sleep stages from Health, and anything else that changes a night's record later, go through the coordinator, never straight to the store: it could still hold an unsaved version and save that over them.
   - During the night nothing waits for the store. A summary that can't be saved is kept in memory, and saved again at the next save, at the end, and after the night until it works.
   - If settling the study sessions throws, the sound is off all the same: the night goes on. Don't settle again after the night: ws1's tracker saves a kept end by itself, and a second `settle()`
     could end a session that began meanwhile. Only a failed read refuses the start.
   - Test each: settling fails; reading fails at the start; the first save fails; every save fails until the morning; the end is saved late.
   **ws1's `SessionTracker`:**
   - There is one in the app, made in the composition root with `coordinator.studySound` as its player. Everything that starts, ends or answers for a session goes through it, never straight to the store.
   - At Start Night, refuse new study sounds first, then call `settle()`: it doesn't refuse any itself.
   - "Delete everything", in this order (D55): write the app shell's own mark; `close()` the coordinator, which ends a night that runs, refuses new starts
     and sounds, drops every summary that isn't saved yet and stops all retries; `settle()`, and go on if it throws; let go of the coordinator, which remembers the last sleep, of the tracker and of every other holder of the stores; `erase(folder:)`; delete the files outside the store, with the whole folder of the `SleepStart` file: that folder is its own, holds nothing else, and may hold a copy from a write that was cut short; remove the mark; make a new coordinator. If the mark couldn't be written, the folder of the `SleepStart` file goes before `erase`.
     `erase` fails while something still holds them. Test it with the real tracker. Test also: every save fails, everything is deleted, saving works again, and the store stays empty.
   - Nothing in the app may start a study loop before ws1's task 5b is in main: only then does something call `check()`, which ends a session after 2 hours.
7. More than one start:
   - Every start is planned again from the data as it is now: the same data gives the same plan, and a corrected subject counts at once.
   - **The same sleep:** a start less than 12 hours after that sleep's first start, however it ended, also after 04:00. But if the sleep began today before 18:00, in the time zone of now, a start from 18:00 on begins another sleep: otherwise a nap would split the night at 04:30. It uses the sessions of the
     study day in which the sleep began, and continues its record, with its first lights-out time and onset; Sensing and CueController get the
     new start.
   - **Another sleep in the same study day:** a start later than that. As the store keeps one record for each `night`, the record
     keeps the earlier cues and stops, and never loses them.
   - In both, a new plan replaces the saved one only once it has played a cue. For another sleep, its lights-out time and onset replace the
     saved ones at that same moment, never earlier. Its `uncuedControl` becomes nil if that subject was already
     cued in the record. A later sleep without a cue leaves only its stops: ws5 is told that the times shown are the earlier sleep's. Test 05:00
     with cues, then 22:00 without.
   - Both take the new ceiling, get only the cue time that is left, and remove an earlier `.userEnded`.
   - Test 05:00, 22:00, 03:00 and 04:30: two sleeps, one record, and the cue time counted once for all four. Test a nap at 12:30 with cues, study, and
     23:00: the afternoon's subjects are in the plan, and its control wasn't cued at noon. A nap that used all the cue time leaves the evening silent, as intended.
8. `docs/DEVICE-RUNBOOK.md`: how Ryan runs a real night and what to check in the morning.

## Out of scope
Feature logic of other modules. Any backend. App Store submission.
