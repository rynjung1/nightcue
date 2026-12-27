# ws2-audio log

## Tasks

Approved by Ryan on 2026-12-23. Full criteria are written per task, just before it starts. Work runs on the simulator first; the
iPhone is used only overnight (D1).

| # | Task | Status |
| --- | --- | --- |
| 1 | S2 app, part 1: signed throwaway app, noise at most -30 dBFS, mic levels to a file outside backups, the noise stops on an output change or interruption | **accepted** 2026-12-23, at 63bd4bd |
| 1b | S2 app: fixes from the audit of task 1 | **accepted** 2026-12-23, at 63bd4bd; audited |
| 2 | S2 app, part 2: hearing check, and a noise limit that holds if iOS folds the channels into one | **accepted** 2026-12-23, at f24e793; audited |
| 2b | S2 app, part 3: test tone at a set time, at 1 a.m. by default, and the volume watch during the night | **accepted** 2026-12-23, with 2c; audited |
| 2c | S2 app: short audio buffers, a silent microphone counts as lost, and a test that missed a planted fault | **accepted** 2026-12-23, at 32f91d9; audited |
| 3 | Evening session with Ryan: the limits shown, then the short device test: microphone permission, calls, alarm, restart from the background, volume buttons, earbuds | running since 2026-12-23, afternoon: S2 is on the iPhone as an optimized build of the accepted code, `filesHaveTheDefaultProtection` passed there. The hearing check worked, by Ryan's report: lines 1 to 4, and nothing plays with the microphone denied. Lines 5 to 13 and tests A to F are not done, as no night was started: only "Start the check" was tapped, so the missing file is right (Ryan to ws0). No night before they pass. On hold since 2026-12-23, as Ryan wants to move on; goes on with a two-minute try that shows whether a night starts and is saved. Instructions: ws2-audio-evening.md |
| 3b | S2 shows on its screen that a night runs and is saved | **accepted 2026-12-23** at 2753014. Next: the two-minute start with Ryan |
| 4 | S2 night and report. The volume result goes to ws0 for CCR-10 | to do |
| 5 | Signature sounds: 8 loops and a control sound, with the published IDs | **accepted** 2026-12-23, at 2fc77e8; audited. Ryan still listens |
| 6 | Levels: dBFS and gain, clamping, refusals, a ceiling that only falls, ramps measured on rendered audio | **accepted** 2026-12-23, at 6719a42; audited |
| 7 | Audio owner and study sound: the rules, on pretend hardware | **accepted** 2026-12-23, at 0db929b; audited |
| 7b | The real hardware for task 7: AVAudioSession, AVAudioEngine and iOS notices | **accepted** 2026-12-23: code at 3c5caeb, tests at 74c6e12; audited |
| 7c | S4, a throwaway app to measure on the iPhone: AirPods between iPhone and iPad, a start during a call, format changes | app **accepted** 2026-12-23, at ed3b599; audited |
| 7c2 | S4: goes on waiting when the engine stops during the silence, and complete rows | **accepted** 2026-12-23, at 15c16bd; audited |
| 7c3 | S4: the music briefly lowered while the sound plays, to compare with a louder mix (D14), and three small points from the audit of 7c2 | **accepted 2026-12-23** at 005752f. Then the measuring, on an evening that Ryan chooses |
| 7d | Headphones only (D13), `isPlaying` (CCR-11), and what 7b left open | split into 7d1 (**accepted 2026-12-24** at ee6d0c6), 7d3 (**accepted 2026-12-24** at 0629535) and 7d2 (**accepted 2026-12-24** at be78191) |
| 7e | The finished study sound: open to the app shell, and in S4 for the check on the iPhone | **accepted 2026-12-24** at 60e6a26. Next: the check on the iPhone with Ryan (ws2-audio-s4-session.md). **The study sound isn't connected to the app shell or to Shortcuts before the check on the iPhone** |
| 7f | The study player never waits without a limit; then its pull request to main (45) | **merged into main at 4d89fc3**, not connected to the app yet |
| 7g | S4 measures how long iOS needs to tell the outputs, from the notice on | **accepted at 8a8325e** |
| 8a | HearingCheck: its rules on the pretend iPhone, with the speed guess for each sound source | **accepted at 37bf0bd**; two small changes before the merge |
| 8b | HearingCheck: the real session, the same as the night's; is the microphone allowed; in `AudioServices` | **accepted at 790f8ec**, not connected before 8c |
| 8c | HearingCheck in S4, and the check on the iPhone with Ryan: does the rise fit his ears, is it as loud as in the night's session, what happens during a call | S4 accepted, app code of 2af5dd9; the check with Ryan is open |
| 8d | A check that stood still never goes on | **accepted at e812d75** |
| 9a | The night's sound: pink noise and one cue at a time, ceiling, fades. Only the calculation, no session and no microphone | accepted 2026-12-27, code of 722d9f5 |
| 9b | The night on the pretend iPhone: begin and end, cues, refusals, silence at every disturbance | accepted 2026-12-27, code of 95715d9 |
| 9b2 | Microphone levels and both streams on the pretend iPhone; the type becomes the `NightAudioEngine` | to do |
| 9c | The same on the real iPhone: session, microphone, permission | to do |
| 10 | NightAudioEngine, part 2: output changes, interruptions, microphone restart, media services reset | to do |
| 11 | Device checklist, edge-case table, final audit, pull request to main | to do |

**Waits for others.** Tasks 8 to 10 can't be accepted before ws0's task 19 (conformance suites: sounds of 5 s, noise after an
interruption). No real night with cues before CCR-10 is settled.

### Task 1: S2 app, part 1

**Goal.** A throwaway app in `Spikes/S2-night-audio/` that plays quiet pink noise and records microphone levels through a locked night, and
goes silent on any output change or interruption. This task is simulator only: **nothing is installed on the iPhone** (D1).

**Acceptance criteria**
1. *Project.* `S2NightAudio.xcodeproj`, shared scheme `S2NightAudio`, app and unit test targets, iOS 26.5, Swift 6 mode, no packages, its own
   bundle ID. Its base configuration includes the ignored `Config/Local.xcconfig` only if that exists. `git grep` finds no team ID.
   `UIBackgroundModes` has `audio`; the microphone usage text is true.
2. *Session.* Set in one place: `.playAndRecord`, mode `.default`, options `.mixWithOthers`, `.allowBluetoothA2DP`, `.defaultToSpeaker`,
   no HFP; the built-in microphone is preferred. The screen shows the output's port type before the start.
3. *Start.* Only by a tap, in the foreground, with microphone permission granted. Without it nothing starts, no sound and no file, and the
   screen says why. Opening or restarting the app never starts sound or recording.
4. *Noise.* The level can be set, never above -30 dBFS. NaN, infinite and above-0 levels start nothing; other levels above -30 count as -30.
   On rendered audio at the highest setting: the RMS of every 1 s window is at most -30 dBFS, and no sample is above -12 dBFS.
5. *Stop for the night.* Each of these silences the noise within 50 ms of the app handling it, and it stays silent until a person taps
   Start for a new night: a different set of outputs (port type and UID) than at the start; an interruption beginning; an
   `AVAudioEngineConfigurationChange` after the start; a media services reset. The end of an interruption doesn't bring it back. A route
   notification with the same outputs, whatever its reason, changes nothing.
6. *Recording goes on* after each event in 5. If the microphone can't restart, the app tries again at least every 30 s, and also when
   an interruption's end is reported, for as long as the night runs. The retry never starts the noise.
7. *Levels.* One RMS value per exact 100 ms of input, counted in frames at the real sample rate, whatever size the tap's buffers
   have. Always finite and in -160...0; silence is -160. The tap's closure passes on numbers only; no audio is ever stored.
8. *Files.* Levels and events (start, end, stops and their cause, recording lost and back, output port type, battery level, charging,
   Low Power Mode) go to a folder with `isExcludedFromBackup` set and the default file protection. No port name, UID or other
   identifier is written or logged. A killed app loses at most the last 10 s. A failed write never stops the app or delays a
   stop; the screen shows it and writing is tried again.
9. *End.* A tap ends the night; it also ends by itself after 12 hours. Then the noise and the microphone are off and the files closed.
10. `scripts/check-privacy.sh` passes, and so does `swift format lint --strict --recursive Spikes`. No force unwraps or `try!` outside tests.

**Acceptance tests.** In the app's own test target, written by the implementer, with these names (D2). Each must fail if its rule is broken:
`startWithoutPermissionStartsNothing`, `launchStartsNothing`, `noiseLevelIsLimited`, `badNoiseLevelsAreRefused`,
`renderedNoiseStaysUnderTheLimit`, `outputChangeSilencesForTheNight`, `interruptionSilencesForTheNight`,
`engineConfigurationChangeSilencesForTheNight`, `mediaResetSilencesForTheNight`, `sameOutputNotificationChangesNothing`,
`noiseIsSilentWithin50ms` (rendered audio), `recordingRetriesWithoutNoise`, `windowsAreExactly100ms` (44.1 and 48 kHz, uneven buffers),
`levelsStayInRange`, `filesAreLeftOutOfBackups`, `filesHoldNoIdentifiers`, `aFailedWriteDoesNotDelayAStop`, `nightEndsAfter12Hours`.

Verify: `xcodebuild test -project Spikes/S2-night-audio/S2NightAudio.xcodeproj -scheme S2NightAudio -destination 'platform=iOS Simulator,name=NC-ws2'`.
The report says what the simulator could not show.

**Out of scope.** Hearing check, test tone, volume watch, other apps' audio (task 2). Any iPhone run. Anything in Packages/.

**Main risk.** The recording restart brings the noise back, because both use one engine.

#### Plan (implementer)

*Approach.* Two separate `AVAudioEngine`s: one plays the noise, one records. Restarting the recording then can't touch the noise
(the main risk). The noise player has a one-way switch: once silenced it can only be thrown away, and only a tap on Start makes a new
one. All decisions sit in `NightController` (main actor), which talks to the phone through a small protocol, so tests use a fake.

*Files* in `Spikes/S2-night-audio/`: `S2NightAudio.xcodeproj` (base configuration: `Config/Base.xcconfig`, which includes the local file
only if it exists), `S2NightAudio/` with `NightController`, `AudioSystem` (the only file that touches the audio session), `PinkNoise`,
`LevelMeter`, `NightFile`, and the app and its screen, and `S2NightAudioTests/`.

- *Noise:* a 10 s loop made at the start and scaled so that its loudest 1 s window, at any position, is at the chosen level. The limit
  then holds by construction, not by chance.
- *Levels:* counted in frames; the time comes from the buffer's own host time.
- *File:* one text file for each night with levels and events in order, written on its own queue, at least every 5 s.
- *Retry:* every 5 s while no levels arrive, which also catches a microphone that claims to run but delivers nothing.

*What could go wrong.* Starting our own engines could post a configuration change just after the start and silence the noise: safe, but
the night would have no noise. After an interruption iOS may suspend the app, so no retry runs until it wakes; a background task gives
about 30 s. Both need the iPhone (task 3).

#### Report (implementer, 2026-12-23)

*Files.* `Spikes/S2-night-audio/`: the project and shared scheme, 8 files in `S2NightAudio/`, 3 in `S2NightAudioTests/`.

*Ran, on NC-ws2 (Debug):*
- The Verify command: 23 tests in 2 suites passed, no compiler warnings. The 18 named tests are among them.
- 20 planted faults, at least one for each named test, in copies outside the repo: the named test failed each time. The last one, a stop
  that waits for the disk, first hung the test. The test now fails after 1 s instead, and was run again with that fault.
- The real audio code for 11 s, noise at -60 dBFS, with notifications posted by the test (interruption began and ended, media reset):
  noise and levels started; the noise went off at the interruption and stayed off; levels came back after both. No configuration change
  came from our own start. Not committed, because it needs microphone permission.
- `scripts/check-privacy.sh`: no violations. `swift format lint --strict --recursive Spikes`: clean. No team ID in `Spikes/`.
- Two bugs found and fixed on the way: a microphone that took over 1 s to deliver was not noticed (now `aSlowMicrophoneIsNoticed`), and
  the mixer changed the level of one-channel noise in one of the two sample rates (now two equal channels).

*Choices.*
- After the permission question a second tap on Start is needed, so that a night always starts from a tap.
- Noise and recording stop at once at the end of the night, without a fade.
- If the backup exclusion can't be set, nothing is written and the screen says so.

*Not run or not verifiable here:*
- Release build, and tapping through the screen, including the real permission question.
- Everything on the iPhone: locked, with real calls, alarms, earbuds, battery state and Low Power Mode, and the 50 ms on real hardware
  (measured on rendered audio only). The two engines side by side ran only on the simulator.
- Killing the app: tests show levels reach the disk after 5 s without an end, but no process was killed.

*Known gaps.*
- During a long interruption iOS may suspend the app. Then neither the retry (every 5 s) nor the 12-hour limit runs until it wakes. A
  background task asks for more time, but not for the whole call. For task 3.
- A microphone rate where 100 ms isn't a whole number of frames (such as 11,025 Hz) counts as no microphone: tried again, never used.
- Night edge cases: 1, 3, 4, 7 and 8 need the iPhone for their real behaviour. 2: another app that takes the audio arrives as an
  interruption; one that only mixes isn't noticed (task 2). 5, 6: the file ends without an end line and nothing starts by itself. 9: times are
  seconds since 1970 and lengths use a clock that doesn't jump. 10: nothing is dropped, and writing is tried again. 11, 12: not in S2.

#### Report, round 1 fixes (implementer, 2026-12-23)

1. *Criterion 6.* The app asks for background time at every interruption and at every attempt to restart the recording. Test:
   `everyAttemptAsksToStayAwake` (an interruption before the first levels; the time runs out and the attempt at the interruption's end fails;
   a later attempt fails; levels return).
2. *Criterion 5.* `AudioSystemTests` runs the real `AudioSystem` and noise engine with notifications posted by the test: interruption
   began, ended, unclear type and no type, media reset, a route notification with the same outputs, and configuration changes of an
   engine in use, a replaced one, a stopped one and a foreign one. `aStoppedPlayerStaysSilent` tests `NoisePlayer.stop()` on rendered audio.
   For this, `AudioSystem.noise` can now be read by the tests.

*Ran, on NC-ws2 (Debug):* the Verify command: 28 tests in 3 suites passed, no compiler warnings. 7 planted faults, one after another, each
with only the suite it targets: caught each time. Privacy, imports and lint: clean. 18 GB or more was free before each run.

*What the new tests don't cover:*
- The real recording: the microphone tap, `startRecording`, `stopRecording`, and a configuration change of the recording's engine. They need
  microphone permission. The recording is a stand-in there. The run on 2026-12-23 before round 1, not committed, used the real one.
- A real change of output, which the simulator can't make: with the real `AudioSystem` only "same outputs" is tested. The change itself is
  tested with the fake.
- Notifications sent by iOS itself, and whether the audio is really dead at that moment. The tests post their own.
- How long `engine.stop()` takes: not measured. The 50 ms is measured on rendered audio only.
- `beginBackgroundTask` itself: the test shows that the app asks, not that iOS grants the time.

### Task 1b: S2 app, fixes from the audit

**Goal.** The six findings below are fixed before the app ever plays on the iPhone. Simulator only.

**Acceptance criteria**
1. *Limit on every output.* Criterion 4 of task 1 holds for outputs with 1 and with 2 channels, at 44.1 and 48 kHz, at the highest setting:
   every 1 s window at most -30 dBFS RMS, no sample above -12 dBFS, in every output channel. With more channels the night doesn't
   start, unless the same is shown for them.
2. *A stop doesn't wait for the main thread.* An interruption beginning, a media reset, a configuration change of an engine in use, and a
   route change to other outputs silence the noise from the notification itself, even while the main thread is blocked. The
   controller then shows and logs the same stop. A route notification with the same outputs still changes nothing.
3. *The end keeps the data.* When a night ends, the app asks for background time and gives it back once the file is closed. While the last
   lines are unwritten the screen says so. A report about an old file never changes what the screen says about a new night.
4. *File names.* Night files end in `.csv`, which `check-privacy.sh` refuses to commit. A night never writes into a file that existed
   before it started, also with two starts in the same second.
5. *File protection.* A test shows that night files have `completeUntilFirstUserAuthentication`. If the simulator doesn't report the
   attribute, say so; it then goes to task 3.
6. Everything in task 1 still holds; privacy check and lint clean.

**Acceptance tests** (D2; each must fail if its rule is broken): `noiseLimitHoldsOnOneChannel`, `stopDoesNotWaitForTheMainThread`,
`sameOutputNotificationChangesNothing` (kept), `endStaysAwakeUntilTheFileIsClosed`, `anOldFileDoesNotChangeTheWarning`,
`nightsInTheSameSecondKeepTheirFiles`, `nightFilesAreRefusedByThePrivacyCheck` (the name's ending), `filesHaveTheDefaultProtection`.

**Out of scope.** Hearing check, test tone, volume watch. Any iPhone run.

**Main risk.** The noise is silenced from the notification, but the controller still believes it plays, or the other way round.

#### Plan for task 1b (implementer)

- *Channels:* the noise uses as many equal channels as the output has, from its source to the output, so nothing is spread or folded on the
  way. More than two channels: the night doesn't start.
- *Stops:* a `NoiseSwitch` behind a lock holds tonight's noise and the outputs it started on. The notification silences the noise on its own
  thread through the one-way switch, then tells the controller. The engine itself is still stopped on the main thread. Against the main
  risk, both use the same rule (`AudioChange.stopCause`) on the same facts: a route change carries the outputs read at that moment, and
  whether an engine is in use is decided once.
- *End:* the controller counts nights whose file isn't closed and asks for background time while there are any, again after each failure.
  Reports carry the number of their night.
- *Files:* `.csv`, a random part in each name, and a file that the night didn't make is never opened.
- *What could go wrong:* the simulator may not report the file protection.

#### Report, task 1b (implementer, 2026-12-23)

*Done.* Criteria 1 to 4 and 6. Criterion 5 is open: the simulator reports no protection for the files (the attribute is nil), so
`filesHaveTheDefaultProtection` is skipped there. It has never passed or been seen to catch a fault. It runs on an iPhone: task 3.

*Files.* In `Spikes/S2-night-audio/`: `PinkNoise`, `NightFile`, `NightController`, `NightScreen`, `AudioSystem` (with the new `NoiseSwitch`),
and the four test files.

*Ran, on NC-ws2 (Debug), one at a time, with 17 GB or more free:*
- The Verify command: 37 tests in 3 suites, 36 passed and 1 skipped (above), no Swift compiler warnings. The run before it failed on that
  one test only, before it was marked for the iPhone.
- The real microphone and noise together for 11 s, noise at -60 dBFS, with posted notifications, not committed: 100 levels arrived, the noise
  went off at the interruption and stayed off, the recording came back twice, and the file was closed. The numbers are deleted and
  the microphone permission is reset.
- 9 planted faults caught, at least one for each named test except the skipped one. Two others were not caught, because the rule still
  held with them: two channels sent to a one-channel output came out within the limit, and four channels were still refused by the
  audio format. They were replaced by faults that do break the rule (6 dB louder on one channel; four channels played as two), which are
  among the 9.
- Privacy check and lint: clean. `check-privacy.sh` refuses a made-up night file with the new kind of name.

*Not covered:*
- What iOS does after the app's output, such as folding two channels into one for a mono earbud or the Mono Audio setting. The limit is
  shown up to the engine's output only.
- Apple's documentation should be checked for the thread on which interruptions are posted. If it is the main thread, a blocked main thread
  still delays that notice, whatever the app does. The tests post from another thread. For the researcher.
- The engine is still stopped on the main thread. Until then it runs, but gives only silence.
- A change of the real recording engine's configuration, and whether iOS grants the time asked for at the end.
- Release build, tapping through the screen, killing the app, anything on an iPhone.

### Task 2: S2 app, part 2, the hearing check

**Goal.** Before a night, Ryan taps when a slowly rising tone becomes audible. That level is the highest the test tone may have (task 2b).
A night can only start after such a check. Simulator only.

**Acceptance criteria**
1. *The tone.* One soft, steady waveform made in code, used by the check and later by task 2b. Its level is its gain in dBFS; no sample is
   louder than that gain.
2. *The rise.* The check starts at -80 dBFS or below, reaches -80 within 1 s, then rises steadily at 3 dB per second, never faster than 5,
   without jumps above 0.5 dB. It never goes above -20, and ends by itself, without a result, within 10 s of reaching -20.
   Shown on rendered audio, so a blocked main thread can't make it jump or go on.
3. *The result.* "I hear it" silences the tone within 50 ms and gives the level that was sounding at that moment. A second tap, a tap after the
   check has ended, and Cancel give no result. A new check throws the old result away at once.
4. *Same set-up as the night.* The check uses the same session, outputs and tone path as the night, with the microphone running and its
   levels thrown away. It needs microphone permission and the app in the foreground. No noise plays, and no check runs during a night.
5. *Cancelled, without a result,* and silent within 50 ms, by: other outputs, an interruption, an engine configuration change, a media reset,
   any change of `outputVolume`, another app's audio starting (`isOtherAudioPlaying`, asked every second), and the app leaving the
   foreground. The check doesn't start while another app plays. The screen says why.
6. *Start needs a check.* A night starts only with a result from this run of the app, at most 60 minutes old, with the same outputs and a
   volume not above the check's. Otherwise nothing starts, and the screen says that a new check is needed. Each result serves one night.
   It is never stored for later.
7. *Noise limit, also when folded.* On rendered audio at the highest setting, the *sum* of all output channels keeps the limits of
   task 1, criterion 4. It then holds whether iOS adds the channels or averages them.
8. The night file's start line holds the check's level and the volume. No sound starts by itself at launch, after a cancelled check, or after a
   night. Tasks 1 and 1b still hold; privacy check and lint clean.
9. *From the audit of 1b: old levels never count as a restarted microphone.* Every restart throws away what arrived before it, also when
   activating the session fails. The app then keeps asking for background time.
10. *From the audit of 1b: nothing sounds after a change during the start.* If the outputs change, or an interruption, media reset or engine
    change comes after the start has read the outputs, the noise never becomes audible. The same goes for the start of a check.

**Acceptance tests** (D2; each must fail if its rule is broken): `checkStartsSilentAndRisesSlowly`, `checkNeverPassesItsLimit`,
`unansweredCheckEndsWithoutAResult`, `heardReturnsTheSoundingLevel`, `aLateOrSecondTapGivesNothing`, `aNewCheckDropsTheOldResult`,
`checkIsCancelledByEachChange` (each cause in 5), `checkWaitsForOtherAudio`, `nightNeedsAFreshCheck` (none, too old, other outputs, louder
volume, used twice), `noCheckDuringANight`, `foldedNoiseStaysUnderTheLimit`, and, left over from 1b,
`changeDuringTheStartStaysSilent` (every cause in 10). Also `oldLevelsDoNotCountAsARestart`, with a fake whose activation can fail.

**Out of scope.** The test tone at night and watching the volume during the night (task 2b). Any iPhone run.

**Main risk.** The level that is returned isn't the level that sounded, so that the night's limit is wrong.

#### Plan for task 2 (implementer)

- *Rise and answer on the audio thread's clock.* The tone's level is a formula over the number of rendered frames, so nothing on the main
  thread can make it jump, go on or stay. The answer comes from the same formula (the main risk): the frame at the start of the latest
  buffer, minus the way to the ear (`outputLatency`), so it is never above what sounded. One atomic step decides between a tap, a
  cancellation and the end, so only one of them wins.
- *One player for noise and tone,* one at a time, with the same way to the output.
- *Terms.* `SoundTerms` (outputs, volume, check or night) are read once, and the switch watches them from that moment, before there is a sound.
  A change in between silences the sound before it is first rendered (criterion 10). Switch and controller still share one rule.
- *Folding:* each channel gets its share of the noise, so their sum is at the limit.
- *Leaving the foreground* means `willResignActive`, so opening Control Center cancels a check too.
- *What could go wrong.* `outputLatency` may be wrong for some earbuds; the answer is then up to 3 dB per second of error off. The outputs may
  read differently before and after the session is activated, so a night compares them after activation, with the session switched
  off again if they differ.

#### Report for task 2, part 1 of the runs (implementer, 2026-12-23)

*Ran, on NC-ws2 (Debug), one at a time, with 18 GB or more free:*
- The Verify command: 58 tests in 5 suites, 57 passed, 1 skipped (`filesHaveTheDefaultProtection`, for the iPhone), no Swift compiler warnings.
  The run before it failed in `noiseIsSilentWithin50ms` only. The fault was in the test: the answered check silenced the player that the
  test measures afterwards. It now sets the player after the check. The app code is as at d35fbab.
- The real audio code with the microphone, not committed: a check answered after 3 s gave -71.1 dBFS, and the start of a night after it ran for
  6 s with 62 levels, the check's level and the volume in the start line. The numbers are deleted, the permission is reset.

*Still to run then:* the 17 planted faults, see part 2 below.

*Not covered so far:*
- The way to the ear: the simulator reports a latency of 0.1 ms. With earbuds it is far longer, and only the iPhone can show it.
- A real change of the volume, and another app that really plays: both are made up in the tests. That iOS reports the volume through
  the observer at all is not shown.
- Release build, tapping through the screen, anything on an iPhone.

#### Report for task 2, part 2 of the runs (implementer, 2026-12-23)

The code and tests are as at b8d664b. 17 planted faults on NC-ws2, one after another, with 18 GB or more free, each with only the suite it
targets: all caught by the test they were meant for, at least one for each of the 13 named tests. Two had to be rewritten first:
- "Every tap counts" didn't compile, so its first run showed nothing.
- "A check during a night" was not caught at first: only the first of two guards was removed, and the second still refused the check. With
  both removed, `noCheckDuringANight` fails.

What is not covered is unchanged from part 1.

### Task 2b: S2 app, part 3, the test tone and the volume watch

**Goal.** At a set time, 1 a.m. by default, a tone plays every 10 s for 10 minutes, never louder than Ryan's check. A louder volume silences
everything for the night. After this the app is ready for the evening session. Simulator only.

**Acceptance criteria**
1. *The tone's limit counts the sum of the channels,* as D6 does for the noise. In the check the sum of all channels never passes -20 dBFS.
   A tone's level means that sum, in the check and at night.
2. *The check's level is never above what was heard.* The delay is `outputLatency` plus `ioBufferDuration`. A test on the real `AudioSystem`
   with a made-up delay shows that it is used.
3. *Night tones.* The same waveform at a steady level, 2 s long with its fades, one every 10 s, at most 60 a night, never two at once.
4. *Their level.* On the built-in speaker the check's level; on every other output 6 dB below it, because one earbud may fall out and iOS may
   then put both channels into the other. Never above the check's level, whatever is asked for.
5. *Their time.* Chosen on the screen, 01:00 by default, and turned into one moment at the start: the next time the clock shows it. It is at
   least 1 minute and at most 11 hours ahead, otherwise nothing starts. Later changes of clock or time zone don't move it. A tone that is
   more than 1 s late is left out, never made up for. No tone plays more than 10 minutes after the first one was due.
6. *Volume watch.* During a night the volume is watched by event and asked for every second. Above the check's volume, the noise and the tones
   are silent within 50 ms of the app learning it, and for the rest of the night. A volume at or below the check's stops nothing.
7. *Mono Audio.* If this setting differs from the check's, a check is cancelled, a night doesn't start, and a running night goes silent
   as in 6. Watched by notification and asked for every second.
8. *One stop for all.* Everything that silences the noise for the night also stops a sounding tone and all later ones, without waiting for
   the main thread. No tone plays while no microphone levels arrive; that alone doesn't stop later tones.
9. *The file* also holds: each tone's start and level; volume changes, and whether they came by event or by asking; another app's audio
   starting and stopping; and for every route notification its reason, and the port types before and after. No names or UIDs. This
   changes `sameOutputNotificationChangesNothing`: such a notice now leaves a line, and nothing else.
10. Tasks 1, 1b and 2 still hold; privacy check and lint clean.

**Acceptance tests** (D2; each must fail if its rule is broken): `foldedToneStaysUnderTheLimit`, `theRealDelayIsSubtracted`,
`nightTonesAreShortAndSpaced` (rendered audio), `nightToneNeverPassesTheCheck` (speaker and earbuds), `toneTimeIsTheNextOne` (also on both
nights when the clocks change), `badToneTimesStartNothing`, `lateTonesAreLeftOut`, `louderVolumeSilencesForTheNight` (by event and by
asking), `quieterVolumeStopsNothing`, `monoAudioChangeSilences` (check, start and night), `everyStopAlsoStopsTheTones` (each cause,
sounding and waiting, main thread blocked), `noToneWithoutLevels`, `fileHoldsTonesVolumeAndRoutes`.

**Out of scope.** Any iPhone run. The instructions for the evening (manager, task 3).

**Main risk.** A tone that was already scheduled still plays after a stop.

#### Plan for task 2b (implementer)

Written down after the code, not before it as the procedure asks. My mistake.

- *One renderer for noise and tones (the main risk).* `NightRenderer` replaces `NoiseRenderer` and mixes both behind the one-way switch, so
  whatever silences the noise silences a sounding tone in the same 10 ms fade. No tone is scheduled ahead: each is asked for when it is
  due, and refused after a stop. One that was accepted but not rendered yet stays silent too.
- *Level.* The gain is divided by the number of channels, so a level is the sum, in the check and at night. `NightToneLevel` can't be made
  above the check's level, nor on anything but the built-in speaker alone above 6 dB below it.
- *Time.* `ToneTime` looks through the coming minutes for the first one at which the clock shows the time; a time that is skipped that night
  starts nothing. The moment is then kept on the clock that never jumps. A 0.2 s timer asks for due tones.
- *Terms.* A night takes over the check's outputs, volume and Mono Audio. They are watched by event and asked for every second, by the same
  rule (`AudioChange.stopCause`). UIKit gives the Mono Audio setting only on the main thread: a notice on another thread stops the night
  without reading it.
- *No levels.* A tone is left out if the last level is more than 1 s old. A tone that already sounds then still finishes its 2 s.
- *Delay.* `PhoneReadings` holds what is read from the phone, so that a test can put its own delay into the real `AudioSystem`.

#### Report for task 2b, part 1 of the runs (implementer, 2026-12-23)

- Full S2 suite, first run: 73 tests, 2 failed, 1 skipped. Both failures were faults of the tests, and only the tests were changed.
  `nightToneNeverPassesTheCheck` took the peaks of the noise for a tone at -160 dBFS; it now measures the noise alone first.
  `sameOutputNotificationChangesNothing` compared the whole file, but a new event also writes out levels that were waiting; it now
  compares the event lines.
- Second run: 73 tests in 6 suites, 72 passed, 1 skipped (`filesHaveTheDefaultProtection`, task 3).
- Run with the Mac's microphone and speaker on the simulator, 124 s, from a scratch copy with a driver in place of the taps: check answered
  after 3 s at -70.9 dBFS, noise at -160, three tones 10 s apart at -70.9 (built-in speaker). 1238 levels, longest gap 0.1 s, so the tones
  didn't disturb the recording. The file, the copy and the app are deleted, and the microphone permission is reset.
- Lint and privacy check: clean.
- Not run yet: the 21 planted faults (part 2).

*Not covered:*
- On the real system, volume and Mono Audio changes are made up by the tests; the simulator's own were never changed. Other apps' audio
  comes from the fake only.
- That a tone is at the ear what the check was: both levels end at the engine's output. The delay in the test is made up too.
- Timers and tones with the phone locked, earbuds, an app killed in the night, and the screen itself: nobody has tapped through it.
- A tone that already sounds when the levels stop finishes its 2 s (agreed with the manager).

#### Report for task 2b, part 2 of the runs (implementer, 2026-12-23)

- 21 planted faults, one at a time on a scratch copy of 3364c62: 20 caught, each by the test it was aimed at. 12 of the 13 named tests
  caught at least one.
- *Not caught:* a tone allowed up to 60 s after the last level, instead of 1 s (`noToneWithoutLevels`). By reading the code: after 3 s
  without levels the recording counts as lost and the last level is forgotten, so in the test, where the levels stop for 25 s, no tone plays
  even with the fault. Between 1 s and 3 s the fault does break the rule, and no test looks there. The app's code has the right limit.
  The test needs a tone that is due 2 s after the last level. Not changed yet, waiting for the manager.
- The scratch copy, the build folder and the app are deleted, and NC-ws2 is shut down.

### Task 2c: S2 app, last fixes before the iPhone

**Goal.** What the review, the audit and the planted faults of 2b left open. Simulator only.

**Acceptance criteria**
1. *Short buffers.* The app asks iOS for audio buffers of 10 ms, in the one place that sets up the session, at every activation. The file
   holds the duration iOS really gives: at the start and at each change, asked for every second. If iOS refuses the request, the audio
   starts anyway, and the file says so.
2. *A silent microphone counts as lost.* When every level is -160 for 10 s, the recording counts as lost: a line in the file, "No levels" on
   the screen, retries as for any loss, and no tones until a level above -160 arrives. The levels of -160 still go to the file. The noise
   isn't changed by it. Shorter silence changes nothing. A retry that brings only silence doesn't count as recovered.
3. *The missed fault.* `noToneWithoutLevels` also covers a tone that is due 2 s after the last level, as the implementer proposed.
4. Tasks 1 to 2b still hold; privacy check and lint clean.

**Acceptance tests** (D2; each must fail if its rule is broken): `shortBuffersAreAskedFor`, `theFileHoldsTheBufferDuration`,
`aSilentMicrophoneCountsAsLost`, `shortSilenceChangesNothing`, `noToneWithoutLevels` (extended, with the missed fault run again).

**Out of scope.** Any iPhone run. Anything else in the app.

**Main risk.** A really quiet room is taken for a silent microphone. Only exactly -160 counts, which real input shouldn't give; task 3 looks at it.

#### Plan for task 2c (implementer)

- *Buffers.* `AudioSystem.activateSession` asks for 10 ms before it activates the session, each time. A refusal is remembered, not thrown.
  The controller compares the real duration and the refusal every second and writes a line at the start and when either changes.
- *Silence.* The arrival times of each recording also keep since when every level is exactly -160, and whether a louder one came. 10 s of
  silence is a loss like any other, with `cause=silence` in its line. After any loss or retry, only a level above -160 counts as recovery,
  not just after a silent one: the criterion says so of retries, and it is the safer reading. At the start of a night silence counts as a
  working microphone until the 10 s are over.
- *Tones* use the same rule as the recording's state, so the two can't disagree between two ticks.
- *What could go wrong:* asking for the buffer again at each retry, every 5 s while the microphone is silent, might disturb the noise on a
  phone. The simulator can't show that.

#### Report for task 2c, part 1 of the runs (implementer, 2026-12-23)

- Full S2 suite at 6fad8b9, one run: 78 tests in 7 suites, 77 passed, 0 failed, 1 skipped (`filesHaveTheDefaultProtection`, task 3).
  Nothing had to be fixed.
- Besides the named tests there is `silenceAtTheStartAndAfterACallCounts`.
- Lint and privacy check: clean.
- Not run yet: the 10 planted faults (part 2).

*Not covered:*
- The duration a real iPhone gives, and whether 10 ms makes a stop faster there. On the simulator only the request itself was checked.
- Whether real input ever reads exactly -160. No microphone was used for this task.
- Whether asking for the buffer again at each retry disturbs the noise.

#### Report for task 2c, part 2 of the runs (implementer, 2026-12-23)

- 10 planted faults, one at a time on a scratch copy of the code of 6fad8b9: all caught, each by the test it was aimed at. Every named test
  caught at least one. The fault that 2b missed (a tone up to 60 s after the last level) is now caught by `noToneWithoutLevels`.
- The scratch copy, the build folder and the app are deleted, and NC-ws2 is shut down.

### Task 5: signature sounds

**Goal.** Eight soft, clearly different sounds and one control sound, made in code, that the study loop, the hearing check and the cues use.

**Acceptance criteria**
1. *Catalog.* `public enum SignatureCatalog` in NightcueAudio, with `public static let subjects: [SignatureID]` ("sig-01" to "sig-08") and
   `public static let control: SignatureID` ("sig-control"). This is the list for the app shell, ws4 and ws5.
2. *Samples.* `static func samples(for: SignatureID, sampleRate: Double) -> [Float]?`, internal: one channel, one pass of the loop, nil for an
   unknown sound or a bad rate. The same call always gives the same samples. Made in code: no sound files, no copied melody.
3. *Each sound* lasts 2 to 4 s at any sample rate and loops without a click. No sample is louder than 1, because a level is a gain.
4. *Equally loud.* With A-weighting the loudest 200 ms of all nine lie within 1 dB, and none below -20 dB, so that a level found with one
   sound also fits the others. (Changed after round 1: the mean over a pass hid moments up to 5 dB louder.)
5. *Soft.* At least 99% of the energy lies between 150 and 2,500 Hz, and no sound starts suddenly.
6. *Distinct.* No two are more than 0.5 alike at their best alignment. They also differ to the ear: by melody, rhythm or timbre, not only
   by pitch. The control sound has no melody that could pass for one of the eight, and
   its strongest tone is at least 3 semitones from that of the bowl, sig-02. (Added after round 1.)
7. The sound code uses only Foundation and NightcueCore, so that it also runs on the Mac without a simulator. The implementer renders the nine
   sounds to files outside the repo, and gives the folder in the report, so that Ryan can listen. The files are never committed.
8. Features tests, privacy and import checks and lint pass, without compiler warnings.

**Acceptance tests** (manager, in `NightcueAudioAcceptanceTests`; they don't build until the catalog exists): `SignatureTests`, 10 tests.
`SoundAnalysis` was checked on known signals. Limits may only be changed by the manager.

**Out of scope.** Playing anything: sessions, engines, fades at a cue's start and end (tasks 7 to 9).

**Main risk.** The sounds pass the numbers but are unpleasant or hard to tell apart. Only Ryan's ears settle that.

#### Plan for task 5 (implementer)

- *Files.* `SignatureCatalog.swift` (the public list and `samples`), `SignatureRecipes.swift` (the nine sounds as data: notes, timbre,
  length) and `SignatureSynth.swift` (turns a recipe into samples by adding sine tones).
- *One pass is whole.* Every note begins after the start of the loop and has faded out before its end. So the loop has no seam by
  construction, and a cue, which plays one pass, is never cut off.
- *Loudness.* The synth adds up a second copy in which each tone is weighted by the A curve, and scales the sound by that copy's level. It
  needs no filter and holds at any sample rate.
- *Differences.* Each sound gets its own mix of timbre, rhythm and contour: plucked rise, single bowl, rocking flute, even wooden steps down,
  slow chords, gliding hum, one repeated string, high pairs of bells. The control is a breath of many unrelated tones without a pitch.
- *Rates* from 8 to 384 kHz; anything else gives nil.
- *What could go wrong:* tones of 2 to 4 s with quiet gaps have high peaks, so equal loudness may leave little room below 1.

#### Report for task 5, before the simulator (implementer, 2026-12-23)

- Compiled with `swiftc` for the Mac, no warnings, and both test sets run there: 15 of 15 passed, the manager's 9 and 6 of my own.
- Measured at 44.1 and 48 kHz: all nine at -23.0 dB with A-weighting, highest peak 0.62, at least 99.9% of the energy between 150 and
  2,500 Hz, steepest rise 21% of the loudest in 10 ms (limit 25%), highest likeness of two sounds 0.26 (limit 0.5).
- Changed after the first measurement: the control was a cloud of 40 tones, which fluttered like noise; it is now three equal swells of five
  tones that form no chord. The wooden steps start more slowly, and the slow chords hardly overlap.
- For Ryan's ears: `~/Desktop/nightcue-sounds`, nine files with three passes of the loop each. Not in the repo. Nobody has listened yet.
- Not run yet: the Features tests on the simulator.

*Not covered:* whether the sounds are pleasant and easy to tell apart. That no melody is a copy rests on how they were made, a few notes
chosen for each; it wasn't compared with existing music. How they sound on the iPhone's speaker or in earbuds.

#### Report for task 5, round 1 fixes (implementer, 2026-12-23)

1. *Equally loud.* `SignatureSynth` scales each sound by its loudest 200 ms with A-weighting. Measured at 44.1 and 48 kHz: all nine at
   -19.0 dB, highest peak 0.46.
2. *Control.* Moved up four semitones: strongest tone 370 Hz, the bowl's 294 Hz. Its rise is steeper than before, 22% of the loudest in
   10 ms (limit 25%). The other melodies and all timbres are unchanged.

- On the Mac with `swiftc`: 16 of 16 tests passed (the manager's 10, 6 of my own), no compiler warnings. Lint, privacy and import checks clean.
- The nine files in `~/Desktop/nightcue-sounds` are rendered again. They replace the first ones.
- Not run: the Features tests on the simulator (the manager's verifier does that).

### Rules for tasks 7 to 10, from the audit of task 6
Each task that plays sound has these in its criteria, with a test:
1. **A sound whose engine has halted is never rendered again.** The fade counts rendered frames. So after a call or a lost output, a stopped
   sound would give up to 10 ms of its old level once the engine runs again. Test: sound, halt, stop, restart, exact zeros.
2. **A new sound of a kind starts only when the old one is silent,** measured on the sum of both. Otherwise two cues can pass the ceiling.
3. **A level means the sum of all output channels** (D6), also if iOS folds them into one. Whether D9's 6 dB margin is needed for real cues is
   decided with S2's result, before task 9.
4. `render` stays on one thread, and the last reference to a renderer is never dropped there. A stop or a level takes effect with the
   next buffer, so the 50 ms limit includes the buffer's length. Nights on the phone use an optimized build.

### Task 7: audio owner and study sound

**Goal.** One owner of all audio, and the study loop on top of it. All rules are here and are tested on pretend hardware; task 7b adds the real one.

**Acceptance criteria**
1. *Hardware behind a protocol.* `protocol AudioHardware: Sendable`, the only way to the session and the engine:
   `observe(_ handler: @escaping @Sendable (AudioNotice) -> Void)`, `outputs() -> Set<AudioOutput>`,
   `activate(_ use: AudioUse) throws -> Double` (sets up and activates the session; returns the output's sample rate),
   `play(_ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void) throws` (starts an engine with one sound),
   `halt()` (stops the engine and lets go of `render`) and `deactivate()`. With it: `struct AudioOutput: Hashable, Sendable` (`type`, `id`),
   `enum AudioUse` (`study`, `hearingCheck`, `night`) and `enum AudioNotice` (`outputsMayHaveChanged`, `interruptionBegan`,
   `interruptionEnded`, `engineHalted`, `servicesReset`). Notices come on any thread.
2. *Owner.* `final class AudioOwner: Sendable`: `init(hardware: any AudioHardware)`, `claim(_ use: AudioUse) async throws -> AudioClaim`,
   `release(_ claim: AudioClaim) async`. An old claim frees nothing (after round 1). Claiming the audio for a check or a night first ends the study sound. Until the release, `start` throws and
   plays nothing. Nothing comes back by itself after the release.
3. *Study sound.* `StudyLoop: StudySoundPlayer` with `init(owner: AudioOwner)` passes the shared conformance suite. Levels:
   -14 dBFS over music, -26 alone, one constant each (first guesses; Ryan's ears decide on the iPhone).
4. *Silent at once.* A changed output (D12), the start of an interruption, a halted engine and a services reset stop the sound **inside the
   notice**, on its thread, without waiting for another thread. It never comes back by itself. The engine is then halted, the session
   deactivated and the renderer let go. A notice without a change of output changes nothing.
5. *Start.* Anything of 4 between the call of `start` and its return makes it throw, silently, also while it waits or replaces a loop. Only new
   earbuds before the engine starts are no loss. A stop or a claim cancels every start called before it, before it is heard (after round 1). Earbuds that
   were lost under a sound count even if their notice hasn't come yet when `start` is called (after round 2). A start after a
   finished stop is a fresh one, on whatever output there is then (settled after round 3; see Needs Ryan). A failed start, or an unknown signature, leaves nothing playing and the
   session inactive.
6. *One at a time.* A new loop starts only after the old one is silent and halted. Calls from many tasks run one after another.
7. *Never stuck, no click.* A stop waits for its fade before it halts, for at most 100 ms: a halted engine renders no fade. Also when a
   start is cut short.
8. No hardware call runs on the main thread, except `observe` and `outputs`. Making an owner or a player touches nothing.
9. Features tests, privacy and import checks and lint pass, without compiler warnings.

**Acceptance tests** (manager): `StudySoundTests`, 21 tests (5 added after round 1, 3 after round 2), on `FakeAudioHardware`. Tried on a throwaway model: the right one passes, and
12 of 12 planted faults are caught, one of them by never ending. After the implementer's report `aStopDoesNotWaitForAHaltedEngine`
measures until the engine is halted, not until the test goes on: a busy Mac made it fail now and then.

**Out of scope.** AVFoundation (7b), the check's and the night's sound and microphone (8 to 10), the public entry for the app shell.

**Main risk.** A lost output is noticed too late, and the loop goes on through the phone's speaker.

#### Plan for task 7 (implementer)

- *Files.* `AudioHardware.swift` (the protocol and its types), `AudioOwner.swift` (all rules), `StudyLoop.swift` (levels, and the way in).
- *One queue.* Every start, stop, claim and release is one block on a serial queue of its own, so they run one after another and no hardware
  call meets the main thread. Only there may a stop wait for its fade.
- *A notice doesn't use the queue to silence.* It marks the sound as lost and stops the renderer under a lock, on its own thread; the
  clean-up follows on the queue. A stop or a claim silences the same way before it queues, so a slow engine start can't delay it.
- *A start* is on record before it touches the hardware, so every loss from then on counts. The outputs are read again after the engine has
  started, which also catches a change whose notice came too early to be compared.
- *The outputs to compare with* are read after the activation, because activating may change them. Outside the phone's own speaker and
  receiver, an output that was there before and is gone after counts as lost: earbuds that drop just then must not move the loop to the speaker.
- *An owner that goes away* while a sound plays stops it.
- *What could go wrong:* the 100 ms wait for a fade after a changed output, when the engine renders nothing any more. It only delays the halt.

#### Report for task 7 (implementer, 2026-12-23)

- New: `AudioHardware.swift`, `AudioOwner.swift`, `StudyLoop.swift`, and `AudioOwnerTests.swift` with 7 tests of my own.
- On the Mac with `swiftc`, all 59 audio tests, no compiler warnings. With the final code 5 full runs: 4 passed, and in one
  `aStopDoesNotWaitForAHaltedEngine` failed (1.2 s, limit 0.5 s). It had failed once before too. `StudySoundTests` alone passed.
- *Why it failed:* the load of the tests, not the stop. Timed inside the owner in 4 more full runs on a copy, the stop took 0.100 to 0.103 s
  each time. In one of them the test went on only 0.35 s after that, because all of Swift's threads were busy making sounds. The test measures
  both together, so it may fail on the simulator too. For the manager.
- 8 planted faults on a copy, all caught: earbuds lost while activating; a stop, and a notice, that only silence on the queue; a late clean-up
  that ends the next loop (after I made its test stronger); an owner that leaves its loop playing; a fade waited for too long; anybody can
  release; a loss during the start forgotten.
- A real fault of mine, found by reading before the first run: an unknown sound in place of a loop left the session active. Fixed, with a
  test of its own, which was never run against the fault.
- Lint, privacy and import checks: clean. Not run: the Features tests on the simulator.

*For 7b and later:*
- Errors are `AudioRefusal`: `inUse`, `unknownSound`, `lost`. Tasks 8 to 10 extend the owner's record of the sound to the other uses; today
  a claim only keeps the study sound out and doesn't activate anything.
- The owner takes "Speaker" and "Receiver" as the phone's own outputs. 7b should check these names against AVFoundation.
- `engineHalted` always counts as a loss, so 7b may only send it for the engine that plays now, not for one that was halted on purpose.
- An interruption that is still going on doesn't stop a new start; on the phone the activation has to fail then.

*Not covered:* real hardware, and what is heard from the speaker before the notice about lost earbuds arrives.

#### Report for task 7, round 1 fixes (implementer, 2026-12-23)

1. *A loss before the sound starts.* Every `start` takes a ticket at its call: how many cancellations there were, and the outputs. A lost
   outside output, an interruption, a halted engine and a services reset each count as a cancellation. An older ticket makes the start throw,
   at its turn, after the activation, before the engine starts and after it. Earbuds that drop and come back meanwhile count too. New earbuds
   before the engine starts don't.
2. *A stop or a claim* is a cancellation as well, from the moment it is called.
3. *Claims.* `claim` returns an `AudioClaim` with a number of its own; `release` with an old one does nothing.

- `AudioRefusal.lost` is now `cancelled`, because a stop or a claim gives it too.
- `aLossDoesNotEndTheNextLoop` now uses new earbuds, after which a waiting start may go on. New tests of my own:
  `earbudsThatDropForAMomentStopAWaitingStart` and `aStopDoesNotCancelALaterStart`.
- On the Mac with `swiftc`: 66 of 66 audio tests passed in three full runs in a row (the manager's 45, 21 of mine), no compiler warnings.
- 8 planted faults on a copy, all caught.
- Lint, privacy and import checks: clean. Not run: the Features tests on the simulator.

*For 7b:* `engineHalted` during our own `halt` cancels the next loop, as the new tests ask. So a halt on purpose must not send it.

#### Report for task 7, round 2 fixes (implementer, 2026-12-23)

1. *Earbuds lost before their notice.* A start now compares the outputs it reads with those last seen, as a notice does. If a sound is on
   record, or another start is under way, lost earbuds cancel every start so far and silence the sound. If not, a first start works.
2. *A start cut short fades* before the halt, if `play` had returned and nothing took the engine away. After an interruption, a halted
   engine or a reset nothing is waited for.
3. *A stop's queued part* ends only a sound that is over: lost, or with a ticket older than the latest cancellation. The clean-up after a
   notice uses the same rule. A claim ends everything.

**Where the calls meet** (by reading; "test" where one shows it)

| Moment | A stop or a claim | A loss |
| --- | --- | --- |
| A start is called, not yet queued | Called before the start's ticket: the start goes on after a stop, and is refused after a claim. Called after it: the start throws | Same, by the ticket. Lost earbuds without a notice: throws if a sound or a start is on record (test) |
| The start waits | Throws at its turn, touches no newer loop (test) | Same (test). New earbuds: it starts on them (test) |
| The old loop fades and halts | The next start throws before it activates | Same (test) |
| Activation, and making the samples | Throws before `play` (test) | Same (test), also if earbuds come and go (test) |
| `play` runs | Silent at once, then throws and fades (test) | Same (tests: new earbuds) |
| After the last check, before the caller goes on | Silent at once, cleaned up. The start still returns without an error | Same |
| The loop plays | Silent at once, then fade, halt, inactive (test) | Same (test) |
| The stop's or loss's clean-up waits, a newer loop plays | A stop leaves it alone. A claim ends it | Left alone (test) |
| A check or a night has the audio | A stop changes nothing for it. A second claim is refused (test) | There is no study sound to lose |

- Found while doing this, and fixed: if earbuds came and went during the activation and the second notice was late, the loop was
  cancelled but went on, and later losses no longer silenced it. Test `earbudsThatComeAndGoDuringActivationStopTheStart`.
- Not closed: "After the last check". A caller can get a success for a loop that was silenced a moment later, as with any loss after the start.
- Unit tests: `earbudsThatDropForAMomentStopAWaitingStart` now has a start that waits, and `aLossDoesNotEndTheNextLoop` waits for no fixed
  time. New besides the one above: `earbudsLostUnderAWaitingStartStopTheNextOne`, `aHaltedEngineIsNotWaitedFor`.
- On the Mac with `swiftc`: 72 of 72 audio tests passed in three full runs in a row (the manager's 48, 24 of mine).
- 7 planted faults on a copy of the final code, all caught. None is planted for the queued part of a stop on its own.
- Lint, privacy and import checks: clean. Not run: the Features tests on the simulator.

*For 8 and 9:* a check's or a night's sound must not go on record as a study sound does: a study stop counts as a cancellation and would
end it.

5. **A study stop, or a claim that is refused, never touches the sound of a check or a night.** `cancellations` counts both today. Test: a check
   sounds, `StudyLoop.stop()` and a refused claim follow, the check goes on. (From the review of task 7, for tasks 8 to 10.)

### Task 7c: S4, measure on the iPhone what `isPlaying` and D13 depend on

**Goal.** Know what iOS reports when AirPods move between iPhone and iPad, and when a start comes during a call. The results decide D13 and how far
`isPlaying` (CCR-11, approved by Ryan) can be trusted. This task is the app; the measuring follows on an evening that Ryan chooses.

**Acceptance criteria**
1. A throwaway app in `Spikes/S4-study-audio/`, bundle ID `com.rynjung.nightcue.spike.s4`, set up like S2: signing only from the ignored
   `Config/Local.xcconfig`, no team in any file. It compiles our real files (`PhoneAudio`, `SoundRenderer`, `Levels`, the signature files) by
   reference and unchanged, so that our own code is measured, not a copy.
2. *Never from the phone's speaker.* A start activates, plays digital silence, and turns the signature up only once the outputs hold no built-in
   one; after 15 s without headphones it gives up. Headphones lost: silent at once, before the notice returns, and for good.
3. *Every sound ends:* after 10 minutes at the latest, also after a start from Shortcuts, and also if the app's own timers don't run.
   Interruption, services reset and halted engine: silent for good. Nothing starts by itself, also not after a relaunch.
4. *Three ways to start,* from a button and as actions in Shortcuts: activation only, activation with silence, and with the sound. Also a stop. The
   actions are in the app target, so that Shortcuts lists them, work on a locked iPhone, and name no subject. Levels to choose from before a
   start: -14, -9, -5 and 0 dBFS (D14).
5. *The record,* one row per event, in seconds since the start: output types before activation, after it, and at 0.5, 1, 3 and 10 s; each
   notice with its reason; whether the engine asked for sound in the last second; granted buffer length and sample rate; whether the iPhone is
   locked. No names or UIDs of outputs, no clock times, no other app's name. In a file outside backups, writable while locked; shown on the
   screen, with a button that deletes it. No microphone.
6. Tests on pretend hardware for 2 and 3; the app builds for the simulator without warnings; privacy, imports and lint pass.

**Out of scope.** Any run on the iPhone, changes in `Packages/`, D13 itself.
**Main risk.** It plays from the speaker in a quiet room, or a forgotten automation starts it at night. So it and its automations are deleted before
a night with S2.

### Task 7c2: S4, so that one evening is enough

**Goal.** A switch of headphones gives a full answer at the first try.

**Acceptance criteria**
1. *A halted engine during the silent wait doesn't end the run.* Before the sound was ever on, `engineHalted` brings a new activation and a new
   engine, silent again, at most 5 times and only within the 15 s; the row says so. The sound is made for the new sample rate. Once the sound was on,
   a halted engine ends the run for good, as now. A call, an interruption and a services reset always do.
2. *After a change of outputs* the run is muted at once, as now, but the silent engine is halted only 1 s later, so that its configuration change
   is recorded. A new start doesn't wait for that second. After a stop, a call or a reset nothing changes.
3. *One row for each sample,* also when several are due at once; a late one says so.
4. The list can't go out of range when the record is deleted. The screen says "Never from the iPhone's own speaker".
5. The scheme runs the app in Release. The record's first row of a run says which configuration it is.
6. Tests: a halt in the wait, with a new rate; six halts; a halt after the sound was on; a call in the wait; a start within that second; a run with
   ticks on that ends at 0.2 s and still has all four rows. As before: no warnings, privacy, imports, lint.

**Main risk.** A new engine sounds on the speaker, or after the run is over.

### Task 7d: what ws0 asks for (2026-12-23; the full spec follows after the S4 session)
Merge main only once ws0 says that CCR-11 and CCR-13 are in it. In that same merge, because NightcueAudio and its tests don't compile otherwise:
- The player gets `isPlaying`; our `StudySoundRig` gets `unplugHeadphones()` and `switchHeadphones()`.
- A new rig has headphones connected. Our pretend hardware starts on the speaker, where `start` now has to throw.

Rules for the player:
- `start` returns only once the loop is really playing, so that `isPlaying` is true at once.
- If `start` throws, nothing plays, also no loop from before.

Tests of our own, as the shared suite can't check them: level and fade after a switch of headphones; nothing from the speaker; a hearing check or a night
ends the wait for headphones; `isPlaying` after a call, a services reset, and an engine that stops without a notice.

**Added by ws0 on 2026-12-24.** PR 11 is merged: main at 6b17629 holds CCR-11, CCR-12 and CCR-13, with fakes and suites. We merge it as the first
step of 7d, not before: nothing here compiles in between.
- The player passes the suite rules `player.isPlaying`, `player.headphones` and `player.otherHeadphones`.
- Rig: `heard()` keeps the samples per signature and doesn't make them on every call.
- Tests: a fade-in longer than allowed, and a loop that goes on in the middle of the sound, are each recognised as what they are, not reported as
  an unknown sound.
- Task 8 still can't be accepted before ws0's task 19.

### Tasks 8 to 10: the rig after ws0's task 19 (2026-12-24, checked against its spec at d8a15f0; no objection)
- *Engine suite:* audio time passes only in `passAudioTime`, and by at most 1 s in `feedMicrophone`. Our pretend iPhone already renders only when asked.
  But `heard()` renders 0.5 s on every call, so this rig needs a way to read signature and total gain that moves no audio time.
  It reads the gain really set, not the level asked for.
- *Fades:* `end()` in `AudioOwner` waits for its fade by the real clock, up to `longestFade`, and then halts. With audio time standing still it
  still ends in silence. A cue that stops while the noise goes on has no halt to end it: task 9 has to settle that.
- *Hearing suite:* time passes by itself, so that rig renders in real time.
- *Microphone denied:* `beginNight` throws and starts nothing. A night begun during a call may start without noise, or throw.
- *Noise:* at most -30 dBFS, and off after an interruption until the next night. Both are already in the brief.

**Added by ws0 (its task 19 is accepted at 1f0ddfc, not in main yet):**
- `cuePlaying` is false again once a cue has ended by itself. No tail, for example for Bluetooth's delay. If S2 shows that one is needed: ask ws0.
- While a call waits for a short fade, the rig may let up to 50 ms of audio time pass. Sounds last 0.5 to 5 s. `passAudioTime` moves the
  microphone's clock too. Noise at -160 counts as silence.
- Tests of our own: a longer sound is cut at 5 s; a short one plays only once; `micLevels()` streams stay open after a `beginNight` that was
  refused without the microphone.

**Added by ws0:** main at 15164b5 holds the new suites and rig (its tasks 19 and 25). We merge it after 7d1, not during it.
- Task 8 can be accepted on them, so the older notes that it can't are out of date.
- Tasks 9 and 10 can be built on them, but **not accepted before ws0's task 26**: the suite doesn't notice an engine that misses a change of output
  during a call and then plays cues from the speaker. Task 10 gets its own acceptance test for that.
- `beginNight` stops a hearing check that is still running (in our brief on main).
- **Later:** task 26 is in main at 4dc9567, with our updated brief. We merge that one after 7d1. Tasks 9 and 10 now wait for ws0's **task 27**:
  1. The output changes during a call before the night: `beginNight` throws `.hearingCheckNeeded`.
  2. It changes during a call at night: microphone levels come back after the call. Also in the short device test (task 11).
- **Later still:** the engine suite is complete in main at b4ac3c6 (tasks 27 and 28). Tasks 9 and 10 can be accepted on it once we have merged it,
  which we do after 7d3. New in it: a change of output during a call before the night, the microphone after a change during a call, and a cue that
  has to play after a new check.
- **No night and no recorded levels with S2 until ws0 says so** (old push check in the main folder). Afterwards copies go only to `Fixtures/private/`.
  The copy of the two-minute try is deleted from the Mac; the one on the iPhone goes with S2's next clean-up.
- The privacy check in main is stricter: only known kinds of files, no saved night in text, no iPhone identifier.
- **"No call hangs"** (new rule in our brief on ws0's branch, dab158e). Each needs a test of our own:
  1. Task 8: after `cancel()`, a `begin` or `heard()` of the hearing check that is still on its way returns soon.
  2. Task 9: `beginNight` returns or throws within a fixed time, and ends without a night if `endNight` comes while it is going.
- **`stop()` during a check or a night** (asked by ws1, 2026-12-24: its tracker calls it whenever a session ends) changes neither engine nor session.
  `AudioOwner` does that already; `stopsLeaveACheckOrANightAlone` checks it on the pretend iPhone, run with task 7e. Tasks 8 and 9 repeat it with the
  real hearing check and night engine: a stop, a refused start and a cancelled start of the study sound while they run.
- **Compiler trap** (ws0's report, its log at 5ac73fc, task 10d; not reproduced by us): no parameter gets an async function or closure as its default
  value. With Swift 6.3.3 a call then jumped to a wrong address. Use an optional with `nil` and write the call out inside. For tasks 8 to 10.
- **Three more rules for the night engine** (our brief on ws0's branch, 31b4340; we merge them with main). The real engine isn't connected to the
  coordinator before the tests for 1 and 2 pass. All in tasks 9 and 10, each as an acceptance test on our pretend iPhone:
  1. `play`, `lowerCeiling` and `stopCues` return or throw within 1 s, also when a call to iOS stalls. `play` returns when the cue starts.
  2. One that is still on its way at `endNight` does nothing afterwards. `play` and `lowerCeiling` throw. The test begins a new night before the old
     call goes on, and then checks that nothing sounds, that the new ceiling is unchanged and that the new night's cue isn't stopped. So each call
     remembers its night from the moment it is made, as a start of the study sound remembers the stops.
  3. `MicLevelSample.time` follows the phone's clock, also after that was changed: read it for every sample, rather than counting on from the start
     of the night. Our own test moves a pretend clock forward and back during a night.
- **Is the microphone allowed?** ws0's task 12 needs a public function of NightcueAudio that only reads the permission and never asks for it.
  Small, goes with task 8.
- The brief names `Fixtures/private/` now. S2 stays on hold: ws0 hasn't confirmed the main folder yet.
- The rig's `feedMicrophone` feeds samples in where the hardware would, so that none arrive while the engine doesn't capture. No test sees that:
  the reviewer of the rig gets it as a point to check.

### On the iPhone with Ryan, first part (night of 2026-12-23 to 24)
**S2, the two-minute try of task 3b: passed.** Saved for 127 s without a gap, ended by the button. The file was seen growing while the iPhone was
locked. Ryan: noise and screen as described. Lines 5 to 13 and the tests of the evening are still open, so still no night.

**S4 at 005752f, AirPods, Spotify at Ryan's normal volume:**

| Case | Result | Source |
| --- | --- | --- |
| E1 | -14 and -9 not audible, **-5 clearly audible**. Music unchanged, "I think". Distortion: not answered. 0 not tried | Ryan; the record shows the levels |
| C1 | Goes on when songs are skipped in Spotify. No engine change in the record. Apple Music not tried | Ryan and record |
| C2 | **Only partly.** Ryan: goes on while locked. But the run lasted 43 s, with under 3 s between the notices "locked" and "unlocked", so not twice a minute | Record |
| Buffer | 10 ms with the app open. Locked: not measured | Record |
| A1 to A4 | **Ryan's word: "they all work"** (said twice). Not measured: the record has no run after block 1, checked twice | Ryan |
| B1 to B3 | Not done, nobody could call | |

**D14, settled for now:** a normal mix at -5 dBFS over music, music untouched; neither way of lowering it is needed, so E2 and E3 are dropped.
This replaces the plan of -14, which came from listening to files. To confirm: no distortion at -5.
**Decided by the manager, as Ryan wants to move on:** no second S4 session is a condition for 7d. The numbers for C2, A1 to A4 and B1 to B3 are
missing, so 7d is built on cautious values that are right without them, and the same cases are checked once with the finished study sound.
Rejected: holding 7d until S4 has measured them, or counting them as measured. Until that check `isPlaying` stays unproven for ws1.
S4 can be deleted from the iPhone. It must be gone before any night with S2.

### Task 7d1: headphones only, `isPlaying`, and the level over music (handed out 2026-12-24)
7d is more than half a day, so it is split. 7d2: the loop goes on in other headphones (CCR-13 allows that and doesn't demand it; until then the loop
stops for good). 7d3: numbered engines, a failed engine kept for a second, the owner together with `PhoneAudio`.
**The study sound isn't connected to the app shell before all three are accepted.**

**Goal.** The study sound is heard only in headphones, clearly over music, and the app can ask whether it plays.

**Acceptance criteria**
1. Main is merged already (manager), so nothing compiles before the player has `isPlaying`. After the task all Shared and Features tests pass, without warnings; the suite rules `player.*` too.
2. Headphones are output types on a list: wired, Bluetooth A2DP, Bluetooth LE and USB. Everything else is refused, also AirPlay, HDMI, a car, a
   type we don't know, and headphones together with any other output.
3. Without headphones `start` waits at most 3 s, in digital silence. If they come and stay for 0.5 s, the loop starts on them. If not, it throws,
   and nothing plays, also no loop from before. The 3 s and the 0.5 s are two named constants. Headphones that are there at the call need no 0.5 s.
4. A stop, a claim, a call, a services reset or a newer start ends the wait at once, and the waiting start throws. An engine that halts during
   the wait doesn't end it: a new one takes over, with the new sample rate. Headphones that were there at the call and go are a loss: it throws at once.
5. During a start and its wait, and after any notice of a loss, no sample other than 0 is rendered while the output isn't on the list.
6. `start` returns only once the loop is being rendered. `isPlaying` is then true. If the engine never asks for sound, it throws.
7. `isPlaying` is true only if the loop isn't over, its outputs, read again, are the same headphones, and sound was rendered in the last 0.5 s.
   Otherwise false, also if the engine stops without a notice. Asking changes nothing.
8. Over music: -5 dBFS. Alone: -26 as before.

**Acceptance tests:** `StudySoundTests.swift`, from "Headphones only" on, and `followsTheContract`. Older tests that started on the speaker now start in
earbuds. The pretend iPhone has earbuds in and renders by itself, as criteria 6 and 7 need. Its recognition also names a slow fade and a loop from
the middle; tried on the Mac. The tests themselves were only typechecked, against a stub: they haven't run yet.
**For the implementer:** `AudioOwnerTests` start on the speaker too and have to follow. Writing and typechecking need no build turn; ws1 has the turn.
**Out of scope:** 7d2, 7d3, hearing check, night, app shell, spikes.
**Main risk.** The iPhone reports its speaker until the AirPods have switched, and digital silence alone doesn't make them switch. Then every such
start is refused after 3 s: silent, never on the speaker. The check with the finished sound shows it, and the constant or the way of waiting is changed then.
**Decided.** Refuse when in doubt. Rejected: starting on the speaker and moving over, as others would hear it.

#### Report for task 7d1 (implementer, 2026-12-24)
**How it works**
- *Headphones* are the port types `Headphones`, `BluetoothA2DPOutput`, `BluetoothLE` and `USBAudio`, and every output of the moment must be one.
- *The gate* (`SoundGate`, new): an engine starts with it closed and renders digital silence. It opens only if the outputs, read again, are headphones
  and nothing has changed since; after that the outputs are read once more. So nothing sounds while the engine starts, also with headphones in.
- *The wait* is on the owner's queue and looks every 20 ms. A stop, a claim, a call, a services reset or a newer start ends it. Headphones that come and go
  don't; the half second then starts again. The 3 s count from the start of the first silent engine (`headphoneWait`, `steadyTime`).
- *A halted engine* during the wait gets a successor after 0.2 s at the earliest, with the new rate. So does one that fails to start. The half second also
  counts from the new engine, as iOS may halt more than once (learned with S4). So headphones that come after about 2.5 s are refused.
- *`start` returns* once a piece with more than silence in it was taken; each signature begins with 10 to 20 ms of digital silence. After 1 s without that
  it throws.
- *A start called right after headphones went without a notice* waits for headphones now, instead of throwing at once.

**Beyond the task:** two loops in `SignatureSynth` are `while` instead of `for`. Without optimization, `for` looked up a type for every sample behind a
lock, which made tests in parallel too slow. All nine sounds are the same bit for bit, at 44.1 and 48 kHz.

**Checked at de77b79**
- NC-ws2: audio tests 108 of 108, twice (once with all Features tests); the app's 3. No compiler warnings. Shared on the Mac: 222.
- On the Mac, without `PhoneAudio`: 95 tests, 10 complete runs, no failure.
- 22 planted faults, all caught in the end. Three got through at first and have a test now.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**The one failure of `headphonesThatComeInTimeGetTheSound`** came before the suite was serialized. Its pause of 0.3 s ends late on a busy Mac, and then the
headphones come too late for the 3 s. With a pause of 2.8 s all six expectations fail in the same way. That the pause was so long in that run is
likely (the test took 4.5 s), not measured.

**Not run:** the owner with the real engine and session in one test, as it could be heard on the Mac if headphones are in; anything on the iPhone.
**Open for the iPhone:** whether digital silence makes the AirPods come over from the iPad at all, and whether 3 s are enough.

#### Review of task 7d1 at 944ee03 (manager, 2026-12-24): CHANGES REQUESTED, round 1
Verifier: Features 114 passed, the audio tests twice more, Shared 222, Release without warnings, checks clean. Auditor: 0 critical, 0 high, 1 medium,
2 low, no privacy finding. Reviewer: changes needed (1 medium, 4 low).

**To fix**
1. *Criterion 5.* When headphones go, the 10 ms fade is still rendered, now to the speaker (review 1, audit 2). If the new outputs aren't all
   headphones, the gate closes at once: every sample after the notice is 0. Also between the opening of the gate and the return of `start`.
   Other stops keep their fade. My test skipped those samples; it doesn't any more.
2. *Criterion 4.* A start that comes between the two steps of `claim` is queued before it, so a hearing check or a night waits up to 3 s behind it
   (audit 3). A claim ends every start that hasn't sounded, whichever came first, at once. With a unit test.

**Logged, not in this round**

| Source | Finding | Decision |
| --- | --- | --- |
| audit 1, medium | A start during a call isn't refused by us, only by iOS or for lack of headphones. With wired headphones it could play over the call | Needs the iPhone (B1, B2). Part of the check with the finished study sound. **Until then the study sound isn't connected to the app shell or to Shortcuts.** If it plays: refuse, but not until `.interruptionEnded` alone, as iOS may never send it |
| review 2, low | Of two starts at the same moment, the older may win, and `isPlaying` then stays false | 7d3: tickets and queue in one order |
| review 3, low | A halted engine of an outdated waiting start can cancel the newer start. Ends in silence | 7d3 |
| review 4, low | During the wait a failed `play` is tried again, a failed activation isn't | 7d3, if the iPhone shows that it happens |
| review 5, low | Two pairs of headphones at once are accepted | Meant so: nobody else hears it. Criterion 2 refuses other outputs beside headphones |
| implementer | 3 s from the first silent engine; 0.5 s also from a new engine; headphones gone before the call: the start waits | Accepted |
| manager | The sound may reach the speaker between iOS's switch and its notice. No code of ours can prevent that | Listen for it in the check on the iPhone |

#### Report for task 7d1, round 1 fixes (implementer, 2026-12-24)
1. As soon as a notice or a start sees outputs that aren't all headphones, the gate closes: from the next piece on every sample is 0. This also holds
   between the opening of the gate and the return of `start`, and for the fade of a stop, if the earbuds go before it is over. `end()` waits for no fade
   then. In other headphones, and for calls and stops, the fade stays. A piece that is being rendered while the notice comes can't be taken back.
2. `claim` has two halves: it announces itself, which ends every start whose gate hasn't opened and keeps it closed for later ones; then it takes its
   turn. The halves are separate functions only so that a test can put a start in between, in that order every time.

- NC-ws2: audio tests 115 of 115, twice (once with all Features tests), no compiler warnings. Mac: 5 complete runs without a failure (101 tests in four,
  102 in the last), without `PhoneAudio`.
- 6 planted faults, all caught. "No loss fades any more" got through at first and has a test now.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off. **Not run:** the app's and the Shared tests again, a Release build, the iPhone.

#### Review of task 7d1 at ee6d0c6 (manager, 2026-12-24): ACCEPTED
Verifier: Features 122 passed, the audio tests (115) twice more, app 2 passed and 1 for the iPhone only, Shared 222, Release without warnings.
Reviewer: PASS. Auditor: 0 critical, 0 high, 0 medium, 3 low. "Not connected before the check on the iPhone" stays in force.
**Our mistake:** the verifier took the disk limit as 15,000,000 KB. Four of its runs started at 14.4 to 14.6 GiB, below the stop. From now on
instructions name the number: 15,728,640 KB in `df -k`.

| Source | Finding | Decision |
| --- | --- | --- |
| audit 1, low | A loudspeaker on USB or on a cable may look like headphones | Known limit, like Bluetooth speakers. Told to ws0, as the contract's text names only Bluetooth |
| audit 2, low | An old reading of the outputs can cancel a newer start. Ends in silence | 7d3 |
| audit 3, low | Unsigned subtraction of two clock values | 7d3 |
| review, low | No test for a refused claim and then a start | Test written, with 7d3 |
| review A, low | If the owner is freed while a loop plays, the halt may click | Accepted: the app keeps its owner |
| review B, low | The engine may halt before the last piece of the fade is heard | Listen for a click in the check on the iPhone |
| review C, low | Sound for a few ms on the speaker, if iOS moves it without a notice | As logged in round 1: listen for it |

### Task 7d3: numbered engines, and starts in order (handed out 2026-12-24; before 7d2, which builds on it)
**Goal.** No late notice, old reading or older call can end or replace a newer study sound.

**Acceptance criteria**
1. The owner gives every engine a new number: `play(_ engine: Int, _ render:)`, and the notice is `.engineHalted(Int)`. A notice with an older
   number changes nothing, also during a wait, and also if the older start is over but not cleaned up yet.
2. Starts take effect in the order of their calls: the latest one wins, and `isPlaying` is then true. An older one never ends or replaces a later one's loop.
3. A reading of the outputs that began before the last recorded one is ignored.
4. An engine whose connection fails is kept for a second like any halted one.
5. `isPlaying` can't crash, whatever the two clock values are.
6. A refused or cancelled claim leaves nothing behind that blocks the study sound.
7. The owner is tested once together with the real `PhoneAudio` on the simulator, through an adapter that reports headphones and turns every sample
   into 0 behind the gate, so that nothing can be heard: start, a posted loss halts the engine, a new start plays.
8. Everything from 7d1 still holds. No warnings.

**Acceptance tests:** `aLateNoticeFromAnOldEngineChangesNothing`, `aRefusedClaimBlocksNothing`, and all older ones. 2 to 5 and 7 by unit tests, as they need the
inside. Written without compiling: the interface of 1 doesn't exist yet.
**Out of scope:** going on in other headphones (7d2), a start during a call, a second try after a failed activation, spikes other than what they need to compile.
**Main risk.** The order of 2 is reached by a lock around a call to the hardware, and a notice from inside that call then deadlocks.
**Decided.** The owner gives the number. Rejected: `play` returns it, as a halt during the start would come before the number is known.
**Settled during the work (2026-12-24):**
- `aLossStopsStartsThatWait` no longer reports a halt: no engine exists at that moment, so the case contradicted criterion 1 (found by the implementer).
- A claim whose task is cancelled before the audio is handed over throws and gives the audio back. If it was cancelled before the call, the study sound goes on.
- Once the latest start has had its turn, also if it failed, an older one is refused.

#### Report for task 7d3 (implementer, 2026-12-24)
1. *Numbers.* A halt counts only if its number is that of the present sound's engine. If that sound is over but not cleaned up, the halt is no loss for
   the next start. While the present loop still counts, its halt also cancels starts that are waiting for their turn, as before.
2. *Order.* A start takes its number as the first thing it does, before it reads the outputs. On the queue, one that comes after a newer one is refused,
   also if the newer one failed. No lock is held during a call to the hardware.
3. *Readings* have numbers too, taken before the outputs are read. If a start's own reading is overtaken by one without its headphones, that is a loss.
4. *Engines.* One whose connection fails is kept for a second. `PhoneAudio` takes the connecting function as a parameter, so that a test can make it fail.
5. *Clock.* A request that seems to come after now counts as just made.
6. *Claims.* A task cancelled before the handover gets `CancellationError`, and the audio is given back. The study sound has ended by then, unless the
   task was already cancelled at the call.
7. *Owner and `PhoneAudio` together* (`theOwnerPlaysOnThePhone`): start, loss (headphones gone, halt, call), engine gone, new start.
   The notices are posted by the test; every sample is made 0 before the engine gets it.

S4: only the call of `play` (always number 0) and the notice were adapted.

**Checked at eb9ec79**
- NC-ws2: audio tests 128 of 128, twice (once with all Features tests); S4's 64; the app's 3. No compiler warnings. Shared on the Mac: 222.
- Mac, without `PhoneAudio`: 4 complete runs of 113 tests, no failure. After the first run, one test got stricter.
- 12 planted faults, all caught in the end. One test was too weak at first.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**Not run:** `swift test` for Tools/replay, a Release build, anything on the iPhone.
**Limits:** "order of the calls" means the order in which the calls begin to run. For two tasks that start at the same moment, Swift decides that. A claim
that is cancelled after the handover is the caller's to give back.

#### Review of task 7d3 at 0629535 (manager, 2026-12-24): ACCEPTED
Verifier: Features 134 passed, the audio tests (128) twice more, S4 64, app 2 and 1 for the iPhone only, Shared 222, Release without warnings.
Reviewer: PASS (1 medium that needed a decision, 2 low). Auditor: 0 critical, 0 high, 0 medium, 3 low. No way found for sound to reach the speaker.

| Source | Finding | Decision |
| --- | --- | --- |
| review 1, medium | A halt of the engine that is being replaced cancels the newer start, as my own older test asked | My test was wrong. 7d2, 5 |
| review 2, audit 1, low | A claim cancelled while it waits for its turn still holds the audio for a moment, so the next call can be refused | 7d2, 6 |
| audit 2, low | A start whose task is cancelled still plays | 7d2, 7 |
| review 3, low | No test: the latest start fails, then an older one has its turn | 7d2, unit test |
| audit 3, low | The brief still names the old folder for recorded nights | ws0's text; told |

### Task 7d2: the loop goes on in other headphones (CCR-13; handed out 2026-12-24)
**Goal.** Ryan changes headphones while studying, and the signature goes on without a tap. Never from the speaker, never after something ended it.

**Acceptance criteria**
1. The output moves from the headphones of the loop to others: the loop is silent at once, as after any loss, and `isPlaying` is false. It sounds
   again within 2 s of the first sign of the move, with a new engine, at its old level, with the 10 ms fade. Then `isPlaying` is true.
2. The move may lead over the speaker or over no output, and the engine may halt before or after it. In between only digital silence is rendered.
   The others must have stayed for a named, short time first, as in 7d1.
3. No others after 2 s: silent for good, no engine, session inactive. **The same headphones that come back get nothing:** the exception in invariant 8 is
   for others only. A halt without a move also stays silent.
4. A stop, a claim, a call, a services reset or a new start ends the wait at once and for good. A claim or a new start doesn't wait behind it.
5. A halt of an engine that is being replaced doesn't cancel the newer start.
6. A claim that is cancelled before its turn never takes the audio.
7. A start whose task is cancelled before it returns throws, and its loop isn't heard, or ends at once if it already sounds.
8. A loss during a start still ends that start, as in 7d1 (4). Everything else from 7d1 and 7d3 holds. No warnings.

**Acceptance tests:** "Other headphones" in `StudySoundTests.swift`, `aHaltOfTheOldEngineDoesNotStopTheNextLoop`, `aCancelledStartIsNeverHeard`, the suite's
`player.otherHeadphones`, and all older ones. Only parsed, not run.
**Out of scope:** a start during a call, what the iPhone reports during a real change (D1), hearing check, night.
**Main risk.** The loop comes back although something had ended it, or on the speaker. Second: without an engine the locked app is suspended during the
wait, and comes back late or never. So the silent engine starts at once.
**Decided.** Same headphones: stay silent. Rejected: bringing the loop back in them too, as taking earbuds out for a moment is how one stops a sound.

#### Report for task 7d2 (implementer, 2026-12-24)
**How it works**
- A loop that has begun and loses its headphones or its engine is silent at once, as before. Its clean-up then starts a new engine behind a closed gate,
  with the session still active, and waits like a start: 0.5 s without a break in the others, counted also from the engine's start.
- It keeps the ticket of its start. So a stop, claim, call, services reset or newer start since then ends the wait by the same check as for a waiting
  start, also if it comes while the old engine is being halted.
- The time counts from the notice (`longestMove`, 2 s). The gate opens only in the first 1.9 s, and the loop must be rendered by 2 s, or it ends.
- *Others* are headphones without any of the old ones, compared by id only. So nothing brings the loop back if the type of the same ones changes, or if
  others join the old ones. After a move, the others are the loop's own, and a move back to the first ones counts as a move.
- *Halts* are no longer a loss for a start that waits for its turn.
- *Cancelled claim:* checked in its turn, before it takes the audio. *Cancelled start:* `CancellationError`, and its loop fades out at once. After any
  start that throws, a loop from before has ended too, unless a newer start was called.

**Checked** (code as in the commit of this report)
- NC-ws2: audio tests 147 of 147, twice (once with all Features tests); S4's 64; the app's 3, one more skipped because it needs an iPhone. No compiler
  warnings. Shared on the Mac: 228. The move also ran on the real engine, silenced, with notices posted by the test.
- Mac, without `PhoneAudio`: 3 complete runs of 130 tests and one of 131, no failure. The very first run had one, from a race in my test helper: it
  reset the loudest sample while a piece was being rendered. Fixed, not seen since.
- 16 planted faults: 11 caught at first, 2 more with new tests. 3 change nothing by themselves, because a second check covers the same case.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**Not run:** Tools/replay, a Release build, the iPhone.
**Known limits:** headphones that come after about 1.4 s are too late, because of the half second. If the others go in the few milliseconds between the
opening of the gate and the first rendered sound, the loop ends for good. Whether a locked iPhone keeps the app awake during the move is open (D1).

#### Review of task 7d2 at 91fe9d4 (manager, 2026-12-24): CHANGES REQUESTED, round 1
Reviewer: changes needed (2 medium, 2 low). Auditor: 0 critical, 0 high, 2 medium, 2 low, no privacy finding. No way found for sound to reach the phone's
speaker, or for the loop to come back after something ended it.
**Verifier: 3 of 4 audio runs had one failure each**, the other 146 tests passed. S4 64, app 2 and 1 for the iPhone only, Shared 228, Release without
warnings. Two runaway test processes of another session used about 3 cores meanwhile.
- `aLoopThatWaitsForOtherHeadphonesCanBeEnded`, once `.servicesReset`, once `.call`: "sounded". Probably my test: it listened from the notice on, while
  the 10 ms fade may still come. Now it waits 0.2 s first.
- `followsTheContract`, once: "unknown" 1.2 s after a switch. Probably my pretend iPhone, which listened just as the loop came in. Now it looks again.
- Not proven. The implementer repeats both, also on a busy Mac. If either fails again, it counts as a fault of the code until shown otherwise.

**To fix**
1. *Criterion 6* (review 1, audit 1). A claim cancelled before its turn has already silenced the loop, but nothing cleans up: engine and session run on,
   perhaps for hours. After such a claim nothing may stay behind. Unit test with a loop that plays.
2. *Criterion 2* (review 2). An activation that fails during a wait ends it. While it waits, a failed activation is tried again like a failed `play`,
   until the time is up. For a start that waits for headphones too.
3. *Criterion 1* (review 3). A move or halt between the opening of the gate and the first rendered sound ends a loop that is moving. It counts as a new
   loss of a loop that plays, with its own 2 s. Only for a move: a loss during a start still ends that start. Unit test.
4. *New* (audit 2). From wired or USB headphones the loop never moves to Bluetooth. Pulling out earbuds is how one stops a sound, and a connected Bluetooth
   loudspeaker would then play it. Every other move stays: Bluetooth to Bluetooth, to a cable, cable to cable. Rejected: only logging it as a limit, as the
   user doesn't ask for this sound; and never moving to Bluetooth, which would leave nothing of CCR-13 for AirPods.
5. *Test* (audit 4). `inOtherHeadphonesALossFades` can pass without having looked. It tries again, and fails if it never could.

**Logged**

| Source | Finding | Decision |
| --- | --- | --- |
| review 4, low | An owner freed during the wait may still be heard briefly | Accepted: the app keeps its owner |
| audit 3, low | The same earbuds could come back under another id | Check on the iPhone (D1): only whether the id stays the same, never the id itself |
| audit 2, rest | Bluetooth headphones off, a Bluetooth loudspeaker connected: the loop may move to it | Can't be told apart. Check on the iPhone what iOS does; known limit, told to Ryan |
| implementer | Choices in the report | Accepted |

#### Report for task 7d2, round 1 fixes (implementer, 2026-12-24)
1. A claim that is cancelled or refused in its turn ends the loop that its call has silenced: engine halted, session inactive.
2. While a sound waits, a failed activation is tried again after 0.2 s, like a failed `play`. If it never succeeds, the start ends with `noHeadphones`
   after its 3 s, and a move after its 2 s. With headphones in at the call, a failed activation still ends the start at once.
3. A loop that was let out again but not yet rendered counts as one that plays: a loss then is a new move with its own 2 s, away from the headphones it
   was just let out in. After a halt alone, those same headphones still get nothing. A loss during a start still ends the start.
4. After a cable (wired or USB) only another cable is accepted.
5. `inOtherHeadphonesALossFades` tries up to 20 times, and fails if it never looked in time.

**The two flaky tests: in both the test was the cause, not the owner.** Measured on a copy of the old tests.
- *"sounded"* (`.call`, `.servicesReset`): the manager's explanation is right. With 1 ms between the switch and the notice, 23 of 30 rounds heard
  something in the first 0.2 s, which fits the fade. Later than 0.2 s: none of 120 rounds. Without the pause, none at all.
- *"unknown"*: the cause is another one. If the loop comes in during a look, sig-01 was recognised in all 50 cases. But a loop that has come back and plays
  steadily isn't recognised at 1 of the 280 positions where a look can end: `recognise` then compares only the last 0.1 s, and there the loop is
  nearly silent. That needs no load. The next look, half a second later, recognises it, so the change in `heard()` does help.
- Neither failure was reproduced as such: the old versions passed 8 of 8 runs under load. The new ones passed 24 of 24, 12 of them next to 14 busy loops
  on 10 cores.

**Checked** (code as in the commit of this report)
- NC-ws2: audio tests 153 of 153, twice (once with all Features tests); S4's 64. No compiler warnings.
- Mac, without `PhoneAudio`: 2 complete runs of 137 tests, no failure.
- 8 planted faults: 7 caught. The eighth (a start may move too) changes nothing, because a start that throws ends its sound anyway.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**Not run in this round:** the app's tests, Shared, Tools/replay, a Release build, the iPhone.

#### Review of task 7d2 at b3f3b5d (manager, 2026-12-24): CHANGES REQUESTED, round 2
Reviewer: PASS, no findings, one missing test. Auditor: 0 critical, 0 high, 0 medium, 2 low, no privacy finding.
**Verifier: 1 failure in 4 audio runs** (153 tests each): `theOwnerPlaysOnThePhone(.call)`, "sounded". Everything else passed: all Features 159, S4 64,
app 2 and 1 for the iPhone only, Shared 228, replay 7, Release and all checks without warnings.
The likely cause, from reading: `muted.forget()` comes right after the call, while the 10 ms fade may still be rendered. After a call nothing can start
the loop again, because `stops` has grown. Not shown by a run yet.

**To fix**
1. *Tests must be reliable.* Show the cause of that failure, as with the other two, and fix the test. Look for the same mistake in all audio unit tests:
   listening right after a loss that fades.
2. *Criterion 1, USB* (audit 1). A loop moves to USB only from USB, because the speakers of a dock or monitor look like USB headphones. Allowed are:
   anything to wired, Bluetooth to Bluetooth, USB to USB. Rejected: only logging it, as nobody asked for the sound there, the same as in round 1. The
   price: whoever changes from AirPods to USB earbuds starts the sound again. A start that the user asks for still plays in USB outputs (7d1).
3. *Test for round 1, item 3* (reviewer). A loop that is let out late in its first move, after about 1.5 s, and is then lost again, still has 2 s.

**Done by the manager** (audit 2): `Heard.recognise` compares the loudest 0.1 s instead of the last, the second look in `heard()` is gone, and a loop that
has moved must be steady. The implementer was right: my reason for the "unknown" failure was wrong.

Accepted from the implementer's report: an activation that keeps failing ends a waiting start with `noHeadphones`; after a halt alone the loop stays silent.

#### Report for task 7d2, round 2 fixes (implementer, 2026-12-24)
1. *`theOwnerPlaysOnThePhone(.call)`.* The manager's explanation is right. Measured on NC-ws2 with the old order of the test, 120 rounds, half of them
   next to 14 busy loops: something was heard between the call and the halt of the engine in 1 round, after the halt in none. The test now starts to
   listen anew only when the engine has halted. Of the other audio unit tests that do so, one relied on a fixed 0.2 s after a fade
   (`onlyOtherHeadphonesBringItBack`); it waits for the halt too. The others follow a move to the speaker, which has no fade, or a finished halt.
2. *USB.* `AudioOutput.connection` says how headphones are connected: wired, Bluetooth or USB. A loop moves to wired ones always, and to the others only
   from the same kind. A start still plays in all of them.
3. *`aLossAfterALateReturnHasItsOwnTime`:* let out about 1.4 s after the first loss, lost again, and back in the first earbuds more than 2 s after the
   first loss.

**Checked** (code as in the commit of this report)
- NC-ws2: audio tests 154 of 154, five times in a row (the last with all Features tests); S4's 64. No compiler warnings.
- Mac, without `PhoneAudio`: 1 complete run of 138 tests, no failure, with a copy of the acceptance tests that had the manager's later correction.
- 3 planted faults, all caught: a second move without its own time, USB from anywhere, never USB to USB.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**Not run in this round:** the app's tests, Shared, Tools/replay, a Release build, the iPhone.

#### Review of task 7d2 at e679b69 (manager, 2026-12-24): app code ACCEPTED, one test to fix
Verifier: all green. Features 160, audio 154 four times more, on a Mac busy with other sessions' tests, S4 64, app 2 and 1 for the iPhone only, Shared
228, replay 7, Release and all checks without warnings. Reviewer: no fault in the app; changes needed in one test. Auditor: 0 critical, 0 high, 0 medium,
4 low, no privacy finding.

**To fix, in the tests only** (reviewer 1, medium; audit 1): `theOwnerPlaysOnThePhone` goes on right after the old engine's halt, in the gap before the
silent engine of the wait. The `where` loop then passes at once, so for `.headphonesGone` and `.engineHalted` nobody checks the wait on the real engine.
It has to watch until the session is deactivated, and then show that nothing was let out and no engine is left. The task is closed when that test is
verified. No new round for the app code, as it doesn't change, apart from one comment (below).

| Source | Finding | Decision |
| --- | --- | --- |
| reviewer 2, low | `aLossAfterALateReturnHasItsOwnTime` has under 0.5 s of slack | Logged. A stall that long didn't happen in 10 runs. If it fails: retry inside the test, as in `inOtherHeadphonesALossFades` |
| audit 2, low | The pretend iPhone reports a loop that ends while it listens as playing | Fixed by the manager: silent at the end counts as unknown |
| audit 3, low | Speakers on an audio cable look like wired headphones: AirPods away, and the loop may go on there | **Known limit**, told to Ryan. Without it nobody could change from AirPods to wired earbuds. Owner ws2: check on the iPhone what it reports. The comment on `StudyLoop.start` has to name the rule: wired ones, or the same kind |
| audit 4, low | Fixed 0.2 s for the fade in two acceptance tests | Fixed by the manager: they wait for the halt |

#### Report for task 7d2, the last test (implementer, 2026-12-24)
- `theOwnerPlaysOnThePhone` now listens from the old engine's halt until the session is deactivated. Then nothing was let out, no engine is left, and
  after `.headphonesGone` and `.engineHalted` the wait had an engine of its own.
- Planted fault: every engine opens its gate, so the waiting one lets the loop out. The test fails for `.headphonesGone` and `.engineHalted`, and only
  there. A call has no wait.
- The comment on `StudyLoop.start` names the rule: wired ones, or the same kind. Nothing else in Sources changed.
- NC-ws2: audio tests 154 of 154, three times, no compiler warnings. Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.
- **Not run:** all Features tests together, S4, the app, Shared, complete Mac runs, a Release build, the iPhone.

#### Review of task 7d2 at be78191 (manager, 2026-12-24): ACCEPTED
Since e679b69 only tests, the log and one comment changed, so the reviews of e679b69 hold for the app code. Verifier: Features 160, audio 154 twice
more, all green, no warnings, lint and both scripts clean. The planted fault (the waiting engine lets the loop out) is caught, by the implementer's
report. Main at 2ad985c is merged afterwards; the next verifier run covers that.

### Task 7e: the finished study sound for the app shell, and in S4 for the iPhone (handed out 2026-12-24)
**Goal.** The app can reach the study sound, and Ryan can try exactly this sound on his iPhone.

**Acceptance criteria**
1. *Open to the app.* `AudioServices.shared.studySound` is public and an `any StudySoundPlayer`: `StudyLoop` on one `AudioOwner` on one `PhoneAudio` for
   the whole process. No other way to make one is public. The hearing check and the night engine join it later, on the same owner. Making it
   activates no session, starts no engine and asks for no permission.
2. *S4 plays that sound.* It uses the package's module, and has no engine, level or rule of its own. Its old kinds of start, both ways of lowering the
   music and their tests are removed.
3. *Buttons:* the sound (all nine), "over music" or "alone", Start, "Start in 15 s" (time to lock the iPhone or take a call), Stop. The screen shows
   whether it plays, and the error if a start throws. Actions for Shortcuts: "S4: start" and "S4: stop", which run on a locked iPhone and name no subject.
4. *Record,* as now: a text file outside backups, default file protection, seconds since the start of the run. Rows: start called, returned or threw
   and after how long; stop; every change of `isPlaying`, read four times a second as long as the app runs; every notice of iOS with its reason and
   the types of the outputs; locked and unlocked; the buffer length once it plays; once a minute "still running" with `isPlaying`.
5. *For D1:* after each change of outputs, whether an output has the same id as one before. Only "same" or "other", never an id or a name.
6. *Quiet by itself:* S4 never starts a sound without a button or an action, also not after a relaunch. "Start in 15 s" can be stopped, and is dropped
   if the app is closed.
7. Nothing else in the module's behaviour changes. No team in any file. No warnings, Release too.

**Acceptance tests.** `AudioServicesTests` (manager), without `@testable`. S4's own tests by the implementer: 3 to 6, on a pretend player.
**Out of scope.** The app shell, widgets, sessions; installing on the iPhone (the manager does that with Ryan, after the acceptance); changes to levels.
**Main risk.** S4 behaves differently from the later app, so the check proves too little. So it uses the module as it is, `.playback` and the background
mode `audio` like the app, and an `AudioPlaybackIntent` like the later start from Shortcuts. **Rejected:** a new project, as S4 has the record, the notices
and the actions already; and trying it in the app shell, because the sound isn't to be connected there before this check.

**The check on the iPhone after it (manager and Ryan, about 30 minutes)**

| Case | What | Known so far |
| --- | --- | --- |
| E1 | -5 dBFS over Spotify: clear, without distortion? A click at Stop? | Level clear with S4; distortion open |
| C2 | Two full minutes locked, with and without music | 43 s only |
| A1 to A4 | AirPods in use at the iPad, silent and with a video: start on the iPhone, also locked. Then the iPad takes them back. Are 3 s enough? | Ryan's word, not measured |
| B1 to B3 | Start while it rings and during a call; a call while it plays. With wired headphones too, if there are some | Open. If it plays over a call: a new task, before anything is connected |
| D1 | AirPods to other headphones, also locked: goes on within 2 s, nothing from the speaker? Same earbuds, same id? | Open |
| D2 | AirPods into the case, with a Bluetooth speaker or a cable to speakers connected, if there is one | Known limit |
| Speaker | Earbuds out of the ears and into the case while it plays: anything from the iPhone's speaker, however short? | Open |

#### Report for task 7e (implementer, 2026-12-24)
**What it is**
- `AudioServices.shared.studySound`: one `StudyLoop` on one `AudioOwner` on one `PhoneAudio`. The initializers of all four stay closed to the app.
- S4 is a thin shell around it: buttons, two actions, a record. Its own engine, levels, ways of lowering the music and their tests are gone. The project
  takes `NightcueAudio` from `Packages/Features`, not single files.
- *Start in 15 s:* Stop, Start or another "in 15 s" drops it. It lives in memory only, so it is gone if the app is closed. If the app slept and wakes up
  more than 2 s late, it is dropped too (my choice). A background task keeps the app awake until then.
- *Record, more than asked:* a row if two looks at `isPlaying` are more than 2 s apart, because the app then slept or was held up. An error of iOS is
  recorded as its domain and code only.
- *Same or other:* ids stay in memory only while the app runs. "Same" means that an output with this id was there before in this launch.
- No async closure as a default value (41d31f6).

**Checked** (code as at daf5deb)
- NC-ws2: audio tests 157 of 157, three times (once with all Features tests, 158 of 158). S4's 17 of 17, once. The app's 3 passed, one more skipped
  because it needs an iPhone. S4 as a Release build. No compiler warnings.
- The S4 Release build launched on NC-ws2: "Not playing", all buttons there, only the launch row in the record. No button was pressed.
- Mac: audio tests without `PhoneAudio` and `AudioServices` 139 of 139, once. S4's 15 without iPhone parts, three times. Shared 317, Tools/replay 7.
- `stopsLeaveACheckOrANightAlone` passes without a change to the code. It catches a halt after a stop, a halt after a cancelled start, a session let go
  by a refused start, and a start that is not refused. (A first planted fault was not caught, because that line is never reached there.)
- 9 planted faults in S4: all caught, after I made two of my tests stricter.
- Lint, privacy and import checks: clean. No team in the project. Build files deleted, NC-ws2 off.

**Not run:** the iPhone; the buttons and the actions "S4: start" and "S4: stop" by hand or from Shortcuts; S4 with a sound on the simulator.
**Known gaps**
- On NC-ws2 the record says "locked" though the simulator was open. S4 goes by whether iOS lets it read protected files. I don't know whether that is
  the simulator only. Before the check, please look on the iPhone that it says "unlocked" while the app is open.
- An output that is the iPhone's own speaker says "same" once it was there before. For D1 only the rows with headphones count.
- That the background task keeps a locked iPhone awake for the 15 s is not shown. If it doesn't, the record says that the start was dropped.

#### Review of task 7e at 9cb3830 (manager, 2026-12-24): CHANGES REQUESTED, round 1
`AudioServices` is accepted. Verifier: all green (Features 163, audio 157 twice more, S4 17 twice, Shared 317, replay 7, app 2 and 1 for the iPhone only,
Release, checks). Auditor: 0 critical, 0 high, 1 medium, 2 low, no privacy finding. Reviewer: 4 medium, all in S4's record, 1 low.

**To fix, in S4 only**
1. *Criterion 6, extended: S4 stops by itself* 10 minutes after the start of a run (audit 1). Otherwise a forgotten loop plays at -5 dBFS all night.
   Checked in `look()`, with a row. The one exception to "no rule of its own". The old S4 had it; the manager left it out of the task.
2. *Criterion 4, outputs at each start* (review 1): the types and numbers (see 4) of the outputs in the rows "start called", "start returned", "start
   threw" and "isPlaying true". The module swallows a refused activation during its wait and then throws `noHeadphones`. If headphones are in that
   row, a refusal was the cause, not missing headphones. The module isn't changed for it.
3. *Criterion 4, the first row* (review 2): written once the app has launched, not in `App.init`, where the lock state can't be read yet, probably. Show on
   NC-ws2 that the launch row and a later one say "unlocked" while the app is open.
4. *Criterion 5, changed* (review 3): instead of "same" and "other" each output has a number for as long as the app runs, "output 1", "output 2", in the
   order in which they appear. No id and no name.
5. *Criterion 4, buffer* (review 4): buffer length and sample rate also in "still running" while it plays, and once 10 s after "iPhone locked".
6. *Test* (audit 3): a file that can't be written turns on the red line and doesn't disturb the sound.

| Source | Finding | Decision |
| --- | --- | --- |
| audit 2, low | The S4 session sheet describes the old app | Rewritten by the manager |
| review 5, low | If start and stop are called at almost the same moment from two tasks, the stop may be registered first, and the sound then plays | Logged. **For ws0 and ws1:** one caller, one call after the other. The owner orders calls as they arrive, and can't know what was tapped first |
| review, test | `stopsLeaveACheckOrANightAlone` didn't check level and claim | Added by the manager. The repeat with the real night sound (tasks 8 and 9) stays necessary: if it is kept as `state.sound`, a study `stop` would end it |

#### Report for task 7e, round 1 fixes (implementer, 2026-12-24)
1. *10 minutes:* `look()` stops whatever plays once the run is 10 minutes old, with a row. Each press of a start begins a new run; "in 15 s" counts from
   the press. It looks at what plays, not at whether Stop was pressed, so it also ends a sound that a stop came too early for (review 5).
2. *Outputs* with type and number in "start called", "start returned", "start threw" and "isPlaying true".
3. *Launch row* at iOS's notice that the app has launched. S4 as a Release build on NC-ws2, app open: "0.02 s the app was launched [unlocked]" and
   "60.12 s still running, isPlaying false [unlocked, app open]". So the "locked" of before came from reading too early.
4. *Numbers* instead of "same" and "other", for the outputs before and after a change. Only type and number leave `OutputMemory`.
5. *Buffer* and rate in "still running" while it plays, and once 10 s after "iPhone locked", with `isPlaying`.
6. *Test* with a folder that can't be made: `hasTrouble`, which turns on the red line, is set; the rows stay on the screen; start and stop work.

**Checked** (code as in the commit of this report)
- NC-ws2: S4's tests 23 of 23, twice. Audio tests 157 of 157, once, with the stricter `stopsLeaveACheckOrANightAlone`. S4 as a Release build. No
  compiler warnings.
- Mac: 21 of S4's 23, four times. 9 planted faults, all caught.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.

**Not run:** the iPhone; S4 with a sound; the buttons and Shortcuts actions by hand; a real lock; the red line on the screen, only its switch.
The other packages and the app, as nothing outside S4 changed.
**Known gaps:** if S4 is suspended, `look()` doesn't run, so the 10 minutes only end the sound while the app runs. While it plays, iOS should keep it
running, which the check on the iPhone shows. An output whose id changes with its type would get a new number.

#### Review of task 7e at 60e6a26 (manager, 2026-12-24): ACCEPTED
Verifier: all green. S4 23 three times, Features 163, Release, checks, no warnings. The Release build on NC-ws2 writes "[unlocked]" at launch and after 60 s.
Reviewer: all six points met; its changes are only for the session sheet, and are made. Auditor: 0 critical, 0 high, 0 medium, 2 low, no privacy finding.

| Source | Finding | Decision |
| --- | --- | --- |
| reviewer 1, medium | No step starts the sound from Shortcuts, though the session decides about it | Sheet: two automations, with S4 open before and closed |
| reviewer 2, medium; audit 1 | The lock check at the beginning may fail only because nothing plays | Sheet: while it plays |
| reviewer 3 and 4, low | When "locked" counts; the AirPods out of the ears | Sheet: 30 s; three tries |
| audit 1, low | "10 s after the lock" can come late | Logged; how to read it is in the sheet |
| reviewer 5, audit 2, low | The 10-minute stop needs `isPlaying` to be true | Logged. Only a backstop: Ryan presses Stop after each step, and S4 is deleted the same evening |

**Next:** the check on the iPhone, at a time that Ryan chooses. Until then nothing connects the study sound to the app shell or to Shortcuts.

### Task 8a: the hearing check, its rules on the pretend iPhone (handed out 2026-12-24)
Task 8 is split. 8a: the rules, on pretend hardware. 8b: the real session with the microphone's settings, the permission function, `AudioServices`.

**Goal.** Ryan taps when the sound is first heard, and gets a level that is not too high for the night.

**Acceptance criteria**
1. *Contract.* `HearingFade`, made with an `AudioOwner`, passes `HearingCheckConformance` on the pretend iPhone.
2. *One owner.* It holds the claim for the hearing check from `begin` until it ends in any way, and then engine, session and claim are gone. It ends a study
   sound that plays. A study `start` during it is refused, and a study `stop` changes nothing. It uses the owner's queue, numbers and gate, not a second set of rules.
3. *The rise.* It begins at the beginning of the sound, at -80 dBFS. It rises only while the sound itself is loud: while the RMS of the 100 ms around a
   moment is at most 10 dB below the loudest 100 ms of the loop. In between it holds its level. Without jumps, at most 5 dB per second.
4. *Two speeds.* 5 dB per second at first, and 1.5 dB per second from a level at which somebody could hear it: -65 dBFS in earbuds; on a speaker -55 dBFS at 1 m, 6 dB
   more for each doubling of the distance and 6 dB less for each halving, within -65 and -35. A distance that makes no sense counts as the lowest. Named constants.
5. *The end by itself.* 5 s of rendered sound after it has reached -20 dBFS.
6. *`heard()`* returns the gain that was really rendered last, before the fade. It throws `.notRunning` if the outputs, read again, have changed, or if
   the engine hasn't asked for sound for 0.5 s.
7. *Other ends,* at once and for good: any change of the outputs, an interruption, a halted engine, a services reset, and another app that begins to play,
   found by asking at least twice a second.
8. *No start,* and nothing heard: while another app plays, or while an interruption is going on. Both throw `.interrupted`. If iOS never reports the end of an
   interruption, `begin` finds out by activating the session: if that works, the interruption is over.
9. *No call hangs.* After `cancel()`, a `begin` or `heard()` on its way returns within 1 s, apart from a call to iOS that is running. The same for a cancelled task.
10. *For the night:* `AudioOwner.lastCheckedOutputs`, the outputs of the last check that was answered. Nil before. Any other end leaves it as it is.
11. `AudioHardware` gets `isOtherAudioPlaying()`, and nothing else unless it is needed. `PhoneAudio` answers with `AVAudioSession.isOtherAudioPlaying`, and still
    refuses `.hearingCheck`. The study sound's behaviour doesn't change; all its tests pass.

**Acceptance tests.** `HearingCheckTests` (manager). Tried on the Mac against a throwaway check: the suite and the rise pass for all nine sounds, and a rise that
goes on in the rests fails for sig-01 to sig-08. The control's rests are too short to show it.
**Your own tests:** 1 s of silence after each kind of end is the manager's; yours are the races: two `begin`, `begin` against `cancel`, a notice during `begin`.
**Out of scope.** The real session, the volume buttons (CCR-10), the night (it will end a running check; task 9), a screen.
**Main risk.** A level that is too high, and Ryan is woken. Most likely by a rise that outruns the tap: 1.5 dB per second and a tap one second late are 1.5 dB,
plus up to 0.5 dB for Bluetooth's delay. ws4 has to stay below the check by more than that: to tell ws4 when 8a is accepted.

**Decided**

| Question | Decision | Rejected |
| --- | --- | --- |
| Sounds with rests (audit of task 5) | Hold the level in a rest. Measured: at 10 dB below the loudest, the longest rests last from 0.2 to 1.4 s | A constant slow rise: still overshoots by up to 2 dB in a rest. Returning the level of the last loud moment while the gain is higher: the contract wants the level that sounds |
| Error while another app plays | `.interrupted`, the nearest case | A new case now: a contract change. It joins the known gap for CCR-10, and the screen says "another app is playing, or a call is on" |
| Finding out that another app plays | Asking, as the notification only tells of apps that don't mix and may miss Control Center (researcher) | The notification alone |
| Numbers in criterion 4 | A first guess. They change only the speed, never the start or the ceiling. Checked with Ryan in 8b | Asking Ryan for a guess |

**What the researcher found, for 8b** (2026-12-24; Apple's documentation unless marked)
- The check has to use exactly the session of the night: `.playAndRecord`, mode `.default`, the same options and the same input. `.measurement` lowers the
  output. Whether `.playAndRecord` is quieter than `.playback`, and by how much, is documented nowhere: **device test**.
- Bluetooth stays on A2DP with `.allowBluetoothA2DP` and without `.allowBluetoothHFP`; then prefer the built-in microphone (reports). `.defaultToSpeaker` may send
  the sound to the speaker although Bluetooth headphones are connected: S2 uses both together, so check there first.
- `isOtherAudioPlaying` also counts apps that mix. What it says while our own session is active is not documented: **device test**.

#### Report for task 8a (implementer, 2026-12-27)
**One acceptance test fails in the project: `followsTheContract`, because of the pretend iPhone.** Measured: the check rises for about 69.5 s, reaches -20 dBFS and ends by itself. Its engine is
halted up to 0.25 s later (`checkInterval`), because the audio thread can't do that. In that gap only digital silence comes. `soundingNow()` calls that "a sound at -160" instead of "no sound",
and `watchRise` takes it for a check that has stopped rising. "After about 3 s" was wrong: that is only the earliest moment at which `watchRise` minds.
With these two lines in a temporary copy, after `guard isClear else { continue }`, the whole contract passes:
`// Digital silence where the signature isn't silent: it has ended, and only the engine still runs.`
`if output[piece..<piece + 480].allSatisfy({ $0 == 0 }) { return nil }`

**What it does**
- *The check* (`HearingFade`, `SoundRise`) uses the owner's queue, engine numbers, gate and clean-up, with a kind of ticket of its own. The rise is computed in `SoundRenderer`, sample by sample.
- *Limits, as in 7f:* `begin` gives up after 4.5 s, `cancel` returns after 0.8 s at the latest and `heard()` after 0.8 s. A `begin` that is cancelled returns at once, also while iOS hangs.
  What was given up stays silent, and is cleaned up when iOS answers.
- *`heard()`* silences the check first and asks iOS then. No level if iOS doesn't answer, if the outputs differ, if another app plays, or if the check has just ended by itself.
- *`keep()`* says whether it came in time. Either it or the end of the sound wins, never both.
- *A notice without an answer during a look:* a start or a `begin` looks again, within its limit. The same headphones: it goes on. Others: it ends. A check that is already out ends.
- *The 2 s of a move* count from the arrival of the notice, or of the earliest one still waiting for an answer.
- The comment at `AudioHardware` says that `outputs` may block too.

**Checked on the Mac, without `PhoneAudio`**
- With the acceptance tests as in the project: 206 of 207, only `followsTheContract` failed. After that I added two tests; the code of the module stayed the same.
- With the two lines above in a temporary copy: 209 of 209, once each normally, next to 8 busy loops, and with `-O`. That includes `aStartLooksAgainAfterANoticeWithoutAnAnswer`, all cases.
- 12 planted faults. 10 were caught at once. The other two led to new tests that catch them: `anotherAppThatBeginsEndsIt`, `aTapJustAfterTheEndIsRefused`.
- Shared: 527 of 527. All audio tests and S4 type-check. Lint, privacy and import checks: clean.

**Not run:** Xcode and the simulator, so also not the tests of `PhoneAudio`. Tools/replay.
**Known gaps**
- Another app that begins to play is noticed within 0.25 s, plus the time that iOS takes to answer.
- For 8b: activating the real session for the microphone may itself change the outputs, which would end `begin`. And whether `isOtherAudioPlaying` is right for an app that mixes needs a device test.

#### Review of task 8a at b4c88e4: CHANGES REQUESTED, round 1 (2026-12-27)
Auditor: 0 critical, 0 high, 1 medium, 4 low, no privacy finding. Reviewer: all criteria met but for points 2 and 3. No way was found for a sound to come back or a claim to stay taken.
1. *Goal, criterion 4.* The speed follows only the source that was picked. With "speaker at 3 m" and earbuds still in, it rises fast up to about -45 dBFS in the ears, and a tap one second late gives about 5 dB
   too much. With any headphones among the outputs, it rises slowly from the lower of the two levels. Test: `headphonesThatAreInSlowItDown`.
2. *Criteria 2 and 11.* A `begin` that was cancelled during its first look still announces its claim, and ends a study loop that was started after the cancel. Decide in one lock whether it is still wanted. Test:
   `aCancelledBeginLeavesALaterLoopAlone`.
3. *Nothing out before a reading that began after the notice* (ws0's condition). While a notice still waits for its answer, an older answer lets the sound out, up to 0.25 s on the speaker. Test:
   `anOlderAnswerLetsNothingOutWhileANoticeWaits`. The last look of a wait or a move has the same gap.
4. *Criterion 6.* `heard()` counts the clean-up in its 0.8 s, so a slow deactivation throws away a good tap. The level first, then the clean-up; a slow clean-up doesn't cost the level. With a test.
5. `SoundRise`: the `guard` for the sample rate before its first use; NaN crashes.

| Finding | Decision |
| --- | --- |
| Auditor, low: a check also plays over AirPlay, HDMI or in a car, where the sound comes late | Task 8b (manager's criterion): a check only in headphones and the iPhone's own speaker, or a reason why not |
| Auditor, low: every error that isn't ours becomes `.interrupted`, also a missing microphone permission | Task 8b, with the permission |
| Auditor: a tap while the rise is still fast means that the guess in criterion 4 was too high | Task 8b: count it, or repeat the check with a lower level |
| Reviewer: a cancelled `start` waits at most 0.8 s for its clean-up instead of until its own limit | Accepted: the sound has stopped by then |

**CI at b4c88e4:** everything that ran passed but `HearingCheckTests/followsTheContract`: "expected it to keep rising, but it stayed at or below -43.8 dBFS for 3 s". On the Mac the same commit passed 209 of 209.
Likely cause, not shown: the pretend iPhone moved a second of sound every 10 ms, fell behind on CI's machine and never catches up, so the sound rose more slowly than the suite's clock allows,
most of all in the rests. Repair (manager): it moves the sound once a second, the suite runs in turn with the other two, and a failure now says how far the pretend iPhone was behind. If it fails
again without a delay, the fault is in the module.

#### Report for task 8a, round 1 (implementer, 2026-12-27)
1. *Speed:* it is chosen when the sound is made, from the outputs of that moment. With any headphones among them, or with unknown outputs, it rises slowly from the lower of the two levels.
   If headphones join between that and the opening, `begin` throws `.interrupted`, and nothing is heard.
2. *A cancelled `begin`:* "still wanted" and the claim are one step under one lock. That holds for `cancel`, a newer `begin` and a cancelled task.
3. *Older answers:* nothing comes out while a notice waits whose reading is newer than the outputs on record. A direct start and a `begin` look again within their limit; a wait and a move go
   on waiting.
4. *`heard()`:* the outputs, then the question for another app, then the clean-up, and it waits for that only within its 0.8 s. The check's own watcher leaves the clean-up to it.
5. *Sample rate:* one rule for renderer and rise. With a rate that makes no sense the sound is silent.

**Own tests:** `earbudsThatJoinRightBeforeTheSoundEndIt`, `headphonesNeverMakeItFaster`, `aCancelledTaskLeavesALaterLoopAlone`, `anOlderAnswerLetsNothingOutWhileANoticeWaits` (a wait and a move),
`aSlowCleanUpDoesNotCostTheLevel`, `aRateThatMakesNoSenseIsSilence`.

**Checked on the Mac, without `PhoneAudio`,** with the pretend iPhone of f002930
- All audio tests: 218 of 218, once each normally, next to 8 busy loops, and with `-O`. The manager's three new tests pass.
- 7 planted faults: all caught.
- All audio tests and S4 type-check. Lint, privacy and import checks: clean.

**One failure that I can't explain:** in the first run of the check and limit tests, with the pretend iPhone before f002930, `aStopDuringAStartThatHangs(in: .activate)` failed: the start hadn't
called `activate` after 2 s. It hasn't come back: 4 runs alone, 7 with the same neighbours (5 of them under load), and the 3 complete runs. The study start's code up to `activate` is the same as at
b4c88e4. A guess, not shown: a start gives up after 1 s if its first look gets no thread, and other suites ran at the same time.

**Not run:** Xcode and the simulator, so also not the tests of `PhoneAudio`. Shared and Tools/replay not repeated.
**Known gaps:** as in the report before. `heard()` still gives no level if iOS takes longer than 0.4 s for the outputs or 0.8 s in all for both answers.

#### Task 8a, round 1, at 37bf0bd: ACCEPTED (2026-12-27)
Reviewer: pass on all five points. Auditor: 0 critical, 0 high, 0 medium, 2 low, no privacy finding. CI green in all jobs at 347ad83, the same code; the implementer's run on the Mac: 218 of 218.

| Finding | Decision |
| --- | --- |
| Auditor, low: an output of a type that isn't on the headphone list counts as a speaker and gets the fast rise | Before the merge (implementer): the fast rise only if all outputs are built in; the same at the opening |
| Both, low: the comment of `beginReading` stands above `cancelStudy` | Before the merge (implementer) |
| Reviewer: no test that a harmless notice during the last look ends no start | `aNoticeWithoutAChangeDuringTheLastLookEndsNoStart` (manager) |
| Reviewer, low: between announcing the claim and its turn, a cancelled `begin` can still make a new study start fail | Logged. Tiny window, silent, was there before; the next start works |
| Reviewer: a `begin` that fails because earbuds went during its first look no longer ends the study loop for good; it may move within 2 s | Accepted: no check ran, so the study rules apply |
| Auditor: a tap at just the wrong moment can still lose its level to a slow clean-up | Accepted: `heard()` throws, never a level that is too high |

**Watched:** `aStopDuringAStartThatHangs(in: .activate)` failed once in the implementer's first run and not again. Not explained. If it comes back: its output to the implementer.
**ws4 is to be told** how far a tap can be late: 1.5 dB per second, plus Bluetooth's delay. With 8b, after the check with Ryan.

#### Two small changes after the acceptance of 8a (implementer, 2026-12-27)
- The fast rise only if there are outputs and all of them are `isBuiltIn`. The guard in `open` uses the same rule. Tests: `onlyTheOwnSpeakerRisesFast` (eight cases, also an unknown type and speaker
  plus car), and `anOutputThatJoinsRightBeforeTheSoundEndsIt`, before for earbuds only, now also for a hands-free headset.
- The comment about the reading stands above `beginReading()` again.

**Checked:** all audio tests and S4 type-check. Lint, privacy and import checks: clean. **Not run:** any test. The limit of -56 dBFS in the new test lies between two calculated levels, -51.5 and -61.

### Task 8b: the hearing check on the real iPhone (handed out 2026-12-27)
On `worktree-ws2-audio`, on top of the final 8a. Not pushed before pull request 47 is merged.

**Goal.** The app can run a hearing check, in exactly the session that the night will use, so that its level is worth something at night.

**Acceptance criteria**
1. *One session for check and night,* set in one place: `.playAndRecord`, mode `.default`, options `.mixWithOthers`, `.allowBluetoothA2DP`, `.defaultToSpeaker`; the wish for 10 ms buffers; after the
   activation the built-in microphone as preferred input, a wish too. As in S2. The study sound keeps its own session, also after a check.
2. *Microphone.* `AudioServices` tells whether it is allowed (granted, not asked, denied) and has a call that asks. Making `AudioServices` and `begin` never ask. Without permission `begin` throws, activates
   nothing and starts no engine. The check itself opens no input and records nothing.
3. *Outputs.* A check plays only if all outputs are on the headphone list, or all are built in. Otherwise `begin` throws and nothing is heard (car, AirPlay, HDMI, hands-free, unknown).
4. *Our own activation.* If it changes the outputs, `begin` goes on with those that are there afterwards, and chooses the speed by them. Any later change ends the check as before. A new session with the same
   outputs is no change.
5. *Errors.* `.interrupted` only if another app plays or iOS refuses the audio. A missing permission and an output that doesn't fit get errors of their own that the app shell can tell apart: public in
   NightcueAudio, not in NightcueCore. No text for Ryan in them.
6. *`AudioServices.shared.hearingCheck`,* with the same owner as `studySound`. `.study` and all its tests stay as they are.
7. *No call hangs:* the limits of 8a hold with the new steps, also if iOS hangs while it is asked for the permission or the input.

**Acceptance tests.** The manager's, for `PhoneAudio` on the simulator (session of the check, no input, study afterwards) and on the pretend iPhone (3, 4, 5). Yours: the races in 4 and 7.
**Out of scope.** The night engine, S4 (8c), any screen, the volume buttons (CCR-10).
**Main risk.** The level doesn't mean the same at night. With the night's open microphone iOS may play louder or quieter than in the check, which opens none. 8c measures that on the iPhone. If they
differ, the check has to open the input too.

**Decided**

| Question | Decision | Rejected |
| --- | --- | --- |
| Check without permission | Refused: the night couldn't start either, and iOS may give another session | Letting it run, and refusing only at night |
| Who asks for the permission | The app shell, at a moment that explains it | `begin`: a system question in the middle of a check |
| AirPlay, car, HDMI | Refused: the sound comes late, so the level would be too high | Allowing it with a larger margin: nobody knows how late |
| A tap while the rise is still fast | `heard()` returns the level as the contract says. 8c counts such taps, and the guess is lowered if there are any | Throwing the level away: not in the contract |

#### Plan for task 8b (implementer, 2026-12-27)
`PhoneAudio.activate(.hearingCheck)` looks at the permission first, then sets up the night's session, in a function that the night will use too. Losses don't count while our own activation runs; right after it
the owner looks once more, and those outputs decide whether the check may play, how fast it rises, and what counts as a change. New public errors in `HearingCheckRefusal`; the permission and the check are in
`AudioServices`.

#### Report for task 8b (implementer, 2026-12-27)
**No test has run on this code.** There was no build turn, so it is only type-checked.

**What it does**
- *Session (1):* `PhoneAudio.activateForNight` has S2's category, mode, options, 10 ms wish and preferred built-in microphone. The night will call it too. The study sound sets its own session at every start.
- *Microphone (2):* `AudioServices.microphonePermission` and `askForMicrophone()`. `activate(.hearingCheck)` looks at the permission before it changes anything. The check never touches `inputNode`.
- *Outputs (3) and our own activation (4):* losses don't count while our activation runs. Right after it the owner reads the outputs, again if a notice is still open or got no answer. These settled outputs decide
  whether the check may play and how fast it rises. The gate opens only in them, and any change from then on ends `begin`.
- *Errors (5):* `HearingCheckRefusal`: `microphoneNotAllowed`, `unsuitableOutput`, `outputsChanged`. The third is an addition: such a change was `.interrupted` before, which now stands only for another app,
  a call, a services reset or a refusal by iOS. An engine that iOS halts during `begin` counts as `outputsChanged` too, although the reason isn't known.
- *Limits (7):* permission and input are asked inside `activate`, on the owner's queue, so the limits of 8a cover them.

**Tests of mine:** outputs moved by our activation (three outputs; without a notice, with one, with one that iOS answers too late), a notice still open after the activation, a later change with and without a
notice, a cancel while the activation hangs and the sound moves, nine refused sets of outputs, the errors, and on the simulator that without permission the category stays as it was. Two older tests of mine expect
`outputsChanged` now. `onlyTheOwnSpeakerRisesFast` lost the outputs that are now refused.

**Checked:** type-check of the module with all audio tests, and of S4; lint; privacy (139 files) and imports (70 files): clean.

**Not verified, for the iPhone (8c)**
- Whether iOS has moved the sound by the time `setActive` and `setPreferredInput` return. If it does so later, or halts the engine for it, `begin` ends with `outputsChanged`.
- Whether iOS plays through `.playAndRecord` at the same level with and without an open input, and whether starting only an output there opens none.
- Whether the preferred input stays set after the check, and whether that matters to the study sound.
- `microphonePermission` asks iOS on the caller's thread, without a limit, as S2 does.

**For the manager:** `PhoneAudioTests.otherUsesAreRefused(.hearingCheck)` still expects a refusal. It holds only on a simulator without the permission.

#### Runs of task 8b at 061c271 (manager, 2026-12-27)
- Mac, without `PhoneAudio`: 228 of 228. Three planted faults (any output allowed, our own activation counts as a loss, a later change is ignored) were all caught.
- NC-ws2: the 24 tests of `PhoneAudio` and `AudioServices` passed, with the permission pretended. Not run there: the rest, which ran on the Mac.

#### What the researcher found for 8b and 8c (2026-12-27)
| Question | Answer | How sure |
| --- | --- | --- |
| Have the outputs settled when `setActive` and `setPreferredInput` return? | Not promised. `setPreferredInput` only "requests a change"; `currentRoute` tells whether it worked (Apple's documentation) | Timing: **device test, 8c** |
| Does output alone open the microphone? | The input node is made when it is first used, and the sign for the microphone comes with an engine whose input node was enabled (`AVAudioEngine.h`). So it shouldn't | An inference: **8c**, look for the orange dot |
| Does the preferred input stay set, and does it matter to the study sound? | Nil clears it, and `.playback` has no inputs (`AVAudioSession.h`). Whether it stays is documented nowhere | It shouldn't matter to the study sound |
| Can `recordPermission` block? | Documented nowhere | **8c** measures it |
| Is `.playAndRecord` quieter than `.playback`? Does an open input change it? | No statement by Apple, no measurement found | **8c**, the main question |
| `.defaultToSpeaker` with AirPods in | Apple contradicts itself: the header says "when no other audio route is connected", the web page "even when" headphones are in use | **8c**. If the speaker plays, the check chooses its speed by it and nothing gets louder than -20 dBFS, but the night would play in the room |

#### Review of task 8b at 061c271: CHANGES REQUESTED, round 1 (2026-12-27)
Reviewer: criteria met but for 5, and a question on 4. Auditor (with 84cc64e): 0 critical, 0 high, 2 medium, 2 low; no privacy finding.
1. *Criterion 5.* `PhoneAudioError.noOutput` (no output, a rate of 0, no channels) must come out as `unsuitableOutput`, not as `.interrupted`, unless a call or a reset came in between.
2. *Criterion 5.* If the outputs changed and the engine's start throws because of it, the error is `outputsChanged`, not `.interrupted`.
3. *Criterion 4, decided:* `.outputIsGone` during our own activation ends `begin` with `outputsChanged`. iOS names that reason for a device that went, not for a new category; if it ever comes with ours, a
   check that has to be started again is the safe side. **Rejected:** going on in the phone's speaker, although Ryan has just taken the earbuds out. Test: `whatElseHappensDuringTheActivationEndsIt`.
Tests of yours for 1 and 2, on the pretend iPhone.

| Finding | Decision |
| --- | --- |
| Auditor, medium: nobody knows whether check and night are equally loud | **No real night with cues before 8c has compared the level with the input open and closed, on speaker and earbuds.** Owner: manager |
| Auditor, medium: a check may start during a call, if iOS lets the session be activated then | 8c: `begin` while it rings and during a call that was answered. **Until then the check isn't connected to the app shell.** If it plays: refuse while a reported interruption has no reported end, with a way out if the end never comes. Owner: manager |
| Auditor, low: S4 has no text for the microphone question, so asking would end the app | 8c, first step |
| Reviewer: no test for the preferred microphone; `microphonePermission` has no limit | 8c looks at the input in use and times the question. ws0 is told not to read it on the main thread before that |

#### Report for task 8b, round 1 (implementer, 2026-12-27)
**No test has run on this state.** There was no build turn, so it is only type-checked.
1. *`noOutput`* becomes `unsuitableOutput`. After a call or a services reset it is `.interrupted`.
2. *A failure in iOS after changed outputs* becomes `outputsChanged`. Before the clean-up the owner reads the outputs once more, so this also holds if no notice has come. Changed outputs go before `noOutput`,
   and a call goes before both.
3. *`.outputIsGone` during our own activation* ends `begin` at the arrival of the notice, without waiting for the outputs.

**Tests of mine:** `anActivationWithoutAnOutputIsToldApart` (nothing else, a call, a reset) and `aFailedEngineTellsWhy` (nothing else, a call, a reset, a change with and without a notice; each with `noOutput` and with
another error).

**Checked:** type-check of the module with all audio tests, and of S4; lint; privacy (139 files) and imports (70 files): clean.

**Known gap:** if iOS sends `.outputIsGone` only after the owner has read the settled outputs, and they already are the phone's speaker, the check goes on there. The decision covers only our own activation, and the
contract says that a notice without a change has no effect.

#### Task 8b, round 1, at 790f8ec: ACCEPTED (2026-12-27)
- The manager read the difference; all three points are done. Mac, without `PhoneAudio`: 231 of 231. Three planted faults, one for each point, were all caught.
- `PhoneAudio` itself hasn't changed since its tests passed on NC-ws2. CI runs everything once this is pushed.
- Known gap, accepted: if iOS reports earbuds as gone only after the owner has read the phone's speaker as the settled output, the check goes on there. It begins at -80 dBFS, and Ryan has the phone in his hand.
  **Rejected:** letting `.outputIsGone` end every `begin`: by the contract a notice without a change has no effect.

#### CI on pull request 49 at f1f7700: one test failed (2026-12-27)
`HearingFadeTests/theLatestBeginWins`: the level at the tap was above -79 dBFS. The rise goes 5 dB/s, so the test allows only 0.2 s between the sound's beginning and the tap, and it ran as the suite's first on a busy machine.
All other tests passed. No fault in the module found: the old `begin` was held before its sound, and each sound has a gate of its own. To repair in the test: compare the level with the time that really passed.

**Repaired by the implementer (2026-12-27), tests only. Only type-checked: no test has run on this state.**
- The manager's reading is right. The pretend hardware also renders up to twice as fast as real time, so 0.1 s could already be too long.
- `theLatestBeginWins` now counts what was rendered since the engine began, and allows 5 dB/s of that plus 0.1 dB. A check that has risen by about 19 dB comes first, so a level that is carried over fails.
- `HearingFadeTests` waits for free threads before each test, like `StudyLimitUnitTests`: at least 0.5 s per test case.
- Time limits of calls allow for a late machine, as in the acceptance tests. Clean-ups are awaited. The gate tests have 1 s instead of 0.1 to 0.3 s.
- Six tests with a window of 0.1 to 0.2 s notice that they missed it and begin anew, at most five times. Then they fail.
- Left: a check whose engine stands still for more than 1 s is over, by design. A machine that stops for so long can still fail tests of a running check.

#### Looser time limits in the tests, 6cfb7ed and ba03c0b (2026-12-27)
The module is unchanged. Mac, without `PhoneAudio`: 237 of 238 at 6cfb7ed; the one that failed also failed on CI and was a mistake in its new version (`isPlaying` asked at the first audible sample). With ba03c0b the suites
of the owner and the limits pass, 86 of 86, and that test five more times. Eleven planted faults, all caught:

| Limit in the tests | Before | Now | Planted fault in the module | Caught by |
| --- | --- | --- | --- | --- |
| Level at a tap right after `begin` | below -79 dBFS | what 5 dB/s allow for the sound rendered so far, plus 0.1 dB, after a check that has risen | a new check starts 6 dB higher | `theLatestBeginWins` |
| Stop and cancel | 1 s | 1 s, plus the machine's measured lateness, at most 1 s | `longestStop` 2.2 s | four tests, such as `aCancelEndsABeginThatHangs` |
| Start and `begin` | 5 s | 5 s, plus the same | `longestStart` 6.2 s | four tests, such as `aBeginThatHangsGivesUp` |
| Tap | 1 s | 1 s, plus the same | `longestTap` 2.2 s | `aSlowCleanUpDoesNotCostTheLevel`, `aTapDuringAHangIsRefusedInTime` |
| First look at the outputs | 2 s | 2 s, plus the same | `longestLook` 3.2 s | `anOlderStartIsOverOnceANewerOneGaveUp` |
| A gate's end | 0.1 to 0.3 s | 1 s | it ends 0.15 s late | four tests, such as `aGateThatIsTooLateGivesNotOneFrame` |
| A gate's standstill | 0.3 s | 1 s | 1.5 times as long | `aGateThatStoodStillIsOverForGood` and one more |
| Wait for steady headphones | fixed sleeps | begins anew if the machine missed the window, at most five times, then fails | 0.3 s and 0.2 s in place of 0.5 s | `anOlderAnswerLetsNothingOutWhileANoticeWaits`, `anOutdatedAnswerLetsNoMoveOut`, `aMoveBeginsItsWaitAnewAfterADoubt` |
| A notice that is still waiting | the same | the same | it is ignored | `anOlderAnswerLetsNothingOutWhileANoticeWaits` |
| A slow answer after a notice | the same | the same | 0.06 s in place of 0.25 s | `aSlowAnswerToAHarmlessNoticeEndsNothing` |
| Another app is found during a check | 0.6 s | 0.6 s until the engine halts, plus the machine's measured lateness, at most 1 s | `checkInterval` 2.5 s | `anotherAppThatBeginsEndsIt` |

What these tests no longer notice: a clean-up that takes up to 5 s in place of 0.2 to 0.6 s. No rule sets a limit for the clean-up itself; the calls have theirs. **Corrected after ws0's review of pull request 49:** one of these
waits did have a rule behind it. Criterion 7 of task 8a says that another app is found "by asking at least twice a second", and `anotherAppThatBeginsEndsIt` waited 5 s or more for it.

#### Review of pull request 49 at d7b6155 (ws0, 2026-12-27): CHANGES REQUESTED, small
Audit: 0 critical, 0 high, 1 medium (a call that began before `begin`: known, open until the check with Ryan), 1 low.
1. `anotherAppThatBeginsEndsIt`: from the moment the other app begins until the sound is silent or lost, about 0.6 s plus the measured lateness. The long wait stays for the clean-up only. Planted fault: `checkInterval` 2.5 s.
2. Earbuds that come out just before our own activation, with the notice still waiting for its answer: an open `.outputIsGone` when the activation begins refuses the check. Test: it is sent before the activation.
3. The steps of the sitting: auto-lock back to what it was, on each evening (manager, done).
4. The comment of `AudioOwner`: the check doesn't play in whatever output there is, only in the phone's own or in headphones.
**Repaired at dc47aa5,** read by the manager: all four points. A notice "output gone" that iOS didn't answer in time refuses the check too, until a newer reading. Mac, without `PhoneAudio`: 239 of 239. Three planted faults, all caught:
`checkInterval` 2.5 s, an open notice ignored, an unanswered one ignored.
The signed S4 stays as it is for the sitting: point 2 is a window of about 40 ms, and the sitting doesn't measure it.

**Report (implementer, 2026-12-27), written before the results above.** Points 1, 2 and 4 are done. At that time no test had run, only type-checks.
- *Point 2:* `begin` is refused with `.outputsChanged` if an `.outputIsGone` is open when our activation begins. The same if iOS didn't answer it in time and no reading has come since: then it isn't open any more, but the loss
  would be hidden in the same way. Test: `earbudsThatGoBeforeOurActivationEndTheBegin`, for both.
- *Point 1:* the row is in the table above. Its result was missing then, and is there now.

### Task 8c: the hearing check in S4, for the iPhone (handed out 2026-12-27)
S4 only. A part of its own on S4's screen; the study part and its record stay as they are.

**Goal.** One sitting with Ryan answers what no source could: is the evening's level worth something at night?

**What S4 can do**
1. *Check:* start the module's real `hearingCheck` with a sound and a source, "I hear it", cancel. It asks for the microphone with a button of its own; S4 gets a true text for that question.
2. *What iOS did:* the outputs right after `begin` returned, and 0.1, 0.5, 2 and 5 s later; every notice with its reason; the input in use; how long the first and the later questions for the permission took;
   the error, if `begin` throws. Port types only.
3. *Same loudness:* a signature at a fixed soft level in exactly the night's session, while an input is opened and closed every 5 s, six times. The input's samples are thrown away: no file, no level kept.
   The screen shows only "part 1, 2, 3…", so that Ryan can say in which part it got louder or quieter without knowing which is which. The record holds the order. The same once more against the study
   sound's session, which the night doesn't use, to know how large a difference sounds.
4. *During a call:* the same check button. The record says whether `begin` worked while it rang and while a call was on.

**Acceptance criteria**
1. The four parts above. The module's code isn't changed for S4. If something isn't reachable, ask first.
2. Privacy: the record holds no names, ids or clock times, and **not the level that Ryan heard**: only whether the tap came in the fast or the slow part of the rise, and by how many dB repeated checks
   differ. The screen may show the level. Nothing from the microphone is stored or shown.
3. No sound is louder than -20 dBFS, and everything stops with Stop, with a call, and by itself after 10 minutes at the latest.
4. Tests for the texts of the record and for the order in part 3. S4's old tests still pass.

**Out of scope.** Measuring loudness in dB, the volume buttons, a whole night. **Main risk.** Ears are a poor meter: a difference below about 1 to 2 dB may go unnoticed. If Ryan is unsure, the Mac's microphone
can compare the speaker's loudness, after asking him.
**Rejected:** measuring with the iPhone's own microphone: with the input closed there is nothing to measure.

#### Report for task 8c (implementer, 2026-12-27)
**Nothing has been built or run.** There was no build turn, so S4 and its tests are only type-checked. S4's project file was changed by hand, and only its syntax was checked. The module's code is unchanged.

**What S4 can do now** (second part of its screen, "Hearing check")
1. *Check:* the module's real `hearingCheck`, with sound, source (earbuds, or a speaker at 0.5, 1 or 2 m), "I hear it" and cancel. A button of its own asks for the microphone, with a true text for the question.
2. *What iOS did:* outputs and input 0, 0.1, 0.5, 2 and 5 s after `begin`, the notices with their reasons as before, the time for each question about the permission, whether another app plays, and the error.
3. *Same loudness:* six parts of 5 s, three pairs, each in an order of its own. Every part begins with a new engine at the same place of the signature, after the same silence with soft edges. The silence is 0.3 s,
   or as long as iOS needed in two silent trials before part 1. An open input has delivered samples before the part sounds. Afterwards Ryan picks quieter, same, louder or unsure for each step, and only then the
   order goes into the record and is shown.
4. *During a call:* Ryan picks "it rings" or "call on" before the check, because S4 can't know it. The rows of `begin` name it.

**Privacy:** the level is only on the screen. No row tells how long the sound rose: the count starts at 0 again at the tap or a cancel, during a check no row shows more than 6 s, and "still running" is left out.
**Limits:** S4's own sound is at -50 dBFS in headphones and -35 on the speaker, never above -20, and falls silent by itself after 10 s without the app. A call, a services reset, other outputs or Stop end the
comparison. A check ends after 10 minutes. The Shortcuts action "S4: stop" now stops all of it.
**Copies:** the rule for the fast part, both sessions and the preferred input. Tests compare them with the module's. Without a built-in microphone the test of the input is skipped and says why. The three
signature files are compiled by reference. Inside S4 its own `SignatureCatalog` hides the module's, and a test compares their sounds.

**Known gaps**
- The orange dot for the microphone gives the order away. The screen asks Ryan to cover its top edge.
- If iOS needs longer in a part than in both trials, that silence is longer. The row shows its length.
- If a session moves the sound to another output, the comparison ends before any part sounds, and the record says which session did it.
- If S4 is ended before Ryan has saved the answer, that comparison isn't in the record.

**Checked:** type-check of S4 and its tests, normal and `-O`; `plutil -lint` of the project; lint; privacy (145 files) and imports (70 files): clean.

#### Review of task 8c at 8b39530: CHANGES REQUESTED, round 1 (2026-12-27)
Verified: S4's 56 tests pass on NC-ws2 (iOS simulator), and four planted faults were caught. Reviewer: changes needed. Auditor: 0 critical, 0 high, 4 medium, 4 low, all in S4, nothing in the module repair 790f8ec.
1. **Limits and the study record (criteria 1 and 3).** S4 isn't told when a check ends by itself. A study sound started after that gets false times in its rows and can play for almost 20 minutes. Both study starts first end the
   check's state and the comparison, also the start after 15 s, right before it plays. Test: a check that ended unnoticed, then a study sound with true times that stops 10 minutes after its own start.
2. **Stop and a tap at the wrong moment (criterion 3).** Compare followed at once by Stop or a call still starts the comparison. "I hear it" before `begin` has returned leaves a rising check that S4 has forgotten.
   Neither may happen; one test each.
3. **The level can be calculated from the record (criterion 2).** The part (fast or slow) stands only in the row of the first check of a kind, and only if all five looks were written; with the phone's own speaker it isn't
   written at all, because the limits of three distances together narrow the level down. No row during a check holds a length of time ("no look for ..."), and a lock row that is due is dropped at the tap. The test
   refuses all of these.
4. **What the comparison really played (goal, part 3).** An "open" part needs an input that runs and has delivered new samples right before the part and during it; otherwise the comparison fails. S4's sound takes the
   module's way to the output: no mixer, the level divided among the channels. The record holds channel count and sample rate for each setting. Other audio that begins during a part ends the comparison, if
   `isOtherAudioPlaying` stays false for S4's own engines; if that can't be known without the iPhone, only record it.
5. **The first question for the permission (part 2)** is timed before anything else in S4 reads it, off the main thread. And `end()` deactivates the session also if `prepare` failed after activating it.

Accepted: the first change from closed to open can have a longer silence than the parts before it. The trials set the length, so it should be rare, and the record shows every silence.

#### Report for task 8c, round 1 (implementer, 2026-12-27)
**No test has run on this state.** There was no build turn, so it is only type-checked.
1. *Study sound:* both starts first end the comparison and the check, right before they call the player. A stop meanwhile drops the start. The 10 minutes count from the press of the start, whatever the rows count from.
   A check that begins drops a start that is still on its way.
2. *Wrong moments:* the comparison counts as running from the press of Compare, so Stop or a call ends it while the other sounds are still being ended, also a start that waits for an older one. "I hear it" before
   `begin` has returned cancels the check.
3. *The record:* the part stands only in the first row of a kind, only after all five looks, and never for the phone's own speaker. The looks are recorded together after the last one. If the tap comes earlier, none is,
   because their number would tell how early. "No look for" says "a while" during a check. A lock before or during a check gets no second row.
4. *The comparison:* an open input must have delivered samples within the last 0.5 s, right before the part and ten times a second during it. The sound goes straight to the output, divided among the channels. Each trial row
   has channel count and sample rate. Other audio during a part is only recorded, because nobody knows yet whether iOS counts S4's own engines.
5. *Permission:* the first question is timed before the comparison, a check or the button for the microphone asks iOS. `end()` deactivates the session also after a `prepare` that failed.

**Tests of mine:** a study sound after a check that ended unnoticed (both starts, true times, 10 minutes), a stop before the player is called, a tap before `begin` returns, Stop right after Compare and during a second
Compare, a silent input before and during a part, other audio, the level among 1, 2 and 6 channels, and the record: early tap, cancel, lock, gaps, repeated checks.

**Not tested:** the real engines and inputs of the comparison, and the session after a failed `prepare`: both need the iPhone. The order in `S4StudyAudioApp`, which connects the parts, has no test either.

**Checked:** type-check of S4 and its tests, normal and `-O`, and of the module with all audio tests; lint; privacy (145 files) and imports (70 files): clean.

#### Review of task 8c at d395347: CHANGES REQUESTED, round 2 (2026-12-27)
By reading only; no test has run. Reviewer: changes needed (one medium, one low). Auditor: 0 critical, 0 high, 1 medium, 4 low. The points 1, 4 and 5 of round 1 are closed.
1. **The record of a check with a level holds no times at all (criterion 2).** The looks tell by their absence whether the tap came before 5 s, and a start after 15 s pressed during a check gives the tap's time away. New rule,
   in place of the one from round 1:
   - A check that ends with a level leaves no looks behind. Only one that ends without a level (cancelled, thrown, ended by S4) writes them. So Ryan cancels one check on purpose for each output.
   - Rows during a check say "during the check" in place of a time, always.
   - Both study starts end a check at once when pressed, before the 15 s begin to count.
   - The part stays as one coarse fact: in the first row of a kind, never for the phone's own speaker, and no longer dependent on the looks.
   - Test: early and late tap leave the same rows, but for that part and the dB; the case "start in 15 s, all looks, tap, end of the countdown".
2. **A cancel that overtakes the start (criterion 3).** If `begin` returns and is no longer the latest, S4 cancels again, unless a newer check runs. The same for the study start and `player.stop()`. Test: a pretend module where
   the cancel comes first.
3. **Stop counts first (criterion 3).** `stopAll` drops the countdown and raises the counters before its first `await`.
4. **A frozen comparison (criterion 3).** More than 1 s between two looks during a part ends it.

#### Report for task 8c, round 2 (implementer, 2026-12-27)
**No test has run on this state.** There was no build turn, so it is only type-checked. The module is unchanged.
1. *The record:* rows during a check say "during the check" and have no time. The looks are kept back, and written only if the check ends without a level, each with its real time after `begin`. Both study starts end a check
   when pressed, before the 15 s count. The part stands in the first row of a kind, not for the phone's own speaker, whatever the looks say.
2. *A cancel that overtakes:* a `begin` that returns after its cancel is cancelled again, unless a newer check is on. If the newest `begin` throws, the module is told to cancel too, as an older one may have come to it later. The
   study start does the same with `player.stop()`.
3. *Stop counts first:* the new `OneAtATime.stop` gives up the countdown, every start, the check and the comparison before its first wait. The connections between the three parts are in the same file now, so that tests reach them.
4. *A frozen part:* more than 1 s between two looks ends the comparison with `frozen`.

**Tests of mine:** an early and a late tap leave the same rows, but for the part and one row that says the app wasn't looking "for a while"; the start after 15 s pressed during a check; looks after a cancel and after a tap
without a level; a cancel, a tap and a stop that overtake the start, each also with a newer one; all nine pairs of study sound, check and comparison right after each other; Stop while iOS hangs in the cancel; a frozen part.

**Known:** the notices during a check have no time either, so how soon after `begin` iOS reports something can only be told from the looks of a cancelled check. If the app wasn't looking for more than 2 s, the record says so without a number.

**Checked:** type-check of S4 and its tests, normal and `-O`; lint; privacy and imports: clean.

#### Review of task 8c at 5b1d69b: two last repairs, round 3 (2026-12-27)
By reading only. Reviewer: PASS, four low notes. Auditor: 0 critical, 0 high, 2 medium, 2 low. Repaired before S4 goes on the iPhone:
1. **No tap ever writes looks**, also not one that gets no level: the looks that are missing would tell roughly when it came. Looks come only from a check that was cancelled or that S4 ended after 10 minutes. This corrects the
   manager's rule of round 2, which had allowed them after a tap that throws.
2. **A standstill between the parts ends the comparison (criterion 3):** more than 10 s in a trial or in the silence before a part. During a part, the 1 s counts from look to look and not only the wait. Test: a clock that
   jumps in `prepare`, once in a trial and once before a part.

Logged, not repaired, owner manager (S4 is deleted after the sitting):
- A lock during a check hints that the tap came late. For the sitting, auto-lock is set to "Never"; it goes into the steps.
- Two checks begun quickly one after the other can swap on the way to the module. In the sitting Ryan waits for "The sound rises". The same goes for a start pressed while Stop still waits, and for an older study
  start when the newest one fails: silence, or a sound that Stop and the 10 minutes still end.
- The end of the comparison by a call has no test, and a comparison begun during a call isn't refused by S4. Both are checked in the sitting.

#### Report for task 8c, round 3 (implementer, 2026-12-27)
**No test has run on this state.** There was no build turn, so it is only type-checked. The module is unchanged.
1. *Looks:* a tap throws them away, also one that gets no level. Only a check that was cancelled, or that S4 ended (a start, a new check, a comparison, 10 minutes), writes them.
2. *Standstill:* the time counts from look to look over the whole comparison. More than 10 s in a trial or in the silence before a part, the fade before it included, or more than 1 s during a part ends it with `frozen`.

**Tests of mine:** the looks after a tap without a level (none) and after a cancel; a clock that jumps in both trials, before the first and before the third part, and right after a part began; a preparation of 9 s that is allowed.

**Checked:** type-check of S4 and its tests, normal and `-O`; lint; privacy and imports: clean.

#### Task 8c, round 3: S4 ACCEPTED, app code of 2af5dd9 (2026-12-27)
- The manager read both repairs. S4's 76 tests pass on NC-ws2 at 940fdf3, once; three planted faults were caught at 2af5dd9 (looks after a tap, times during a check, a standstill ignored).
- At 2af5dd9 one test failed without a fault: the test counted from the wrong moment and went on too early. Only the test changed after that.
- The signed Release build is from 23841db, whose code is that of 2af5dd9. Not installed: that needs Ryan's yes.
- Open: the sitting itself, steps in ws2-audio-s4-session.md. The task ends with its results.

**Audit at 955c13c (2026-12-27):** 0 critical, 0 high, 2 medium, 3 low. Both repairs of round 3 are closed, S4's code stays. All five were about the steps of the sitting and are corrected there: automations deleted right after
their block, and S4 on the first evening if there are two; a check during a call is cancelled before hanging up; which rules hold only for blocks 1 to 5; the source for the speaker; what "frozen" and a lock when face down mean.

### Task 9a: the night's sound (handed out 2026-12-27)
**Goal.** One place calculates everything that sounds at night. No cue can be louder than the ceiling there, whatever the code around it does: the second guard of CLAUDE.md, rule 6. No session, no engine, no microphone.

**Interface** (internal, for the acceptance tests)
```swift
enum PinkNoise {
    /// A loop whose loudest second, at any position and across its end, is at `level`; at most at -30 dBFS.
    static func loop(level: DBFS, sampleRate: Double) throws -> [Float]
}
final class NightSound: Sendable {
    /// `noise` as it is to sound; nil for a night without noise. Throws `.invalidLevel` for a bad ceiling.
    init(noise: [Float]?, sampleRate: Double, ceiling: DBFS) throws
    /// Replaces a cue that sounds. Throws `.invalidLevel` for a bad level, and then changes nothing.
    func play(_ samples: [Float], level: DBFS) throws
    var ceiling: DBFS { get }
    /// Never raises it. Returns the new one. Throws `.invalidCeilingReduction` as the contract says.
    func lowerCeiling(byDecibels decibels: Double) throws -> DBFS
    func stopCues()
    /// For the rest of this object's life.
    func stopNoise()
    /// Whether the last piece had a cue in it that wasn't over, also a cue at -160 dBFS.
    var isCueSounding: Bool { get }
    /// Audio thread.
    func render(into output: UnsafeMutableBufferPointer<Float>)
}
```

**Acceptance criteria**
1. *Ceiling.* A cue above the ceiling plays at the ceiling. A lower ceiling holds for a cue that already sounds, after at most 10 ms of rendered sound. The audio thread itself applies the ceiling, so that a `play` and a `lowerCeiling` at the
   same time, in any order, never let a louder sample out. It never rises, also after many reductions from several threads: each of them counts. It stops at -160.
2. *One cue.* It sounds once, at most 5 s. A new one replaces it: the old one fades out in 10 ms, and only then does the new one begin. After `stopCues` it is silent within 10 ms and never comes back, also if `play` and `stopCues` meet:
   what `stopCues` has found is over, and a `play` that begins after it returned sounds.
3. *Noise.* Never above -30 dBFS, whatever is asked for. Fades in and out, no click where the loop begins again. After `stopNoise` silent within 10 ms, for good. Cues go on without it, and starting or stopping a cue doesn't change the noise.
4. *Bad values.* NaN, infinite or above 0: refused as the contract says, and nothing changes. A finite level below -160 counts as -160. Bad samples and rates become silence, and every sample that comes out is finite and within -1 to 1.
5. *No click.* No jump that a 10 ms fade wouldn't make: at the start, the end, a stop, a replacement and a lower ceiling.
6. *Audio thread.* `render` doesn't allocate, free memory, lock or wait. That includes the old cue's samples: they are let go on another thread.
7. *`isCueSounding`* is false from the piece after the cue's end, without a tail.

**Acceptance tests** (manager, `NightSoundTests`, on rendered samples): `aCueIsNeverLouderThanTheCeiling`, `aSoundingCueDropsWithTheCeiling`, `theCeilingNeverRises`, `reductionsFromManyThreadsAllCount`, `aCueEndsByItself`,
`aNewCueWaitsForTheOldOne`, `stoppedCuesNeverComeBack`, `playAndStopThatMeet`, `noiseIsNeverAbove30`, `theNoiseHasNoSeam`, `cuesDoNotTouchTheNoise`, `noiseStaysOffForGood`, `badValuesChangeNothing`, `nothingClicks`,
`theCueIsReportedAsLongAsItSounds`.

**Out of scope.** Session, engine, microphone, events, `cuesBlocked`, which outputs. The hearing check and the study sound don't change.
**Main risk.** The handover of a cue to the audio thread: a race there could let a cue out at the wrong level, or a stopped one.
**Decided.** `SoundRenderer` stays the only place where a level becomes sound; `NightSound` uses it for the cue. The ceiling is read once for each piece, on the audio thread, right before the gain.
**Rejected.** An `AVAudioPlayerNode` for each sound with the mixer's volume: its level changes can't be tested sample by sample, and two nodes could sound together. A ceiling that is only applied in `play`: a cue that sounds
wouldn't follow it.

#### Report for task 9a (implementer, 2026-12-27)
**No test has run.** There was no build turn, so it is only type-checked. The interface is the one of the spec.
- *Handover:* `play` puts the cue into an atomic slot, and whoever swaps it out has it: the audio thread, or a later call. All cues stay in a list under a lock that the audio thread never takes. It only notes the number of the
  cue it is through with, and a later `play` or `stopCues` frees that one. So a cue that is over stays in memory until then, or until the end of the night's sound.
- *Ceiling:* `SoundRenderer.render` has a new limit for the gain, 1 for all others. `NightSound` works in parts of 10 ms and reads the ceiling for each part, not once for a whole piece: iOS may ask for more than 10 ms at once.
  A new cue doesn't wait for the next piece either.
- *Noise:* `PinkNoise` is that of S2 with one channel and the module's levels. `NightSound` also turns down noise that is above -30 dBFS, so "as it is to sound" has this one exception.

**Tests of mine:** when a cue is let go; many calls at once while a thread renders; a replacement within one long piece; the limit in the renderer; a cue at -160; noise that is too loud, and quiet noise that stays as it is; bad rates.

**Not shown:** that `render` never allocates or frees is by reading only. The channels aren't decided here: the level is that of one, and two that iOS adds up would be louder (9b).
**Checked:** type-check of the module with all audio tests; lint, privacy, imports: clean.

#### Review of task 9a at c161da4: CHANGES REQUESTED, round 1 (2026-12-27)
Reviewer: PASS, one low gap in the code, several in the tests. Auditor: 0 critical, 0 high, 1 medium, 2 low. No way was found for a cue above the ceiling, a stopped cue or two cues at once. Both differences from the spec
are accepted: the ceiling is read every 10 ms, and `NightSound` turns down noise that is too loud.
1. **A cue that is overtaken never sounds.** `play` copies the sound before it takes the lock, so one that is on its way at `stopCues` still sounds afterwards. Criterion 2 allowed that; it no longer does. New in the interface:
   `newTurn() -> Int`, taken by the caller when it is asked for a cue, and `@discardableResult play(_:level:turn: Int? = nil) throws -> Int?`. It returns the cue's number, or nil, without a sound, if there was a stop or a newer
   turn since. Without `turn` it takes one on entry. `latestStartedCue: Int?` is the number of the cue that has begun to sound last, for "`play` returns when the cue starts" in 9b.
2. **The second guard for the noise:** no sample above the highest level times `highestCrest`, and for a loop shorter than a second the RMS counts over a real second, with its repetitions.
3. **After a halt** a `NightSound` isn't used again: say so in its comment. 9b makes a new one.

New acceptance tests: `aCueThatWasOvertakenNeverSounds`, `loudMomentsInTheNoiseAreTurnedDown`, `theNoiseFadesInAndOut`; `reductionsFromManyThreadsAllCount` and `theCueIsReportedAsLongAsItSounds` check more.
Logged: that `render` never allocates, locks or frees is by reading (reviewer, auditor, manager) and the thread sanitizer; a check of allocations on an optimized build belongs to 9c (manager).

**For 9b, from the audit:** the check of night, blocked state and stop is one step with the turn. After each halt a new `NightSound` with the *lowered* ceiling, also if `lowerCeiling` comes meanwhile, and without noise after an
interruption or a change. No `play` while no engine renders; a cue that hasn't started in time is stopped before `play` throws. `cuePlaying` covers the whole 100 ms window, and is false after a halt. Decide whether the engine holds
the ceiling to -20 itself. **For 9c:** one path to the output, without a mixer; noise and sounds for the real rate, again after a change; the last reference is let go off the audio thread; a stop within 50 ms includes iOS's buffer.

#### Report for task 9a, round 1 (implementer, 2026-12-27)
**No test has run on this state,** only type-checks.
1. *Turns:* `newTurn`, `play(_:level:turn:)` and `latestStartedCue` as in the review. Two things that the review doesn't say: a turn is good for one cue only, because the number also tells which cue's memory may be freed; and a
   `play` without a turn that throws for its level takes none, so it doesn't end a cue that is on its way. A cue that was stopped before it began, or without samples, never counts as started or as sounding.
2. *Noise:* single moments are cut off at the highest level times `highestCrest`. The RMS counts over a real second, with the repetitions of a shorter loop.
3. *After a halt:* the comment says why a `NightSound` isn't used again.

**Tests of mine:** a turn used twice and wrong turns; a bad level that takes no turn; a new turn that leaves the present cue alone; a cue that was stopped first; a loop of 0.6 s.
**Checked:** type-check of the module with all audio tests; lint, privacy, imports: clean.

#### Review of task 9a at 722d9f5: ACCEPTED (2026-12-27)
All three points of round 1 are closed. Auditor on 0e71f22..722d9f5: 0 critical, 0 high, 0 medium, 0 low. The manager read the change; no second reviewer.
- On the Mac, module of 722d9f5 with the tests of 5cd2a39: 75 of 75 (36 of the night's sound, 39 others). Thread sanitizer on the 36: two runs, no warnings.
- The suites of the owner, the study sound, its limits, the hearing check and its fade (199 tests) passed with the module of c161da4 and were not repeated: since then only the flag `hasBegun` came into the code they use. CI repeats
  them with the next PR.
- Planted faults at c161da4: ceiling ignored, reduction halved, old cue goes on, noise too loud, sum not limited: caught. "No blend at the noise's seam" was not caught; a real click at the seam, planted at 722d9f5, was.
- Planted faults at 722d9f5: `stopCues` forgets turns, an older turn is allowed, peaks of the noise allowed: caught. With the older turn allowed the test run also ended without its summary, probably a crash; not looked into.
- Open: a new turn doesn't end a cue that `play` accepted but that hasn't begun. It sounds until the newer `play` replaces it. Accepted, because one cue at a time still holds; the comment of `newTurn` should say so (implementer, with 9b).

**Also for 9b:** turns start at 0 in each `NightSound`, so a call keeps the object together with its turn; test: a new night begins before an old `play` goes on. The wait for a start has a limit, and ends also when a higher number has
started. A cue without samples never starts.

### Task 9b: a night on the pretend iPhone (handed out 2026-12-27)
**Goal.** `NightSound` plays through the one `AudioOwner`, with the refusals of the contract, and everything that disturbs the night makes it silent. Split from the old 9b, which was too large: microphone and streams are 9b2.

**Interface** (internal, for the acceptance tests)
```swift
final class NightPlayer: Sendable {
    init(owner: AudioOwner)
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws
    func play(signature: SignatureID, level: DBFS) async throws
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS
    func stopCues() async
    func endNight() async
}
```
**Acceptance criteria**
1. *Begin.* Ends the study sound, activates `.night`, and returns once the noise is being rendered. Refuses in this order: `.alreadyRunning` (also while another `beginNight` is still on its way; nothing about that night changes),
   `.hearingCheckNeeded`, `.invalidLevel`. It ends a hearing check that runs, as the brief says. *(Corrected in round 1. Before: it throws and leaves the check alone.)* If it throws, nothing plays, the audio is given back and no night is in progress. It gives up after 4.5 s, also if iOS hangs,
   and nothing of it is heard later. The noise is at most at -30, the ceiling at most at -20, the highest level a check can return.
2. *`.hearingCheckNeeded`:* if no check was answered since the app started; if the outputs have changed since the last answer, with or without a night, also if they are back by now; after `.outputIsGone`, whatever the readings say; after a
   notice that iOS didn't answer in time; and if the outputs after our own activation aren't those of the check. Speaker and receiver count as one device while nothing of ours is active, because our own session switches between
   them. Only an answered check lifts it.
3. *Play.* Refuses in the order `.notRunning`, `.cuesBlocked`, `.invalidLevel`. Returns once its own cue has begun, after 2 s at the latest, otherwise it stops that cue and throws. Checking the night and the block, and handing over the
   cue, are one step. A `play` that a stop, a disturbance, a newer `play`, the end of the night or of its task overtakes throws and is never heard, also not in the next night. An unknown signature throws and changes nothing.
4. *Ceiling.* As the contract says, also while cues are blocked. It holds for the rest of the night.
5. *Disturbances:* outputs changed, an interruption, a services reset, an engine that halts. Before the notice returns, cue and noise are ending, and both are silent after 10 ms of rendered sound. Then cues are blocked and the noise is off
   for the rest of the night, which is still in progress. A notice without a change does nothing. If iOS doesn't tell the outputs within the limits of the owner, that counts as a change.
6. *An engine that stands still for more than 1 s:* its cue never goes on.
7. *End.* Silent at once and all given back, also if a `beginNight` is on its way: that one throws. Returns after 0.8 s at the latest. Harmless without a night. A new night has nothing of the old one: no block, no ceiling, no cue.
8. *The rest.* No study sound and no hearing check during a night. Study sound and hearing check behave as before. No call to the hardware on the main thread, and none while a lock is held.

**Acceptance tests** (manager, `NightPlayerTests`): one group for each criterion, on rendered samples, with hanging calls, notices inside of calls, and calls that meet.

**Out of scope.** Microphone, `events()`, `micLevels()`, the shared conformance suite (9b2 and 10). *Coming back after a disturbance is task 10:* until then cues stay blocked after an interruption too, which is stricter than the contract, and a
night can't begin while iOS refuses the audio. The real iPhone (9c). `AudioServices` doesn't change: nothing in the app can begin a night yet.
**Main risk.** A cue that is handed over just as the block or the end of the night comes, and sounds afterwards.
**Decided.** The night is a claim of the owner, which stays the only place that hears notices and starts engines. How the owner tells the night is the implementer's choice, but the block takes effect on the thread of the notice.
The errors the contract doesn't name (overtaken, too slow, audio in use) stay internal, as with the study sound.
**Rejected.** An observer of its own for the night: two places would decide what a change is, and one could still play. Trusting the caller about the check: after a new start of the app nobody knows whether the output is the same.
Holding the ceiling to the level of the last answer: the contract lets the caller choose, and ws4 plans with it; -20 is enough as a second guard.

#### Report for task 9b (implementer, 2026-12-27)
**No test has run,** neither the manager's nor mine. There was no build turn, so it is only type-checked.
- *The night in the owner:* one record from the call of `beginNight` to its end. Notices disturb it on their own thread, under the owner's lock. `play` looks at night and block and hands the cue over under the same lock.
- *A cue* either begins or is cancelled, decided by one atomic step. So whoever gives a cue up knows for sure whether it was heard. `play` gives up after 1.8 s, to stay within the 2.
- *`.hearingCheckNeeded`:* the owner counts changes of the outputs. A check is valid while the count is the one at the tap. Speaker and receiver are one device, except during a night, where every difference counts.
- *`NightGate`* (new) is silent until the outputs after our own activation are known, and ends a cue after a standstill of more than 1 s. The noise goes on then, and later cues sound.

**Choices the spec leaves open**
1. `.outputIsGone` during a night always disturbs it, also if the outputs look the same (as in the manager's test).
2. A `beginNight` that is refused for the check or a level still ends the study sound: "if it throws, nothing plays". It leaves everything alone for `.alreadyRunning` and while a check runs.
3. A notice without an answer in time needs a new check and disturbs the night, also if a newer reading has found the same outputs. The study sound goes on in that case.

**Tests of mine:** `NightPlayerUnitTests`, and two in `NightSoundUnitTests` for the cue's one step and for dropped cues.
**Not known:** whether iOS names other outputs while no session of ours is active, apart from speaker and receiver. Then every check would be void at once. For the iPhone (9c).
**Checked:** type-check of the module with all audio tests; lint, privacy, imports: clean.

#### Review of task 9b at bce02b5: CHANGES REQUESTED, round 1 (2026-12-27)
Reviewer: not passed, one medium gap, two gaps in the tests. Auditor: 0 critical, 0 high, 2 medium, 3 low. Mac, without `PhoneAudio`: 304 of 305; the thread sanitizer reports no race in the 67 tests of the night. Seven planted faults, all caught:
no block, no silence at a disturbance, "output gone" ignored, no limit at -20, speaker and receiver as two, a late cue not cancelled, a standstill ignored.
1. **A change is a change, also if it is known late or not reported (criteria 2 and 5).** (a) In `compare`, an old answer that proves a change voids the check but doesn't disturb the night that has begun meanwhile. (b) `play` hands a cue over
   while a notice still waits for its answer: it waits for that, within its 1.8 s. (c) `play` also reads the outputs itself, with a limit, before the hand-over: iOS moves the sound before it says so. A change found there disturbs the night, and
   `play` throws `.cuesBlocked`.
2. **The reason of a refusal gets lost (criterion 2).** `playNight` calls `silence`, which sets `isOver`, and so the waiting `beginNight` throws `.cancelled` before the real reason arrives. Caught by `ourOwnActivationMustNotMoveTheSound`.
3. **A night ends a hearing check that runs (criterion 1, corrected).** Criterion and brief contradicted each other, a mistake of the manager's. If an earlier check is still valid, the night begins; otherwise `.hearingCheckNeeded`, and the check is over
   too.
4. **After a standstill the noise stays off too (criterion 6),** until task 10 brings it back: iOS may have frozen the app while the earbuds were taken out. Cues may go on, because `play` looks at the outputs itself.

New acceptance tests: `aLateAnswerDisturbsTheNight`, `noCueBeginsWhileANoticeWaits`, `aNoticeWithoutAChangeOnlyDelaysACue`, `aCueFindsAChangeThatNobodyReported`, `aNightEndsACheckThatRuns`, `aCheckThatNobodyAnsweredEndsWithARefusal`,
`theNoiseStaysOffAfterAStandstill`, `anEngineThatHaltsDuringItsStartIsNoticed`, `lateNewsOfAnOldEngineDoesNothing`, `noCallKeepsTheMainThread` (the pretend iPhone now also counts looks at the outputs).
Confirmed: `.outputIsGone` always disturbs the night; a refused `beginNight` also ends the study sound; a notice without an answer in time disturbs the night and needs a new check.

**Logged, with owner:**
- A call or an alarm that was reported *before* `beginNight` (auditor, medium): if iOS lets our session activate, the night would play over it. Task 10 (implementer) remembers an open interruption and begins blocked and without noise, as the
  contract says, with a way out if its end is never reported. **Until then the night isn't connected to the app.**
- Our own deactivation after the tap may bring a notice that iOS answers late, or other outputs, and void every check. To the safe side, but then no night could begin. Device check in 9c (manager).
- An app that only mixes with ours isn't looked for at night: device check in 9c (manager).

#### Report for task 9b, round 1 (implementer, 2026-12-27)
**No test has run on this state,** only type-checks. PR 49's repairs are merged in a commit of their own (155da86), both changes in `handle` kept.
1. *Changes:* an old answer that proves a change disturbs the night too. `play` reads the outputs before the hand-over, and reads them again as long as any notice waits for its answer. If iOS doesn't tell them within 1 s, it throws and the
   night goes on.
2. *Reason:* a night that fails is taken off the record without `isOver`, so the caller hears the real reason. `isOver` is set only by the end of the night, a cancelled task and a call that has thrown.
3. *Hearing check:* a night ends one that runs or is on its way, also if it is refused then. `.alreadyRunning` changes nothing.
4. *Standstill:* the audio thread cuts off the noise for good, together with the cues. Later cues sound.

**Tests of mine:** a cue without an answer about the outputs, a cue after a standstill, the reason of iOS twenty times, a night that ends a check on its way.
**Checked:** type-check of the module with all audio tests; lint, privacy, imports: clean.

#### Review of task 9b at 97711bf: round 2, small repairs (2026-12-27)
All four points of round 1 are closed (auditor, and the manager by reading). Auditor: 0 critical, 0 high, 0 medium, 3 low. Mac, without `PhoneAudio`: 318 of 318; thread sanitizer: no race in the 79 tests of the night. Six planted faults: five
caught. "A cue doesn't wait for an open notice" was not, because the cue's own look covered it: new test `aCueWaitsForAnOlderAnswer`. Confirmed: if iOS doesn't tell the outputs within 1 s, `play` throws `.tooSlow` and the night goes on.
1. **No hand-over on an old look (criterion 5).** iOS may freeze the app between the answer and the hand-over. In the locked step: look again if the look began 1 s ago or more. Test by the implementer, or by reading if it can't be brought about.
2. **No check while a night is on its way (criterion 8).** `playCheck` refuses if a night is on record. New test: `aCheckDuringABeginIsRefused`.
3. **No begin without its noise (criterion 1).** If the gate was cut off by a standstill before the begin is done, `beginNight` throws.
4. From ws0's review of pull request 49: an unanswered `.outputIsGone` is forgotten if a newer notice gave up first, because `lastReading` is higher by then. Set the flag also if `outputs` is empty.

Accepted (ws0): a check can be refused although nothing changed for it; a second tap works. Accepted (manager): an `endNight` during the clean-up of a failed `beginNight` returns at once; nothing is heard, and the next night waits for the
clean-up.

#### Report for task 9b, round 2 (implementer, 2026-12-27)
**No test has run on this state,** only type-checks. All four repairs are done.
1. *Old look:* `handOver` looks again if its look began 1 s ago or more. **By reading only:** the pretend iPhone can delay an answer, but not the time between the answer and the locked step.
2. *Check:* `playCheck` refuses if a night is on record.
3. *Standstill during the begin:* `beginNight` throws `.silentEngine`. Test: `aStandstillDuringTheBeginRefusesTheNight`.
4. *Lost output:* the flag is also set if `outputs` is empty. **By reading only:** the older notice has to give up after the newer one although its time ends first. Only a delayed thread does that.

**Checked:** type-check of the module with all audio tests; lint, privacy, imports: clean.

#### Review of task 9b at 95715d9: ACCEPTED (2026-12-27)
All four repairs of round 2 are in; the manager read them. Mac, without `PhoneAudio`: 321 of 321; thread sanitizer: no race in the 82 tests of the night. Three planted faults, all caught: an open notice ignored, a check during a begin let in, a
begin without its noise. **Without a test, by reading only:** the hand-over on an old look (repair 1), and an unanswered "output gone" after a newer notice gave up (repair 4). The pretend iPhone can't bring either about.

### Task 8d: a check that stood still never goes on (2026-12-27)
From ws0's audit of pull request 47 (low), and a condition of ws0 before the hearing check is connected.

**Goal.** If the engine or the whole app stands still during a check and then goes on, nothing sounds again: Ryan may have put the phone away.

**Acceptance criteria**
1. Once a check's sound was let out and the engine then didn't ask for it for more than 1 s, the gate itself ends it for good, in the next piece already and without waiting for `watchCheck`. No piece after the gap sounds.
2. `heard()` then throws `.notRunning`, and the audio is off as after every check that ended.
3. The study sound behaves as before.
4. `PhoneAudioError` moves to `AudioHardware.swift`.

**Acceptance tests.** `aCheckThatStoodStillNeverGoesOn(seconds:)` with 3 s and 6 s; `anOlderAnswerLetsNoCheckOutWhileANoticeWaits`, which should pass already. **Out of scope.** The night's cues: task 9 decides for them.
**Main risk.** A short halt when iOS changes the output ends a check that was fine. Then Ryan starts it again; that is the safe side.
**Rejected:** a shorter interval for `watchCheck`: a piece can still be rendered before it looks.

**Review and audit at e812d75 (2026-12-27):** reviewer PASS, auditor: the gate is right. One low finding, about the manager's test: the watcher also ends a check after 1 s now, so a check without the gate's limit would have
passed it. Repaired with `aFrozenCheckIsSilentBeforeAnybodyLooks`, where the watcher stands still too. Planted fault for the next run: a check's gate without its limit.

**ACCEPTED at e812d75 (2026-12-27), tests at 0eb0c09.** Mac, without `PhoneAudio`: 238 of 238. Two planted faults were caught: a check's gate without its limit (only by the new test), and a waiting notice that is ignored.

**For task 9, from ws0's audit of pull request 48 (low, manager):** earbuds that drop and are back before the first reading give two equal readings. For `beginNight`, `.outputIsGone` counts as a change since the check all the
same. Test: both changes before the first reading.

**Logged from the same audit:** `beginNight` must refuse after any change of the outputs since the last completed check, also there and back (task 9, manager). `aStopDuringAStartThatHangs` now reports why a start
failed (acceptance test, this commit).

#### Report for task 8d (implementer, 2026-12-27)
**No test has run.** There was no build turn, so it is only type-checked.
- `SoundGate` can have a longest standstill, which only a check gets: 1 s. If a piece is asked for later than that after the one before, or after the gate was let out, this piece and all after it are silent.
- `heard()` throws `.notRunning` then, and the watcher ends the check. `longestStall` is now 1 s and not 5: the check is over by then anyway, so the audio is free sooner, also if the engine never comes back.
- The study sound's gate has no longest standstill. `PhoneAudioError` is in `AudioHardware.swift`.

**Tests of mine,** on the gate: a gap (over for good, not fading, not kept), an engine that comes too late the first time, a closed gate that may stand still, and a gate without the limit that goes on.

**Checked:** type-check of the module with all audio tests, and of S4; lint: clean.

### Task 7f: the study player never waits without a limit (handed out 2026-12-25, before task 8a)
On the branch `ws2-audio-player`: task 7e with main merged, without the hearing check. After it, the study player goes to main in a pull request of its own,
because the app waits for it (ws0). Task 8a stays on `worktree-ws2-audio` and goes on afterwards, on top of this.

**Goal.** Whatever iOS does, a start or a stop of the study sound comes back soon, and nothing that was given up is heard later.

**Acceptance criteria** (from the brief on main, 2026-12-24, and ws0's rule of 2026-12-25)
1. *`start`* returns or throws within 5 s of its call, on `ContinuousClock`. Everything counts together: the wait for its turn, for headphones, and for any call to iOS that
   hangs, `outputs()` included. If it throws, nothing plays, also no older loop.
2. *Right before any sound* it looks at that clock again: at the opening of the gate, and in the renderer at the first frame that isn't silent. If iOS froze the app in
   between and the 5 s are over, no frame is heard. The same for a loop on its way to other headphones, with its own 2 s.
3. *`stop`* returns within 1 s with the sound off, also while a start or a clean-up hangs in iOS. The clean-up of engine and session follows when iOS answers.
4. *A start that is given up, stopped or overtaken* never plays, also when iOS answers later, and it cleans up only after itself: the loop of a later start stays.
5. *A stop that a new start has overtaken* leaves the new loop alone.
6. *A stop without a loop* calls neither engine nor session, also in a process that never started one. Holds already.
7. *After a hang* the next start works. While iOS still hangs, a start throws within its 5 s.
8. Calls to the hardware stay one after another and off the main thread. All earlier tests pass.

**Acceptance tests.** `StudyLimitTests` (manager), with `hang(in:)` on the pretend iPhone. Run on the Mac against the player of task 7e: those for criteria 1 and 3 fail, as they
should (a start took 8 s and then played), those for 4 (overtaken), 5 and 6 pass.
**Your own tests:** the renderer's look at the clock (criterion 2), directly on the gate; a claim while a start hangs still ends with the claim or an error; a move during a hang.
**Out of scope.** Limits for `claim` and for the night (tasks 8 to 10), `isPlaying`, connecting the player to the app (after the check on the iPhone).
**Main risk.** The clean-up of a call that was given up comes late and hits the next loop: it halts its engine or ends its session.

**Decided**

| Question | Decision | Rejected |
| --- | --- | --- |
| Where the limit sits | At `start` and `stop`: they stop waiting, silence the sound at once and leave the clean-up in the queue | A second queue or a new engine beside the one that hangs: two owners of the session at the same time |
| The order of tasks | 7f before 8a, on its own branch | 8a first: the app would wait longer for the player. 7f on top of the unfinished 8a: the pull request would contain half a hearing check |

#### Report for task 7f (implementer, 2026-12-26)
**How it works**
- All calls that can change something stay on the one queue. Only the callers stop waiting: a start 4.5 s after its call, a stop after 0.8 s, on
  `ContinuousClock`. The block of a start that gave up cleans up after itself when iOS answers, before a later start has its turn.
- *Giving up* is remembered as the number of the start. It and all older ones are over for good; the sound that plays is silenced unless its start is newer.
  The start throws once the fade is over (0.1 s at most).
- *The first look* at the outputs runs on a thread of its own and has 1 s. Then the start gives up with `.tooSlow`. It is still made at the moment of the
  call, so what is lost afterwards still counts.
- *The clock before any sound:* `open` looks at it, and the gate looks at it for every piece until the start is confirmed. After that the loop no longer
  depends on it. A move has its own 2 s. The gate's clock goes on during sleep (man page of `clock_gettime`).

**Checked on the Mac, without `PhoneAudio`** (code as in the commit of this report)
- All audio tests: 157 of 157 twice, once of these next to 8 busy loops. Both suites for the limits are among them.
- The first complete run failed in 2 of my older tests, rightly: a look that hung held up the look of a newer start. Fixed, looks now run side by side.
- 9 planted faults: 8 caught, 3 of them only after I had fixed one thing and added tests. The ninth, `open` without the clock, changes nothing by itself,
  because the gate looks too.
- Optimised (`-O`): 156 of 157, once. `aLateNoticeFromAnOldEngineChangesNothing` fails, as it listens during the fade. That is the test that the manager
  corrected in f28d5eb, on the branch of 8a only.
- Shared 489 and Tools/replay 7 pass. S4 type-checked with this module. Lint, privacy and import checks: clean.

**Not run:** Xcode, the simulator (so also not the tests on the real engine), a Release build, the iPhone. A frozen app is only shown on the gate, with a
time that has passed.
**Known limits**
- An iOS that needs between 1 and 4.5 s to tell the outputs makes a start fail that could still have worked. The look blocks the thread of the call
  meanwhile. Each look that hangs keeps one thread until iOS answers.
- If a start is stopped while iOS hangs, the stop comes back within 1 s, but the start itself only throws at its limit.
- `claim` still waits without a limit (tasks 8 to 10).

#### Review of task 7f at ec50abb (as merged, e9d8a98): CHANGES REQUESTED, round 1 (2026-12-26)
Pull request 45 is a draft; its CI builds with Xcode for the first time. Reviewer: one gap, no way for sound that must not be heard. Auditor: 0 critical, 0 high, 2 medium, 2 low.
1. *Criterion 4: an overtaken start still plays* (auditor, medium). Start A hangs in iOS, B is called, iOS answers: A is let out for a moment, and its `start` even
   succeeds. The manager's test missed it; `anOvertakenStartNeverPlays` now fails for that reason, with `enginesHeard` on the pretend iPhone.
2. *`isPlaying` waits without a limit* (auditor, medium), so questions of ws1's tracker can pile up and take the threads that `stop` needs. It answers within 0.5 s, false if
   iOS doesn't tell the outputs, and never starts a new look while one is out. Test: `askingWhetherItPlaysHoldsUpNoStop`, fails now. The manager was wrong to leave it out of scope.
3. *Criterion 1: the limit of the first look* runs on a clock that stands still while the phone sleeps (reviewer). Use `ContinuousClock`, and never later than the end of the start.
4. *Criterion 1, your own test:* `outputs()` hangs on the queue after the gate has opened. `start` ends in time, it is silent from then on, and nothing comes back. If it is
   simple, let it fade there instead of cutting it off.

| Finding | Decision |
| --- | --- |
| Auditor, low: an engine that stalls without a notice and later goes on sounds again | Logged, not changed. Owner: manager, task 11. No sign yet that iOS does this. Closing the gate after every gap of 0.5 s would end the study sound for good after a mere hiccup. The record of S4 on the iPhone shows whether such gaps happen |
| Auditor, low: the table and the runs in the log are behind | Fixed here. The runs come with the result of CI |
| S4's tests and its Release build aren't part of CI | They need a build turn, before the merge |

#### Report for task 7f, round 1 fixes (implementer, 2026-12-26)
1. *Overtaken starts:* a start is over as soon as a newer one is called, until it has returned. Before, that only held while it waited for headphones. If its
   sound is out already, it fades at once.
2. *`isPlaying`* gives up after 0.4 s with false. All questions share one look at a time and block no thread while they wait. Whoever asks while a look is
   out gets the next one, as the first may have begun before a change. Without a sound on record it answers false without asking iOS.
3. *The first look* is limited to 1 s on `ContinuousClock`, and never goes past the end of the start.
4. *`outputs()` hanging after the gate has opened:* own test. The start throws in time, and nothing comes back once iOS answers. A sound that is being heard at its limit
   fades. If more than 0.1 s passed since the last piece, as after a freeze, nothing comes, not even the fade.

**Checked on the Mac, without `PhoneAudio`** (code as in the commit of this report)
- With 1953b53: all 161 audio tests, once. Before that commit was there or while it came in: once each normally, next to 8 busy loops, and with `-O`, all passed.
- 7 planted faults: 6 caught. The seventh (a question starts its look although one is out) changes nothing that can be seen, because these looks run on a
  serial queue: there is still one at a time, only more blocks that wait.
- Shared: 512. S4 type-checked with this module. Lint, privacy and import checks: clean.

**Not run:** Xcode and the simulator, so also not the tests on the real engine, S4's tests and its Release build. Tools/replay not repeated.
**Known limits:** as in the first report. New: if iOS needs more than 0.4 s to tell the outputs, `isPlaying` says false though the loop plays.

#### Review of task 7f at abc9132, round 1 (2026-12-26): ACCEPTED, once CI is green on the final commit
After the audited abc9132 only acceptance tests and this log changed. At 21a541e, on NC-ws2: S4's tests 23 of 23, and S4 builds as a Release build (unsigned). Manager's run on the Mac without `PhoneAudio`: 161 of 161. CI on e9d8a98: compiled with
Xcode; `followsTheContract` failed, because the pretend iPhone was too slow there (faster since 1953b53). Reviewer: pass, no unmet criterion. Auditor: 0 critical, 0 high, 1 medium, 1 low.

| Finding | Decision |
| --- | --- |
| Auditor, medium: `isPlaying` is false when iOS is slow to tell the outputs, and during a move of up to 2 s. A single false costs a session of Docs or Quizlet its confirmed end, or, when Ryan corrects the subject, the sound | Owner: ws1, told 2026-12-26: ask again after a little more than 2 s before relying on a false. **The player isn't connected to the app before that is settled.** It is ws1's task 6h, after 6g, which is a condition too (ws0). The check on the iPhone is the third. Rejected: only a second look in this module, which doesn't cover a move |
| Reviewer, low: if the audio thread ends a late sound in the instant in which it is confirmed, `isPlaying` says true for a silent loop | Logged. Owner: implementer, with task 8a, which changes the same gate. Microseconds wide, and it is silent, not loud |
| Reviewer: no test of a start that is heard already when a newer one is called | `anOvertakenStartThatIsHeardFallsSilent`, added by the manager |
| Second reviewer, on that test (21a541e): it missed a sound that is silenced only after the new start has looked for the outputs, and could fail by chance on a slow machine | Both fixed by the manager. It fails with each of two planted faults: silenced after the look, never silenced |
| Auditor, low: S4's 10-minute stop trusts `isPlaying` | Logged. S4 is thrown away after the check on the iPhone, and deleted that evening |

#### ws0's review of pull request 45 at 45208a3: CHANGES REQUESTED, round 2 (2026-12-26)
0 critical, 0 high, 1 medium, 1 low. Main is merged since.
1. *Medium: a loop can go on from the speaker while iOS hangs* (ws0's reviewer and auditor). At a notice that the outputs may have changed, the owner asks iOS for them without a limit, and
   silences the loop only after the answer. Confirmed on the pretend iPhone: it plays on for more than 3 s. **Wanted:**
   - If iOS doesn't tell the outputs in time after such a notice, the loop is lost, as if its headphones were gone: silent at once and for good, except under CCR-13. An answer that comes later changes
     nothing about that.
   - In time means 40 ms for a notice with the reason `oldDeviceUnavailable`, in Apple's words "The old device became unavailable (e.g. headphones have been unplugged)"
     (AVAudioSessionTypes.h), and 250 ms for all others, also for a reason that can't be read. So the reason only shortens the limit and is never the only guard.
   - `PhoneAudio` reads the reason and sends `AudioNotice.outputIsGone` for it, with a test of its own.
   - A notice without a real change ends nothing if iOS answers in time.
   - Tests: `aLoopFallsSilentIfItsOutputsStayUnknown` (fails now), `aNoticeWithoutAChangeEndsNothing` (passes and must stay so).
2. *Low: `anOvertakenStartThatIsHeardFallsSilent` depended on a fixed 300 ms.* Fixed by the manager: a thread of its own, and the time of the last sound instead of a pause.

| Question | Decision | Rejected |
| --- | --- | --- |
| Silence first at `oldDeviceUnavailable`, and ask then | No: 40 ms come close to the contract's 50 ms (not within them with the buffer, see round 3: open) and need no way to let the sound out again | Silencing first: a device that isn't the loop's own could go too, and the loop would have to come back by itself |
| 40 ms for every reason | No | A harmless notice, as for a new device, would end the loop whenever iOS is a little slow |

Open, for the check on the iPhone: how long iOS takes to tell the outputs at a real loss. S4 gets this repair before block 2 of the check.

#### Report for task 7f, round 2 fixes (implementer, 2026-12-26)
- *Outputs that iOS doesn't tell:* after a notice the owner waits 250 ms for them, or 40 ms after `outputIsGone`. Without an answer the loop is lost: silent without a fade, as it may be
  the speaker that plays it. From there on it is a loss like any other, so others may get it back under CCR-13, and the same headphones may not.
- A late answer is thrown away. If a newer look has told the outputs meanwhile, that one counts, and nothing is lost.
- A start whose sound isn't out yet isn't ended by this: it looks at the outputs itself before it lets anything out.
- *`PhoneAudio`* sends `outputIsGone` only for the reason `oldDeviceUnavailable`. Any other reason, an unreadable one or none is `outputsMayHaveChanged`.

**Checked on the Mac, without `PhoneAudio`** (code as in the commit of this report)
- All audio tests: 167 of 167, once. Before I put a limit on two waits in my tests: once each normally, next to 8 busy loops, and with `-O`, all passed.
- 5 planted faults: all caught. Two of them first made my own test wait forever, hence that limit.
- S4 and the tests of `PhoneAudio` type-checked. Lint, privacy and import checks: clean.

**Not run:** Xcode and the simulator, so also not `theReasonOfARouteChangeIsRead`, my test for the part in `PhoneAudio`. Shared and Tools/replay not repeated.
**For the manager:** `noticesArriveAtOnce` in `PhoneAudioTests` still expects `outputsMayHaveChanged` for `oldDeviceUnavailable`. That contradicts this round, and will fail in CI.
**Known limits:** the 40 ms include the way to another thread and back. On a very busy iPhone a harmless `oldDeviceUnavailable`, for a device that isn't the loop's own, could end the loop.

#### Review of task 7f at 9df96e5: CHANGES REQUESTED, round 3, the last (2026-12-26)
ws0's two points are met for a loop that is out. Auditor: 0 critical, 0 high, 0 medium, 4 low. The reviewer found the auditor's first point too, and calls it a narrow medium.
1. *An answer from before the notice lets the sound out to the speaker.* A start's look has read "earbuds" and comes back late. Meanwhile they drop, and the notice gets no answer in
   time. That leaves no trace, because no sound is out yet. Then the old answer opens the gate, and if iOS hangs once more, the sound goes on up to the limit of the start. New with round 2, which drops
   the late answer. **Wanted:** a notice without an answer in time makes every reading that began before it count for nothing, whether a sound is out or not, also in a wait for headphones and in a move.
   Test: `anAnswerFromBeforeTheNoticeLetsNothingOut`, fails now. The implementer's own test: the same in a move.
2. *S4 measures what the pretend iPhone can't:* its record says for each output notice how many ms a reading of the outputs takes, started on another thread while the handler waits for it, at most 1 s.

| Finding | Decision |
| --- | --- |
| Reviewer and auditor: perhaps iOS holds a lock while it reports a change. Then no other thread gets an answer before the handler returns, and each harmless notice ends the loop | No evidence for it. Point 2 measures it, and the check on the iPhone gets a step with a harmless notice. **The player isn't connected before that.** If it is so: read on the thread of the notice, and let another one watch the time |
| Auditor: 40 ms and one buffer are more than 50 ms, and other reasons have 250 ms | **Open, not allowed by the contract** (ws0, 2026-12-27). It doesn't hold up pull request 45, but is settled before the player is connected (ws0's task 14c). S4 measures on the iPhone, also locked, how long iOS needs to tell the outputs, and how long its buffers are. After `oldDeviceUnavailable`, the limit and the longest buffer must then fit into 50 ms. If they can't, or if 250 ms stay for the other reasons: a change request, which only Ryan can approve. The manager sends ws0 the numbers and a proposal |
| Reviewer: a start that waits for its turn doesn't notice a loss without an answer, if the same earbuds are back by then | Solved with point 1, or the comment at `startStudy` says so. It plays in the earbuds, not from the speaker |
| Both: `aNoticeWithoutAChangeEndsNothing` can fail by chance | Fixed by the manager: once instead of 20 times for `outputIsGone` |

#### Report for task 7f, round 3 (implementer, 2026-12-27)
- *Outdated answers:* a notice without an answer in time now makes every reading that began before it count for nothing, whether a sound is out or not. The outputs are unknown until a newer
  reading, and nothing is let out before that. In a wait for headphones and in a move, the headphones must then stay for the whole 0.5 s again.
- *Losses:* the outputs from before the notice are kept for one purpose, to compare them with the next reading. Without that, a start on its way could go on in other headphones than it was
  called for.
- *A start on its way* looks again. With the same headphones it goes on, even if they were gone for a moment (the comment at `loseOutputs` says so). With others it is cancelled.
- *S4:* each row of an output notice ends with "outputs read elsewhere in 3.1 ms", or "outputs not read elsewhere within 1000 ms". The reading comes first in S4's handler, so the time of the row
  is later by that much. `PhoneAudio`'s own handler has run before it.
- The comment at `longestDoubt` no longer promises 50 ms. `StudyLimitUnitTests` wait for free threads.

**Checked on the Mac, without `PhoneAudio`** (code as in the commit of this report)
- All audio tests: 171 of 171, once each normally, next to 8 busy loops, and with `-O`.
- 5 planted faults: all caught. The first version of my move test passed without the repair, so I rewrote it, and added one for the 0.5 s.
- S4 and all audio tests type-checked. S4's timing function ran by itself on the Mac: 57.5 ms for a reading of 50 ms, and no answer when a lock was held.
- Lint, privacy and import checks: clean.

**Not run:** Xcode and the simulator, so also not S4's tests, with two new ones: `theReadingInANoticeIsTimed`, `eachOutputNoticeSaysHowLongTheReadingTook`. Shared and Tools/replay not repeated.
**Known limits**
- A start whose own first look began before such a notice is cancelled, even if its headphones never went.
- If iOS holds a lock while it reports, S4's handler holds up the notices after it by up to 1 s each. That is S4 only.

#### Review of task 7f at 53c2e74: the player passed review and audit (2026-12-27)
Reviewer: pass; no way left for sound to come from the speaker, and `doubted` can't stay set. Auditor: 0 critical, 0 high, 1 medium, 2 low, none in the player.

| Finding | Decision |
| --- | --- |
| Auditor, medium, and reviewer: S4's clock starts only after the player has waited for the same outputs, so iOS looks faster than it is | Task 7g, before the check on the iPhone |
| Auditor, low: S4 can stand still if iOS hangs, on the notice's thread and the main thread | The first in 7g. For the second a line in the session sheet: close S4 |
| Auditor, low: the sheet allowed the harmless notice with an older S4 | Fixed: the whole check needs S4 of task 7g |
| Reviewer, low to medium: a notice without an answer in time, during the first look of a start, counts as a loss although nothing went. The start is refused, and a loop that played ends too | Logged. Owner: implementer, with task 8a. It fails silently and the next start works; it takes a slow iOS and a notice at the same moment. If 7g shows that iOS is often that slow: before the player is connected |
| Reviewer, low: the same in the last look of a direct start | The same |

### Task 7g: S4 measures from the notice on (handed out 2026-12-27)
On `ws2-audio-player`, S4 only. **Goal.** The record shows whether 40 ms and 250 ms are enough on a real iPhone, and whether a lock in iOS makes the player's reading wait.

**Acceptance criteria**
1. An observer that is registered before the player exists notes the moment of each output notice, and does nothing else: it never waits and asks iOS nothing.
2. The row of that notice gives two times: from that moment until S4's own reading begins (the share of `PhoneAudio` and the player), and S4's own reading, as now.
   Two notices close together don't mix up their times. If the moment is missing, the row says so.
3. If S4's reading gets no answer within 1 s, a row with both times is written before anything else asks iOS.
4. No comment claims that nothing has read the outputs before. S4 still writes no names, ids or clock times.
5. The player and its tests don't change.

**Tests.** The implementer's, without a real notice: two notices close together; a missing moment; a reading that hangs, whose row is there while it still hangs.
**Out of scope.** Time limits on S4's main thread. **Main risk.** iOS might call the observers in another order; then the first time is near 0 although the player was slow. The check compares it
with whether the loop stopped.
**Rejected:** S4's waiting observer in front of the player's, which would delay the silence by up to 1 s.

#### Report for task 7g (implementer, 2026-12-27)
- *The moment:* `NoticeMoments` is made in `S4.prepare` before the player. It only notes the time of each output notice. It never waits, and asks iOS nothing.
- *The row* ends with "<n> ms after the notice, outputs read elsewhere in <n> ms". The first number runs until S4's own reading begins. If the moment is missing: "moment of the notice missing".
- *Two notices close together* are told apart by the notice object itself, which every observer gets from the notification center. If the observers are called in the wrong order, the row says
  that the moment is missing.
- *No answer within 1 s:* the row says "outputs not read elsewhere within 1000 ms". That handler asks iOS nothing more, so this row has the reason and both times, but not the outputs.
- The comment that nothing had read the outputs before is gone. The player and its tests are unchanged.

**Checked**
- On the Mac, before the new rule about build copies, with a stand-in for `AVAudioSession`: 26 of 26 of S4's tests, three times. All but `theAppUsesThePlayerOfTheModule`, which needs the module.
- After that I rewrote `twoNoticesKeepTheirTimes`, because its first version could hardly notice swapped times. **The new version has only been type-checked, never run.**
- 4 planted faults, before that rewrite. Two were noticed: asking iOS again before the row of a hang (the test then hung), and counting the reading in the first time. For the two that swap
  the times I have no clear result.
- S4 and its tests type-check. Lint, privacy and import checks: clean.

**Not run:** Xcode, the simulator and the Release build. So it isn't shown yet that iOS hands every observer the same notice object, as the Mac does; if not, every row would say that the moment
is missing, and `aRowHasTheShareOfThePlayerAndTheReading` fails on the simulator.

#### Review of task 7g at be3f960: CHANGES REQUESTED, round 1 (2026-12-27)
Reviewer: pass, all five criteria met. Auditor: 0 critical, 0 high, 1 medium, 4 low; no privacy finding.
1. *After a successful reading S4 asks iOS for the outputs once more, without a limit* (auditor, low). If that hangs, the player hears of the next loss late. Let the timed reading give the outputs
   for the row too, so that the handler asks iOS only once.
2. *Test:* the row of a reading that hangs must hold no outputs (reviewer): today the test would pass if S4 asked iOS again before writing it.

| Finding | Decision |
| --- | --- |
| Auditor, medium: no sure step measures a real loss on a locked iPhone | Fixed in the session sheet: block 2 unlocked and locked |
| Auditor and reviewer, low: how to read the two times, S4 holding up the next notice, a check at the beginning that the measurement works, the buffer is only the reported one | Fixed in the session sheet |
| Reviewer, low: time limits in tests may fail on a busy machine; two comments say more than Apple promises | Logged, not changed: throwaway app, and the rows show a missing moment |

#### Report for task 7g, round 1 (implementer, 2026-12-27)
- *One question to iOS per output notice:* the timed reading now returns the outputs, and the row uses them. `text(for:)` asks iOS nothing any more.
- `aReadingThatHangsHasItsRowMeanwhile` now checks that the row has only the reason and the two times, and no outputs.
- `aRowHasTheShareOfThePlayerAndTheReading` also checks that the outputs in the row are those of the timed reading, and that there was only one such reading.

**Checked:** S4 and its tests type-check, also with the optimiser. Lint, privacy and import checks: clean.
**Not run:** all of S4's tests in this state. No planted faults this time.

#### Task 7g at 8a8325e: ACCEPTED (2026-12-27)
- Both points are done; the manager read the difference. S4 asks iOS once per output notice.
- S4's tests on NC-ws2: 27 of 27. Two planted faults that mix up the moments of two notices (the newest, the oldest) were both caught by `twoNoticesKeepTheirTimes`, in the cases expected.
- Signed Release build: succeeded, signature valid. Not on the iPhone yet: that needs Ryan's OK.
- Open until the check on the iPhone: whether iOS calls the observers in this order there, and gives all of them the same notice.
- After the player's audit at 53c2e74 only S4 and docs changed. No new audit of 8a8325e: it is the repair of an audit finding in a throwaway app. The final commit of pull request 45 is reviewed and audited by ws0.

#### CI at be3f960: `followsTheContract` failed, a fault of the acceptance test (2026-12-27)
- Everything else that ran passed; app tests and builds were skipped because of it. No call of the player was too slow: three times it was the listening, `playingSignatures`, over the suite's 3 s.
- Likely cause, from the code: the first listening also makes all nine sounds to compare with, and the three groups that failed are the first that listen, on a machine where other suites hold the processor.
- Repair (manager): the sounds are made before, and the test waits for free threads like `StudyLimitTests`. The suite's 3 s stay. Type-checked and linted; whether it was the cause, the next CI run shows.

#### CI at 9502984: `followsTheContract` passes, one stop took 1.11 s (2026-12-27)
- `aStopEndsInTime(.deactivate)`: the player gives up after 0.8 s, and the test went on 0.31 s later. `StudySoundTests` ran at the same time in the same process. Read from the code and the times in CI's log, not measured.
- Repair (manager): both suites are now in `StudyPlayerSuites` and run one after the other. For the rules of 1 s and 5 s, a timer beside the call measures how late the machine wakes; only that is allowed on top, up to 1 s.
- **Rejected:** a longer limit in the test, which would also let a slower player pass; repeating a failed test, which hides the same.
- Still without that allowance: the limits after a notice (150 and 500 ms) and the one answer within 40 ms. If one of them fails on CI, the machine is the first suspect, but it has to be shown.

#### Pull request 45 merged into main (2026-12-27)
CI green in all jobs at eaaaf8f. ws0: review passed, audit 0 critical, 0 high, 0 medium, 2 low, on eaaaf8f. Main at 4d89fc3 has the same content, so that audit is also the one after the merge.

| ws0's point, all low | Decision |
| --- | --- |
| The timer for the machine's delay runs on Swift's threads, which a faulty player could block | Fixed (manager): a thread of its own |
| `AudioHardware` says that `outputs` can't block | Implementer, with 8a: correct the comment before anything else calls it |
| No test for a notice without an answer during a start's first look | Manager's test, with 8a. Expected then: the start looks again. The same headphones: it plays. Others, or no answer: it throws, nothing is heard, `isPlaying` is false. Until 8a it always throws. "Fails silently" in the review of 53c2e74 means just that: it throws, and nothing is heard |
| After a notice without an answer, the 2 s of invariant 8 count from the end of the limit, so up to 2.25 s after the change | Implementer: count from the arrival of the notice. **Before the player is connected**, together with the 50 ms |
| No allowance for a slow machine in the limits after a notice | Known, see above |

**Before the player is connected, all of these:** the check on the iPhone, ws1's 6g and 6h, the 50 ms, the 2 s from the arrival of the notice.

### Task 3b: S2 shows that a night runs and is saved (handed out 2026-12-23)

**Why.** After the evening test of 2026-12-23 the iPhone held no file of any night. Found without the iPhone:
- The place was right: the app's own storage could be listed, and it had no `Application Support` folder at all. The code writes to `Nights` in there.
- Every successful start writes a row at once, by the same path as in the tests. A failed write is shown in red, during a night and after it (tested).
- A start that fails leaves no file, but it shows a message and no "End the night".
- Not covered by any test: the app's real folder. All tests use a folder of their own.

**Confirmed by Ryan (to ws0):** no night was started. "Start the check" and "Start" are easy to mix up. S2 did what it should.

**Acceptance criteria**
1. During a night the screen shows, read from the file on disk and not from memory: "Saved: <n> rows, last one <s> s ago", red if nothing was added for 15 s.
   Without a night: "Nights saved on this iPhone: <n>".
2. After a completed check the screen says that no night runs yet, and that "Start the night" begins it. That is the button's new name.
3. A test on NC-ws2 with the app's real folder and pretend sound: a start leaves a file, and the screen's values come from it. It removes only its own file.
4. Nothing else changes: noise, tones, limits and file format as accepted at 32f91d9. All tests pass, no warnings.

**Tests:** unit tests for 1 and 2 (rows that grow, a file that stops growing, no file, several nights), and the one in 3.
**Out of scope:** the sound, the limits, sharing or deleting nights on the screen, S4.
**Main risk:** reading the file disturbs the writing or the main thread during a night. A night's file has several hundred thousand rows by the
morning, so don't read all of it each time. Second risk: the screen reports a night as saved from memory although the file is missing.

**Then with Ryan:** one start of two minutes with the phone locked, and the file is read. Only after that the evening test again, with the files read after its first round.

#### Report for task 3b (implementer, 2026-12-23)
1. *Saved line.* `NightReader` (new) reads the file back once a second, on a queue of its own, and only what is new since the last look. Only whole
   rows count. The age is that of the last row on disk; if the clock is set back, at least the time since the file last changed. Red from 15 s on,
   also without a file. As rows are written every 5 s, an age of 0 to about 6 s is normal. Without levels from the microphone it turns red too.
   Without a night: the number of night files that aren't empty, or "unknown" if the folder can't be read.
2. *After a check* the screen says in orange, right under the result: "No night runs yet. "Start the night" below begins it." It stays until a night
   or a new check starts. The button is called "Start the night".
3. *The app's real folder:* a start leaves a file there, and the line follows a row that the test adds to the file by hand. Only its own file is
   removed; after the tests the app showed 0 nights.
4. Noise, tones, limits and file format are unchanged. New during a night: one small read a second, also while the iPhone is locked.

- NC-ws2: 86 of 86 tests passed, twice, no warnings. That count includes `filesHaveTheDefaultProtection`, which only runs on an iPhone. Release build
  for the simulator without warnings.
- On the Mac: the 74 tests that need no phone passed. 13 planted faults, all caught; one got through at first, and a stricter test shows it now.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off.
- Seen on NC-ws2: only the first screen. **Not seen, only tested through their texts:** the screen after a check and during a night, and the red.
- **Not run:** anything on the iPhone.

#### Report for task 3b, round 1 fixes (implementer, 2026-12-23)
1. The orange line is gone after a refused start, and a new check brings it back. *Not quite as asked:* a completed check shows a message itself
   ("Check done. ..."), so "nil while a message is shown" would hide the line always. It shows with exactly that message, and with no other.
2. `onlyNewRowsAreRead`: early bytes changed at the same length, one row added, and the count grows by one.

- NC-ws2: 87 tests, no failure and no warnings, in one run; the one for the iPhone is skipped there. On the Mac: 75 passed, and 3 planted faults
  caught: the line after a refusal, the line never shown, and the whole file read each time.
- Lint, privacy and import checks: clean. Build files deleted, NC-ws2 off. **Not run:** a Release build of this commit, anything on the iPhone.

### Task 7c3: S4, the music briefly lowered

**Goal.** Ryan can compare D14's two ways on one evening, and we know whether iOS lowers music only briefly on a locked phone.

**Acceptance criteria**
1. *Two more ways to start,* by button and in Shortcuts. In both, one pass of the signature (at most 12 s) sounds every 60 s, with silence in
   between, at the chosen level. The music is lowered only from just before the pass until just after it.
   - "Lower, way A": `.duckOthers` is added and removed on the active session.
   - "Lower, way B": each time stop the engine, deactivate, set the category with or without `.duckOthers`, activate, new engine. Without a wait.
2. S4 sets the option itself; `PhoneAudio` stays unchanged. Our own changes of category don't end the run. If way B's activation fails, the run ends,
   silent, and the session is inactive, so the music isn't left low.
3. *Every end gives the music back:* stop, limit, loss, call, reset and failure all deactivate the session.
4. Rows: each change with its result and how long it took, route reasons, configuration changes, and the gap between passes as measured.
5. 7c's criteria 2 and 3 hold: never from the iPhone's speaker, 10 minutes at most, nothing starts by itself after an end.
6. *From the audit and review of 7c2,* for the ways that exist already too:
   a. A first engine that fails after a successful activation gets a new one like any later one. A refused first activation still ends the run.
   b. The 0.5 s of steady headphones also count from the start of the present engine, so that a second halt still finds the run silent.
   c. An engine that halts during its extra second ends that second: halted and deactivated at once, also without a timer. Otherwise the music
      could stay low on a phone that suspends the app.
   d. Tests for a, b and c, and for a new start, a reset, and the end of the 15 s while a new engine is due.
7. Tests for 2, 3 and 5 on pretend hardware; no warnings; privacy, imports, lint.

**Out of scope.** Pausing other apps (`.interruptSpokenAudioAndMixWithOthers`), and any change in `Packages/`.
**Main risk.** The music stays low, or way B is suspended or refused on a locked phone.

**The measuring** (manager and Ryan; case letters from task 7c)

| Case | Do | Write down |
| --- | --- | --- |
| A1 | AirPods last used by the iPad, iPad silent: start. iPhone unlocked, then locked | Output type before activation, after it, and 0.5, 1, 3 and 10 s later. Where is it heard? |
| A2 | The same while the iPad plays a video | The same. Does the video stop? |
| A3 | A1 with activation only, then with digital silence | Which of them makes the AirPods switch, and how fast? Sets D13's wait, also if neither does |
| A4 | Sound plays from the iPhone in the AirPods; start a video on the iPad. iPhone unlocked, then locked | Which notice, how late? Is anything heard from the speaker before the app is silent? |
| B1 | During an answered call: start | Does activation fail? Is sound rendered? Is it heard, also by the other side? |
| B2 | While the phone rings: start | The same |
| B3 | Sound plays, a call is answered, then hung up | Interruption seen? Does it stay silent? |
| C1 | Sound plays; start Spotify, then Apple Music, and change tracks | Does the engine report a configuration change with the same outputs? Then the study sound would end unseen |
| C2 | Sound plays, iPhone locked, with and without music | The buffer length that iOS grants. With the fade, a stop must be over within 50 ms; settle it before tasks 8 to 10 |
| E1 | Spotify at normal volume: the sound at -14, -9, -5, 0. Clearly audible? Distorted? | The first level that is clearly audible (D14) |
| E2 | Only if E1 finds no level, or Ryan wants to compare. Spotify: way A, then way B, 5 passes each on a locked iPhone. Then Apple Music and a podcast | Does the music get lower, and does it come back each time? Any gap, pause or refusal? Is the end of the sound cut off? Does the music ever stay low on the locked iPhone? In way B, does the sound have the right pitch? Which does Ryan prefer, E1 or E2? |
| E3 | Close S4 in the app switcher while the music is low | Does the music come back? |
| D1 | Sound plays in one pair of headphones; switch to another | Notices and their order, how long it takes, whether the speaker shows up in between, whether the engine reports a configuration change |

**`isPlaying` may count as "it is heard" only if** A4 and B1 to B3 never give true without sound in the AirPods. Otherwise the case is named in the
log and in the contract text, through ws0, and ws1 goes on treating it as unproven.

#### Report for task 7c3 (implementer, 2026-12-23)
**How it works**
- S4 changes the session through a small interface of its own (`MusicSession.swift`). `PhoneAudio` is unchanged and only starts and halts the engines
  in between: its `activate` would always remove `.duckOthers`, and its `deactivate` hides errors.
- The first pass comes once the headphones are steady, the next ones 60 s after the start of the last. The app's timer looks every 0.1 s, so the
  music comes back up to 0.1 s after the pass, and the measured gap is that exact too.
- *Way B* may lose the headphones for up to 2 s after each switch without ending the run. The voice is closed meanwhile and opens only in the same
  headphones. During a pass a loss counts at once, as before.
- A failed change ends the run, in both ways. Only way B's deactivation may fail: the row says so, and the activation after it decides.
- Every end deactivates. If that fails: option off, and a second try. A new start also deactivates first, if the run before was still active.
- A pass that isn't over 13 s after its start ends the run, so that the music can't stay low.
- After a change of outputs the music may stay low for the extra second of 7c2.
- *Criterion 6:* a, b and c as asked. The extra second is left out if no engine runs.

**Checked**
- On NC-ws2: 51 tests, all passed in three separate runs, no warnings. The Release build succeeds without warnings and lists six actions, none of
  which opens the app. The app was opened once: all buttons fit. Nothing was started in it.
- Two of the tests use the real session and `PhoneAudio`, with digital silence: the option goes on and off on the active session, and in way B an
  engine starts and asks for sound after each switch.
- 18 planted faults on the Mac, all caught. Lint, privacy and import checks: clean. NC-ws2 is off, build output deleted.

**Not run:** Shortcuts, a run started in the app by hand, anything audible, anything on the iPhone.

**For the measuring**
- *Way A may give the music back late or not at all:* Apple's header says that other audio stays lowered for as long as the session is active, and that
  the session must be deactivated to restore it (AVAudioSessionTypes.h, DuckOthers). E2 shows it. A stop always deactivates.
- *Way B on a locked phone:* for a moment there is neither an engine nor an active session. The app asks for no extra background time then, so that
  E2 shows what iOS does. Only the first 17 s after a start are covered. So count passes from the second on.

#### Report for task 7c3, round 1 fixes (implementer, 2026-12-23)
1. *A halt by our own change* brings a new, silent engine 0.3 s later and a sound for its rate: while no pass sounds, up to 2 s after the change, at
   most 5 times in a run together with those of the wait. The session is switched before that engine starts, so that the change can't halt it too.
   - **A pass now begins only 0.5 s after the last change, new engine or return of the headphones.** Without that, a halt just after the lowering would
     hit a pass that sounds already and end the run. So the music is low for about 0.5 s before each pass. Way B's steps themselves still follow each
     other without a wait. The lowering starts 0.5 s earlier, so passes stay 60 s apart.
   - New limit: if a pass hasn't begun 10 s after the lowering, the run ends, so that the music can't stay low.
   - For a new engine `PhoneAudio` activates the session itself, as only that tells it the new rate. It removes the option for a moment, so in that
     case the music may briefly get louder. The rows show it.
2. *Way B* looks whether the run goes on after the deactivation, before the activation and after it. The 10 minutes count there too.
3. The test waits until the sound is stored (`isSoundReady`), and so do the new ones.

- On the Mac with `swiftc`: 58 of 58 tests passed, three times in a row. This leaves out the two tests with the real session, `PhoneAudio` and the
  screen. The whole app was type-checked against the simulator SDK, without warnings.
- 18 planted faults, all caught. Three got through at first; two new tests and a stricter one now show them.
- Lint, privacy and import checks: clean.
- **Not run: anything with xcodebuild or on the simulator,** as ws1 has the build turn: the tests in the app, those with the real session, and the
  Release build.

*For the measuring:* the first 17 s after a start are still covered by background time. A pass that began late shows as more than 60 s after the last began.

#### Report for task 7c3, round 2 fixes (implementer, 2026-12-23)
1. `restartBetweenPasses` renews `returnsBy` and `changedAt` together: before its switch, just before the engine starts, and after. The normal change
   of way B now also renews both just before its engine starts. Tests: headphones that go at every deactivation, with one halt; a halt so late that
   the new engine comes after the first 2 s; activations that take over 2 s, with two halts.
2. It looks whether the run goes on just before it activates. Test, in both ways: a call and a stop there; no activation and no engine follow.

- On the Mac with `swiftc`: 62 of 62 tests passed, three times in a row, without the two with the real session. The whole app was type-checked
  against the simulator SDK, without warnings.
- Planted faults: 5 for these changes, all caught, among them `returnsBy` as it was at b3c6b17. One got through at first; the test with the late
  halt shows it now. A sixth got through because it changes nothing: `returnsBy` is renewed again right after the engine start.
- Lint, privacy and import checks: clean.
- **Not run on this commit: anything with xcodebuild or on the simulator** (ws1 has the build turn), nor anything on the iPhone.

#### Report for task 7c2 (implementer, 2026-12-23)
1. *A halt in the silent wait* brings a new activation and a new engine, up to 5 times within the 15 s, also in the mode "with silence". The sound
   for the old rate is dropped at the halt, so nothing can be let through until the new one is ready. A call in the middle of it ends the run.
2. *After a change of outputs* the muted engine runs on for a second. A stop, a call, a reset or a new start ends that second at once. The
   app's own timer ends it, every 0.1 s, so it may take a little longer.
3. *Samples:* one row each, "at 0.5 s: ...", with "LATE" from 0.3 s of delay on. They also come after a run that ended early.
4. The list works on a copy of the rows. New text on the screen.
5. The scheme runs Release, and the first row of a run names the build. Tests still use Debug.
6. All the tests asked for, and more.

- On NC-ws2: 28 tests, all passed in both runs of the final code, no warnings. The Release build for the simulator succeeds, also without warnings.
- 13 planted faults on the Mac, all caught. Two got through at first; the test for the old sample rate is stronger now.
- Lint, privacy and import checks: clean. NC-ws2 is off, build output deleted.
- **Not run:** the app by hand, deleting the record while the list is on the screen, Shortcuts, `PhoneAudio` inside this app, anything on the iPhone.

*For the measuring:* a row "engine halted while silent, new engine 1 of 5" answers whether the switch stops the engine. The rows after it show the
new sample rate and outputs.

#### Report for task 7c2, round 1 fixes (implementer, 2026-12-23)
1. *Steady headphones.* The sound goes on only once the same headphones have been there for 0.5 s without a break. A halt in that time brings a new
   engine. A new row, "headphones there, <type>", marks when they were first seen, by a notice or by the timer. So the sound starts at least 0.5 s
   after that row, also with headphones that were there all along.
2. *A new engine* comes 0.3 s after the halt or the failure (the timer looks every 0.1 s). A failed activation or engine counts as one of the 5; row:
   "engine 1 failed while silent, new engine 2 of 5". After the fifth: "END engine 5 failed". The very first engine isn't tried again: a
   refused first activation is the answer that case B1 asks for.
3. *No sound for an old engine* no longer ends the run.
4. *A halt counts only* from the run's own engine, from just before its start on.
5. `aLossIsSilentAtOnceAndForGood` checks the hardware for a call, a reset and a halted engine before the clock moves.

- On the Mac with `swiftc`: 36 of 36 tests passed, three times in a row. This leaves out `PhoneAudio` and the app's screen, actions and notices.
  The whole app was type-checked against the simulator SDK, Debug and optimized, without warnings.
- 13 planted faults, all caught. Two got through at first, so there is one more test and one stricter one.
- Lint, privacy and import checks: clean.
- **Not run: anything with xcodebuild or on the simulator,** as ws1 has the build turn. Neither the tests in the app nor the Release build.

#### Report for task 7c (implementer, 2026-12-23)
The app is in `Spikes/S4-study-audio/`. It compiles seven of our files by reference, `PhoneAudio` among them, and NightcueCore as a local
package. No plan was needed: everything in the criteria works with our files.

**How it behaves**
- The engine plays digital silence from the start. The signature (always the first) is let through only while no output is one of the phone's
  own. Any later change of outputs mutes it for good, with exact zeros from the next buffer on and no fade. Only a stop fades.
- The 10 minutes are checked for every buffer against a clock that goes on while the phone sleeps. No timer is needed for that.
- Activation only and silence end after 15 s, with headphones too. The sound without headphones also ends then.
- The action "activation only" stays running for 11 s, so that the app is awake for the last sample. The others return at once. The app also
  asks for background time for 17 s.
- Actions use the level that was last chosen in the app, -14 if none was.
- Rows come from the app's own observers too, because `PhoneAudio` drops the reasons.

**Checked**
- On NC-ws2: it builds without warnings, and all 16 tests passed, in two runs. The built app lists the four actions, none of them opening the app.
- 11 planted faults, on the Mac: 10 caught. The other lets a run that has ended open again; it stays silent, because its voice is muted for good.
- Lint (also on `Spikes`), privacy and import checks: clean. No team in any file. NC-ws2 is off, build output deleted.

**Not run:** the app was never started by hand, and no action was run from Shortcuts. The tests use pretend hardware, so `PhoneAudio` hasn't played
inside this app. Nothing on the iPhone.

**For the measuring**
- If the switch from the speaker to AirPods changes the sample rate or the channel count, the engine stops itself (AVAudioEngine.h), and the run
  ends with "engine halted" before anything is heard. For D13 that is a result: a start would then need a new engine after the switch.
- "locked" means that protected files can't be read. Not checked: how soon after the lock iOS says so, and that it does without a passcode. So
  wait for the row "iPhone locked" before the locked cases.
- 0 dBFS is as loud as the signature gets: start it with the iPhone's volume low.
- "faded, n ms" after a stop is the time until the engine had rendered the fade. What is still in the output's buffer comes on top (C2).

### Task 7d: headphones only, `isPlaying`, and what 7b left open (to be written after 7c)
- Clearly audible over music: the level, or the briefly lowered music, as chosen by Ryan's ears (D14), and the level without music.
- CCR-13: the loop goes on in other headphones.
- D13, with the wait that 7c shows to be needed, and with a list of the output types that count as headphones: not AirPlay, HDMI or a car.
- `isPlaying`: also checks that sound is still rendered, and reads the outputs again.
- Each `play` gets a number, which its `engineHalted` carries; the owner ignores an older one (review 1, audit 3).
- An engine whose connection fails is kept for a second too (review 2).
- A test of the owner together with `PhoneAudio`, silent: a posted loss halts the engine, and a new start plays.

### Task 7b: the real hardware

**Goal.** `AudioHardware` on AVAudioSession and AVAudioEngine, for the study sound. The rules stay in task 7's owner.

**Acceptance criteria**
1. `final class PhoneAudio: AudioHardware` with `init(notifications: NotificationCenter = .default)`. The only file that touches
   AVAudioSession or AVAudioEngine. Making it touches nothing.
2. *Session.* `activate(.study)`: `.playback`, `.mixWithOthers`, no ducking, 10 ms buffers asked for (a refusal doesn't stop the start). Returns the
   session's sample rate. Other uses throw until tasks 8 and 9.
3. *Notices* arrive on the thread that posts them, before the post returns: route changes, interruptions (one that can't be read counts as a
   beginning), services lost or reset, and a configuration change of the engine as `engineHalted`.
4. *`engineHalted` only for the engine that plays now.* Never for a halt on purpose, also not late, and never for an older engine.
5. *Engine.* A new one for each `play`. After `halt()` returns, `render` is never called again and is let go of, not on the audio thread. No engine
   is freed inside its own configuration notice: it can deadlock.
6. *Channels.* The level is the sum of all output channels (rule 3), for 1, 2 and more channels. Nothing is allocated and nothing waits in the
   render block.
7. No Now Playing info and no remote commands. The names of the built-in outputs fit `AudioOutput.isBuiltIn`.
8. Features tests, privacy and import checks and lint pass, without compiler warnings.

**Acceptance tests** (manager): `PhoneAudioTests`, 7 tests, on the simulator; they play only digital silence. They compile, but no code has
passed them yet. **By the implementer,** because they need the inside: `channelsShareTheLevel` (rendered offline, criterion 6),
`onlyThePlayingEngineReportsItsHalt` and `aHaltOnPurposeIsNeverReported`, also late (criterion 4).

**Out of scope.** Microphone, check and night sessions, the public entry for the app shell, and anything audible.

**Main risk.** A late configuration notice cancels the next loop, or the real one is missed.

### Task 6: levels

**Goal.** The one place where a level becomes sound, with a ceiling that only falls. Tasks 7 to 9 build on it.

**Acceptance criteria**
1. *Levels.* `enum Levels`: `static func checked(_ level: DBFS) throws -> DBFS` throws `.invalidLevel` for NaN, infinite or above 0, and
   makes a finite level below -160 -160. `static func gain(of level: DBFS) -> Float` is exactly 0 at -160 and for any bad level.
   `static func level(ofGain gain: Double) -> DBFS` is always in -160...0; NaN, 0 and negative gains give -160.
2. *Ceiling.* `struct Ceiling: Sendable`: `init(_ level: DBFS) throws`, `level` (read only), `func limited(_ level: DBFS) throws -> DBFS`
   and `mutating func lower(byDecibels: Double) throws -> DBFS`. It can only fall and stops at -160. A negative, NaN or infinite
   reduction throws `.invalidCeilingReduction` and changes nothing.
3. *Renderer.* `final class SoundRenderer: Sendable`: `init(samples: [Float], sampleRate: Double, level: DBFS, loops: Bool) throws`,
   `func setLevel(_ level: DBFS) throws`, `func stop()`, `var isFinished: Bool`, and
   `func render(into output: UnsafeMutableBufferPointer<Float>)`, which overwrites the output. It plays `samples` times the gain.
4. *Soft and fast.* It starts from silence. Every change of level, and a stop, is a fade that ends within 10 ms of rendered sound, without a
   jump, also if the next change comes during a fade. Never louder than the larger of the old and the new level.
5. *Stopped is stopped.* After `stop()` nothing brings the sound back, whatever other threads do. The output is then exactly 0.
6. *One pass.* With `loops: false` it plays once, for at most 5 s, ends softly by then, and is finished. A loop goes on without a gap.
7. *Broken samples* (NaN, infinite, beyond 1) never give a sample louder than the level.
8. `render` runs on the audio thread: no memory allocation, no lock that can wait, no logging, no Objective-C or file calls. The review checks
   this by reading. `setLevel`, `stop` and `isFinished` may be called from any thread.
9. The code uses only Foundation, Synchronization and NightcueCore. Features tests, privacy and import checks and lint pass, without
   compiler warnings.

**Acceptance tests** (manager): `LevelTests`, 5 tests; `SoundRendererTests`, 12 tests (two added after the review). All types are internal. The tests were tried on a
throwaway model: the right one passes, and 11 of 11 planted faults are caught.

**Out of scope.** AVAudioEngine and sessions, noise, the hearing check's rise, the ceiling's link to a cue already sounding (task 9), and
`cuePlaying`.

**Main risk.** The renderer is right in tests but waits or allocates on the audio thread, which can be heard as dropouts at night.

#### Plan for task 6 (implementer)

- *Files.* `Levels.swift` (levels, gains and the ceiling) and `SoundRenderer.swift`.
- *Threads.* Other threads write only two atomics: the wanted gain, and a stop flag that is never cleared. `render` reads them once for each
  buffer; everything else belongs to the audio thread. So a level that arrives after a stop changes nothing (the main risk of a race).
- *Samples* are cleaned and copied into fixed memory when the sound is made. `render` only reads that memory.
- *Fades* are straight lines of just under 10 ms, from wherever the gain is. A new level during a falling fade never makes the fall slower, so
  a quick series of lower levels can't put off the first one.
- *One pass* has a fade of its own at its end, on top of the level's.
- *A bad sample rate* has no error in the contract. Such a sound is silent and finished from the start.
- *Check of criterion 8:* besides reading, the compiled `render` is searched for calls that allocate or lock.

#### Report for task 6 (implementer, 2026-12-23)

- New: `Levels.swift` (`Levels` and `Ceiling`), `SoundRenderer.swift`, and `SoundRendererUnitTests.swift` with 6 tests of my own.
- On the Mac with `swiftc`: 37 of 37 tests passed (the manager's 25 and 12 of mine, all audio tests), no compiler warnings.
- 3 planted faults on a copy, all caught by my own tests too: a series of lower levels puts the first one off; a stop flag that is ignored
  until the sound is silent anyway; no fade at the end of a pass.
- *Criterion 8.* In the optimized build for iOS, `render` calls only `bzero`, which fills memory with zeros. The build without optimization
  also calls Swift's own runtime: exclusivity checks, and looking up type information, which may allocate or lock the first time. So dropouts should
  be judged on an optimized build.
- Lint, privacy and import checks: clean. Not run: the Features tests on the simulator (the manager's verifier does that).

*For tasks 7 to 9:*
- A level or a stop is seen at the start of the next buffer. The 10 ms count from there, so the 50 ms limit also depends on the length of
  the buffers.
- `isFinished` comes true only when the fade was rendered. If the engine stops first, it stays false.
- `render` may run on one thread only, and the last reference to a renderer shouldn't be dropped on the audio thread: that frees memory.
- A sample rate outside 1 kHz to 1 MHz gives a sound that is silent and finished; the contract has no error for it.

*Not covered:* real playback, dropouts on a phone.

## Decisions

- **D1. iPhone only overnight, simulator first** (Ryan, 2026-12-23). ws1 has the iPhone during the day. Every task is built and tested on
  `NC-ws2` first, and what needs the iPhone (tasks 3, 4 and part of 11) is collected for the night. Showing Ryan the limits of the S2
  app happens in the evening, before its first night. Tasks that don't depend on S2's result don't wait for it, so tasks 5 and 6 may
  run before the S2 report. Rejected: sharing the iPhone by day, which would disturb ws1's tests.
- **D2. The spike's acceptance tests are named here and written by the implementer** in the spike's own test target. Spikes are never
  imported, so the manager's test folder can't reach them. The reviewer checks that each test can fail. Rejected: the manager writing
  in `Spikes/`, which mixes the two roles.
- **D3. Mixable `.playAndRecord` without HFP for S2.** Sources below. Rejected: a non-mixable session, which can't be activated in the
  background, so the microphone could never come back after a call; and `.measurement` mode, which lowers the playback level.
- **D4. An engine configuration change also silences S2 for the night,** though the brief names only output changes and interruptions.
  The engine has stopped by then, and staying silent is the safe side. Rejected: restarting the noise if the outputs look the same.
- **D5. Build rules** (Ryan, 2026-12-23). No build or simulator run below 15 GB of free disk space. One test run at a time, never in
  parallel. ws0 decides when ws2 may build; ws1 has priority on 2026-12-23 for its iPhone test. Writing code goes on meanwhile. Test
  copies are deleted as soon as their runs finish. This also holds for the verifier. Rejected: parallel runs of copies with planted
  faults, which filled the disk and memory.

- **D6. The noise limit counts the sum of the channels.** No source says whether iOS adds or averages them for Mono Audio, one earbud or a
  mono speaker. Limiting the sum is safe in both cases and needs no measurement; two equal channels then play at most at -36 each.
  Rejected: waiting for a device test, which can't cover every speaker and earbud.
- **D7. Every S2 night needs a hearing check, and a louder volume than at the check stops both the noise and the tone.** Rejected: nights with
  noise only and no check, a second path through the start.
- **D8. Part 2 of S2 is split** into the check (2) and the tone with the volume watch (2b), so that each passes in one or two rounds.

- **D9. On outputs other than the built-in speaker, night tones stay 6 dB below the check.** The app can't see that one earbud fell out. Rejected:
  measuring first in task 3, because the first night would then run without the margin.

- **D10. Signature sounds are made in code.** Rejected: bundled files, which need a licence record, a sound file in a public repo and
  resampling, and whose level can't be checked by reading the code.

- **D11. All sound gets its level in our own renderer, sample by sample.** Rejected: the volume of a player node or mixer, whose ramp we
  don't control and couldn't check against the 50 ms limit without a device test.

- **D12. Any change of output stops the study sound,** also when earbuds are put in. Rejected: going on when the sound moves from the speaker to
  earbuds. The engine may stop by itself then, and the contract forbids a restart by itself. Ryan may decide otherwise; that needs a
  contract change.

- **D13. The study sound plays only through headphones** (Ryan, 2026-12-23). Without them `start` throws and plays nothing. It gets a small task of
  its own after 7b, once it is known which device the earbuds are connected to. Rejected: the phone's speaker, which an automation could
  start in a quiet room.

- **D14. The study sound must be clearly audible over music** (Ryan, 2026-12-23). Beside Spotify, S1's pulse was inaudible at normal music volume and
  only faint at volume 1. Computed: that pulse has about -36 dBA at each ear, and ours at -14 dBFS about -39, as each ear gets half (rule 3).
  Ryan chooses between two ways, both by ear:
  1. *A louder mix:* files at -14, -9, -5 and 0 dBFS; without music -26, -20 and -14, in both cases with each ear's half taken off.
  2. *The music briefly lowered while the sound plays.* Ryan allows this; it replaces "never ducks" in the brief, but other apps are still never
     paused. Heard on the iPhone in S4, once the researcher has shown whether iOS can lower it only briefly.
  *Ryan's answer (2026-12-23):* all four `music` files are clearly audible over music, the softest one, -14 dBFS, too. So the plan is way 1 at -14, and
  the music isn't touched. Not proven for the iPhone: the files were to be played on the Mac, where the level beside Spotify can differ, and
  by the numbers above -14 is softer than S1's pulse, which was inaudible there. E1 decides, at -14 first; way 2 is needed only if no level is enough.
  The level without music is still open.
  The manager prefers 1 if it is enough, as the music stays as it is. The iPhone confirms the choice (7c). By day only: the night's levels and
  ceiling don't change.

### Platform facts (researcher, 2026-12-23)
*From Apple's documentation:*
- A non-mixable session can't be activated in the background ([cannotInterruptOthers](https://developer.apple.com/documentation/coreaudiotypes/avaudiosession/errorcode/cannotinterruptothers)).
- `.measurement` lowers the playback level ([measurement](https://developer.apple.com/documentation/avfaudio/avaudiosession/mode-swift.struct/measurement)).
- The engine stops when the hardware's sample rate or channel count changes ([configuration change](https://developer.apple.com/documentation/foundation/nsnotification/name-swift.struct/avaudioengineconfigurationchange)).
- The tap may choose another buffer size ([installTap](https://developer.apple.com/documentation/avfaudio/avaudionode/installtap(onbus:buffersize:format:block:))).
- The end of an interruption isn't always reported. The notice about other apps' audio reaches only apps in the foreground.
- Apple's pages disagree on whether `.defaultToSpeaker` overrides connected earbuds.

*Only reported by developers, mostly from search snippets:* restarting recording in the background often fails; `outputVolume` isn't
updated in the background; changing the microphone permission kills the app.

*Inferred, not documented:* comparing outputs by port type and UID; recording going on while locked.

*For the iPhone (task 3):* levels and noise while locked; which output and microphone are used with earbuds; alarm, declined call,
answered call and Siri, and whether the microphone comes back; whether noise leaks to the speaker when earbuds drop; volume buttons while
locked; seeing other apps' audio; permission never asked, denied and revoked. The simulator can't show any of these.

### Platform facts, second round (researcher, 2026-12-23)
*From Apple's documentation:*
- Interruptions and media resets are posted on the main thread, route changes on a secondary thread, engine configuration changes on an
  internal queue ([interruption](https://developer.apple.com/documentation/avfaudio/avaudiosession/interruptionnotification),
  [route change](https://developer.apple.com/documentation/avfaudio/avaudiosession/routechangenotification)). So a blocked main thread still
  delays the app's own stop at an interruption. **Tasks 9 and 10: no audio call that can block runs on the main thread.**
- Activating `.playAndRecord` while another app hosts a call fails
  ([setActive](https://developer.apple.com/documentation/avfaudio/avaudiosession/setactive(_:options:))). The retries then wait for its end.
- `mach_absolute_time()` needs a declared reason (35F9.1 or 8FFB.1) in a privacy manifest; `clock_gettime_nsec_np` isn't on that list. **Task 9:
  avoid the first, or ask ws0 to declare it.**
- Headphone Accommodations make soft sounds louder; Conversation Awareness and Personalized Volume change the volume by
  themselves. No way was found for an app to see them. **They are switched off before the check** (runbook of task 3; also for the app: ws5, with
  CCR-10).

*Unknown, for the iPhone (task 3):* whether our retries change an alarm's volume or output; whether `outputVolume` reports changes on a
locked phone. No other way to see the volume was found. Developers report that it doesn't update in the background.

### Seen on the iPhone with S1: AirPods between iPhone and iPad (Ryan, 2026-12-23, reported by ws1)
Automatic switching on, start with the button, so the iPhone was unlocked.

| Case | Seen | What it means |
| --- | --- | --- |
| iPad silent, start on the iPhone | The AirPods moved to the iPhone, and the pulse was heard | A mixable background sound does make them switch. D13's wait makes sense |
| iPad plays a video, start on the iPhone | The AirPods stayed on the iPad. The pulse was heard nowhere | D13 would have to refuse here. Not proof that the iPhone's speaker was silent: the pulse is very soft, a video was playing, and S1 has no separate row for this start. Ryan is asked to repeat it |
| Loop plays, then a video on the iPad | The AirPods went to the iPad. "Old device gone", and S1 stopped at once | The iPhone is told, so our loop would stop too |

**Open for S4:** what the iPhone reports as its output in each case and how fast (A1 to A4), the second case above all; a start on a locked iPhone; what a second
start does afterwards. Until then `isPlaying` isn't proof that the sound is heard.
**For Ryan's daily use:** the iPad set to "When Last Connected to This iPad" should keep it from taking the AirPods by itself (fourth round below). Not tried yet; S4 tries A2 and
A4 once more with it.

### Platform facts, fifth round: lowering other apps' music (researcher, 2026-12-23)
*From Apple:*
- "Ducking begins when you activate your app's audio session and ends when you deactivate the session", and it isn't meant for "more than a few
  seconds" ([duckOthers](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/duckothers)). So a loop
  without a break would keep the music low all the time.
- An app that only plays has no way to choose how far or how fast (SDK headers). `.interruptSpokenAudioAndMixWithOthers` pauses podcasts: we leave it out.

*Unknown, for the iPhone:* whether removing the option on an active session brings the music back; whether a quick deactivation and activation
works on a locked phone; how far the music is lowered; whether iOS limits or distorts the sum of our sound and loud music.
*Reported by developers only:* Spotify staying low afterwards.

### Platform facts, fourth round: AirPods between iPhone and iPad (researcher, 2026-12-23)
*From Apple:*
- AirPods connect to "whichever device you're listening to" ([104988](https://support.apple.com/en-us/104988)). "When Last Connected to This ..."
  stops a device from taking them by itself
  ([AirPods guide](https://support.apple.com/guide/airpods/switch-airpods-between-apple-devices-dev228ba3df8/web)).
- `.longFormAudio` can't be combined with mixing (header `AVAudioSession.h`). `AVAudioRoutingArbiter`, which takes part in the switching, exists
  only on the Mac. No other way was found to ask for the AirPods from an app in the background.

*Unknown, for the iPhone:* whether a mixable background sound makes them switch at all; what `currentRoute` shows before that, and how long it
takes; what the iPhone app is told when the iPad takes them back; whether the iPad can take them at night.

**What it means for D13.** If the iPhone reports its speaker until the AirPods have switched, "refuse without headphones" would refuse every start
while the iPad has them. Possible way: activate, play digital silence, wait a short time for headphones, and only then start the sound or refuse.
Not built on a guess: first S1's result, then a measurement with our own code (iPhone locked and unlocked, output types only).

### Platform facts, third round: study sound (researcher, 2026-12-23)
*From Apple:*
- When earbuds drop, iOS interrupts only Now Playing apps by itself. A mixable session isn't one
  ([route disconnect](https://developer.apple.com/documentation/avfaudio/avaudiosession/setprefersinterruptiononroutedisconnect(_:)),
  [Now Playing](https://developer.apple.com/videos/play/wwdc2022/110338/)). The engine stops by itself only when the format changes
  ([configuration change](https://developer.apple.com/documentation/foundation/nsnotification/name-swift.struct/avaudioengineconfigurationchange)).
  **So the app must silence the loop itself.** The same page: never free the engine inside that notice, it can deadlock.
- After a media services reset: build everything anew, and play only when the user starts it
  ([QA1749](https://developer.apple.com/library/archive/qa/qa1749/_index.html)).
- `setActive` blocks (header `AVAudioSession.h`). A change of category posts a route change with the reason `categoryChange`.
- Without `.duckOthers` nothing says that other apps get quieter. No Now Playing entry is expected for a mixable session.

*Unknown, for the iPhone (task 11; the first also from ws1's S1):* start from an automation with the app not running; how much reaches the speaker
before the notice; the order of the notices; whether timers, Siri and other players interrupt a mixable session; Spotify and Apple Music.

#### Plan for task 7b (implementer, 2026-12-23)
- One source node connected straight to the output node, no mixer, so that no other gain is involved. It has the output's channel count and
  the rate that `activate` returned (AVAudioEngine.h: the output node converts rates). The block renders into the first channel, divides by
  the number of channels and copies to the others.
- The engine is on record before it starts, and off record before it is stopped. A configuration notice counts only if its object is the
  engine on record, so a late one or one from our own stop is ignored.
- `halt` stops the engine, detaches the node and drops it, which frees `render` there. The engine itself is kept a second longer and freed on
  a queue of its own: a notice that is still running may hold the last reference otherwise.
- Observers without a queue run on the posting thread. Tests: the three asked for, the engine outliving its notice, and the owner with a
  silent start on the real engine if that is possible without sound.

#### Report for task 7b (implementer, 2026-12-23)
Built as planned, in `PhoneAudio.swift`.

- `PhoneAudioTests`: 7 of 7 passed at the first build that compiled. None was wrong about the simulator.
- Mine, `PhoneAudioUnitTests`, 6: `channelsShareTheLevel` (1, 2, 4 and 6 channels), `onlyThePlayingEngineReportsItsHalt`,
  `aHaltOnPurposeIsNeverReported`, `startsAndHaltsBringNoHaltFromTheSystem` (the real notification center, five starts and halts),
  `anEngineOutlivesItsNotice`, `withoutASessionNothingPlays`.
- All Features tests on NC-ws2, final code: 91 tests, 85 of them for audio. **Three of four runs passed; one failed** in
  `aStopFadesBeforeItHalts`. Before the last change to the render block three more runs passed. No compiler warnings.
- *That failure.* The test uses the pretend phone only, none of the new code. By reading, the one way to it is that the test's audio thread
  got no turn for 100 ms, so the owner halted without the fade, as criterion 7 of task 7 allows. **Not proven:** 210 repeats on the Mac,
  150 of them under heavy load, all passed.
- 7 planted faults on a copy, all caught; the two about channels again on the final code.
- *Render block,* optimized for the iPhone: it calls `render`, `memmove`, and the system's retain and release around the block; `render`
  calls only `bzero`. `UnsafeMutableAudioBufferListPointer` is avoided because it looked up its type on the audio thread.
- Lint, privacy and import checks: clean. NC-ws2 is off, build output deleted.

*Not covered.* A real configuration change, interruption or reset: the tests post those notices themselves. Real outputs, more than two real
channels, and whether 10 ms buffers are granted. The owner together with the real engine: its sounds are audible, so there is no test.

*Known gaps.* A notice that has just found its engine on record while that is being halted can still be reported and cancel the next start,
which then doesn't play. A halted engine is freed after one second; a notice that takes longer could still free it from inside.

## Reviews

### Task 3b at 2753014: ACCEPTED (2026-12-23), round 2
**Evidence.** Verifier: Release build and tests without compiler warnings; 86 passed, 1 skipped (only runs on an iPhone) in each of three runs. Auditor
(c6ca8a0..2753014): 0 critical, 0 high, 0 medium, 2 low. Reviewer: CHANGES NEEDED for one low point, which the manager accepts, see below.
The implementer's change to item 1 is right: a completed check shows a message itself, so "nil while a message is shown" would always have hidden the line.

**Logged, not fixed** (all low, owner ws2):
- Review: if the app isn't in front at the moment of the tap, nothing starts, no message comes, and the orange line stays. Accepted, because the line is true: no
  night runs. The steps ask for "Tonight" and a growing Saved line before each lock.
- Audit: after a refusal the reason stands below the button, perhaps out of view. Same safeguard. Ryan's try shows how the screen looks.
- Review: the new reader test checks what is counted, not how much is read. The code reads only new rows.
**Fixed here** (audit, low, a real fault of the manager's): after line 8 of the evening steps the tone time was in the past, so later starts were refused,
and a refused start is silent like a passed line. The steps now set the time back and check that a night runs.

### Task 3b at c6ca8a0, round 1: CHANGES REQUESTED (2026-12-23)
**Evidence.** Verifier: S2 85 passed, 1 skipped (only runs on an iPhone) in each of three runs; Features 91 passed with main merged; no compiler warnings.
Reviewer: PASS, 4 low. Auditor (1bc902f..c6ca8a0): 0 critical, 0 high, 0 medium, 2 low.

1. *Criterion 2* (audit, low; confirmed by the manager in the code). After a refused start ("Something has changed since the check") the orange line
   still says that "Start the night" begins it. `nextStep` is nil while a message is shown. The refusal and the result of the check stay as they are.
   Test: a check, a refused start, `nextStep` is nil; a new check brings it back.
2. *Main risk* (review, low). A test that fails if the file is read whole each time: after a first look, change early bytes without changing the length, add
   one row, and the count grows by exactly one.

**Logged, not fixed** (all low, owner ws2): after 60 minutes the orange line stays until the refused tap; "Saved" may stay uncoloured while only the
sync to disk fails, but another red line shows it; a file that vanishes turns red after 15 s, not at once; a wall clock set forward gives about 5 s of red.
The battery result of S2 now includes one small read a second.
**Fixed here:** the evening's instructions named the old commit and the old button.

### Task 7c3 at 005752f: ACCEPTED (2026-12-23), round 3
**Evidence.** Verifier: Release build and tests without warnings, 64 passed in each of three runs. Reviewer: PASS, 1 low. Auditor (b3c6b17..005752f):
0 critical, 0 high, 0 medium, 2 low. Both items of round 2 are fixed.

**Logged, not fixed.** All three concern only the lowered music, end silent with the music given back, and are in an app that gets deleted. Owner: ws2.
- Way A: if the change of the option takes over 2 s and the engine halts meanwhile, the run ends. If E2 shows "engine halted" right after a slow
  "duckOthers", it is this, not iOS.
- No test for headphones that never return after a replaced engine, and none for a refused activation while an engine is replaced. Both are right by reading.
  If way 2 is ever built into the real app, its criteria include both.

### Task 7c3 at b3c6b17, round 2: CHANGES REQUESTED (2026-12-23)
**Evidence.** Verifier: Release build without warnings, 60 tests passed in each of three runs. Reviewer: CHANGES NEEDED, 1 medium, 2 low.
Auditor (73903af..b3c6b17): 0 critical, 0 high, 0 medium, 4 low. No path found to sound on the speaker or after an end. The three choices are accepted.

1. *Criterion 2* (medium; reviewer and auditor, confirmed by the manager in the code). `restartBetweenPasses` sets only `changedAt`, not `returnsBy`,
   though in way B it switches the session again. Headphones that go once more end the run as "outputs changed". Renew both, there and just before
   each engine start, so that a slow change counts too. Test: way B, headphones that go at every deactivation and return, one halt after the first
   return: no end, and a pass at the new rate.
2. *Criterion 5* (low; both). `restartBetweenPasses` looks whether the run goes on just before it activates. Test: a call and a stop there; no
   activation follows.

**Logged, not fixed:**
- The music may stay low if iOS suspends the app while an engine is being replaced (low, not proven). Owner: ws2, watched in E2. Until then way 2
  isn't built into the real app.
- Way B's new engine keeps the old sample rate if the headphones return with another one and no halt is reported (low, not proven). Owner: ws2, E2.

This is the last round. If only a low point is left after it, it is logged and the task accepted.

### Task 7c3 at cb07bee, round 1: CHANGES REQUESTED (2026-12-23)
**Evidence.** Reviewer: CHANGES NEEDED, 1 medium, 4 low; no path found that leaves the music low, the session active, or sound on the speaker.
**Not finished:** the verifier and the audit stopped at the usage limit. Both run on the next commit instead; the audit covers the whole range from 73903af.

1. *Criterion 2* (medium; confirmed by the manager in the code). Once the headphones are steady, `engineHalted` always ends the run, also when our own
   change of the session caused it: way B's new engine, headphones that come back with another format, or way A's change of the option. While no pass
   sounds, and within 2 s of our own change, a halted engine gets a new one, silent, at most 5 times in a run, with a row; a sound for the new rate. During a
   pass, or without a change of ours, it still ends the run. Tests: both ways, during and just after the change, and headphones that go and return with a halt.
2. *Criterion 2* (low). In way B, look once more whether the run goes on just before the activation, so that a call in the middle of a change isn't followed by one.
   Tests in the middle of a change: a call, a reset, a new start and the 10 minutes.
3. *Criterion 7* (low). The test at ProbeTests.swift:828 waits until the sound is stored, not only made.

**Accepted:** way B may cut the last moment of a pass on Bluetooth. Ryan listens for it in E2.

### Task 7c2 at 15c16bd: ACCEPTED (2026-12-23), round 2
**Evidence.** Verifier: Release build for the simulator without warnings; 36 of 36 tests passed, three times in a row; privacy, imports and lint clean.
Reviewer: PASS, no material findings. Audit: 0 critical, 0 high, 0 medium, 3 low. All files in owned paths. The five items of round 1 are done.
**Open, all low, now in task 7c3 (implementer):** a first engine that fails ends the run; the 0.5 s don't start again with a new engine; a halt in the
extra second waits for a timer; three timing cases have no test. **Accepted:** headphones that go and return before any look aren't noticed; the
sound still opens only on headphones.

### Task 7c2 at afe0557, round 1: CHANGES REQUESTED (2026-12-23)
**Evidence.** Verifier: 28 of 28 tests passed, three times in a row, no compiler warnings; privacy, imports and lint clean. **Not run:** the Release
build, as ws1 got the build turn. Reviewer: PASS, 3 low. Audit: 0 critical, 0 high, 1 medium, 1 low. All files in owned paths.

1. *Criterion 1, and the goal* (audit, medium; confirmed by the manager in the code). If the route notice, or a tick, comes before the halt, the voice
   is already open and the run ends. Open it only once the same headphones have been there for 0.5 s, within the 15 s; a halt in that time brings a
   new engine. Test: headphones, then the halt 0.1 s later with a new rate, then the sound at the new rate; also with headphones first seen by a tick.
2. *Criterion 1* (audit, low). A new engine comes 0.3 s after the halt. If its activation or engine fails, that counts as one of the 5 and is
   tried again; the row says so. A call, a reset or a stop still ends the run. Test: two failures, then the sound; and only failures.
3. *Criterion 1* (review, low). A sound that can't be made for an old engine doesn't end the run.
4. *Criterion 1* (review, low). A halt of an earlier run's engine isn't counted against a new run whose own engine hasn't started. Test: a halt
   between a new start and its first engine.
5. *Criterion 2* (review, low). `aLossIsSilentAtOnceAndForGood` checks again that a call and a reset switch the hardware off without the clock moving.

### Task 7c at ed3b599: ACCEPTED (2026-12-23)
**Evidence.** Verifier: 16 of 16 tests passed, three times in a row, no compiler warnings; privacy, imports and lint clean; four actions in the built
app, none opens it; no team in any file. Reviewer: PASS. Audit: 0 critical, 0 high, 1 medium, 3 low. All files in owned paths.

| From | Finding | What was done |
| --- | --- | --- |
| audit, medium | The checklist for the S2 night didn't name S4: a forgotten automation could play the study sound that night | Fixed in ws2-audio-evening.md, part 1 |
| review, medium, suspected | If the switch to the headphones changes the format, the engine halts and the run ends before anything is heard | Task 7c2, 1 (implementer), before the iPhone |
| review, audit, low | A slow activation swallows sample rows | Task 7c2, 3 |
| review, low | "locked" is read late | Logged: in the locked cases wait for the row "iPhone locked" before the start (manager) |
| review, low | The list might go out of range after a delete | Task 7c2, 4 |
| audit, low | AirPlay, HDMI and a car count as headphones | Text in 7c2, 4; none of them connected during the test. For the app: task 7d allows a list of output types |
| audit, low | The measuring would run in a Debug build | Task 7c2, 5 |

### Task 7b: ACCEPTED (2026-12-23), code at 3c5caeb, tests at 74c6e12
**The repeat at 74c6e12:** all 91 Features tests passed, three times in a row, no compiler warnings; privacy, imports and lint clean. Only tests and
this log changed after 3c5caeb. What follows is the first round.

**Evidence.** Reviewer: PASS, two low findings. Audit: 0 critical, 0 high, 1 medium, 5 low. Verifier: two runs with all 91 Features tests passed,
**the third failed** in `aStopCancelsAStartNotYetHeard` and `aLossStopsStartsThatWait`. `aStopFadesBeforeItHalts` had failed once for the implementer.

**The failed tests were wrong, not the code.** They held a start for at most 10 s; on a busy Mac the stop came later than that, when the start was
rightly over. Shown on a copy: with a stop made late on purpose, both fail with the same sequence of calls. Now everything happens inside the held
call, without a time limit. The two fade tests try again only if the 100 ms limit was reached, which the owner may use. That starvation caused
the implementer's failure is likely, not proven. All 21 tests passed on the Mac, three more times under heavy load; missing fade, stop and loss were
planted and caught. The three runs on the simulator are repeated with these tests.

| From | Finding | What was done |
| --- | --- | --- |
| implementer, review, audit | A notice caught in the middle of a halt can silence the next sound, also after its start succeeded. Criterion 4 is not fully met | Accepted for now: tiny window, ends in silence. Fixed in task 7d (implementer) |
| review, low | An engine whose connection fails is freed at once | Task 7d (implementer) |
| audit, medium, suspected | A change of format with the same outputs ends the sound for good, and nobody is told | Task 7c, C1 (manager); `isPlaying` shows it to ws1 |
| audit, low | The 50 ms limit isn't shown on the real engine; the last buffer may be cut off | Task 7c, C2 (manager), before tasks 8 to 10 |
| audit, low | An assertion in `theEngineAsksForSoundUntilTheHalt` couldn't fail | Fixed: it now uses the real notification center |
| audit, low | A stop test fails now and then | Fixed, see above |
| audit, low | D13 had no task and no gate | Task 7d, with the gate |

### Task 7 at 0db929b: ACCEPTED (2026-12-23)
**Evidence.** Verifier: all 80 Features tests passed, three times in a row, 72 of them for audio, no compiler warnings; privacy, imports and
lint clean. All changed files are in owned paths. The review and the audit found all three items of round 2 fixed; item 3 by reading.

**The review said CHANGES NEEDED for one case; accepted all the same, by the manager.** Earbuds drop, the loop is stopped, and another starts,
all before the notice: the new loop plays from the speaker. Once the stop is done, that start is no different from one an hour later, and
starting on the speaker is allowed today. The criterion now says so. Whether it should be allowed at all is Ryan's question; if not, the
owner refuses such starts, and this case goes too.

**Other findings,** all low:

| From | Finding | What was done |
| --- | --- | --- |
| review | New earbuds while the sound is being made cancel the start | Logged. The safe side. Task 11 (manager) looks whether it happens on the iPhone |
| review | A study stop could end a check's sound once tasks 8 to 10 exist | Rule 5 for those tasks |
| both | An owner that goes away while a loop plays may click | Logged. The app shell keeps one owner for its lifetime (task 11, manager) |
| audit, medium | A start may succeed during a call | As before: task 11 (manager), on the iPhone; not connected to the app shell before |
| audit | Earbuds that change their profile count as lost | As before: task 11 (manager) |
| implementer | A stop at the very end of a start silences it, but `start` returns without an error | Accepted: the loop is silent, and no caller can tell it from a stop a moment later |

### Task 7 at a5903e6: CHANGES REQUESTED, round 2 (2026-12-23)
**Evidence.** Verifier: all 72 Features tests passed, three times in a row, 66 of them for audio, no compiler warnings; privacy, imports and
lint clean. The items of round 1 are fixed. Reviewer: CHANGES NEEDED. The review and the audit found item 1 separately. The manager had
seen that gap while reading and wrongly judged it too small to raise.

1. Criteria 4 and 5: iOS moves the sound to the speaker before its notice arrives. A `start` called in between takes the speaker for the
   normal output, overwrites `state.outputs`, and plays there. Lost earbuds count if a sound is on record; not if nothing played (then a
   first start must work). Tests `earbudsLostBeforeTheirNoticeStopTheNextLoop`, `earbudsRemovedLongAgoStopNothing`.
2. Criterion 7: a start cut short by a stop, a claim or new earbuds after `play` has begun halts without its fade. Test
   `aStartCutShortAlsoFades`. After an interruption, a halted engine or a reset no fade is needed.
3. Criterion 6: the queued part of a stop can end a loop whose `start` was called after the stop. It may only end older ones. A claim ends
   everything. No test shows this from outside; the review checks it by reading.

Also: two tests of the implementer prove less than they say (audit, finding 5). The manager's tests no longer wait a fixed 300 ms:
`OwnThread` in `FakeAudioHardware.swift` returns once a call is under way, and may be used in unit tests by a copy.

The current code fails the new tests of items 1 and 2. A copy repaired by the manager outside the repo passes all 21.

**Audit at a5903e6:** 0 critical, 0 high, 2 medium, 3 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | A start between the drop of earbuds and its notice plays on the speaker | Item 1 above |
| 2 | medium | A start may succeed during a call | As at df265a5: task 11 (manager), on the iPhone. Not connected to the app shell before that |
| 3 | low | A stop can end a later start | Item 3 above |
| 4 | low | A start cut short may click | Item 2 above |
| 5 | low | Two unit tests prove less than they say | Implementer, in this round |

From the review, no change: outputs read just before earbuds connect can be stale; the start then stays on the speaker it was called on.
**For 7b:** a halt on purpose must never lead to `engineHalted`, also not late, or the next loop is cancelled. With a test.

### Task 7 at df265a5: CHANGES REQUESTED, round 1 (2026-12-23)
**Evidence.** Verifier: all 65 Features tests passed, three times in a row, 59 of them for audio, no compiler warnings; privacy, imports and
lint clean. Reviewer, fresh: CHANGES NEEDED. All changed files are in owned paths. The manager's own reading missed finding 1; the review and
the audit found it separately.

1. Criterion 5, brief "Unplugged while studying": earbuds that drop while one loop replaces another, or while a start waits, are
   forgotten, and the new loop plays from the phone's speaker. Tests `aLossBetweenTwoLoopsStopsTheNext`, `aLossStopsStartsThatWait`.
   The implementer's own test `aLossDoesNotEndTheNextLoop` must change with it.
2. Criterion 5, invariant 8: a stop or a claim before the renderer exists leaves no trace, and the loop is heard for a moment. Test
   `aStopCancelsAStartNotYetHeard`.
3. Criterion 2: `claim` returns an `AudioClaim`, and `release` takes it. Test `anOldClaimFreesNothing`.

The current code fails the three tests of items 1 and 2. A copy repaired by the manager outside the repo passes all 18.

**Audit at df265a5:** 0 critical, 0 high, 3 medium, 4 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | A stop or claim early in a start isn't kept | Item 2 above |
| 2 | medium | Lost earbuds while one loop replaces another | Item 1 above |
| 3 | medium | A start may succeed during a call | Logged, needs the iPhone. Task 7b (implementer) adds nothing on a guess; task 11 (manager) starts the loop during a ringing and an answered call. If it plays, starts are refused then. Until settled, no release of the study sound to the app shell |
| 4 | low | The protocol doesn't say what a level means on two channels, or how long a buffer may be | Task 7b (manager): both in its criteria, with a test on rendered channels |
| 5 | low | No test showed that a stop waits for its fade | Test `aStopFadesBeforeItHalts` added |
| 6 | low | A late release can free another's claim | Item 3 above |
| 7 | low | Earbuds that change their profile may count as lost | Logged. Task 11 (manager), on the iPhone. The safe side: the loop doesn't start |

### Task 6 at 6719a42: ACCEPTED (2026-12-23)
**Evidence.** Verifier: all 43 Features tests passed, 37 of them for audio, no compiler warnings; privacy, imports and lint clean. Reviewer,
fresh: PASS; `render` neither allocates nor waits. All changed files are in owned paths. The manager's own check was the main risk, the audio
thread: read, nothing found.

**From the review:** no test stopped or lowered a sound that plays once, as cues do. Two tests added by the manager, `aCueCanBeStopped` and
`aCueCanBeLowered`. On the Mac both pass on the accepted code and catch a planted fault each. The next verifier run includes them.

**Audit at 6719a42:** 0 critical, 0 high, 0 medium, 3 low. All three concern code that isn't written yet. They are now rules 1 to 3 for
tasks 7 to 10 (manager).

### Task 5 at 2fc77e8: ACCEPTED (2026-12-23)
**Evidence.** Verifier: all 22 Features tests passed, 16 of them for audio, no compiler warnings; privacy, imports and lint clean. Reviewer,
fresh: PASS. All changed files are in owned paths. The implementer measures the loudest 200 ms of all nine at -19.0 dB. The main risk,
sounds that are unpleasant or too alike, stays open until Ryan has listened; a change is then a small task of its own.

**Audit at 2fc77e8:** 0 critical, 0 high, 0 medium, 1 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | low | The control sound is now 2 semitones from sig-07, the only other sound on one repeated pitch | Logged. Owner: manager, with Ryan's answer after listening. If they are alike: another pitch, and the test covers sig-07 too |

### Task 5 at 719b2e1: CHANGES REQUESTED, round 1 (2026-12-23)
**Evidence.** Verifier: all 21 Features tests passed, 15 of them for audio, no compiler warnings; privacy, imports and lint clean. Reviewer,
fresh: PASS, with one point for the manager. All changed files are in owned paths.

**The fault was in the manager's criterion.** "Equally loud" compared means over a whole pass. Measured on the rendered sounds, the loudest
200 ms differ by 5.2 dB: the bowl lies that far above the flute at the same gain. A night's cue could then be louder than what was heard in
the check. Criteria 4 and 6 and their tests are changed. The sounds at 719b2e1 fail both, as they should.

1. Criterion 4, `soundsAreEquallyLoud`: scale each sound by its loudest 200 ms with A-weighting, not by its mean.
2. Criterion 6, `controlHasAnotherPitchThanTheBowl`: move the control sound's pitch.

**Audit at 719b2e1:** 0 critical, 0 high, 3 medium, 1 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | Equal means hide louder moments | Item 1 above |
| 2 | medium | A phone speaker is probably weaker at low pitches, so a check with a low sound could allow too much for a high one | Logged, needs the iPhone. Task 11 (manager) compares a low and a high sound on speaker and earbuds. Until then no real night cues a sound other than the checked one |
| 3 | medium | A check that rises through a sound with rests can overshoot, and a tap during a rest returns a level that isn't sounding | Task 8 (manager): its criteria must cover both, by the level of the last loud moment or a slower rise. Contract change request if `heard()` can't say so |
| 4 | low | The control sound has the bowl's pitch | Item 2 above; Ryan is asked about this pair |

Also for tasks 7 to 9, from the review: rendering is slow, so do it before the sound is needed, never on the audio thread or the main actor.

### Task 2c at 32f91d9: ACCEPTED, with task 2b (2026-12-23)
**Evidence.** Verifier at 04b4567: 77 tests passed, 0 failed, 1 skipped (file protection), no compiler warnings; privacy, imports and lint
clean. Only the log and the evening's instructions changed since. Reviewer, fresh: PASS. All changed files are in owned paths. The
implementer reports 10 of 10 planted faults caught, with the one missed in 2b. The manager's own check was the main risk, a quiet
room taken for a silent microphone: only 10 s of exactly -160 count, and the result is fewer tones, never more sound.

**Audit at 04b4567:** 0 critical, 0 high, 0 medium, 3 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | low | The evening's files were read only in the morning | Fixed at 38ba84f: read before the night, with limits for "no night" |
| 2 | low | The timer test couldn't fail, because a declined call had already silenced the sound | Fixed at 38ba84f: a line of its own |
| 3 | low | Restarting a silent microphone every 5 s could end the noise, or lose a recording that would have recovered | Logged. It needs 10 s of exact -160, which the evening's files show; then no night. Task 3, then task 10 (manager) |

**S2 is ready for the iPhone.**

### Task 2b at 3364c62: review and audit passed, open until 2c (2026-12-23)
**Evidence.** Verifier: 72 tests passed, 0 failed, 1 skipped (file protection), no compiler warnings; privacy, imports and lint clean.
Reviewer, fresh: PASS. All changed files are in owned paths. The manager's own check was the main risk, a tone after a stop: no path found.
**Not yet met:** the implementer reports 20 of 21 planted faults caught. `noToneWithoutLevels` doesn't fail when tones play up to 60 s after
the last level. The app has the right limit, 1 s. Task 2c, criterion 3.

**From the review:** the 50 ms stop is only shown with buffers of 256 frames. Longer ones on a locked phone could delay a stop while the main
thread is blocked. Task 2c, criterion 1; task 3 reads the real value.

**Audit at 3364c62:** 0 critical, 0 high, 1 medium, 2 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | The evening's instructions allowed the night even if a call, a restart or the file protection test failed | Fixed at 39a228c |
| 2 | low | A microphone that delivers only silence counts as working | Task 2c, criterion 2; the same rule for task 10 (manager) |
| 3 | low | No clean-up of the evening's files if the night is cancelled | Fixed at 39a228c |

### Task 2 at f24e793: ACCEPTED (2026-12-23)
**Evidence.** Verifier at b8d664b: 57 tests passed, 0 failed, 1 skipped (file protection), no Swift compiler warnings; privacy, imports and
lint clean. Only the log changed since. Reviewer, fresh: PASS. All changed files are in owned paths. The implementer reports 17 of 17
planted faults caught, two after a rewrite. The manager's own check was the main risk, a wrong level: any error goes to the quiet side,
except the small one in finding 2.

**Audit at b8d664b:** 0 critical, 0 high, 1 medium, 1 low.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | The tone's limit doesn't hold if iOS folds the channels, or if one earbud falls out | Task 2b, criteria 1, 4 and 7, D9 |
| 2 | low | The level can be up to about 0.3 dB too high: the buffer's own time isn't subtracted | Task 2b, criterion 2, with the test the reviewer missed |

**No S2 night before 2b is accepted:** nothing watches the volume during a night yet (manager).

**For the iPhone (task 3, manager):** the real delay with earbuds; whether the volume is up to date after a change in another app; whether
activating the session posts a volume or route change that cancels a check for no reason; whether `isOtherAudioPlaying` sees every app.

### Task 1b at 63bd4bd: ACCEPTED, with task 1 (2026-12-23)
**Evidence.** Verifier: 36 tests passed, 0 failed, 1 skipped, no Swift compiler warnings; privacy, imports and lint clean. Reviewer, fresh:
PASS, no material findings. All changed files are in owned paths. The manager's own check was the task's main risk, the switch and the
controller disagreeing: no path found, as both use one rule and the same reading of the outputs.

**Open, with an owner (manager)**
- File protection (criterion 5) has never been shown: the simulator doesn't report it. Task 3, on the iPhone.
- Two channels that iOS folds into one after the engine, as for a mono earbud or the Mono Audio setting, could be louder than -30 dBFS.
  Task 3, before the first night with sound. The researcher looks for a source first.
- On which thread iOS posts interruptions and media resets. If it is the main thread, a blocked main thread still delays that stop. The
  researcher, before tasks 9 and 10.
- No test changes the outputs during the start. The code handles it (`begin` checks again at its end). Goes into task 2's tests.

**Audit at 63bd4bd:** 0 critical, 0 high, 1 medium, 2 low. Of the first audit's findings, 1 to 5 are fixed.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | medium | After a failed activation, old levels can count as a restarted microphone, and the app gives its background time back | Task 2, criterion 9. Checked: `recordingLost()` returns early, so the old arrivals stay |
| 2 | low | A change during the start can let the noise sound briefly on the new output | Task 2, criterion 10 |
| 3 | low | Earbuds that drop and return before the notice is read go unnoticed | Task 3 (manager) records what iOS reports: the reason and the previous outputs. Not fixed now, because our own start may post the same notices, and every night would then be silent |

### Task 1, round 2 at 1f0b143: review passed, open until 1b (2026-12-23)
**Evidence so far.** Reviewer, fresh: PASS, both items of round 1 met, no material findings. The manager read the diff of the fixes: the app
now asks for background time at every interruption and every attempt, and the real stop path is tested with posted notifications. All changed
files are in owned paths. **Missing:** the verifier's run. The audit's fixes change the code, so one run after task 1b covers both tasks.

**Logged for the iPhone (task 3, manager):** the real end of the background time, a refused activation of the session during or after a call,
and a configuration change of the real recording engine. The simulator tests cover none of these.

**Audit at 1f0b143:** 0 critical, 1 high, 3 medium, 3 low. No path found by which data leaves the phone or stopped noise comes back.

| # | Severity | Finding | What was done |
| --- | --- | --- | --- |
| 1 | high | The -30 dBFS limit was only shown for two output channels; folding two equal channels into one could add up to 6 dB | Task 1b. Checked: the tests render only two channels |
| 2 | medium | Night files end in `.txt`, which the privacy check lets through | Task 1b. Checked: `.csv` is refused |
| 3 | medium | A failed last write is lost if iOS suspends the app after the end | Task 1b. Checked in `end(cause:)` |
| 4 | medium | A blocked main thread delays every stop | Task 1b; the same rule for tasks 9 and 10 (manager) |
| 5 | low | Two nights started in the same second share a file, and the second erases the first | Task 1b. Checked in `open()` |
| 6 | low | No test for the file protection | Task 1b |
| 7 | low | `mach_absolute_time()` may need a declared reason in the app's privacy manifest | Researcher, before task 9 (manager). S2 is never published |

**Also for the iPhone (task 3, manager):** does the retry every 5 s disturb a call or the alarm's volume or output, and what happens
when a night is started during a call.

### Task 1, round 1 at b60eb15: changes requested (2026-12-23)
**Evidence.** Verifier: 23 of 23 tests passed, no Swift compiler warnings; privacy, imports and lint clean. All changed files are in owned
paths. The manager's own check was the main risk, a recording restart that brings the noise back: no path found. Only `begin`, after
a tap, starts noise, and the recording has an engine of its own.

**Changes requested**
1. *Criterion 6, retry at least every 30 s.* `NightController.recordingLost()` asks for background time only while `isRecording` is true, so
   once per loss. When that time has run out, no later attempt asks again. Example: a long call, iOS suspends the app, the end of the
   call wakes it, the one attempt fails, and nothing keeps the app awake for the next. An interruption before the first levels never asks at
   all. Ask at every interruption and every failed attempt. The fake must record `keepAwake`, with a test: the time runs out, the attempt at
   the interruption's end fails, and the app asks again.
2. *Criterion 5, the real stop path has no test.* The fake calls `silence()`, but the app calls `NoisePlayer.stop()`, and nothing tests how
   `AudioSystem` turns notifications into changes or ignores replaced engines. Add tests with the real `AudioSystem` and posted
   notifications (interruption began and ended, an unclear type, media reset, a changed engine in use and one that isn't), as far as they
   need no microphone permission. The report says what they can't cover.

**Logged, not sent back**
- `NoisePlayer.stop()` stops the engine before the 10 ms fade is heard, so the noise may click. The criterion asks only for silence within
  50 ms. NightAudioEngine must fade for 10 ms (tasks 9 and 10, manager).
- For the iPhone (task 3, manager): whether iOS wakes the app at the end of a long call, the 12-hour limit while suspended, two engines side by
  side, the output shown before the start, and what the file holds after the app is killed.

## Needs Ryan

- **Decided by Ryan (2026-12-23): the study sound plays only through headphones** (D13).
- **Answered (2026-12-23):** Ryan's AirPods switch automatically between iPhone and iPad. Ryan asked for a test of it; see part 0 of the evening's
  instructions. D13 is built only once it is known what the iPhone reports before they have switched.
- **CCR-11, `StudySoundPlayer.isPlaying` (ws0's proposal, waits for Ryan; not built before).** The manager's answer to ws0: possible, if the getter also
  checks that sound is still rendered and reads the outputs again, for an engine that stops without a notice. Open until the iPhone test: the iPad
  takes the AirPods, and a start during a call. Until then true alone is no proof of studying. Asked for in the text: `start` may wait a short,
  limited time for headphones, with nothing audible; and no promise to refuse a Bluetooth speaker, which can look like headphones by its port type.
- **Approved by Ryan (2026-12-23): CCR-13,** the study loop may go on after a switch to other headphones.
- **Open (2026-12-23):** the level of the study sound, with and without music: files in `levels`, next to the nine sounds (D14). With music answered: A, -14 dBFS, to be confirmed on the iPhone.
- **Agreed (2026-12-23):** first S1's trials, then S1 and its automations are deleted, then S2: tonight if there is time, otherwise the night after.
- **Closed (2026-12-23):** earbuds put in while the speaker plays: can't happen with D13.

- **Coming, not blocking:** listen to the nine signature sounds in `nightcue-sounds` on the Desktop, and say which ones to change.
  Especially: does the control sound remind of sig-02, sig-05 or sig-07?

- **Open (2026-12-23), S2 is ready and waits for this:** an evening of about an hour with the iPhone, then the night. Before that Ryan confirms that the S1 app and its Shortcuts automations are deleted. A
  leftover automation could start a sound at night (from ws0). ws1 must be done with S1 first.
- **Closed (2026-12-23):** the ignored `Config/Local.xcconfig` is in this worktree.
- **Closed (2026-12-23):** tasks 5 and 6 may run before the S2 report (D1).

## Contract Change Requests

### CCR-13 (approved by Ryan 2026-12-23): the study loop may go on in other headphones
**Seen.** In S1 a switch between two headphones ended the sound for good: route change "new device", 0.3 s later "old device gone" (ws1). That the
second ones were the AirPods is likely, not shown. Our loop would stop too (D12).
**Change.** Invariant on sounds that never resume, one exception: *when the output moves from headphones to other headphones, the study loop may go on,
or start again within 2 s. It is silent in between, and nothing is heard from the phone's speaker. If no headphones are there by then, or after a
call, an interruption or a services reset, it stays silent for good. `stop()`, a new `start`, a hearing check or a night that begins while it waits
ends the wait for good; a new `start` then plays its own loop. It comes back at no more than the level it had, and fades in.* `isPlaying` is false while it is silent. Cues and the hearing check: unchanged.
**Why.** Otherwise a switch of headphones ends the sound unnoticed, and that subject's signature is hardly heard.
**Rejected.** Stopping for good, as now: safe, but easily missed. Going on without a break only: iOS may stop the engine at a switch, so it can't be promised.
**Until it is built** the loop stops for good and `isPlaying` is false. Built in task 7d; S4 shows first what a switch looks like (case D1).

None from ws2 yet. CCR-10 (volume buttons) is ws0's, after S2. Known gap to go with it: `NightAudioError`, `HearingCheckError` and
`StudySoundPlayer` name no error for a forbidden microphone, for another app playing, or for a study sound refused during a check or a night.
