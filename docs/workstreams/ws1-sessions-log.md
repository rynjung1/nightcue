# ws1-sessions log

Status (2026-12-24): store, session rules and the tracker without the lock are built; they are in main since pull request 22. The lock rule waits for S1's trial 5 on Ryan's iPhone. See the table.

## Tasks

| # | Task | Status |
| --- | --- | --- |
| 1 | Spike S1: a Shortcuts automation starts a soft loop behind another app; lock seen or not; result reported to Ryan | part A accepted at d14fef5 and audited; trials 1 to 4 passed, 5 waits for Ryan |
| 1a | Spike S1: the loop ends by itself; two small faults from the audit | accepted at 9365e2c and audited |
| 1b | Spike S1: its actions appear in Shortcuts | met on the iPhone with build 3 (2026-12-23); trials 1 to 4 passed: the day flow stands. Trial 5 is left |
| 2a | Experiment: which way of deleting leaves no old text in the store's files, with the store still usable in the same run | accepted at 37c05fc |
| 2 | Store, part 1: container, folder left out of backups, SubjectStore, and a `deleteAll()` that leaves nothing behind | accepted at 05ecaee and audited |
| 2c | Store: a way out when it is damaged, an unfinished clean-up can be seen, one list of models | accepted at f7a9c29 and audited |
| 3b | Store: old change history goes at opening; what is logged when two saves collide | accepted at ae94318 and audited |
| 3c | Store: no date and no id in the system log, also when an insert is refused | accepted at c99608c and audited |
| 2d | Store: name the nights and sessions that can't be read, and delete exactly one | accepted at 4ae26f5 and audited |
| 2e | Store: a damaged page of the file, wrong dates, a damaged id | written 2026-12-26; handed out after 6h. No build in which entries can be deleted goes on the iPhone before it |
| 2b | Store, part 2: StudySessionStore | accepted at da891e5 and audited |
| 3 | Store, part 3: NightLogStore and SelfCheckStore; `deleteAll()` of one store leaves the others alone | accepted at aeb6efe and audited |
| 4a | Session rules that don't need the lock test: continuing a session, which sessions count, the subject guess | accepted at adac047 |
| 5a | Session tracker without the lock: start, continue, stop, 2-hour limit, unobserved end, settling at Start Night | accepted at fda56a6 and audited |
| 5c | Session tracker: Ryan's answers (the end, the subject), and the fixes from the audit of 5a | accepted at 9e94dd7 and audited |
| 5b | Session tracker: it calls `check()` itself; small repairs; with the real store | accepted at 5a14051 and audited |
| 5e | Session tracker: a damaged session blocks nothing but its own time | accepted at 17898f8 and audited |
| 5d | Session tracker: the lock rule (takes in what was task 4) | proposed; waits for S1 trial 5 |
| 5f | Session tracker: small repairs | proposed; goes with 5d |
| 3d | Store: "Delete everything" works on a full phone too | accepted at db22dbb and audited |
| 6a | App Intents: start and stop; wording of the setup guide | accepted at 978a7dc and audited |
| 6c | A start that hangs or comes late never keeps the sound on or the limit off | accepted at 2bc1e52 and audited |
| 6d | Repairs from the audits of 6c: more time for slow headphones, a late stop holds no tracker and ends no newer session | accepted at 71533ef and audited |
| 6e | The app's start and stop buttons go through `TrackerAccess`; the last gap for a late start | accepted at 9601440; sources audited at 4824bbd |
| 6f | The stops become `AudioPlaybackIntent`, before the first install on Ryan's iPhone; small repairs of 6e | accepted at 711b99e; sources audited at 8a23da8 |
| 6g | A start or stop that was held up acts on nothing newer than itself | handed out 2026-12-26; before ws2's player is connected |
| 6h | One false of the player isn't believed at once | written 2026-12-26; handed out after 6g, before 2e; before ws2's player is connected |
| 6b | App Intent: confirm a subject, hidden from Shortcuts, Siri and Spotlight | put off to task 7 (D17) |
| 7a | Trial app: where a start and a stop run from a widget, a control and an automation | app accepted at c4619dd and audited; the trials wait for Ryan's OK |
| 7 | Widget and Control Center control, without subject names | proposed; waits for the trials of 7a |
| 8 | Shortcuts setup content for Google Docs and Quizlet, and the AirPods step, as data | accepted at 270c266; three wordings change in task 6a |
| 8b | Setup content for GoodNotes on the iPad | proposed; waits for trial 10 |
| 9a | The real store with a full disk, on the simulator | accepted at c1c29df |
| 9b | The real store on Ryan's iPhone: file protection, backup mark, saving while locked | proposed; needs Ryan's OK to install |
| 9 | Pull requests to main: the first with store, rules and tracker, after 5c; the second with the rest | the first is merged (pull request 22, 2026-12-24); 5b alone is merged (24), 5e too (25); 6a goes alone; 6d and 6e together are merged (37, as ee68434, identical to the audited commit); 6f and 7a's trial app too (40, as f05e978); 2d too (43, identical to 506a384); the last waits for 5d to 7 and 9b |

Specs are written one at a time, when a task is handed out.

### Task 1: spike S1, sound started by a Shortcuts automation

**Goal.** Learn on Ryan's iPhone whether the day flow in ARCHITECTURE.md can work, before anything is built on it. The code is thrown
away; the answer is kept. The task has two parts, with a review between them: **A**, the app, now; **B**, the trials on the iPhone, only
after A is accepted and audited.

**What we know** (researcher, 2026-12-23)
- An intent that doesn't open the app launches it in the background without scenes (Apple, WWDC22 10032). Apple staff name
  `AudioPlaybackIntent` as a common way to start audio from Shortcuts, and say the `audio` background mode is needed (forum 763149).
- Unclear: whether a mixable session may be activated there. One developer got `'!pla'` after a push, on iOS 15 (forum 739647).
  Unclear too: whether the loop keeps the app alive after `perform()` returns.
- There is no supported way to see the lock itself (Apple DTS, forum 744170). The protected-data notifications stand in for it: they come
  some 10 s or more after the lock, need a passcode, and are missed if the app is suspended first.
- Intents in a Swift package are supported (Apple, WWDC25 275 and 244), but sources disagree on how reliable that is. Ours will live in one.

**Acceptance criteria, part A**
1. `Spikes/S1-intent-audio/S1IntentAudio.xcodeproj`, scheme `S1IntentAudio`, bundle ID `com.rynjung.nightcue.s1`, iOS 26.5. The team comes
   only from the ignored `Config/Local.xcconfig`. No entitlements, no microphone, no permission, only the `audio` background mode.
2. `S1StartIntent` (`AudioPlaybackIntent`) and `S1StopIntent`, in the app target, run without opening the app. Start sets `.playback` with
   `.mixWithOthers`, activates the session, starts a loop and returns without waiting for the loop to end. A second start doesn't add a second sound.
3. `S1StartFromPackageIntent` does the same through the same code, but is declared in a local Swift package inside the spike's folder. The report says
   whether it is in the built app's metadata. If it is not, that is a finding, not a failure.
4. The loop is made in code, soft (peak at most -30 dBFS), and pulses, so that Ryan can tell it from music. It stops when earbuds are
   unplugged and on an interruption, and never starts again by itself: only a start intent or the app's Start button starts it.
5. The app keeps a list of events in one file with the default protection, left out of backups: process launch and whether in the
   background; intent start, sound started and the time between; the error code if a step fails; sound stopped and why; route change; interruption
   began and ended; both protected-data notifications; and once a second, app state, `isProtectedDataAvailable` and whether the loop really
   runs. The observers are in place when an intent launches the app without a scene. Nothing else is recorded: no name of what plays or of what is studied.
6. The app's screen shows this as a short table made for Ryan: seconds since the start of the trial, gaps of more than 3 s in the
   one-second beat marked as "suspended", buttons Start, Stop, New trial and Delete log. No Xcode is needed to read it.
7. `python3 docs/workstreams/ws1-sessions-s1-check.py -v` passes, and `scripts/check-privacy.sh` exits 0. No compiler warnings.

**Trials, part B** (Ryan's iPhone, daytime only; started from the Home Screen, never from Xcode; passcode on)

| # | Trial | What is written down |
| --- | --- | --- |
| 1 | Force-quit the spike, open GoodNotes. Twice | Sound? Does GoodNotes stay in front? Delay, any prompt or banner and its text |
| 2 | Spike in the background, open GoodNotes. Three times | The same |
| 3 | Spotify playing, open GoodNotes | Does Spotify go on, at the same volume? Is the loop heard? |
| 4 | Stay in GoodNotes for 10 minutes | Does the loop last? Any gap in the beat? |
| 5 | Open GoodNotes, lock 10 s later, unlock after 60 s. Three times; once more, unlock after 5 s | Is the lock seen, and how late? |
| 6 | Unplug the earbuds, wait 60 s, lock, unlock | When is the app suspended? Is the lock missed? |
| 7 | A call, declined once and answered once, then lock. During the answered call, open GoodNotes | The same. Does a start sound during the call? |
| 8 | "GoodNotes is closed" runs Stop: go Home; lock; open Control Center | Which of the three fires it? |
| 9 | Trial 1 with `S1StartFromPackageIntent` | Any difference |
| 10 | GoodNotes opens on the iPad, which turns on the shared Focus "Study"; the iPhone runs `S1StartIntent` when it turns on, `S1StopIntent` when it turns off. Twice with the iPhone unlocked, three times locked for at least a minute. Then leave GoodNotes, three times. Only these two automations exist on the iPhone | Sound? Delay from opening GoodNotes, by Ryan's watch. Does the stop arrive, and how late? Which device does the sound come from, with earbuds as Ryan really uses them? |

**App used (2026-12-23):** Google Docs in place of GoodNotes in every trial, as Ryan's iPhone has no GoodNotes. The trigger is the same; what the trials
show is shown for Google Docs only.

**The Focus bridge: what we know** (researcher, 2026-12-23)
- Focus sharing, "app is opened / closed" and "Focus turns on / off" are documented by Apple. Each automation belongs to one device. That a *shared* Focus fires the
  other device's automation is reported only in forums, 2021 to 2023, with delays of up to 20 s. Unclear: whether it runs on a locked iPhone.
- "Is closed" also fires when switching to another app (Apple). On iOS 26.6, opening Control Center is reported to fire it (forum 841128).
- Another Focus, such as Sleep, replaces Study (Apple). Unclear: whether "turns off" then fires.
- If the earbuds are on the iPad, the iPhone may play from its own speaker (our inference). Trial 10 looks at this.
- Widget buttons do nothing on a locked phone until Ryan unlocks it (Apple). So the widget fallback needs an unlock; for the control this was not checked.
- Extra looks in trial 10, not part of the pass mark: Control Center and Split View on the iPad; Sleep turned on while Study is on.

**Rules for every trial** (from the reviews and audits). Tap Stop, then New trial, before each start. A start counts only with its own "Sound started" row,
not "Already playing". Judge by the red rows after "Sound started", not by the longest gap. An end by "our time limit" (20 minutes) is ours, not iOS's.
Make the "is closed" automation only for trial 8.

**What the result decides** (fixed before the trials)
- **The day flow stands** if trials 1 and 2 give sound 5 times out of 5, within 5 s, with GoodNotes in front; Spotify plays on; and trial 4 has
  no gap. Otherwise Ryan chooses another start, such as the widget or control, before task 2.
- **The lock rule stands** if trial 5 sees all three 60 s locks, each within 60 s. Otherwise such an end counts as not observed, and the app asks.
- Trials 6 and 7 are expected to miss the lock sometimes. They tell task 5 when an end is not observed.
- **The Focus bridge stands** if trial 10 gives sound 5 times out of 5, each within 30 s, also with the iPhone locked. If the stop doesn't arrive 3 times out of 3
  within 2 minutes, the bridge can stand, but such an end counts as not observed. Otherwise GoodNotes sessions start from the widget or control.
- Trial 9 decides whether the real intents can live in NightcueSessions. If not, ws0 must know before task 6.

**After the trials, the same day.** Delete both automations and the spike from the iPhone, before ws2 uses it for the night: a forgotten automation could
start a sound during S2. The log gets conclusions and delays in seconds only: no identifiers and no clock times.

**Tests.** `ws1-sessions-s1-check.py`: 9 checks. They can't show anything about the iPhone.
**May change.** `Spikes/S1-intent-audio/`, and the plan and report under this task.
**Out of scope.** The store, session rules, real signature sounds, widgets, anything in `Packages/`.
**Main risk.** A pass that comes from our setup and not from iOS: Xcode attached, or the app still in front or running from before.

**Plan (implementer, 2026-12-23).**
- *Layout.* `S1IntentAudio.xcodeproj`, `App/` (the two app intents, the screen, the app delegate) and a local package `S1Kit/` with everything
  shared: event log, loop player, observers, table rows and `S1StartFromPackageIntent`. Both start intents call the same function.
- *Sound.* `AVAudioPlayer` on a WAV made in memory: a 660 Hz pulse, peak about -30.5 dBFS. Not `AVAudioEngine`, which stops itself when the
  hardware format changes: that would look like a failure of iOS. "Sound started" is written only once the player's position moves, and the
  beat calls the loop running only if the position moved since the beat before.
- *Observers.* Installed in `didFinishLaunching`, and again (without effect) by each intent, in case an intent comes first.
- *Log.* One line of JSON per event, appended, in a folder of its own that is left out of backups. If a write fails, the lines wait and are tried again.
- *Table.* A pure function from events to rows. Beats are shown only when something changed; a gap that ends in a new launch says so.
- *Failures.* The intents don't throw: a Shortcuts error banner would be mixed up with the prompts of trial 1. The code goes in the list.
- *What could go wrong.* The app state at launch may read "background" in front too, so I check that on the simulator. The package's intent may be missing
  from the metadata. A quiet loop may not be heard over Spotify at this peak; trial 3 asks that.
- *Tests.* In `S1Kit/Tests`, on NC-ws1: rows, gaps, log file, WAV peak, start twice, stop. No contract change and no file outside the task's paths.

**Report, part A (implementer, 2026-12-23), code at fea4ede.**
- *Files.* Only new files in `Spikes/S1-intent-audio/`, and this log.
- *Runs, on this code.* `ws1-sessions-s1-check.py -v`: 9 of 9 passed. Unit tests of `S1Kit` on NC-ws1: 19 of 19 passed. `check-privacy.sh`: exit 0.
  Builds for iOS (unsigned) and the simulator: succeeded, no warnings. `swift format lint --strict` on the spike: clean. The other Verify
  commands: not run, as nothing in `Packages/` or the app changed.
- *Finding, package.* `S1StartFromPackageIntent` is in the built app's metadata, next to the two app intents. The app lists the package with
  `AppIntentsPackage`; without that was not tried. Whether Shortcuts can run it is trial 9.
- *Finding, launch.* In `didFinishLaunching` the app state read "background" on the simulator although the app opened in front. So the launch event
  carries no state, a change from the letter of criterion 5. "Screen opened" and the first beat, about 1 s later and always shown after a launch,
  tell the two apart: a launch by an intent should show no "Screen opened" and "in background".
- *Not verified.* Any intent run by Shortcuts, or a launch without a scene. `S1StartIntent` and `S1StopIntent` were only built; the package's intent was run by
  a test, called directly. Unplugging and interruptions were tested with posted notifications, not real ones. The lock, suspension, the protection
  class of the file, and signing for the iPhone were not tried. The app was opened on the simulator and its table seen, but no button was tapped.
- *Known gaps.* "Sound started" means that the player's position moved, not that it was heard; its delay counts from the start of the intent, not from
  the opening of GoodNotes. Reasons and failures are shown as Apple's numbers. If the app isn't running, a gap can't tell suspended from closed until the next launch.
  A failed start gives no banner in Shortcuts, only a line in the table.
- *Night edge cases.* 1 to 3 (interruption, other audio, unplugging): the loop stops and only a start brings it back; real ones are trials 3, 6 and 7. 6: nothing
  starts by itself at launch. 7: the default protection is kept, not checked on a phone. 10: a failed write waits and the screen says so (tested). The others don't apply to the spike.

**Results, part B (2026-12-23)**, build 3, Google Docs, headphones. Ryan's report, checked against S1's own list, which was copied from the iPhone and is kept outside the repo.

| Trial | Ryan | S1's list | Result |
| --- | --- | --- | --- |
| 1, S1 closed | Sound right away, 2 of 2; Docs stays in front | 2 starts in a new process in the background; sound 0.3 to 0.4 s after the intent began | passed |
| 2, S1 in the background | Sound right away, 3 of 3; Docs stays in front | 3 starts, one of them after about 16 s of suspension; sound within 0.3 s | passed |
| 3, Spotify | Music plays on. The pulse is faint at volume 1 and not heard at normal volume | Which start was with Spotify can't be seen; there is no sixth "Sound started" | music passed; **the sound is too soft** |
| 4, 10 minutes | The pulse went on for 10 minutes | First run not there. Repeated: 556 s without a gap | passed, third run |

- The list has no holes that could hide trial 4: it begins soon after build 3 was installed, and all of it spans about 12 minutes. The manager doesn't know why it differs
  from what Ryan heard. So trial 4 was repeated, see below.
- **Trial 4 repeated: the loop ran 261 s in the background without a gap, then S1 stopped it itself.** The audio output changed: a new one appeared, and the old one went
  away half a second later (route change reasons 1 and 2). S1 stops on reason 2 by design. No sign that iOS stopped the sound or suspended the app before that. Opening Docs again
  started it again. Ryan thinks that the AirPods were used by accident; that fits, but S1 doesn't log the output. 
- **Trial 4, third run: passed.** The loop ran 556 s in the background without a gap (longest pause between two beats 1.1 s), until Ryan tapped Stop. That is 44 s short of the planned 10 minutes;
  accepted, as it is far beyond the first run and nothing pointed to an end. Longer runs and a locked phone are not shown by this.
- **Result: the day flow stands** by the rule fixed before the trials: sound 5 times of 5 with Docs in front, Spotify plays on, no gap. Shown for Google Docs, on this iPhone and iOS only.
- For ws2 and tasks 4 and 5: a change between two outputs looks like unplugging to S1 and ends the sound for the rest of the session. The session has to go on, with an end that needs confirming.
- The delay from opening Docs to the start of the intent is Ryan's impression, not measured.
- The sound: S1's pulse is soft on purpose (peak about -30.5 dBFS). Ryan wants the study sound to be heard over music, by a louder mix or by lowering the music for a moment. That is ws2's.
- **AirPods test (automatic switching on, Start button).** S1's list holds one start and one stop for the three cases, so not every case can be matched to it.

  | Case | Ryan | S1's list |
  | --- | --- | --- |
  | iPad silent, start on the iPhone | AirPods move to the iPhone, pulse heard | loop runs |
  | iPad plays a video, start on the iPhone | AirPods stay on the iPad; pulse heard nowhere, also not from the iPhone's speaker | **no start of its own: not answered** |
  | Loop runs, then a video on the iPad | AirPods go to the iPad, pulse lost | the iPhone noticed: old output gone (reason 2), loop stopped at once |

  - So when the iPad takes the AirPods, `isPlaying` can turn false and the end needs confirming. The delay between the video's start and the notice isn't known.
  - The second case is the risk: a loop that counts as running and that nobody hears. To be repeated, one start only. Until then, the session rules may not take
    `isPlaying` true as heard, as already decided under CCR-12.
- Still to do: 5 and the second AirPods case, today or another day; 10 on another day, with the AirPods setting from the brief; 6 to 9 later. The lock rule (trial 5) is needed before task 4, trial 9 before task 6.

### Task 1a: the loop ends by itself

**Goal.** A forgotten automation can't keep a sound going into the night, and a normal stop never looks like a failure.
**Acceptance criteria**
1. A loop ends by itself 20 minutes after its start, also when the process gets no beat. The table names the time limit as the cause, so
   it can't be taken for a stop by iOS. A new start gets a new 20 minutes; a start while the loop plays does not extend it.
2. After a failed start the session is deactivated, whichever step failed after the activation.
3. The test of start and stop compares the whole list of events, so that an unexpected failure at the end fails it. If deactivation does fail
   right after a stop, report it: don't hide it.
4. Tests for 1 and 2 that don't wait 20 minutes. The check script, S1Kit's tests, lint and `check-privacy.sh` pass, without warnings.

**May change.** `Spikes/S1-intent-audio/`, and the plan and report under this task. **Out of scope.** The other audit findings.
**Main risk.** A limit that counts on the one-second beat, which doesn't run while the app is suspended.

**Plan (implementer, 2026-12-23).**
- *Limit, twice.* The player gets a finite number of repeats, 20 minutes in all, so it ends without any code of ours. A timer on the continuous clock,
  which also counts while suspended, stops it 20 minutes after the start: without it, a loop suspended after 5 minutes could go on hours later. Every start and beat
  checks the same deadline, so an end at the limit is never logged as "stopped by itself".
- *Failed start.* Any failure after the activation deactivates the session.
- *Tests.* The limit, the player and the activation call are passed in: a limit of 2 s, players that fail, and a list of the activation calls, as
  `AVAudioSession` doesn't tell whether it is active. The start and stop test compares the whole list.
- *What could go wrong.* A real deactivation right after a stop may fail as busy. Then the test fails, and I report it.

**Report (implementer, 2026-12-23), code at 5ec59ad.**
- *Files.* In `S1Kit`: `LoopPlayer.swift`, `Event.swift`, `Table.swift`, `PlayerTests.swift`; and this log.
- *Runs, on this code, one at a time.* `S1Kit` on NC-ws1: 24 of 24 passed. Check script: 9 of 9. Unsigned iOS build: succeeded. No warnings in the test and
  iOS builds. Lint clean, `check-privacy.sh` exit 0. The other Verify commands: not run, nothing in `Packages/` or the app changed.
- *Criterion 1.* As planned: 800 plays of 1.5 s, and a deadline. The table says "Sound stopped: our time limit". Tested with a limit of 2 s and no beat, with a
  start halfway that doesn't extend it, and a new start that gets the whole time.
- *Criterion 2.* Tested for a sound that can't be made, a refused `play()` and a player that never moves. If the activation itself fails there is nothing to undo, so no
  deactivation is tried.
- *Criterion 3.* The whole list is compared. The real deactivation right after a stop did not fail in this run on the simulator. The iPhone may differ; it would show as
  "FAILED at deactivate" right after "Sound stopped".
- *Not verified.* A real 20 minutes, the end by the player's own count (only the count is tested), and the deadline after a real suspension.
- *Known gap.* The 20 minutes count from `play()` in clock time. If the app is suspended before the end and runs again after it, "our time limit" is logged then, after the
  red gap row: the sound itself had stopped earlier, at the suspension.

### Task 1b: the S1 actions don't appear in Shortcuts (handed out 2026-12-23)

**Seen by Ryan (2026-12-23).** No S1 action in the automation's action search or app list, also after opening the app once and restarting the iPhone. The
trials that need an automation are blocked. Ryan asked for a fix and a reinstall.
**Checked in a new iPhone build of the same code** (the installed build itself was not inspected):
- `Metadata.appintents` is in the app, and holds all three intents with their titles. All are `isDiscoverable: true` and run in the background. No warnings or errors.
- The extraction steps ran for both the package and the app. "No AppShortcuts found": there is no `AppShortcutsProvider`.
- The app's display name is "S1 Spike". The manager had told Ryan "S1IntentAudio".
**So** missing metadata and `isDiscoverable` are ruled out for this build. The cause is not known. Suspects, none tested: no `AppShortcutsProvider`;
the iPhone didn't index the app; the package's intent makes iOS refuse the whole metadata.
**Researcher (2026-12-23).** No confirmed cause and no confirmed fix. Apple's pages don't say that plain actions need an `AppShortcutsProvider`, and say nothing about
a package making iOS refuse the metadata. Both are experiments.

**Goal.** Ryan can choose "S1 Start" in an automation. One review and audit covers both versions, so that a failed first try costs only a reinstall.
**Acceptance criteria**
1. The app target has an `AppShortcutsProvider` with S1 Start and S1 Stop, and the app calls `updateAppShortcutParameters()` at launch. No phrase or title names a subject.
2. The build number is above 1.
3. Two schemes with the same bundle ID and the same behaviour: `S1IntentAudio`, with the package's intent, and `S1IntentAudioNoPackage`, whose metadata
   holds only the two app intents. Nothing else differs.
4. The check script passes, now also on two builds for an iPhone. S1Kit's tests, lint and `check-privacy.sh` pass, without warnings.
5. If it can be done on NC-ws1: say whether Shortcuts there lists the actions of the old and the new code. If it can't, write "not checked".

**May change.** `Spikes/S1-intent-audio/`, and the plan and report under this task. **Out of scope.** Sound, log and table.
**Main risk.** The metadata is right, as it already was, and the iPhone still doesn't list the actions: only the iPhone can show that.
**On the iPhone.** Delete the old app, install the first version, open it once, look in Shortcuts. If the actions are missing, the same with the second. If the second works and the
first doesn't, trial 9 is answered: real intents can't live in a package this way, and ws0 must know.

**Plan (implementer, 2026-12-23).**
- *Shortcuts.* `S1Shortcuts` (`AppShortcutsProvider`) in the app target; `updateAppShortcutParameters()` in `didFinishLaunching`. Build number 2.
- *Two versions.* The package's intent moves to a library of its own, `S1PackageIntent`, in the same package. A second target uses the same `App/` folder but
  neither links that library nor names it (one compilation condition). Product and module name stay `S1IntentAudio` in both, as the system may
  use the names. Rejected: only leaving out `AppIntentsPackage`, since the intent would still be in the binary.
- *Simulator.* Install the old code (9365e2c), then both new versions, each on its own, and look at what Shortcuts on NC-ws1 has indexed.
- *What could go wrong.* The simulator lists the actions of the old code too. Then it can't show the fault, and only the iPhone decides.
**Report (implementer, 2026-12-23), code at e6adc0a.**
- *Files.* In the spike: `App/Intents.swift`, `App/S1App.swift`, the project and a second scheme, `S1Kit/Package.swift`, the package's intent (moved to
  `S1PackageIntent`), one import in `PlayerTests.swift`; and this log.
- *Runs, on this code, one at a time.* Check script: 11 of 11 passed; the new device checks look right. S1Kit's tests on NC-ws1: 24 of 24 passed, now with
  `-scheme S1Kit-Package`: with two libraries in the package, `-scheme S1Kit` has no test action any more and fails. Lint clean, `check-privacy.sh` exit 0, no warnings.
  The other Verify commands: not run, nothing in `Packages/` or the app changed.
- *Cause, on the simulator: our `AppIntentsPackage` declaration.* With it, iOS on NC-ws1 refused the metadata of the whole app, also of the intents in the
  app itself (`aggregateMetadataIsEmpty` in the log of `linkd`). Each version was installed on its own; what the system and Shortcuts had indexed was then read:

  | Version | Actions indexed |
  | --- | --- |
  | Old code, 9365e2c | none (2 of 2 installs) |
  | Old shape plus `AppShortcutsProvider` | none (2 of 2); also none with ad hoc signing, and none in a Release build |
  | The same app, only the file `extract.packagedata` removed | all three |
  | Final `S1IntentAudio`, declaration dropped, intent still in the package | all three; also in a Release build |
  | `S1IntentAudioNoPackage` | the two app intents |

  So a missing `AppShortcutsProvider` was not the cause there, and an intent can live in a package without the declaration. Why iOS refuses it is not known.
- *Change to the plan.* Neither version has the declaration now. The package's intent is still in the app's metadata and in its binary.
- *Criterion 5.* The library of Shortcuts on NC-ws1 shows "S1 Spike" with S1 Start and S1 Stop for the final `S1IntentAudio`. For the old code it showed nothing of S1. The action
  search inside an automation was not opened: only its index was read, and that it uses this index is an inference.
- *Not verified.* The iPhone: the same symptom fits, but its log was not read. Whether an action runs when Shortcuts starts it, for either kind of intent. A signed
  iPhone build. That the package's intent runs is trial 9.
- *For ws0 and task 6.* `AppIntentsPackage` with a local, statically linked package had this effect here, Xcode 26.6 and the iOS of NC-ws1. A check of what is in the built metadata doesn't
  show it: all three intents were there. A test for the real app has to look at what the system lists. Widgets and dynamic frameworks were not tried.
- *Correction.* My first comparison of the final versions read entries left from the version before. The table's last two rows come from runs that started from an empty index,
  except the Release build, which followed a version with nothing indexed.


**On the iPhone (2026-12-23).**
- Build 2 (Debug, first version): Ryan sees no S1 action, also after a restart. It was the build on the phone. So the declaration was not the only cause, or not the cause there.
- Build 3 is installed: `S1IntentAudioNoPackage`, **Release**, no change to the source. Its metadata holds both actions and both App Shortcuts. **Result: Ryan sees S1 Start in a normal
  shortcut and in a new automation.** Whether it runs from there is trial 1.
- Suspect: a Debug build keeps the app's code in a separate `.debug.dylib`; Release doesn't. One project reports that its iPhone listed nothing until
  `ENABLE_DEBUG_DYLIB = NO` (researcher; one report, another iOS version, no word from Apple). Why the simulator lists it anyway is not known.
- Build 3 changes two things at once, Release and no package intent, because of the time. So the cause isn't proven, and trial 9 stays open until the
  first version is tried as a Release build. It has to be settled before task 6, as the real intents are planned in a package. The iPhone's log wasn't needed.
- Not done: a review or audit of build 3 as a Release build. The source is the same as audited at dfdde55.

### Task 2a: which way of deleting leaves no old text behind (handed out 2026-12-23)

**Goal.** Choose by experiment how `deleteAll()` works, before the store is built on it (D8, D9). The answer is kept, not the code.
**Acceptance criteria**
1. Tests in `NightcueSessionsTests`, on NC-ws1, with a SwiftData store on disk in a temporary folder, `cloudKitDatabase: .none`, and a throwaway model made in the test
   target. The store is written as the real one will be: a value is saved, changed and saved again, then deleted, with the container still open.
2. Two unusual texts, one short and one of at least 20,000 characters, each different at every save, so that old values can be told apart.
3. The search reads the bytes of every file under the folder, hidden ones and side files too, for each text in UTF-8 and UTF-16. **It first proves that it can find
   them:** before the delete, each current text is found. A method without that proof doesn't count.
4. Compared, each on a fresh store: rows deleted and saved; the same plus the history deleted; `erase()`; and rows and history deleted, then vacuum and truncation of the
   `-wal` file over a separate SQLite connection.
5. For each method the report says, per file: what was found right after the delete, and after the container was released. And whether a save and a read work in the same
   run, and after the store is opened again.
6. Each method runs at least 5 times. One failure in 5 is a failure.
7. The report names the method to use and one rejected alternative. If none passes, it says so and proposes nothing that isn't shown.

**Builds.** Only once the manager says that ws1 has the build turn. The plan can be written before that.
**Tests.** None from the manager: the result is a finding. The acceptance test for `deleteAll()` comes with task 2 and searches the real store in the same way.
**May change.** `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** The real store, the widget's file, the iPhone, protection class and backups (task 9).
**Main risk.** A pass because the text was never in the file in a form the search knows, or because it was still only in memory. Criterion 3 is there for that.
**Not shown by this.** The simulator isn't the iPhone: task 9 repeats the search there. And a search of files says nothing about the flash memory below them.

**Plan (implementer, 2026-12-23)**
- **Files,** all in `NightcueSessionsTests`: `ByteSearch.swift` (search and marks), `ByteSearchTests.swift` (the search tested on files made by hand),
  `DeletionExperiment.swift` (throwaway models, the four methods, the runs and the printed table). `PlaceholderTests.swift` goes.
- **Marks.** Every saved value is made of its own 24 random capital letters: once for the short text, repeated to at least 20,000 characters for the long
  one. A long text is split over several SQLite pages, so it never lies in the file in one piece and a search for the whole of it would miss it.
- **Search.** One pass over the bytes of every file under the folder, looking for any 8 letters in a row of any mark, in UTF-8 and UTF-16 (both byte orders). A half
  overwritten value counts as found: any trace is a failure. The table says "whole" or "part".
- **Proof.** Before each delete, all current texts must be found whole, or the run fails as invalid. As the store may hold only one encoding, the
  UTF-16 search is proven on files made by hand.
- **Two situations for each method,** since the text lies in different files: (A) everything written in one run, probably still in the `-wal`; (B) written, the store closed
  and opened again, changed, then deleted, so old text is in the main file too. 4 methods x 2 situations x 5 runs = 40 runs, each in a fresh folder.
- **Looked at in every run:** the files right after the delete; a read (nothing left), a save and a read with the same container; the files after the container is
  released, with a weak reference to show that it is; a read and a save after opening again.
- **The saves of the same-run check come after the first search,** so that new text can't overwrite old text before it is looked for. For the search after
  release, each run is made twice: once with those saves and once without.
- **One extra question:** a second model with a row that isn't deleted. `deleteAll()` belongs to one store, and `erase()` takes no type, so it may take the
  other stores' rows with it.
- **What could go wrong:** a method crashes the test process instead of throwing (then it is run alone and reported as such); the container stays alive
  because something holds it (the weak reference shows it, and the run says so); vacuum finds the file busy (its result codes are checked and printed).
- The tests fail only on an invalid run. What each method leaves is printed, not asserted, except that the chosen method must be clean every time.

**Report (implementer, 2026-12-23): use "rows and history deleted, then vacuum and truncation over a separate SQLite connection"**

Each cell: runs with old text, of 20 (2 situations x with and without saves after the delete x 5). `test.store-shm` was clean in every run.

| Method | `test.store`, right after | `-wal`, right after | `test.store`, after release | `-wal`, after release | Save and read, same run | Opened again | Other model's row |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Rows deleted and saved | 10 | 20 | 20 | 0 (empty) | works | works | kept |
| The same, and history | 10 | 20 | 20 | 0 (empty) | works | works | kept |
| `erase()`, then a new container | 0 | 0 (empty) | 0 | 0 (empty) | works | works | **gone, 20 of 20** |
| **Rows, history, vacuum, truncate** | **0** | **0 (empty)** | **0** | **0 (empty)** | **works** | **works** | **kept, 20 of 20** |

- The 10 are the runs opened again before the delete: there the old text is in the main file too. What was left was always whole, in both the short and the long
  text, and included values that had been replaced long before the delete.
- The last method was also clean in an earlier full round of 20 runs, so 40 of 40.
- **`erase()` with the container still in use ends the app.** A read with the same context: fatal error in SwiftData, "Editors must register their
  identifiers", 2 of 2. With a new context of the same container the first read gave nothing, without an error, in the 5 runs that finished, and the first save then ended the process, 1 of 1
  (Core Data: "no persistent stores"). Not repeated 5 times, since one failure is a failure. These two aren't in the test run, as each would stop it.
- **Rejected: `erase()` and a new container.** Its files are clean, but it empties the whole container, so `deleteAll()` on one store would delete the
  other three as well, and anything still holding the old container would crash.
- **For the real store:** the order is delete, save, delete history, `VACUUM`, then `wal_checkpoint(TRUNCATE)`, with `temp_store = MEMORY` so that no temporary copy is
  written elsewhere. If another connection is reading, `VACUUM` succeeds and the truncation returns busy: old text was still there. After the reader had gone,
  the same call left nothing. So `deleteAll()` has to check every result code, and throw or try again. A test covers this.
- **Proof of the search:** in each run all six current texts were found whole before the delete, or the test fails. UTF-8 and both UTF-16 orders are proven on files made by hand.
- **Files:** `ByteSearch.swift`, `ByteSearchTests.swift`, `DeletionExperiment.swift`, all in `NightcueSessionsTests`; `PlaceholderTests.swift` removed.
- **Change from the plan:** `erase()` became three cases (same context, new context, new container), as the first crashed.
- **Run on the final code:** `xcodebuild test -scheme Features-Package` on NC-ws1: exit 0, 15 tests, no compiler warnings. `swift format lint`: exit 0. `check-imports.sh`: exit 0.
  `check-privacy.sh`: exit 0. Not run: Shared and the Nightcue app, as nothing there changed.
- **Not verified:** the iPhone; a real app that is killed between the delete and the truncation; a full disk during `VACUUM`; several contexts in use at the same time;
  texts inside stored `Codable` values or external storage, which the throwaway model doesn't have.
- **Known gaps for task 3:** if the app is killed or the vacuum fails halfway, the rows are gone but their text stays until the clean-up runs again. A mark that the clean-up
  is unfinished, checked at launch, would close that. No Apple text was found that supports a second SQLite connection beside SwiftData (D9), so this rests on the test, and
  the test has to run again on each new iOS version.

### Task 2: the store's container and the subjects (handed out 2026-12-23)

**Goal.** Subjects are kept on the phone, survive a relaunch, stay out of backups, and are gone from the files after `deleteAll()`, also when that was cut short.
**Acceptance criteria**
1. `public` type `NightcueStores` with `init(folder: URL) async throws` and `subjects: any SubjectStore`. It makes the folder if needed and keeps every file of the store in it.
   The caller gives the folder; nothing in the module opens the real App Group folder yet. `cloudKitDatabase: .none`, default file protection.
2. `SubjectStoreConformance` finds no violation. Subjects are the same after opening again.
3. The folder is marked as left out of backups at every opening, also if the mark was reset.
4. `deleteAll()` uses the method of task 2a. After it returns, no file in the folder holds an earlier or current name, also with other readers in the same
   process. The store works on in the same run. It checks every result code and that no history is left.
5. If the clean-up can't finish, `deleteAll()` tries again for a few seconds at most, then throws. The subjects are gone for the reader all the same. A mark that the clean-up is due is written
   **before** the first row is deleted, and removed only after success. Every opening that finds it finishes the clean-up, without deleting what was saved since. If that fails, the
   store opens all the same and the mark stays.
6. A folder that can't be made, or a damaged store, throws. Nothing is deleted or replaced by itself.
7. No error text, log or file name holds a subject name. No force unwraps or `try!`.
8. Unit tests of your own: killed after the mark and before the delete; killed after the delete and before the clean-up; a failed save changes nothing, and the store stays usable after it.

**Tests.** `SubjectStoreAcceptanceTests`, 8 tests: `followsTheContract`, `subjectsAreThereAfterOpeningAgain`, `theFolderIsLeftOutOfBackupsAtEveryOpening`, `deletingAllLeavesNoNameInAnyFile`,
`deletingAllWhileOthersReadLeavesNoName`, `anUnfinishedCleanUpIsReportedAndFinishedLater`, `aFolderThatCannotBeMadeThrows`, `aDamagedStoreThrowsAndIsNotReplaced`. They don't compile until
the type exists. The manager tried them on two throwaway stores: one that only deletes rows fails three of them, one with the method of 2a passes all.
**Builds.** Only once the manager says that ws1 has the build turn. The plan can be written before that.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Sessions, nights and scores (2b, 3); the widget's file; the App Group folder and protection class on the iPhone (task 9). Deleting one subject doesn't clean the
files: the brief asks that only of deleting everything.
**Main risk.** A `deleteAll()` that reports success while a name is still in a file.

**Plan (implementer, 2026-12-23)**
- **Files in `Sources/NightcueSessions`** (`Placeholder.swift` goes):
  - `NightcueStores.swift`: the public type and `NightcueStoresError`, which holds only a step and a number. Every system error is turned into it, since Core Data's errors can
    carry the values of the row that failed.
  - `StoreFile.swift`: one actor that owns the container and the folder: opening, backups, the mark, deleting all rows of one model, the clean-up. Tasks 2b and 3 use it too.
  - `CleanUp.swift`: the second SQLite connection (vacuum, truncation, every result code checked) and `Turns`.
  - `SubjectRecord.swift`: the model and the `SubjectStore`. Apps and class times are kept as JSON in one field each.
- **A new `ModelContext` for every call.** A failed save then leaves nothing behind in a context for the next save to write, and no context holds old names or rows.
- **`deleteAll()`:** write the mark and sync it to disk; delete the rows; then delete the history, vacuum, truncate, and check that the history is empty; remove the mark. Busy or failed
  steps are tried again until 3 seconds are over, then it throws and the mark stays. The rows are deleted once, not in each try: a save that arrives during the clean-up must survive.
- **One clean-up at a time in the process** (`Turns`). Otherwise the clean-up of one opening could remove the mark that another `deleteAll()` has just written. It
  runs in a task of its own, so that a cancelled caller doesn't cut it short.
- **Opening** with a mark: the same clean-up, 1 second at most, without deleting rows. If it fails the store opens and the mark stays.
- **Unit tests:** the three of criterion 8, the first two by calling the inner steps and stopping there; a failed save through an SQLite trigger that refuses the insert; the same for a failed delete;
  odd names (empty, emoji, long); a rename seen by a second opening; a cancelled `deleteAll()`; a save during a held-up clean-up survives; the error text. The test of task 2a stays, as it guards the method on new iOS versions.
- **What could go wrong:** a killed process can't be made in a test, only the state it leaves; a full disk can't either, so the trigger stands in for it. A save by another opening may meet
  the vacuum's lock: SwiftData is expected to wait, and the acceptance test with readers doesn't cover a writer, so I add one.
- **One point to know:** if the app is killed after the mark and before the delete, the subjects are still there at the next opening, and stay. `deleteAll()` never returned, and criterion 5
  forbids deleting at opening what may have been saved since. And if the rows can't be deleted at all, for example with a full disk, `deleteAll()` throws and the subjects are still
  readable. "Gone for the reader" holds only when the clean-up is what failed.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-23)**
- **Files:** `NightcueStores.swift`, `StoreFile.swift`, `CleanUp.swift`, `SubjectRecord.swift` in Sources (`Placeholder.swift` removed); `StoreTests.swift`, 12 tests.
- **Run on the final code,** on NC-ws1: `xcodebuild test -scheme Features-Package`: exit 0, 34 tests, 8 of them the acceptance tests. Store and acceptance tests 5 more times: exit 0, 100 of 100.
  `-scheme Nightcue`: exit 0, 3 tests. `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0. No compiler warnings. Not run: Shared, as nothing there changed.
- **Found while testing, and changed from the plan:**
  1. **Core Data writes text values to its log** when it takes a failed save for a collision: the first version's log showed the subject's name in plain text. Now a record is an id and one
     block of data (the subject as JSON), and the same failure logged only `<NSData len=214>`. A test checks that no field of the model is text. **Tasks 2b and 3 need the same.**
  2. **Such a failure ends the process,** and Swift can't catch it. Seen with a trigger that breaks a rule of the database, with and without a unique id. With the unique mark, a refused insert was
     even dropped without an error. So the id is not marked unique, and one write runs at a time in the whole process, which also keeps two openings from making two rows with one id (tested). Another
     process that writes could still cause a collision: one more reason for D8.
  3. An SQLite error that isn't a broken rule is thrown as it should be: nothing changes and the store works on. The tests use that kind, as a stand-in for a full disk.
- **`deleteAll()` when the rows can't be deleted:** it throws with step `write`, the subjects stay readable and the mark stays. The next opening then only cleans, which is harmless.
- **Night edge cases:** 6 (killed): the state after a kill at both points is tested, not a real kill. 7 (locked phone): default file protection, not verified before task 9. 10 (storage
  full): only the stand-in above. The rest doesn't touch this task.
- **Not verified:** the iPhone; a real kill; a really full disk; a store before the first unlock; whether the system log on an iPhone shows what the test's output showed.
- **Known gaps:** the folder is marked for backups at each opening, not after each save. A record that can't be decoded makes `all()` throw, and hides the other subjects until it is repaired.
  A clean-up blocks other writes for the length of one try. With a reader in the way SQLite waits up to 0.1 s per step; the total was not measured.

### Task 2c: a damaged store, and an unfinished clean-up that can be seen (handed out 2026-12-23)

**Goal.** Findings 1, 4 and 5 of the audit of task 2. Ryan can always delete everything, also when the store can't be opened, and the app can say when a deletion isn't finished.
**Acceptance criteria**
1. `static func erase(folder: URL) async throws` on `NightcueStores` removes the store in the folder without opening it. Its comment says that it is only for an explicit "delete everything" by Ryan,
   never as an answer to a failed opening. After it, no file in the folder holds a name, and a new, empty store can be opened there.
2. It throws, and changes nothing, while any opening of that folder is alive in the process. No store in the folder: it does nothing.
3. Cut short at any point, it doesn't leave a mix of old and new: a mark is written and synced before the first file goes, and removed last. An opening that finds it finishes the erasing first,
   since Ryan asked for it and nothing can have been saved since. If that fails, the opening throws.
4. `wasCleanUpDueAtOpening: Bool` says whether a clean-up was due when this opening began, also if it is done by now. `isCleanUpDue() async -> Bool` says whether one is due now.
5. One list of models, used by the container and by the test against text fields. That test allows only UUID, Data, Date, Bool and numbers, so that an enum with a text value fails too. Show once,
   by a throwaway change, that it fails for a model with such a field, and say so in the report.
6. Unit tests of your own: erasing cut short after the mark, and after the main file but not the `-wal` file is gone.

**Tests.** `DamagedStoreAcceptanceTests`, 4 tests: `erasingADamagedStoreLeavesNoNameAndANewStoreOpens`, `erasingAnOpenStoreIsRefusedAndChangesNothing`, `erasingWhereThereIsNoStoreDoesNothing`,
`aCleanUpThatIsStillDueCanBeSeen`. They were not tried on a throwaway store: if one can't be met, say so. The 9 of task 2 still pass.
**Builds.** Only once the manager says that ws1 has the build turn.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Telling "locked since the restart" or "storage full" from "damaged" (task 9); any screen or button (ws5); nights and scores (3).
**Main risk.** A way to erase that can hit a healthy store.

**Plan (implementer, 2026-12-23)**
- **Files:** new `Folder.swift` (marks, syncing, which openings are alive, erasing); changes in `StoreFile.swift` and `NightcueStores.swift`; `StoreTests.swift` and a new `EraseTests.swift`.
- **Which openings are alive:** a list for the process holds a weak reference to every open `ModelContainer`, so it counts what is really open and not what we remember to sign off. The
  folder is known by its number in the file system, not by its path: another spelling or a link must not get around the check.
- **Erasing and the first part of opening take turns** (one lock): otherwise an opening could begin between the check and the removal.
- **`erase`** waits up to half a second for openings that are just being let go, then throws `stillOpen` and has changed nothing. Then: write and sync the mark `erase-due`; remove the files; sync the
  folder; remove the mark.
- **It removes only files whose names the store makes** (`nightcue.store…`, `.nightcue_SUPPORT`, the marks), not everything in the folder. A wrong folder then loses nothing else. Rejected:
  emptying the folder.
- **Opening** finishes an erasing that is due before it opens anything, and throws if it can't, also if only the mark can't be removed: a store that is used while the mark is there would be
  erased at the next launch.
- **`wasCleanUpDueAtOpening`** is read first of all. An erasing that was due doesn't count for it: the criterion speaks of the clean-up.
- **Models:** `StoreFile.models`, used by the container and the test. The test also runs on a small model with an enum with a text value, which it must refuse. The throwaway change is done as well.
- **Own tests:** the two of criterion 6; an erasing that can't be finished makes the opening throw and is finished later; an erasing whose mark can't be written changes nothing; the same folder under
  another path; other files in the folder stay; openings and erasings at the same time.
- **What could go wrong:** a container that something still holds after a failed or a finished opening, so that erasing is refused for no reason. The acceptance tests would show it.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-23)**
- **Files:** `Folder.swift` (new), `StoreFile.swift`, `NightcueStores.swift`; `EraseTests.swift` (new, 8 tests), `StoreTests.swift`.
- **Run on the final code,** on NC-ws1: `xcodebuild test -scheme Features-Package`: exit 0, 47 tests, 13 of them the acceptance tests, all met. Store, erase and acceptance tests 5 more times: exit 0, 165 of 165.
  `-scheme Nightcue`: exit 0, 3 tests. `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0. No compiler warnings. Not run: Shared, as nothing of mine there changed.
- **Criterion 5, the throwaway change:** an enum with a text value added to `SubjectRecord` made `noFieldIsText` fail and name the field; then taken out again. The test also always runs its check on a small
  model with a text, an optional text and such an enum, and has to find all three.
- **The main risk, erasing a healthy store.** `erase` refuses while any opening of the folder is alive, also under another path or through a link, and also if only `subjects` is still held (tested). It can't see an
  opening in another process (D8). A healthy store that is closed is erased: that is what the call is for, so the caller decides, and the comment says when not to call it.
- **Changed from the plan:** when several openings find an erasing that is due, the first does it and the others go on; my first version would have refused them. Tested.
- **For ws5 and ws0:** a refusal is the step `stillOpen`, after half a second of waiting. The app must let go of its `NightcueStores` and of every store it got from it before it erases.
- **`wasCleanUpDueAtOpening`** doesn't count an erasing that was cut short: criterion 4 speaks of the clean-up. The opening has then finished the erasing, or has thrown.
- **Not verified:** the iPhone; a real kill (the states it leaves are made by hand); a damaged store other than a broken start of the file; erasing before the first unlock, where I expect the mark not to
  be writable, so that nothing is removed.
- **Known gaps:** text that SwiftData might put in a file with a name we don't know would stay, since only known names are removed. With today's model none is made: after erasing, only a file that isn't ours was left (tested).
- **Build turn:** my first run may have overlapped with ws2's round, as the message to stop arrived while it was going.

### Task 3: nights and self-check scores, and the audit's fixes (handed out 2026-12-23)

**Goal.** The store keeps nights and scores, each kind can be deleted alone, and the findings of the audit of task 2c are closed first.
**Acceptance criteria, part A, fixes. A commit of its own, before part B**
1. No `stat()` in Sources: Apple wants a declared reason for it. A folder is recognised by its resolved path instead, and by nothing else that Apple's list of such calls may hold (file times, disk space,
   start-up time, user defaults). `python3 Tests/AppAcceptanceTests/Scripts/test_task17_privacy.py` passes. It is part of every "ready for review" from now on.
2. After the erase mark is removed, the folder is synced once more. Marks, and the removal of the erase mark, are synced with `F_FULLFSYNC`: `man fsync` says that a plain `fsync` may lose or
   reorder writes when the power goes. Where the file system refuses that call, it falls back to `fsync`.
3. A `NightcueStoresError` keeps its own step on its way out: an opening that meets another caller's unfinished erasing says `erase`. The comment of `erase` mentions cancellation.
4. `openingAndErasingAtTheSameTime` fails if not one erasing succeeded.
**Acceptance criteria, part B**
5. `nights: any NightLogStore` and `selfChecks: any SelfCheckStore` on `NightcueStores`. Both conformance suites find no violation. Both are the same after opening again.
6. The new models are in the one list, with no text field (D10). `deleteAll()` of one kind leaves the others alone, and no file holds anything of that kind afterwards. `erase` removes all kinds.
7. A night with numbers that aren't finite (NaN, infinite) is saved and read back as it was: `JSONEncoder` refuses them by default, and the night would be lost.
8. D11: a unit test for each of the three kinds reads a record in today's format from fixed bytes in the test. The report says what happens when a later version adds a model or a field: checked by opening
   a store that was made with the subjects' model alone.
9. A failed save of a night or a score changes nothing and is thrown.

**Tests.** `NightAndScoreAcceptanceTests`, 6 tests: `nightsFollowTheContract`, `scoresFollowTheContract`, `nightsAndScoresAreThereAfterOpeningAgain`, `aNightWithNumbersThatAreNotFiniteIsKept`,
`deletingOneKindKeepsTheOthersAndLeavesNothingOfItself`, `erasingRemovesEveryKind`. New in the tests of 2c: `erasingIsRefusedWhileOneOfTwoOpeningsIsLeft`. None of these 7 has run yet: if one can't be met, say so.
**Builds.** ws1 has the build turn, with the same rules as before.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Sessions (2b); saving through the night (ws0); the iPhone (task 9).
**Main risk.** A night that is lost because one value in it can't be stored.

**Plan (implementer, 2026-12-23)**
- **Part A,** in `Folder.swift`, `StoreFile.swift`, `NightcueStores.swift` and the tests:
  - A folder is known by `realpath()`, which follows links and `..`. A folder that was removed and made again counts as the same one: that refuses more, never less.
  - One `sync` for all marks: `F_FULLFSYNC`, and `fsync` if that is refused. The folder is synced again after the erase mark is removed.
  - The one place that turns errors into `NightcueStoresError` passes on an error that already is one.
  - `openingAndErasingAtTheSameTime` saves a subject before each round and counts an erasing only if that subject is gone. An erasing of nothing would count otherwise.
- **Part B:** new `NightRecord.swift`, `ScoreRecord.swift` and `RecordCoding.swift` (one JSON format for all kinds, with sorted keys, and with NaN and infinite numbers as strings).
  - `NightRecord`: the night's date, for replacing and order, and the block of data. `ScoreRecord`: subject id, date and the block of data.
  - A night whose own date is NaN: SQLite stores NaN as "nothing", so the date field gets a stand-in, and the block keeps the real value. Nothing is refused.
- **Own tests:** the three fixed records, read and written; a record with a field missing throws; a store made with the subjects' model alone; failed saves of a night and a score; a night with odd
  dates; replacing among many nights; the list of files after a migration.
- **What could go wrong:** the migration leaves a copy of the old store in the folder, with names in it: the test lists the files. A `Date` that doesn't come back exactly would break replacing.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-23)**
- **Commits:** part A is 80a1e54, part B the commit of this report.
- **Files:** A: `Folder.swift`, `StoreFile.swift`, `NightcueStores.swift`, `EraseTests.swift`, `StoreTests.swift`. B: `RecordCoding.swift`, `NightRecord.swift`, `ScoreRecord.swift` and `RecordTests.swift` (new, 8 tests),
  `SubjectRecord.swift`, `StoreFile.swift` (the list of models), `NightcueStores.swift`.
- **Run on the final code,** on NC-ws1: `xcodebuild test -scheme Features-Package`: exit 0, 63 tests, 20 of them the acceptance tests: all 7 new ones can be met. Store, erase, record and acceptance tests 5 more
  times: exit 0, 245 of 245. `-scheme Nightcue`: exit 0, 3 tests. `test_task17_privacy.py`: OK, 25 tests. `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0. No compiler warnings.
  Not run: Shared, as nothing of mine there changed.
- **Part A alone** was tested in a scratch copy without `NightAndScoreAcceptanceTests.swift`, which can't compile before part B: exit 0, 43 tests, the erase tests 10 times. So a checkout of 80a1e54 doesn't build
  its acceptance tests; the next commit does.
- **`F_FULLFSYNC`** is accepted for files and folders on this Mac's disk (tried with a small program). On the iPhone: not verified. The fallback to `fsync` was not exercised.
- **A later version (criterion 8):**
  - A new model: a store made with the subjects' model alone opens, keeps its subjects and takes nights. The change left no other file in the folder, and `deleteAll()` afterwards left no name.
  - A new field inside a record (a Core type): it has to be optional, or be given a value while decoding. Without that `all()` throws for old records, as a test with a missing field shows. A field that is removed or
    renamed in Core is the same case. So a contract change that adds a field needs a look at this, CCR-12 not yet, as no sessions are stored.
- **NaN as a night's own date:** the date field gets a stand-in and the block keeps the NaN. Two such nights replace each other, and they sort first. All other odd numbers come back as they were.
- **Night edge cases:** 10 (storage full): a failed save of a night is thrown and the earlier record stays, shown with the stand-in for a full disk. What then happens to the night's record is ws0's. 7 (locked) and 6 (killed): as
  in task 2, open until task 9. 9 (time zones): the store keeps exact moments. If the time zone changes between two saves of one night or day, "start of the day" is another moment, and both are kept.
- **Not verified:** the iPhone; a loss of power; a real full disk; whether the night's date, the score's date or its subject id is logged when two saves collide. The three are fields of their own, and D10 leaves
  that check to 2b.
- **Known gaps:** a night that can't be decoded makes `nights(last:)` throw for all of them (D11).

### Task 3b: the store stays small, and what a collision logs (handed out 2026-12-23)

Split off from task 2b, because it doesn't need CCR-12. From the audit of task 3, findings 1 to 4.
**Goal.** A year of nights doesn't fill the store with old changes, and it is known whether a date or an id can reach the system log.
**Acceptance criteria**
1. Each opening deletes the change history from before it, once. If that fails, the store opens all the same and nothing saved is lost. It sets no mark: `wasCleanUpDueAtOpening` stays false.
2. Measured on the simulator with 10 nights of 400 saves each, with and without the trimming: size of the files, time of the next opening, time of a `deleteAll()`. The trimming holds up that opening
   by at most a second. If it takes longer, the report proposes another way. A year is given by calculation and named as such. The measuring code isn't part of the test run.
3. D10: what Core Data logs of the night's date, the score's date and the subject id when two saves of such a row collide, with the exact form redacted to "value" or "length only". If a value is
   logged: stop and report before changing a model, as the queries need these fields. Made-up values only. The check may end the test process, so it isn't part of the test run either.
4. Comments: at `wasCleanUpDueAtOpening`, that it covers one `deleteAll()` only, and that "delete everything" needs `erase` or a mark of the caller's; at `erase`, never to move the folder while it is open.

**Tests.** `StoreSizeAcceptanceTests`, 1 test. It was run on 270c266 and fails there for the right reason: the old changes are still in the file after opening again.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Sessions; making the file smaller at each opening (free pages are used again).
**Main risk.** Trimming that loses a saved row, or that hides an unfinished clean-up.

**Plan (implementer, 2026-12-23)**
- **Files:** `StoreFile.swift` (one more step in `open`), `NightcueStores.swift` (comments), `StoreTests.swift`.
- **Trimming:** after a clean-up that is due, `open` deletes SwiftData's whole change history once, in one try, under the same lock as every write. A failure is swallowed there. It neither reads nor
  writes a mark, and runs after the clean-up, so that it can't make an unfinished one look finished. Nothing in the module reads the history.
- **Own tests:** a history that can't be deleted (an SQLite trigger on Core Data's table): the store opens, every kind is kept, no mark, and the next opening trims; trimming while a clean-up stays due leaves
  the mark; two openings, one of them trimming while the other saves.
- **Measuring and the log check** run in a copy of the packages in the scratch folder, with a switch for the trimming that the real code doesn't have. Nothing of it goes into the repo, only numbers and conclusions.
  - Nights grow like real ones: a cue more with most saves, up to 180. One opening per night.
  - Collisions: two containers on one file, past our lock; and a refused insert, as an insert binds every field. Each in a run of its own. I look at the test's output and at the simulator's system log, as these can
    differ in what they hide.
- **What could go wrong:** deleting a long history the first time takes more than a second. Then: in pieces, or after the opening. The numbers decide.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-23)**
- **Files:** `StoreFile.swift` (`forgetChanges`, called once at the end of `open`), `NightcueStores.swift` (comments only), `StoreTests.swift` (3 new tests). No model was changed.
- **Run on the final code,** on NC-ws1: `xcodebuild test -scheme Features-Package`: exit 0, 75 tests, 26 of them the acceptance tests. `StoreTests` and `StoreSizeAcceptanceTests` 10 times: exit 0, 172 passes, no
  failure. `-scheme Nightcue`: exit 0, 3 tests. `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK. No compiler warnings. Not run: Shared, as nothing there changed.
- **Criterion 1:** with a history that SQLite refuses to delete, the store opens, keeps everything and sets no mark; the next opening trims. Trimming beside a clean-up that can't finish leaves its mark.
- **Criterion 2,** one run on the simulator, 10 nights of 400 saves, a cue more with each save up to 180, one opening per night:

  | | with trimming | without |
  | --- | --- | --- |
  | size of the files, closed | 336 KB | 808 KB |
  | openings after a night | 2 to 3 ms | 0 to 1 ms |
  | next opening after the ten nights | 9 ms | 5 ms |
  | `deleteAll()` of the nights | 11 ms | 28 ms |

  - The first trimming of a long history: 4,000 changes 27 ms, 40,000 changes 117 ms (4 ms without). So it stays far below a second here. Not measured on an iPhone.
  - **A year, by calculation, not measured** (365 nights, growing evenly): about 8 MB with trimming, 26 MB without.
- **Criterion 3 (D10): a value can be logged, in one of the cases I made. Models unchanged, as the spec asks; the manager decides.** The forms below were the same in the test's output and in the simulator's system log.

  | Case | What happened | Logged |
  | --- | --- | --- |
  | Two containers save the same night or score, the second one from an old read | no error; for the score I checked who wins: the last save | nothing |
  | One changes a score that the other has deleted | no error | nothing |
  | A real race past our lock: 600 saves by two containers, twice | no failed save, no row lost | no value |
  | SQLite refuses to change a score (a trigger) | the process ends | the content, length only: `SQLite bind[n] = <NSData len=n>` |
  | **SQLite refuses to insert a night or a score** (a trigger) | the process ends | **the date: `SQLite bind[4] = (timestamp)value`; the subject id: `SQLite bind[5] = value`;** the content, length only |

  - So a collision of two saves logged no date or id. A refused insert logs both, at the level "error", in plain text, several times. The first save of each night and score is an insert; a later save changes only the content.
  - I refused the insert by a trigger. Which real failures end in the same lines isn't known: a full phone or a damaged file might. Not tried.
  - No subject name, score or cue was logged: they are in the block of data.
  - **My proposal:** leave the models as they are. It takes a refused insert, the queries need the fields, and an id is random and means nothing without the store. The date does say which night. The other way is to
    keep the fields in the block and read every row for a query, which costs little at a few hundred rows.
- **Known gaps:**
  - Every opening now writes. If something outside our lock held the store's write lock, Core Data waited 240 s for one insert and then tried again (seen once). I'd expect an opening to wait too, but didn't test it. In
    the app nothing else opens the store. That makes "a widget must not open it" matter more.
  - The space of trimmed changes stays in the file and is used again. Only a `deleteAll()` makes the file smaller.
- **Cleaned up:** the measuring copy, its stores and logs, and my build files are deleted; NC-ws1 is shut down.

### Task 3c: no date and no id in the system log (handed out 2026-12-23)

From the audit of task 3b, finding 1, and small points of its review.
**Goal.** Whatever SQLite refuses, the log shows no night, no day and no subject id. Nothing has shipped, so no store has to be converted.
**Acceptance criteria**
1. Every field of every model is `Data`, the subject's id included. A night's and a score's date and the ids are kept as bytes of fixed length next to the block of data. `noFieldIsText` becomes a test that
   every field is `Data`, so that a later model can't bring this back.
2. Everything the contracts promise stays: replacing, the last nights, the half-open range of scores, the order, odd dates (not a number, infinite, before 2001). No query decodes the block of data of a night
   it doesn't return. If SwiftData can't compare or sort bytes, read only the keys and sort those in memory; say which it is, with what you saw.
3. The refused insert of task 3b again, for a subject, a night and a score, with made-up values: the system log and the test's output show no date and no id, as a value or as bytes. Not part of the test run.
4. Time of `nights(last: 30)` and of one save with 365 nights of 180 cues in the store, on the simulator. If either takes more than 100 ms, the report proposes another way.
5. Tests: a night saved many times is the same after an opening that trims. In `openingWhileAnotherOpeningSavesLosesNothing` at least one opening lies between the first and the last save. In
   `forgettingChangesIsNoCleanUp` the check of the history goes, or its comment says that the clean-up can cause it too.
6. The warning "vnode unlinked while in use" in the tests' output: which test causes it, and whether `erase` can remove files that SQLite is still closing. If it can, `erase` waits, or the report says why it is harmless.
7. The comment at `init(folder:)` says that each opening writes, and can wait long if another process holds the store.

**Tests.** `StoredFieldsAcceptanceTests`, 1 test. It should fail before the change; not run yet, as ws2 has the build turn.
**Builds.** Not before the manager says so. Plan and code can go on.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Sessions; the app ending on a refused insert (task 9).
**Main risk.** Nights or scores that come back in the wrong order, or are missing from a range, because bytes sort differently from dates.

**Plan (implementer, 2026-12-23)**
- **Files:** `SubjectRecord.swift`, `NightRecord.swift`, `ScoreRecord.swift`, `RecordCoding.swift` (bytes of an id and of a date), comments in `NightcueStores.swift`, the unit tests; `Folder.swift` or
  `StoreFile.swift` only if criterion 6 needs it.
- **Bytes:** an id is its 16 bytes, a date the 8 bytes of its number of seconds. Minus zero is stored as zero, and a date that isn't a number keeps its stand-in, so equal dates have equal bytes.
- **Finding:** saving looks for equal bytes, which a query can do. `Data` isn't `Comparable` in Swift, so I expect that neither a range nor sorting can be written as a query. Then a read fetches the keys alone, turns
  them back into dates, picks and sorts those, and fetches only the chosen rows. So nothing depends on how bytes sort. A key that has the wrong length makes the read throw (D11).
  - The chosen rows are fetched with a second query and not one by one from the first: a row that another opening deletes in between is then missing, where touching it could end the app.
- **Tests:** ids and dates to bytes and back; the range at its two ends, with odd dates and before 2001; 2,000 scores in one range; the changes of criterion 5; every field is `Data`.
- **Criterion 6:** in the scratch copy each test folder gets the name of its test, so the warning names it. Then: open, save, let go, `erase`, many times, with a look before the files go at whether SQLite still has
  the store open. If it does, `erase` waits for that, inside its half second.
- **Criteria 3 and 4** in the scratch copy, as in task 3b.
- **What could go wrong:** SwiftData fetching whole rows although only the keys were asked for (I look at its SQL); a query with thousands of chosen dates; two dates that are equal but have different bytes.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24)**
- **Files:** the three records, `RecordCoding.swift`, `StoreFile.swift` (`rollback`, `erase` waits), `CleanUp.swift` (`isInUse`), `NightcueStores.swift` (comment), `RecordTests`, `StoreTests`, `EraseTests`.
- **Run on the final code,** on NC-ws1: the store tests 20 times: exit 0, 66 tests each time, no failure. `-scheme Features-Package`: exit 0, 83 tests, 27 of them the acceptance tests. `-scheme Nightcue`: exit 0,
  3 tests. `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK (25). No compiler warnings. Not run: Shared, as nothing there changed.
- **Your new acceptance test** failed on the old models for the right reason: a night's and a score's date are TIMESTAMP. It can't see an id: a UUID is a BLOB column too, but was logged as its value. My test
  `everyFieldIsData` covers that.
- **Criterion 1:** done. **2:** done, but not by reading only the keys. `Data` can't be compared or sorted in a query (compiler). And SwiftData reads whole rows even with `propertiesToFetch`: 40 rows of 1 MB took
  16 to 18 ms with and without it. So all rows are read, and only the nights asked for are decoded (tested with a broken one among them).
- **Criterion 3:** a refused insert of a subject, a night and a score: the date and the ids are logged as `<NSData len=8>` and `<NSData len=16>`. No made-up date, id, name or score in the system log or the test's
  output, as text or as hex bytes. The process still ends.
- **Criterion 4,** simulator, 365 nights of 180 cues (7.6 MB): `nights(last: 30)` 17 to 18 ms, saving a night again 1.5 to 1.7 ms, a new night 1.3 to 1.5 ms.
- **Criterion 5 and 7:** done.
- **Criterion 6: found two things, both changed.**
  - The warnings came from three tests with a failed save. **After a failed write and then a good one, SwiftData kept the store open for good,** so `erase` was refused until the app started again. A
    `rollback()` after a failed write ends that: open for more than 1.5 s before, closed at once after, for insert, update, delete and `deleteAll()`.
  - Once in 20 erasings during simultaneous openings, SQLite still had the store open when `erase` was about to remove the files. `erase` now waits for SQLite too, inside its half second, and else throws `stillOpen`.
  - Left: the warning still comes now and then, for the `-shm` file. With named folders it came from `theFolderIsLeftOutOfBackupsAtEveryOpening` and `aSecondOpeningSeesARename`. Neither calls `erase`: they
    remove their folder at the end, just after letting go of the store. In 539 erasings no warning. The app never removes the folder itself, so I left it.
- **The tests that failed once** (at d61351b), and why:
  - `killedAfterTheDeleteAndBeforeTheCleanUp`: it looked into the files while SQLite was still closing and moving the text from the `-wal` file to the main file. Of 400 runs of it at once, the first look found the
    text in neither file 17 times, each time with the store still open just before; after waiting for the close it was in the main file in all 400. So the test now waits for the close.
  - `openingForgetsOldChangesAndKeepsWhatWasSaved`: SQLite's answer was "busy". No failure since the manager's timeout (350573b).
- **Known gaps:**
  - A refused insert still ends the app (task 9).
  - Nothing was timed on an iPhone. All nights are read for each call, so the time grows with the years.
  - `erase` is refused, with `stillOpen`, while anything outside the app has the store open, also when it finishes an erasing at opening; the store then stays closed. Nothing else opens it today (D8).
  - A store made before this task doesn't fit the new models. What happens then wasn't tried, as nothing has shipped.
- **Cleaned up:** build files, measuring copy and stores are deleted; NC-ws1 is shut down.

### Task 2d: one entry that can't be read (handed out 2026-12-25)
**Why.** Ryan's decision, passed on by ws0 (2026-12-25): "Start Night should name the night or session that can't be read, and delete only that one after I confirm." ws0's plan is in its log, "Task 20". This task is the store's part. NightcueCore doesn't change.

**Interface**, public on `NightcueStores`:
- `damagedEntries() async throws -> [DamagedEntry]`, oldest first, those without a date last.
- `delete(_ entry: DamagedEntry) async throws`.
- `DamagedEntry: Identifiable, Sendable` with `kind` (`.session`, `.night`), `date: Date?` and `id`.

**Criteria** (tests: `DamagedEntryAcceptanceTests`, tried on a rough solution and with seven planted faults)
1. Only a night or a session whose content can't be decoded is named. A night of which only the field for the date is damaged is read from its content, as sessions are already, also by `nights(last:)`.
2. `date` is a session's start or the night's `plan.night`, from the field; nil if that is damaged too or holds a stand-in.
3. If the store can't be read, it throws and names nothing. One kind that can't be read is enough for that.
4. `delete` looks again in the write that deletes. An entry that was changed, or can be read by now, stays, and it throws an error of its own kind. An entry that is gone already: nothing happens, no error. An entry of another store never deletes a row here.
5. The deleted text is gone from the files, as after `deleteAll()`: noted before, cleaned after, and finished at the next opening if it was cut short. A call that deletes nothing leaves no note of its own, and never removes one that was due before.
6. No subject, name or content in the type, in its description or dump, or in an error. A fingerprint of the content is fine.
7. An end that the tracker had noted for a deleted session blocks nothing afterwards.

**Unit tests, by the implementer:** a content that was changed but still can't be decoded; two damaged entries of the same date; a kill between the note, the deletion and the clean-up; another reader that holds up the clean-up (the entry is gone, and the error says `cleanUp`).

**Out of scope:** damaged subjects and scores (Ryan hasn't decided), any deletion by itself, repairing a damaged field, no change of a stored `@Model` (D16).

**Rejected:** the session's own id as the handle, as the field with it can be damaged and a night has none. Leaving out the clean-up for a single row, as its text would stay in the files.

**Main risk:** a healthy entry is named, and Ryan deletes it. That also happens if a type in NightcueCore changes so that old contents no longer decode: then every old night looks damaged. **Condition for ws0 and any later change of a stored Core type:** old contents have to go on decoding, shown by a test with a stored example, before it reaches the iPhone. The example stands in `OldContentAcceptanceTests` (asked for by ws0): two nights and two sessions, made up, as fixed text in today's format. So CI refuses such a change. Subjects and scores have no such example yet; they are never offered for deletion. Owner ws1, with the next task on the store.

**Plan (implementer, 2026-12-25; written beside the first version of the code, not before it)**
- **Finding:** `DamagedEntry.swift` decodes every night and session in one read. Its `id` is the store's own number for the row plus a hash of what is stored. The entry holds the date and nothing else.
- **Deleting:** in turn with the other deletions. Look, note the clean-up, look again and delete in one write, clean up. If nothing was deleted, a note of this call goes and an older one stays; it stays too if nobody can say whether the row is still there.
- **Row of another store:** all rows are read and compared, as asking SwiftData for a number it doesn't know may end the app.
- **Errors:** a new step `entryChanged` of `NightcueStoresError`.
- **A night's damaged date field:** read from the content, with the code of the sessions.
- **What could go wrong:** the entry might keep the store open, so that "Delete everything" is refused; a test holds one meanwhile.

**Report (implementer, 2026-12-25): ready for review**
- **Changed:** new `DamagedEntry.swift` and `DamagedEntryTests.swift`; `NightcueStores`, `StoreFile`, `NightRecord`, `SessionRecord`, `RecordCoding`; this log. No stored `@Model` has another field.
- **Runs on NC-ws1** (iOS 26.5): `Features-Package` succeeded, 184 unit, 143 acceptance and 1 placeholder test. 20 repeats of the store suites: 960 and 220 passed. Scheme `Nightcue` succeeded, 30 and 20.
- **Planted faults,** on the Mac: 11, of which 10 were found. Leaving out the first look is not found, as the look in the write decides; the first one only saves writing the note for nothing.
- **Unit tests asked for:** all four are there. Also: a failed deletion, with and without an older note; an entry that is gone; odd dates; an entry that is held while everything is erased.
- **Checks:** lint 0, `check-imports` and `check-privacy` no violations, `test_task17_privacy.py` OK. Two warnings of the compiler, both in `OldContentAcceptanceTests` (lines 52 and 82, a `#require` that is not needed).
- **Night edge cases:** nothing here runs in the night by itself. Killed halfway, a full phone (as a write that fails) and a clean-up that is held up are covered.
- **Not verified:** an iPhone; the time for many long nights, as each call decodes all of them. `swift test` of `Packages/Shared` and `Tools/replay` not run, as nothing there changed.
- **Known gaps:**
  - If only the date field of a night is damaged and that night is saved again, it gets a second row: `save` finds a night by that field. Before this task `nights(last:)` threw there, now it gives the night twice. Repairing the field was out of scope.
  - A date field with 8 wrong bytes passes for a date, so a damaged entry could be named with a wrong one.
  - An entry whose note was written and whose app was then killed is still there, while `wasCleanUpDueAtOpening` is true, as for `deleteAll()`.

### Task 2e: what a damaged file really looks like (written 2026-12-26; handed out after 6h)
**Why.** ws0's condition from its review of pull request 43: a test that damages a page inside the file, and no build in which entries can be deleted on the iPhone before that. The manager's trial with it, on the Mac, for each page of a small store: no healthy entry was ever named, and a kind that can't be read makes the call throw. **But it found a fault:** a long night lies on pages of its own, with the date field at their end. Damage there takes both, and eight zeros read as 2001-01-01. So the night is named with a wrong date, tonight's record passes for an old one, and ws0's `removeNight` would not see that it is tonight's.

**Criteria**
1. `DamagedPageAcceptanceTests` passes (switched off until this task): for each page of the file, filled with zeros or with 0x5A, either the call throws, or it names only entries whose content is damaged, each with its real date or none.
2. A date field that gives a date which can't be true counts as damaged, everywhere a date is read for finding or for `date`. Proposed: true means from 2020 to 2100. A healthy entry with such a date in its content stays readable, with that date.
3. A night whose field gives a wrong but believable date is found by its content when it is saved again (audit of 2d, 1).
4. A session whose id field is damaged can be ended and answered, by the id in its content (audit of 2d, 2).
5. Subjects and scores get stored examples too, as `OldContentAcceptanceTests` has for nights and sessions.

**Rejected:** a checksum in each row, as it changes the stored model (D16).
The tests for 3 to 5 are written by the manager at the hand-out.

### Task 2b: study sessions in the store (handed out 2026-12-24)

**Goal.** Sessions are kept with everything the rules of task 4 need, and the store stays small over a year of nights.
**Acceptance criteria**
1. `sessions: any StudySessionStore` on `NightcueStores`. The conformance suite with `endConfirmed` finds no violation. A finished, an unconfirmed and a running session are the same after opening
   again: a running one stays without an end.
2. The store has no study rules: it keeps short sessions, two running at once, and any number for one app. The rules are task 4's.
3. `StoreError.notFound` and `.endBeforeStart` reach the caller as they are, not as a `NightcueStoresError`. An end that isn't a number is refused as `endBeforeStart`, and changes nothing.
4. The new model is in the one list, without text fields: app and mode only inside the block of data. `deleteAll()` leaves nothing of the sessions in any file, their subject ids included, and keeps the
   other three kinds. `erase` removes them too. A store made with today's three models opens and takes sessions. A record in today's format is read from fixed bytes (D11).
5. The new model, `SessionRecord`, follows D10: every field is `Data`. Reads decode only what they return.
6. Audit of task 3c, finding 1: make a lookup fail (a damaged page after opening, or what you find) for a subject, a session, a night and a score, with made-up values, in the scratch copy. Search the system log and
   the test's output for the value, its bytes in hex, and the id as text. If any shows, look up without a predicate and compare in memory. Not part of the test run.
7. Audit of task 3c, finding 2: after a history that can't be deleted, a good save and letting go, `erase` succeeds. Extend `aHistoryThatCannotBeDeletedDoesNotKeepTheStoreClosed`, and roll back in
   `forgetChanges` and `removeDeletedText` if it is refused.

**Tests.** `SessionStoreAcceptanceTests`, 6 tests, and `StoredFieldsAcceptanceTests` now also asks for the table of `SessionRecord`. They don't compile before `sessions` exists; not run yet.
**Builds.** ws1 has the turn; start a run from 15.8 GB free, stop it below 15.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Every rule about sessions; which of them count for a plan (task 4).
**Main risk.** An estimated end that comes back as a confirmed one, so that guessed minutes count.

**Plan (implementer, 2026-12-24)**
- **Files:** new `SessionRecord.swift`; `StoreFile.swift` (the list of models; `StoreError` passes as it is), `NightcueStores.swift` (`sessions`), `RecordTests`, `StoreTests`.
- **Record:** `id` and `start` as bytes, for finding, and the whole `StudySession` in the block of data. As with nights, all rows are read and only those in the range are decoded.
- **Changes** run inside one write: find, decode, change, encode. `finish` sets the end and `endConfirmed` together from its two arguments, and refuses with `guard time >= start`, which refuses an end that isn't a
  number too. A start that isn't a number counts as its stand-in, or such a session could never end. `assign` touches only the subject and its flag.
- **Own tests:** a session from fixed bytes; a store made with the three models of today; 100 sessions changed by two openings at once; odd starts; a broken session outside the range; an estimated end stays estimated
  after `assign`, and after a refused `finish`.
- **Criterion 7:** first the longer test on today's code, to see whether `erase` is refused. Only then the rollback.
- **Criterion 6,** scratch copy: three ways to fail a lookup through the real `save` and `finish`: the table is gone; the table answers with an error while SQLite steps through it; the pages on the disk are damaged. For
  each kind, with made-up values, and both logs searched for text, number and hex.
- **What could go wrong:** the change of format of an existing store when a model is added; a failed lookup that ends the process, so that nothing after it is tried.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24)**
- **Files:** `SessionRecord.swift` (new), `StoreFile.swift` (list of models; `StoreError` passes as it is), `NightcueStores.swift` (`sessions`), `RecordTests` (6 new tests), `StoreTests` (1 new, 1 longer).
- **Run on the final code,** on NC-ws1: `-scheme Features-Package`: exit 0, 97 tests, 33 of them the acceptance tests, no compiler warnings. The store tests 10 times: exit 0, 80 tests each time, no failure.
  `-scheme Nightcue`: exit 0, 3 tests. `swift format lint` with Tools, `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK. Not run: Shared and `Tools/replay`, as nothing there changed.
- **The manager's tests** compiled and are right as they are. One caught a mistake of mine: for `Date`, `>=` means "not before", so an end that isn't a number passed `guard time >= start`. I now compare the numbers.
  - **For ws0:** `FakeStudySessionStore.finish` has the same `guard time >= start`, so by reading it accepts such an end. Not run.
- **Criteria 1 to 5:** done. A start that isn't a number counts as the distant past, so such a session is found from there on and can be ended.
- **Criterion 6: no value is logged by a failed lookup, so the predicates stay.** Each of the four kinds, through the real `save` or `finish`, failed in three ways: the table missing, an error while SQLite steps
  through it, and damaged pages on the disk. All 12 threw a `NightcueStoresError` of the step `write`, and none ended the process. Both logs hold the SQLite errors, but not the made-up date, id, name or score, searched
  as text, number, day, hex in both byte orders, and base64.
- **Criterion 7: `erase` isn't refused, so I added no rollback there.** After a history that can't be deleted, at an opening and in a clean-up, then a good save and letting go, `erase` succeeds with today's code:
  the first case 5 of 5 times by itself, and both in all the runs above. My first try seemed to show a refusal; it was the test's own connection, still open.
- **Known gaps:**
  - Sessions with the same start have no promised order; the fake returns them in the order they began.
  - All rows are read for each call, as for nights. Not timed for sessions, and nothing on an iPhone.
  - A later field of `StudySession` has to be optional, or old sessions can't be read (D11).
- **Cleaned up:** build files, the scratch copy and its stores are deleted; NC-ws1 is shut down.

### Task 4a: session rules that don't need the lock test (handed out 2026-12-24)

**Goal.** Three pure functions that the tracker (task 5) and ws0's two calls build on. No clock, store or player inside: the caller passes the time and the sessions.
**Acceptance criteria**
1. `public enum SessionRules` with `sessionToContinue(app:at:in:) -> StudySession?`. It returns the session that starts last, if it is of this app, has ended, and the time is 0 to 2 minutes after its end, exactly 2 included.
   Never one that lasted 2 hours or more, nor if 2 hours or more have passed since its start: a continued session keeps its 2 hours. The three lengths (5 minutes, 2 minutes, 2 hours) are constants here, and used from here only.
2. `public struct SessionOverview: Equatable, Sendable` with `usable`, `needsEnd` (both oldest first) and `running`, made by `init(of:from:to:now:playing:silent:)`. `playing` is the id of the session whose loop is
   playing now, `silent` holds those known to run without sound since this start of the app.
   - Usable: starts in the range, has an end, `endConfirmed`, at least 5 minutes. A guessed subject counts.
   - Needs an end: starts in the range, has an end that isn't confirmed, whatever its length. And each session without an end that isn't running and starts before `to`, whatever `from` is.
   - Running: without an end, starts before `to`, playing or silent or on paper, and less than 2 hours old. Only the latest such session; the others need an end.
3. `public enum SubjectGuess` with `subject(for:at:subjects:sessions:calendar:) -> SubjectID?`. First a class time, by the local clock, start included, end excluded. With several at once: those studied in this app, then
   the last confirmed one for this app among what is left, else none. Without a class time: the subject of the latest session of this app with `subjectConfirmed` whose subject still exists, else none. Sessions of
   deleted subjects are skipped (corrected 2026-12-24: the first text disagreed with the test).
   A slot that ends before it starts matches nothing.
4. Unit tests with other values than mine: the order of the input doesn't matter; a clock that goes back; a time that isn't a number never makes a session running or continued.
5. From the audit of task 2b, a test only: `begin`, `finish` and `assign` that SQLite refuses are thrown and change nothing, and a good `finish` works afterwards.

**Manager's decisions, not in the brief:** another session in between ends the chance to continue, or minutes would count twice (rejected: joining across it). A class time wins also if the subject isn't marked for the app, as
the app only breaks ties (rejected: only subjects marked for the app, which leaves the guess empty when Ryan hasn't marked any). Exactly 2 minutes continues, exactly 2 hours is over, exactly 5 minutes counts.
**Tests.** `SessionContinuationAcceptanceTests` (4), `SessionOverviewAcceptanceTests` (5), `SubjectGuessAcceptanceTests` (5). They were compiled against an empty stand-in, not run.
**Builds.** Not before the manager says so: ws2 has the turn.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Anything that starts, stops or saves; the lock; the question to Ryan about an end.
**Main risk.** Minutes that count although nobody knows whether Ryan studied: an estimated end, a lost loop, or the same minutes twice.
**No audit:** pure functions without data of their own, sound or permission. They are part of the audit of task 5.

**Plan (implementer, 2026-12-24)**
- **Files:** new `SessionRules.swift` (the three lengths, `sessionToContinue`, and the one order of sessions that all three functions use), `SessionOverview.swift`, `SubjectGuess.swift`, `SessionRulesTests.swift`.
- **Times as numbers:** every comparison is between seconds, never between `Date`s, as `>=` on a `Date` lets a time through that isn't a number (task 2b). A length counts only if it is finite.
- **A start that isn't a number** counts as the distant past, as in the store. Such a session is never running, continued or usable; without an end it needs one, so that it doesn't disappear.
- **Order:** by start. With the same start, one without an end comes last, then by id. So the order of the input never matters, and an ended session isn't continued beside one that began at the same moment and still runs.
- **Clock set back:** nothing is continued before its end. A running session that starts "in the future" is less than 2 hours old and stays running, as criterion 2 says, so its 2 hours last longer by that much.
  Rejected: it needs an end. A correction of one second would then ask Ryan about a session that is playing.
- **Class times:** weekday, hour and minute from the calendar that is passed in. Not asked for a time outside the calendar's sensible range (distant past to distant future).
- **Several classes at once, none marked for the app:** then all of them are left, and the last confirmed one among them wins, since the app only breaks ties.
- **Open question to the manager:** criterion 3 says that if the subject of the latest confirmed session is gone, the guess is none. `theLastSubjectIsConfirmedForThisAppAndStillThere` expects the next older subject that still
  exists. I follow the test until the manager decides; it is one line.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24)**
- **Files:** `SessionRules.swift`, `SessionOverview.swift`, `SubjectGuess.swift`, `SessionRulesTests.swift` (13 tests), `StoreTests.swift` (1 test for criterion 5).
- **Run on the final code,** on NC-ws1: the Sessions tests: exit 0 at the first run, 119 tests. `-scheme Features-Package`: exit 0, 125 tests, 47 of them the acceptance tests, no compiler warnings. The Sessions tests
  10 times, without `ByteSearchTests` and the deletion experiment of task 2a: exit 0, 111 tests each time, no failure. `-scheme Nightcue`: exit 0, 4 tests; `SessionsStoreOnPhoneTests` compiles, its two tests are skipped on
  the simulator. `swift format lint` with Tools, `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK. Not run: Shared and `Tools/replay`, as nothing there changed.
- **Criteria 1 to 5:** done. A session of a deleted subject is skipped, as decided.
- **Criterion 5:** `begin`, and `finish` and `assign` on a running and on an ended session, refused by SQLite, throw with the step `write`; the sessions stay the same, also after opening again, and a good `finish` works.
- **For whoever calls these (tasks 5, 6 and ws0):**
  - `sessionToContinue` can only see a session in between if it is passed in. `SessionOverview` needs every session without an end from before the range too: read the store from the distant past.
  - If two sessions run at once, only the later one is `running`, even if the earlier one is the one playing. The earlier one is in `needsEnd` then.
  - A session with a confirmed end under 5 minutes is in no list.
- **Known gaps:** with the clock set back, a session on paper stays running for longer than 2 hours, by as much as the clock went back. For the sound, task 5 uses another clock.
- **Cleaned up:** build files deleted, NC-ws1 shut down.

### Task 9a: the real store with a full disk (handed out 2026-12-24)

**Goal.** Know whether a full disk ends the app or is thrown, without filling Ryan's iPhone. An experiment: nothing of it goes into the repo, only the result.
**How.** A simulator app or test can write to a folder of the Mac. Put the store on a small disk image of its own (20 MB at most, made with `hdiutil` in the scratch folder), and fill the rest of it with a file. So the error is the real one,
`ENOSPC`, and not a trigger. Rejected as the first way: `setrlimit` with `RLIMIT_FSIZE`, as that is another error (`EFBIG`), which SQLite may report differently; and filling the iPhone, which touches everything on it.
**Acceptance criteria**
1. First show that the disk is full: a plain write there fails with `ENOSPC`. If the simulator can't use the image, say so and stop.
2. For each kind (subject, session, night, score) the first save and a later one, and `finish` of a session: thrown or the process ended, with the error's code. Each case in a run of its own if one can end the process.
   Repeat each with the disk filled at different moments, since the side file may still have room: at least 20 saves in a row until one fails.
3. After a thrown failure: what was there is still there, and saving works once there is room again.
4. Opening an existing store, a new store, `deleteAll()` and `erase` on the full disk: the same questions.
5. What is logged of dates, ids, names and scores in each case: nothing but lengths.
6. If anything ends the process: which case, and a proposal how the store can avoid it, for example by checking the free space before a save. No change to the code in this task.

**Not shown by it:** the iPhone, where iOS may also free space or warn. 9b decides whether that is still needed.
**Main risk.** A disk that isn't really full when the save happens, so that everything seems fine. Hence criterion 1, and the repeated saves until one fails.

**Plan (implementer, 2026-12-24)**
- **Files in the repo:** only this log. The experiment lies in the scratch folder, in a copy of the packages.
- **The disk:** a 20 MB APFS image (the iPhone has APFS too), mounted in the scratch folder. Tried already: made, mounted, filled until a plain write gives `ENOSPC`, emptied, unmounted. The code that fills it asks the
  open file itself for its disk each time: not the Mac's own, under 25 MB in all, and it stops at 25 MB written.
- **Cases:** nine kinds of save (the first and a later one of subject, session, night and score, and `finish`), each with 0, 16 KB, 100 KB, 1 MB and 5 MB left, so that the disk gets full at other moments: at once, while the
  side file grows, and when it is written back to the main file. Each saves up to 1,500 times until one fails. Seven more (open an existing store, one as a kill leaves it, with and without its index file, a new one with
  and without its folder; `deleteAll()`; `erase`) with 0, 16 KB, 100 KB and 1 MB left.
- **At the moment of a failure** a plain write is tried too, so that each case shows whether the disk was full. Then: is everything there that was saved before, does saving work with room again, is it the same after opening.
- **A case that ends the process** is seen in a progress file on the Mac's disk: it began and never ended. The next run goes on after it, and I then repeat that case alone.
- **The logs:** made-up ids, dates, names and scores, searched in the test's output and the system log, as in task 2b.
- **What could go wrong:** APFS frees space late, so "full" may not be full; cases in one process may influence each other. The plain write and the repeats alone show the first and the second.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24): ready for review**

**Answer.** On the simulator (iOS 26.5) a full disk never ended the process. Every failure was thrown, and nothing that was saved before was lost. But on a full disk an open store often can't be *read* either until there
is room again, and a closed one can't be opened.

*Files changed:* this log only. The experiment is in the scratch folder (test code and results are still there for the review; image, build files and copy of the packages are deleted).

*1. The disk was full.* Shown first: a simulator test can use the image, and a plain write there gives `ENOSPC`. 324 cases in all, three passes in one process each, and 15 cases each in a process of its own. Of the 185 cases that
save, 167 went on until a save failed (after 0 to 2,655 saves), and 18 with 4.4 to 5 MB left never failed in 3,000 saves. In 33 of the 167 a plain write of 64 KB still worked right after the failure. So I checked SQLite's own
lines: each of the 2,649 errors "disk is full" (13) in the logs has a failed write with `ENOSPC` before it.

*2. Saves.* Subject, session, night and score: the very first in an empty store, a new row, and a change of a row; and `finish`. All thrown as `NightcueStoresError(.write)`, with code 13 (56 times) or 256 (111 times; SQLite's
code below it, where I looked, is 4618: the index file can't be made). 20 more tries after each failure: thrown in the same way, or saved where some room had come back.

*3. After a failure.* In all 167: with room again, the same open store has exactly what was saved before (a save that threw is not there), saves again, and has the same after opening it anew. While the disk is full, reading
threw `.read` code 256 in 133 of the 167: after some errors Core Data opens its connection again, and that needs 32 KB for the index file. No new opening is needed afterwards.

*4. Opening and deleting,* with 0 to 1 MB left. Whatever failed was thrown, and with room again everything was right:
| | with the least room | with a little more |
|---|---|---|
| open an existing store, also as a kill leaves it | thrown, `.excludeFromBackup` 640 | opens, or `.open` 1 |
| open a new store | `.makeFolder` or `.excludeFromBackup` 640 | `.open` 1, then opens |
| `deleteAll()` | `.noteCleanUp` 640 or `.write` 256: all rows are still there | `.cleanUp` 256, 13 or 10: the rows are gone, the clean-up stays due, and the next opening with room removes the text; then done |
| `erase` | `.erase` 640: nothing is erased | done |

The amounts are no limits to rely on: an existing store opened with 160 to 400 KB left, but not with 600 or 700 KB (tried twice for 700). Such a small APFS disk gives space out in its own way.

*5. Logged.* Made-up names, ids, dates, scores and levels, searched as text and as hex bytes (ids also as base64) in the system log and the test output: nothing, also no lengths. The few hits were clock times of the log itself, looked at one by one. The path of
the store is logged, as with every error.

*6. Nothing ended the process,* so no proposal against that is needed. Checking the free space before a save would not have helped: writes failed while the system reported free space. Two things for you to decide, no change made:
- **Whoever uses the store at night has to expect that reading throws too,** not only saving, and must go on without it. That is for the callers (ws4, ws5, ws0's composition root).
- **Opening stops at the backup mark** although the folder has had it since the first opening. Setting it only when it isn't set might let an existing store open with a little less room. Not tried.

*Commands*
- `xcodebuild build-for-testing` and `test-without-building -only-testing:'NightcueSessionsTests/FullDisk/…'` in the scratch copy, on NC-ws1, one at a time: exit 0, except the first build (my compile error) and 12 single runs which
  ended in a mistake of the experiment itself (it read its case file wrongly) before any case began; run again after the correction. Their 12 crash reports are deleted. Lowest free space 18,589,588 KB.
- The first pass is not counted: the space "left" wasn't really there, and reading hid what the save did. Both corrected.
- `scripts/check-privacy.sh` and `test_task17_privacy.py`: results in the handoff message. The Verify tests: not run, as no code changed.

*Not verified, known gaps*
- The iPhone: iOS may free space or warn, and files are protected there. 9b decides.
- The side file never grew past what fits on 20 MB, so an index file of more than 32 KB on a full disk was not seen.
- Two saves at the same time, and the app being killed while the disk is full: not tried.

### Task 5a: the session tracker, without the lock (handed out 2026-12-24)

**Goal.** One place that starts, continues and ends sessions and their sound. The App Intents (task 6) and ws0's two calls use it. The lock rule follows in 5b, after S1's trial 5.
**Interface.** `public actor SessionTracker` with `init(subjects:sessions:player:clock:uptime:calendar:)`, where `uptime` is `@Sendable () -> ContinuousClock.Instant` and is `ContinuousClock.now` by default. The four stores and the player come in as Core protocols.
`start(app:mode:) async throws -> StudySession` · `stop(app: StudyApp?) async throws` · `check() async throws` · `settle() async throws` · `overview(from:to:) async throws -> SessionOverview` · `static let checkInterval` (15 s).
**Acceptance criteria**
1. **Start.** Ends every session that is open, stopping its loop first, then continues the last one (`SessionRules.sessionToContinue`) or begins a new one, and saves the guess as not confirmed. A continued session keeps its subject, and its old end is saved as not confirmed.
   It plays the subject's signature in the given mode. Without a subject, or if `player.start` throws, the session runs silently and `start` doesn't throw.
2. **Stop.** With an app that isn't the running session's: changes nothing. Else it ends the session, with or without a loop. Without any open session it still calls the player's `stop()`.
3. **A confirmed end** comes only from `stop`, under 2 hours, and in an app on this phone only if the loop is playing at that moment and was watched the whole time: no two checks more than 60 s apart, and never found silent twice 2 s or more apart.
   For `paper` and `goodNotes` the stop itself is enough, also for a silent session, and for one from before iOS ended the app.
4. **An end that isn't confirmed** is the last moment at which the session was observed, never later: the last check before a gap or before the loop was found silent; for a session from before this start of the app, its start. Never before the start, also with the clock set back.
5. **2 hours,** measured with `uptime` for a session of this start of the app (a continued one has already used the time since its first start): `check()` stops the loop and ends the session, not confirmed. After it the next start is a new session, also with a clock that was set back.
6. **Settle** stops the loop and ends every open session, none confirmed. **Overview** only reads, from the distant past, and calls neither `stop()` nor `start`.
7. **The sound stops first.** Every end calls the player's `stop()` before the store, whatever `isPlaying` says (which is read before). If the store throws, the call throws, nothing is playing, and the next `check()`, `stop` or `settle` saves the end that is missing, with the time it had.
8. **One call after the other,** in the order they come, also while `player.start` waits for headphones. An actor alone doesn't do that: others get in at each `await`.
9. Unit tests of your own: criterion 3's edges (60 s, 2 s), a store that throws at each of its calls in `start`, and a second start of the same app without a stop.

**Manager's decisions, not in the brief**
- `stop` takes the app, as iOS may report "Docs closed" after "Quizlet opened", and that would end the new session. Rejected: a stop for whatever runs. Task 6 adds the app to the Stop intent and to the setup steps.
- Without a subject nothing plays until Ryan chooses one. Rejected: a neutral sound, which would tie a sound to no subject or to the wrong one.
- An end by opening another app isn't confirmed. If S1 shows that "closed" regularly comes after "opened", task 6 decides whether the late stop confirms it, so that Ryan isn't asked at each change of app.
- `overview` shows a session as not running in the 2 s in which its loop changes headphones. Rejected: waiting 2 s in a call that a screen makes.

**Tests.** `SessionTrackerStartAcceptanceTests` (7), `SessionTrackerEndAcceptanceTests` (9), `SessionTrackerSettleAcceptanceTests` (4). Type-checked against an empty stand-in, not run.
**Out of scope.** The lock; whatever calls `check()` in the app; intents; confirming a subject (task 6); notifications.
**Main risk.** Sound that goes on after its session, or comes back: at night it would lie under the night sound. Hence criteria 7 and 8.
**Builds.** ws2 has the turn. Write the plan and the code; build when the manager says so.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Audit:** yes, after acceptance, with task 4a's rules.

**Plan (implementer, 2026-12-24)**
- **Files:** new `SessionTracker.swift` and `SessionTrackerTests.swift`. `Turns` in `CleanUp.swift` (one after the other, goes on if the caller is cancelled) gets a return value and is used for criterion 8.
- **One path for every end:** look at the player, note the end in memory, `player.stop()`, and only then the store. A noted end stays until the store has it, so a store that throws loses nothing and can't keep the sound on.
  An end of a session that was deleted meanwhile (`notFound`) is dropped, or it would block every later start.
- **What is remembered of the running session:** its first start by `uptime`, the last moment it was seen, since when the loop is silent, and whether it was lost. Once lost, "last seen" doesn't move any more. For each session of this start of
  the app its first start by `uptime` stays known, so none goes on after its 2 hours, also with a clock that was set back.
- **My readings, say so if one is wrong:**
  - Silent twice 2 s or more apart means: with no check in between that found it playing. A loop that plays again was changing headphones, as the contract says it otherwise stays silent. So two changes in an hour don't leave the end open.
  - A continued session is confirmed only if its earlier part was watched too, or had a confirmed end.
  - If the clock on the wall was changed by more than 60 s during a session, a stop isn't confirmed: the end would be wrong by that much.
  - A stop with nothing running in this start of the app is about the last open session in the store. Older open ones wait for the next start or `settle`.
  - `overview` waits its turn as well, so it can wait as long as `player.start` waits for headphones.
- **What could go wrong:** a session begun in the store whose subject can't be saved (it is ended at its start by the next call); a `player.start` that never returns would hold up every later call, also `settle` (the contract says its wait is short).
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24): ready for review**

*Files:* new `SessionTracker.swift` and `SessionTrackerTests.swift` (18 tests); `Turns.run` in `CleanUp.swift` now returns a value; this log. The manager agreed to the five readings in the plan. `overview` says that it can wait for a start.

*Found by my own test and corrected:* if a new session's guess couldn't be saved and the app was opened again within 2 minutes, the session went on without a subject, so without sound. A continued session without a
subject now gets a guess too. If saving that guess fails, the session keeps the end it had.

*Commands* (NC-ws1, one at a time; lowest free space 18,405,132 KB)
- `xcodebuild test -scheme Features-Package`, Sessions tests only: first run exit 65, 1 of my tests failed (the flaw above), all acceptance tests passed. After the correction exit 0: 90 unit and 67 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 158 tests (90 + 67 + 1).
- The tracker's tests with `-test-iterations 30`: exit 0, 540 unit and 600 acceptance tests passed (18 and 20, 30 times).
- `xcodebuild test -scheme Nightcue`: exit 0, 4 tests.
- `swift format lint --strict --recursive Packages App WidgetExtension Tools`: clean. `check-privacy.sh`: 61 files, no violations. `check-imports.sh`: 39 files, no violations. `test_task17_privacy.py`: 43 tests OK.
- `swift test` for Packages/Shared and Tools/replay: not run, nothing there changed.

*Night edge cases* (the auditor's list), as far as the tracker meets them
- 1, 2, 3 (call, another app, earbuds): the loop is found silent, the end stays open. Tested with the fake only.
- 6 (iOS ends the app): nothing starts by itself. The open session ends at its start, not confirmed, at the next start, stop or `settle`; for paper and GoodNotes a stop within 2 hours still counts.
- 7 (locked): the lock itself is 5b. 9 (time zone): lengths use absolute times; a clock that is set is tested.
- 10 (full disk): an end is kept in memory and tried again at each call. **A start on a full disk fails, so that session isn't recorded and has no sound.** That follows from criterion 7.
- 4, 5, 8, 11, 12: nothing in the tracker depends on them.

*Known gaps*
- **The 2-hour limit works only while something calls `check()`.** Whoever calls it in the app must not stop while a loop plays. `check()` throws if the store does, and has to be called again all the same.
- An end that isn't saved yet is lost if the app is ended. The session then counts as open and ends at its start, not confirmed.
- After a clock that was set back *and* a relaunch, a session that ended at the 2-hour limit could be continued within 2 minutes, as only the running app knows its real age.
- A `start` after `settle` plays: refusing it at night is ws0's action, as the brief says.
- A `player.start` that never returns would hold up every later call, also `settle`.

*Not verified:* the real player, the real store together with the tracker, and the iPhone. All tests use the fakes.

### Task 5c: Ryan's answers, and the audit's fixes (handed out 2026-12-24)

**Goal.** What Ryan says about a session, its end or its subject, goes through the tracker and stays. Plus the small faults found in 5a.
**Interface.** On `SessionTracker`: `confirmEnd(of: UUID, at: Date) async throws` and `confirm(subject: SubjectID, for: UUID) async throws`. Both wait their turn like the other calls.
**Acceptance criteria**
1. **`confirmEnd`** saves the end as confirmed, and nothing the tracker still holds replaces it, now or later. For the running session it stops the sound first and the session is over. For another session the sound is left alone.
   An end before the start, or an unknown session, is refused and changes nothing, the sound included. If the store refuses the save, the call throws and the next call saves the answer.
2. **`confirm(subject:)`** saves the subject as confirmed. Unknown subject or session: `StoreError.notFound`, nothing changes. For the running session, under 2 hours: another subject's sound replaces the old one, in the mode the session was started in; the same subject's sound isn't started again;
   a session that is silent from its start gets its sound now, if its last start was less than 10 minutes ago (added 2026-12-24, see below). A loop that was lost doesn't come back. If the sound can't start, the call doesn't throw and nothing plays. Whether the end can be confirmed follows criterion 3 of task 5a, so more than 60 s without a check before the choice leaves it open.
3. **`overview`** includes ends that the store has refused so far.
4. A `start` that fails leaves a confirmed end confirmed. Test it for each store call that can fail.
5. A continued session whose subject no longer exists gets a new guess.
6. A confirmed end by `stop` is under 2 hours on the wall clock too.
7. `settle` tries to end every open session, also if one save fails, and then throws the first error.
8. The documentation of `erase(folder:)` says: settle first, go on if that throws, let go of the tracker, then erase, as it holds the stores. The documentation of `StudySessionStore` in Core is frozen; so `SessionTracker`'s says that ends are only confirmed through it.
9. In `manyCallsAtOnceEndInOrder`, also check what plays against the open session.

**Manager's decisions, not in the brief.** An answer about the running session ends it: whoever gives an end has stopped. Rejected: refusing it, which would leave a screen without a way out. A time in the future isn't refused here; ws5's screen offers none (told ws0).
- **A first sound only within 10 minutes of the start** (added after the implementer's remark on the main risk). Else a question answered in bed starts a sound for a session whose end was missed. Later the subject is only saved, and opening the study app again
  brings the sound. Measured with `uptime`, exactly 10 minutes is too late. Rejected: no limit; and only within 60 s, as Ryan may take longer to choose.
- The implementer's five readings in the plan are accepted.
**Tests.** `SessionAnswerAcceptanceTests` (11), `SessionTrackerRepairAcceptanceTests` (5). Type-checked with two empty stand-ins, not run.
**Out of scope.** The lock, what calls `check()`, intents, screens.
**Main risk.** Sound that starts when a subject is confirmed although the session is over, for example from a question answered in bed.
**Builds.** ws2 has the turn; the manager says when. **May change:** as in task 5a. **Audit:** the changes, together with the first pull request.

**Plan (implementer, 2026-12-24)**
- **Files:** `SessionTracker.swift`, the documentation of `erase(folder:)` in `NightcueStores.swift`, `SessionTrackerTests.swift`.
- **`confirmEnd`:** for the running session the answer takes the place of the tracker's own end, then the sound stops, then the store. For any other the store is asked directly, as it knows whether the session exists and when it started; if it
  can't answer, the end is kept and tried again. An end that turns out impossible then is dropped, or it would hold up every later start.
- **`confirm(subject:)`:** the subject must exist, then the store, and only then the sound. So if it throws, nothing has changed.
- **A start** now removes the confirmation of an old end as its last call to a store. **`settle`** first notes every end, then tries them all.
- **My readings, say so if one is wrong:**
  - A session whose end Ryan gave is never continued, also not within 2 minutes: the next start would replace the answer. Only until the app is started again, as the store can't tell an answer from an observed end.
  - Another subject, chosen while the loop is silent for the moment (perhaps changing headphones): the old loop is stopped and no new one starts, as nobody can tell it from a loop that was lost. Costs the sound in a window of 2 s.
  - A silent session with regular checks can get a certain end once its sound plays, however long it was silent: before the choice only the 60 s count.
  - "The mode the session was started in" is that of the last start, if it was continued.
  - If the running session was deleted from the store, `confirmEnd` stops the sound and doesn't throw.
- **What could go wrong:** the main risk. Changed at 31f40b9: a session that began silent gets its first sound only within 10 minutes of its last start, by `uptime`. What is left is a question answered in bed within those 10 minutes.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `SessionTracker.swift`, the documentation of `erase(folder:)` in `NightcueStores.swift`, `SessionTrackerTests.swift` (9 new tests, 27 in all); this log. No code was changed after the first test run: it is that of d8591be, with the manager's tests of df9ef5a.

*Commands* (df9ef5a, on NC-ws1, one at a time; lowest free space 17,714,332 KB)
- `xcodebuild test -scheme Features-Package`, Sessions tests only: exit 0, 99 unit and 83 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 188 tests: these 182, and one placeholder in each of the six test bundles of the other modules.
- The tracker's six suites with `-test-iterations 30`: exit 0, 810 unit and 1,080 acceptance tests passed (27 and 36, 30 times).
- `xcodebuild test -scheme Nightcue`: exit 0, 4 tests.
- `swift format lint --strict --recursive Packages App WidgetExtension Tools`: clean. `check-privacy.sh`: 61 files, no violations. `check-imports.sh`: 39 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- `swift test` for Packages/Shared and Tools/replay: not run, nothing there changed.
- About the 5a report: its total of 158 counts one placeholder test. There are six such bundles, so 163 is more likely; that run's log is gone, so I can't check it.

*Night edge cases* (the auditor's list), what changed since 5a
- 1, 2, 3 (call, another app, earbuds): a loop that was lost doesn't come back when a subject is chosen. Tested with the fake only.
- 6 (iOS ends the app): nothing starts by itself. What is only in memory is lost, see the gaps.
- 7 (locked): 5b. 9 (time zone, clock): a confirmed end is now under 2 hours on both clocks; the 10 minutes use `uptime`, so setting the clock doesn't matter.
- 10 (full disk): an answer about an end is kept and saved by a later call; a chosen subject isn't kept: the call throws and Ryan has to choose again. `settle` tries every session. If the sessions can't be read, `overview` throws.
- 4, 5, 8, 11, 12: nothing in the tracker depends on them.

*Known gaps*
- **A question answered in bed within 10 minutes of the last start can still start a sound,** if that session was silent and no night is open. Once Start Night is open, ws0's player refuses it.
- An answer about an end that the store refused is lost if the app is ended before the next call.
- After a relaunch the tracker no longer knows which ends Ryan gave: a start of the same app within 2 minutes of such an end continues the session, and the answer is replaced.
- `confirmEnd` accepts a time in the future. ws5's screen has to offer none.
- Choosing another subject in the up to 2 s in which the loop changes headphones ends the sound until the next start (reading 2 in the plan).
- If an *older* end can't be saved during `confirmEnd` for another session or during `confirm(subject:)`, the call doesn't say so; the end stays noted and the next call throws.
- Those of 5a stay, above all: the 2-hour limit works only while something calls `check()`.

*Not verified:* the real player, the real store together with the tracker, and the iPhone. All tracker tests use the fakes.

**Report on round 1 (implementer, 2026-12-24): ready for review**
- **1.** The tracker remembers which sessions began since the last `settle()`, and continues only those. It doesn't compare times, so a clock that is set changes nothing, and it holds also if `settle` throws. **It lasts only for this start of the app:** after a relaunch, a start within
  2 minutes of the end continues the session, as before.
- **2.** Without a running session, `stop` now reads the sessions first, notes the end, and then saves all ends. A session whose own end still waits to be saved doesn't count as open. If the sessions can't be read, the waiting ends are saved all the same.
- **3.** Nothing changed for it; its test passes.
- *Files:* `SessionTracker.swift`, `SessionTrackerTests.swift` (3 new tests: `settlingEndsAllContinuing`, `aStopPassesOverASessionThatHasItsAnswer`, `aStopThatCannotReadStillSavesWhatWaits`), this log.
- *Commands* (on 2eb3294 with these changes, NC-ws1, one at a time; lowest free space 17,603,432 KB): Sessions tests only: exit 0, 102 unit and 85 acceptance tests. All of Features-Package: exit 0, 193 tests (these 187 and 6 placeholders). The tracker's six suites, 30 times: exit 0,
  900 unit and 1,140 acceptance tests passed (30 and 38 each time). Lint clean; `check-privacy.sh` 69 files and `check-imports.sh` 47 files, no violations; `test_task17_privacy.py` 43 OK.
- *Not run:* the Nightcue scheme (not needed, says the manager), Shared and replay; the new tests against the old code.
- *Known gap that stays:* if the sessions can't be read at a stop after a relaunch, that stop is lost, as nobody knows which session it is for. The session then ends at its start, not confirmed.

### Task 5b: the watch, and small repairs (handed out 2026-12-24)

**Goal.** The 2-hour limit works without anyone calling `check()`, so that task 6 may start a loop in the app. Plus the low findings that were left. The lock rule is task 5d.
**Interface.** `SessionTracker.init` gets a last parameter `sleep: (@Sendable (Duration) async throws -> Void)? = nil`. Nil means a sleep on the continuous clock, written out inside: an async function as a default value has crashed ws0's tests with Swift 6.3.3.
**Acceptance criteria**
1. **The watch.** From a `start` on, the tracker calls its own check at least every `checkInterval`, until no session is running and no end waits to be saved. It goes on after a check that throws. There is never more than one watch. `check()` stays public.
2. **It doesn't hold the tracker,** nor the stores: letting go of the tracker during the sleep is enough for `erase(folder:)`.
3. **After a suspension** the next check comes at once, as the clock went on meanwhile. No background task and no timer that keeps the app awake: a silent app may be suspended, and has no sound to stop.
4. **`SessionOverview`:** GoodNotes counts like paper, so also without a loop or after a new start of the app. One place says which apps are away from the phone.
5. `settle()` ends a session also if an impossible answer waits for it (audit of 9e94dd7, 3). Its documentation says that a session begun after settling may still be continued (1).
6. The comment at `answered` says that after a new start of the app such a session can be continued.
7. **`DeletionExperiment` is removed.** It answered task 2a's question, the result is in this log, and the acceptance tests search the store's bytes after a delete. It took 84 s in CI. Remove `ByteSearch` only if nothing else uses it.
8. The tracker works with the real store: test below, and your own with a full day of several sessions.

**Manager's decisions.** The watch lives in the tracker. Rejected: a caller in the app shell, which can be forgotten, and then a loop has no limit. `confirmEnd` doesn't refuse an end after the start of the next session (ws0's fourth point): ws5's screen offers none, and Core has no error for it.
**Tests.** `SessionWatchAcceptanceTests` (5), `TrackerWithStoreAcceptanceTests` (1), one case more in `SessionOverviewAcceptanceTests`, `refusedEnds: 3` in the test of a stop after a new start. Type-checked against a stand-in, not run.
**Out of scope.** The lock (5d), intents (6).
**Main risk.** A watch that ends too early, for example after a store error or a second start: then the loop has no limit again.
**Builds.** The manager says when. **May change:** as in task 5a. **Audit:** yes.

**Plan (implementer, 2026-12-24)**
- **Files:** `SessionTracker.swift`, `SessionOverview.swift`, `SessionRules.swift` (which apps are away from the phone), `SessionTrackerTests.swift`, new `SessionWatchTests.swift` and `TrackerDayTests.swift`; `DeletionExperiment.swift` goes. `ByteSearch` stays: `StoreTests`, `RecordTests` and `EraseTests` use it.
- **The watch** is one task that sleeps, asks the tracker for a check and whether to go on, and holds the tracker only for that. One flag says whether it exists. It is set where a session becomes the running one and where an end is noted, so no path can forget it. The end of the watch is
  decided on the actor without a wait in between: a start that comes just then finds the flag off and begins a new watch.
- **My readings, say so if one is wrong:**
  - An end that waits is watched also without a `start`, for example after a `stop` or an answer that was refused after a new start of the app.
  - "At least every `checkInterval`": it sleeps 15 s after each check, so the distance is 15 s and the duration of a check. The limit for a missed lock is 60 s.
  - If the end from Start Night can't be saved, the watch tries it every 15 s, also during the night, as criterion 1 asks. It touches only the store then, never the player.
- **Found on the way:** `overview` applied an impossible answer too, and the session was then in none of its lists. The same helper as for criterion 5 corrects it.
- **What could go wrong:** the main risk. My tests: a start at the very moment at which the watch ends, a start that fails, and the default sleep, which no other test uses (15 s, once).
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `SessionTracker.swift`, `SessionOverview.swift`, `SessionRules.swift`; tests: `SessionTrackerTests.swift` (1 new), new `SessionWatchTests.swift` (5) and `TrackerDayTests.swift` (1: a day of five sessions on the real store, with a new start of the app in the middle); `DeletionExperiment.swift` removed; this log.

*Commands* (NC-ws1, one at a time; lowest free space 16,778,508 KB)
- `xcodebuild test -scheme Features-Package`, Sessions tests only: the first two runs, exit 65, didn't compile, because of two mistakes in my new tests (a closure without `@Sendable`, a name used twice). Then exit 0: 107 unit and 91 acceptance tests.
- All of Features-Package: exit 0, 204 tests (these 198 and 6 placeholders).
- The tracker, watch, day and TrackerWithStore suites, `-test-iterations 30`: exit 0, 1,080 unit and 1,320 acceptance tests passed (36 and 44 each time). `RealSleepTests` wasn't repeated, as it takes 15 s; it passed in both runs above.
- `-scheme Nightcue`: exit 0, 4 tests, 2 of them skipped as they need an iPhone.
- Lint clean. `check-privacy.sh`: 72 files, `check-imports.sh`: 50 files, no violations. `test_task17_privacy.py`: 43 OK. No compiler warnings from Swift files.
- `swift test` for Packages/Shared and Tools/replay: not run, nothing of mine there changed.
- Criterion 3, a small program on the Mac: a sleep of 4 s on the continuous clock, the process stopped after 1 s and resumed about 9 s after its start: it woke after 8.85 s, so at once. **That is macOS and a stopped process, not iOS and a suspended app.**

*Night edge cases* (the auditor's list), what changed since 5c
- 1, 2, 3 (call, another app, earbuds): the watch goes on while the app is awake; a lost loop doesn't come back.
- 6 (iOS ends the app): no watch until the next call that needs one; nothing starts by itself. A GoodNotes session now shows as running after it, up to 2 hours.
- 7 (locked): 5d. 9 (time zone, clock): the watch sleeps on a clock that can't be set.
- 10 (full disk): the watch tries a waiting end every 15 s, also at night, until there is room. It touches only the store.
- 4, 5, 8, 11, 12: nothing in the tracker depends on them.

*Known gaps*
- **The limit still needs the app to be awake.** A playing loop keeps it awake on the iPhone; that this watch then fires on time there is not tested.
- A session begun during the night, silent, reaches its limit after 2 hours, and the tracker then calls `player.stop()` once. ws0's `StudySoundGate` passes it on, so the real study player's `stop` must not touch the night's sound. For ws0 and ws2.
- A call to the player or the store that never returns holds up the watch too.
- Those of 5c stay, but for the 2-hour limit that needed a caller.

*Not verified:* the real player, the iPhone, a suspended app; the new tests against the old code or a broken watch.

### Task 5e: a damaged session blocks nothing but its own time (handed out 2026-12-24)

**Goal.** One session that can't be decoded, however old, must not stop every later start and every Start Night (ws0's audit of main at 16186ce, low). Plus the low findings of 5b.
**Acceptance criteria**
1. **What must be right is read strictly:** `overview` its range, and `start` and `stop` the last 3 hours and everything later. An error there is thrown, as before.
2. **What is older is read in steps of a week,** up to 12 weeks back from the strict part. A step that can't be read is left out, and the others still count. It serves only the subject guess, the open sessions of earlier days, and `overview`'s sessions without an end from before the range.
   Nothing older than that is read. `settle` reads all of it like this, and still saves every end it can.
3. No session is taken twice at the edge of two steps.
4. An answer whose time isn't a number counts as impossible, also while it waits (audit of 5b, 2).
5. The tracker's documentation says: call `settle()` before letting go of it, as the sound doesn't stop by itself. The app keeps one tracker for as long as it runs.
6. Unit tests of your own: a damaged row in the real store behind the tracker; a sleep that throws once while a loop plays: the watch goes on, there is only one, and the loop stops at 2 hours; a tracker with several subjects in one day.
7. The upper bound of the real-sleep test is 60 s, as CI can be slow.

**Manager's decision.** Weekly steps. Rejected: reading only the last hours, which loses the guess for an app used once a week; and one read of all older sessions that may fail as a whole, after which nothing would ever be guessed again.
12 weeks are enough: an open session gets its end at the next start or Start Night. **What is lost in silence,** by decision: the guess and the question about an end from a damaged week outside the range. What was studied is never counted wrongly by it.
**Tests.** `DamagedSessionAcceptanceTests` (3). Type-checked, not run. **Out of scope.** Damaged subjects and nights; what the screen says (ws0 asks Ryan).
**Main risk.** Leaving out something that counts. Hence criterion 1.
**Builds.** The manager says when. **May change:** as in task 5a. **Audit:** yes, together with task 6's first part if that comes soon; before any pull request in any case.

**Plan (implementer, 2026-12-24)**
- **Files:** `SessionTracker.swift`, `SessionRecord.swift`, `SessionTrackerTests.swift`, `SessionWatchTests.swift`, `TrackerDayTests.swift`.
- **Reading:** one strict read, and one function for the 12 weeks before a time, each week read on its own and left out if it fails. The steps share their edges, and a range has its beginning but not its end, so nothing is taken twice.
- **My reading, say so if it is wrong:** `settle` also leaves out nothing in silence in the last 3 hours: it saves every end it can, and then throws that error. `theSoundStopsAlsoIfTheStoreRefuses` expects an error if the read is refused, and ws0 goes on if `settle` throws. An older damaged week makes it throw nothing.
- **Damaged start bytes** (manager's decision, 2026-12-24): `StoredSessions` reads the start of every row before it knows the range, so one row whose 8 bytes of the start are damaged failed every range. Now the start is taken from the content then, also if the bytes give no number. **Known gap:**
  with both damaged every range goes on throwing, as nobody can say which day the session belongs to. Bytes that are damaged but still give a date can't be told from good ones.
- **Two reads instead of 13** (manager's decision, 2026-12-24): the 12 weeks are read in one go, and only if that throws in steps of a week. A test counts the reads. Measured on the Mac with the real store (optimised build, 5 sessions a day), a `start`:

  | Sessions | 13 reads, a0ab3f1 | now, no damage | now, one damaged |
  | --- | --- | --- | --- |
  | 200 | 0.028 s | 0.007 s | 0.027 s |
  | 1,000 | 0.10 s | 0.019 s | 0.11 s |
  | 2,000 (about a year) | 0.21 s | 0.036 s | 0.23 s |
  | 5,000 | 0.53 s | 0.088 s | 0.58 s |

  Each measured once. Not measured on an iPhone (9b).
- **Corrected after a0ab3f1:** `settle` read the old weeks first, so an error of the first read was left out instead of thrown. It reads the last 3 hours first now.
- **Two additions from ws0's review of 5b** (2026-12-24): after an injected sleep that throws, the watch waits with the real one, so there is always a pause between two checks. One test has a sleep that always throws; the one with a
  sleep that throws once now takes 15 s, so it is in `RealSleepTests`. The comment at `isAwayFromPhone` no longer reads as if GoodNotes had no loop.
- **What could go wrong:** the main risk. My tests put sessions on both sides of the edges of the steps.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `SessionTracker.swift`, `SessionRecord.swift`, `SessionRules.swift` (a comment); `SessionTrackerTests.swift`, `SessionWatchTests.swift`, `TrackerDayTests.swift`; this log. No code was changed after the first test run: it is that of f8c8678, which includes main at 693381e.

*Commands* (f8c8678, on NC-ws1, one at a time; lowest free space 16,693,660 KB)
- `xcodebuild test -scheme Features-Package`, Sessions tests only: exit 0, 115 unit and 94 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 215 tests: these 209, and one placeholder in each of six other bundles.
- The three unit suites (tracker, watch, day) and eight acceptance suites (start, end, settle, answers, repairs, watch, with the store, damaged session) with `-test-iterations 30`: exit 0, 1,290 unit and 1,410 acceptance tests passed. `RealSleepTests` wasn't repeated, as it takes 15 s: it passed in the two runs above.
- `xcodebuild test -scheme Nightcue`: exit 0, 4 tests ran, 2 skipped as they need an iPhone.
- `swift format lint --strict --recursive Packages App WidgetExtension Tools`: clean. `check-privacy.sh`: 73 files, no violations. `check-imports.sh`: 51 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- `swift test` for Packages/Shared and Tools/replay: not run. I changed nothing there, but the merge brought in changes to Packages/Shared.
- Time of a `start`: the table in the plan. About a year of sessions: 0.21 s with 13 reads, 0.036 s now, 0.23 s with one damaged. On the Mac, once each, before the last two additions, which don't touch the reading.

*Night edge cases* (the auditor's list), what changed since 5b
- 6 (iOS ends the app): nothing starts by itself. What is only in memory is lost, as before.
- 7 (locked): not tested on an iPhone. If the store can't be read at all, the strict read throws, and `settle` still stops the sound.
- 9 (time zone, clock): the 3 hours and the weeks are counted in seconds, so a day of 23 or 25 hours changes nothing.
- 10 (full disk): an answer without a real time is no longer kept, so it can't block later saves. `settle` saves every end it can.
- 12 (several subjects in one day): tested with the tracker, each with its own sound and minutes.
- 1, 2, 3, 4, 5, 8, 11: nothing changed.

*Known gaps*
- A session with both its start and its content damaged still makes every read throw, so also every start and Start Night. Start bytes that are damaged but still give a date can't be told from good ones.
- A damaged session of the last 3 hours makes `start`, `stop` and `settle` throw until it is older; that is criterion 1.
- If a session is damaged after its end was noted but before that end was saved, the end stays noted and later starts throw until the app is started again. Not tested.
- An open session from more than 12 weeks ago gets no end.
- While something is damaged, every start reads the store up to 14 times.
- Those of 5b stay.

*Not verified:* anything on the iPhone, its timing included (9b); the real player.

### Task 6a: the actions Start and Stop (handed out 2026-12-24)

**Goal.** Opening or closing a study app can start or stop a session through Shortcuts, without opening Nightcue.
**Acceptance criteria**
1. `public struct TrackerAccess: Sendable`, made with `@Sendable () async throws -> SessionTracker`. It is the only way from an intent to the tracker. The app registers it in its `init` with `AppDependencyManager.shared.add(dependency:)`, synchronously (ws0's decision, 2026-12-24).
   Each run asks for the tracker once and keeps it no longer than the run. No intent opens a store or makes a tracker.
2. `StartStudySession` (`AudioPlaybackIntent`) and `StopStudySession` (`AppIntent`), public, each with `init()`, `init(app: StudyAppChoice)` and `run(with: TrackerAccess) async throws`. `perform()` only gets the dependency, calls `run` and returns `.result()`: no dialog, no value.
3. Start calls `start(app:mode: .overMusic)`; Stop calls `stop(app:)` with its app. Both need the app: the parameter isn't optional and has no default, and it is in the parameter summary.
4. `StudyAppChoice`, an `AppEnum` with `app: StudyApp`: GoodNotes, Google Docs, Quizlet, paper. Not the flashcards inside Nightcue.
5. Titles are the two constants of `SetupGuide`. `supportedModes` is `.background`, `authenticationPolicy` is `.alwaysAllowed`, both written out. Both are discoverable.
6. Any failure is thrown as `StudyIntentError`, whose text is general: no subject, no path, and nothing of the error beneath, also not in its description. A start without headphones or without a subject is no failure.
7. No `AppIntentsPackage` (task 1b), no `AppShortcutsProvider`, no donation, no `IndexedEntity`, no print or log. No subject anywhere in this task.
8. `SetupGuide`: in each automation the last but one step chooses the app in the action, also for Stop, and the last taps the blue checkmark. "Make sure Is Opened has a checkmark." `airPodsCondition: String` says who needs the AirPods steps; `unfinishedAutomation: String` says to delete one that shows "No actions".

**Tests.** `StudyIntentsAcceptanceTests` (7), `SetupGuideAcceptanceTests` (2 new, 1 replaced), `aDamagedSessionOfTheLastHoursStopsOnlyABlindStop`. Type-checked against a stand-in of the new types, not run.
**Yours to test.** `perform()` with a registered `TrackerAccess`, if `@Dependency` can be read in a test; if it can't, say so in the report. Not with a missing dependency: developers report that this ends the process.
**To look at on NC-ws1,** as in task 8, with a throwaway app in the scratch folder: both actions are listed in Shortcuts, and the words for choosing the app. Correct the guide to what is on the screen.
**Out of scope.** Confirming a subject (6b), widget and control (7), registering in the app (ws0), the iPhone.
**Main risk.** The actions are complete in the built app but iOS doesn't list them, as in task 1b.
**Audit:** yes, it starts sound and writes data.

**Sources** (researcher and ws0, 2026-12-24; Apple's pages unless marked)
- Register as early as possible, in the app's `init` (creating-your-first-app-intent). `supportedModes` replaces `openAppWhenRun` in iOS 26. The default policy is `.alwaysAllowed`. About 30 s in the background (longrunningintent).
- `AudioPlaybackIntent` runs in the app's process from a widget button (adding-interactivity-to-widgets-and-live-activities). For a control nothing is said. Choosing the process needs iOS 27.
- Shortcuts runs are donated by the system itself. So the app chosen may appear in suggestions; it names no subject.
- Forum only, no Apple answer: a protocol type as dependency isn't found (762113); on the iOS 26.5 simulator an `AppEnum` from a package is lost in widget and control buttons (827414). Task 7 must test that.
- **Only the iPhone can show it, before Ryan relies on the actions:** app force-quit and phone locked, Release build, several runs: does the app's `init` come before `perform()`, does the store open, does the sound start; which process a control uses; what an automation does when no app was chosen. Task 9b.

**Plan (implementer, 2026-12-24)**
- **Files:** new `TrackerAccess.swift`, `StudyAppChoice.swift`, `StudyIntents.swift`, `StudyIntentsTests.swift`; changed `SetupGuide.swift`, `SetupGuideTests.swift`. No contract change and no file outside my paths.
- **The titles are written out in the actions,** not taken from the constants of `SetupGuide` (criterion 5). Tried on the Mac with Xcode's `appintentsmetadataprocessor`: with a constant it stops with "'LocalizedStringResource' must be initialized with a call to its initializer or a string literal" and writes nothing.
  Your `bothAreWhatTheSetupGuideSays` compares both texts, so they can't drift apart.
- **Errors:** `StudyIntentError` has two cases, not started and not stopped, and keeps nothing of the error beneath.
- **The guide:** for "opened" there is no step about Is Closed, as it has no checkmark at first (seen in task 8). In the action it says "tap Study App and choose Google Docs": Study App is the title of the parameter. Seen on NC-ws1 since, see the report.
- **The names of the choices** (`googleDocs` and so on) are kept in what Ryan sets up in Shortcuts, so a test holds them fixed.
- **What could go wrong:** the main risk. `perform()` in a test may end the process if a dependency can't be read there; then all tests of that bundle stop, and I take the test out and say so.

**Report (implementer, 2026-12-24): ready for review**

*Files:* new `TrackerAccess.swift`, `StudyAppChoice.swift`, `StudyIntents.swift`, `StudyIntentsTests.swift` (6 tests); changed `SetupGuide.swift`, `SetupGuideTests.swift` (4 tests); this log.

*Commands* (80e0503, with the corrected acceptance test of 79d83a0, on NC-ws1, one at a time; lowest free space 18,346,224 KB)
- Sessions tests only: at 93c9d89 exit 65. `stopEndsTheSessionOfItsApp` failed (test corrected by the manager), and my test that read a registered `@Dependency` ended the process. On the code of 80e0503, before a last change to one comment: exit 0, 124 unit and 106 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 236 tests: these 230 and 6 placeholders.
- 15 suites (tracker, watch, day, actions, setup guide) with `-test-iterations 30`: exit 0, 1,650 unit and 1,920 acceptance tests passed. `RealSleepTests` not repeated.
- `xcodebuild test -scheme Nightcue`: exit 0, 4 tests ran, 2 skipped (need an iPhone). The metadata in the built Nightcue app holds both actions and the enum.
- `swift format lint`: clean. `check-privacy.sh`: 76 files, `check-imports.sh`: 54 files, no violations, `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- `swift test` for Packages/Shared and Tools/replay: not run, nothing there changed.

*The look at Shortcuts* (NC-ws1, iOS 26.5; a throwaway app with the real module, the real store and a silent player, which registers a `TrackerAccess` in its `init`)

| Question | Debug | Release |
| --- | --- | --- |
| Both actions are listed, without an `AppShortcutsProvider` | yes | yes |
| `StartStudySession` with Google Docs chosen, run with the play button of the editor | asks "Which one?" | asks "Which one?" |
| The same after answering Google Docs | not shown | the session is recorded |
| Trial with an enum of its own, intent and enum in the app | asks | asks |
| Trial with an entity | asks | not tried |
| Trial with a text | runs with the text chosen | not tried |
| **Trials without a parameter, one for start and one for stop** | not tried | **both run without a question, with the app not running before** |

- **`perform()` gets the registered `TrackerAccess`** (Release): the two trials without a parameter read it with `@Dependency`, after iOS had started the app, and called `run(with:)` of the real actions.
- **The fault isn't in our package:** the trial enum in the app asks too. So on this simulator the chosen value is lost for an enum and for an entity.
- **Reports of others, none from Apple:** forum 827414, an enum lost in widget and control buttons since 26.5; one reply sees it on the simulator but not on an iPhone. GitHub memrynote/memry 4933, 26.5 simulator: the enum arrives as nil and `perform()` never runs, while numbers work; fine on 27.2. **Neither is about an automation, and whether Ryan's iPhone (26.5.2) has the fault is not known.**
- **The words of the guide fit:** the field reads "Study App", and its menu has GoodNotes, Google Docs, Quizlet, Paper and "Ask Each Time". An automation can be saved without choosing an app; run like that, it asks (Debug).
- **Not shown:** an automation that runs by itself. With both saved, opening and closing Maps started nothing (Debug, with the enum). The cause isn't known.

*Night edge cases:* 6 (iOS ends the app): an action starts the app again and the tracker then works from the store; nothing starts without an action. 7 (locked): not verified. 10 (full disk): the action fails with a general text; the tracker keeps what it did before. 2, 3 (another app, earbuds): a start without headphones is recorded and silent. 1, 4, 5, 8, 9, 11, 12: nothing in the actions depends on them.

*Known gaps*
- **If the iPhone has the fault, the actions as specified are useless in an automation.** Then one action for each app, without a parameter, is the shape that ran here.
- **Until ws0's task 14 registers the access, running an action in a build of Nightcue should end the app:** reading a dependency that isn't there did that in my test. No such build should go on the iPhone.
- No unit test covers that iOS fills in the access; only the look above does.
- "Ask Each Time" in the menu can't be removed as far as I know. Whoever chooses it gets a question every time.

*Not verified:* everything on the iPhone (locked, force-quit, before the first unlock, the 30 s), real sound, controls and widgets.

### Task 3d: "Delete everything" on a full phone (handed out 2026-12-24)
Medium, from ws0's audit of its task 12b (2026-12-24). On a full phone `erase(folder:)` can't write its mark, so it deletes nothing, and after a restart of the app the old data opens again. ws0 tried it on a full 30 MB APFS image on a Mac: an empty file can't be written, removing files works, and after that it can.
Until this is on main, no screen offers "Delete everything".
Criteria, agreed with ws0 (2026-12-24):
1. If the mark can't be written, `erase` removes the main file first, syncs the folder, then removes the rest, the `-wal` file last. If even the main file can't go, it throws and nothing has changed.
2. Other files of the store without the main file mean a deletion that was cut short. An opening finishes it before it makes a new store.
3. `erase` does the same if the main file is already gone: it doesn't return early. ws0's `AppData` calls it again before it opens anything.
4. A first opening that was cut short leaves nothing that the next opening treats wrongly: that one opens normally.
5. With space, the mark, the order after it and both syncs stay as they are.
6. A test on a really full small volume; if CI can't run that, a test with the mark refused, and a measurement here. On the iPhone in 9b.

- **Why the main file first** (researcher, 2026-12-24): nothing new has to be written, and the missing file is the mark itself. Rejected: ws0's first idea, making room by removing `-shm`. SQLite confirms that this loses nothing (sqlite.org/walformat.html), but not that the file is always there after a close, and no source
  says that freed space can be used at once. An Apple engineer says only that APFS keeps space back so that deleting works (forum thread 807771). Rejected too: a rename or an extended attribute as the mark, as both may fail for lack of space (their man pages).

- **Tests.** `EraseCutShortAcceptanceTests` (4): what a cut-short deletion leaves is made by hand. Type-checked, not run.
- **Yours to test.** The mark refused, by a stand-in for writing it: everything goes, the main file first and the `-wal` file last; cut short after each file, the next opening and a second `erase` both finish it; if the main file can't go, it throws and the store opens as before.
  With the mark, the order is the one of today.
- **To measure once,** by hand on a full 20 MB APFS image as in task 9a, not in the repo: `erase` with 0, 16 KB, 100 KB and 1 MB left, then opening with room again. Nothing of the old store may be left.
- **Also in this task** (audit of 6a): the unit test `noActionKeepsTheTracker` uses one `TrackerAccess` for the whole test, as the app will.
- **Out of scope.** `deleteAll()` of one store, which also needs its mark; the iPhone (9b); ws0's own mark and sleep file.
- **Main risk.** The look whether the store is still in use, `isInUse`, runs without a main file now: it must neither make an empty one nor take the rest for a store in use. And two callers at once: a new store that another opening has just made must never be taken for a rest.
- **Audit:** yes, it deletes data.

**Plan (implementer, 2026-12-24)**
- **Files:** `Folder.swift`, `StoreFile.swift` (`open`, `erase`), `NightcueStores.swift` (documentation), `EraseTests.swift`, `StudyIntentsTests.swift`. No contract change and no file outside my paths.
- **Without the mark:** if writing it fails, whatever the reason, half a mark is removed again, then the main file goes, the folder is synced, the rest goes, the `-wal` file last. If the main file can't go, it throws; a mark of an earlier `erase` stays.
  If the sync after the main file fails, it throws too, before the rest goes: else the main file could come back alone after a power cut, and open.
- **Cut short:** the mark, or files of the store without the main one, both from one listing of the folder: asking for the main file alone can't tell "not there" from an error, and an error must never erase a healthy store. `open` and `erase` ask the same question, and again under the lock in which nothing else opens or erases.
- **`isInUse` without a main file** (tried on the Mac with SQLite alone): false, and it makes no file, as it opens without `SQLITE_OPEN_CREATE`.
- **Tests:** the steps on the disk (make, remove, sync) can be replaced, so that each can fail and the order is noted.
- **What could go wrong:** a store that another opening is just making looks like a rest for a moment. Only the second look, under the lock, counts. Files of ours beside a missing main file are now removed at an opening; before, a new store was made beside them.

**First results, on the Mac only** (2026-12-24; no simulator yet, as ws1 doesn't have the build turn)
- The code and all tests of the module compile for the simulator with `swiftc`.
- The store's sources and its tests, as a package in the scratch folder with `swift test`: 74 tests in 11 suites, 14 runs with the final code. In 13, only `sessionsFollowTheContract` failed: `deleteAll` took over 3 s. It fails in the same way with the code before this task. In one run all passed.
- In the run before those, with one of my own tests still wrong, `aDamagedStoreThrowsAndIsNotReplaced` and `theFolderIsLeftOutOfBackupsAtEveryOpening` failed once each, and never again. The first overwrites the store's file without waiting until it is closed, which may be the reason; for the second I have none. To be watched on the simulator.
- `EraseCutShortAcceptanceTests` also passes with the code before this task, so it doesn't show the change. My tests with the replaced steps do.
- `erase` on a full 20 MB APFS image, the store left open by a process that ended: with 0 (three times) and 16 KB left the mark was refused (640), and all went, the main file first, the `-wal` file last. With 100 KB and 1 MB left it went with the mark. Each time no file was left, a new store opened empty while the disk was still full, and with room again no file held a name.
- Not run: anything on the simulator, and the measurement there.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `Folder.swift`, `StoreFile.swift` (`open`, `erase`), `NightcueStores.swift` (documentation), `EraseTests.swift` (7 new tests), `StudyIntentsTests.swift` (one access for the whole test); this log.

*Commands* (95ca52b, on NC-ws1, one at a time; lowest free space 17,955,956 KB)
- Sessions tests only: exit 0, 131 unit and 112 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 249 tests: these 243 and 6 placeholders.
- `EraseTests`, `StoreTests`, `EraseCutShort…` and `DamagedStoreAcceptanceTests` with `-test-iterations 30`: exit 0, 1,080 unit and 270 acceptance tests.
- `SubjectStore…` and `SessionStoreAcceptanceTests` with `-test-iterations 30`: **exit 65,** 450 tests, one failure: `aDamagedStoreThrowsAndIsNotReplaced`, once in 30. See below.
- `swift format lint`: clean. `check-privacy.sh`: 79 files, `check-imports.sh`: 53 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay (nothing there changed).

*The measurement* (iOS 26.5 simulator, a full 20 MB APFS image, `erase` in a process of its own, the store left as by a process that iOS ended)
| Left | The mark | Result |
| --- | --- | --- |
| 0 (three times), 16 KB | refused, 640 (no space) | all gone: the main file, sync, `-shm`, `-wal`, sync |
| 100 KB, 1 MB | written | all gone, in the order of today |

Each time no file was left in the folder, a new store opened empty while the disk was still full and again with room, and no file held a name. The same on the Mac. Before this task `erase` threw 640 there (task 9a).

*Do the new tests fail without the change?* Run on the Mac with the erasing logic of before, and only the steps made replaceable:
- Fail: `withoutRoomForTheMarkTheMainFileIsIt`, `cutShortWithoutAMarkIsFinishedLater`, `halfAMarkDoesNotStay`, `anOldMarkStaysIfNothingCanBeRemoved`.
- Pass, as they hold what must not change: `ifNothingCanBeRemovedEitherTheStoreIsAsBefore`, `withRoomTheMarkComesFirstAndGoesLast`, `severalOpeningsFindARest`.
- `halfAMarkDoesNotStay` shows an old fault that is gone now: if the mark was made but its sync failed, `erase` threw, and the next opening erased the store all the same.

*The tests that failed now and then*
- **`aDamagedStoreThrowsAndIsNotReplaced`: the test is wrong, not the store.** It overwrites the store's file while the store may still be closing, and closing writes to that file. Tried on the Mac: overwritten while surely open, the file changed in 50 of 50; the way of the test, 8 of 4,000; after waiting until it is closed, 0 of 4,000. Not changed by me, as it is an acceptance test. What it needs, before `damaged.write`: `try await Task.sleep(for: .seconds(1))`, as in `EraseCutShortAcceptanceTests`.
- **`theFolderIsLeftOutOfBackupsAtEveryOpening`: not explained.** It failed once, on the Mac, with 73 other tests beside it: `SubjectStoreAcceptanceTests.swift:46: Expectation failed: (values.isExcludedFromBackup → false) == true`. The code that sets the mark didn't change. It passed in 14 later runs on the Mac and in all 32 on the simulator.
- `sessionsFollowTheContract` over 3 s: not on the simulator, 32 of 32 passed.

*Night edge cases:* 10 (full disk) is what this is about. 6 (iOS ends the app): cut short after each file, the next opening and a second `erase` both finish it. Nothing else changed.

*Known gaps*
- `deleteAll()` of one store still needs its mark, so on a full phone it deletes nothing (out of scope).
- If the sync of the folder fails after the main file has gone, `erase` throws, with the rest still there; the next opening or call goes on.
- A power cut can't be tried; that the order holds then rests on `F_FULLFSYNC`.

*Not verified:* the iPhone, where iOS may free space by itself and files are protected (9b).

### Task 6c: a start that hangs or comes late (handed out 2026-12-24)
From ws0's review and audit of pull request 29 (2026-12-24): one medium, one low. **A condition for ws0's task 14.** Criteria, tests follow with the task:
1. The tracker waits at most 5 s for `player.start`, and 2 s for `player.stop`. After that the session goes on as a silent one, and the tracker is free for the next call: `stop`, `check()` with the 2-hour limit, and `settle()`.
2. A start of the player that comes back after that is silenced at once, unless a newer start has taken its place: that one's loop goes on.
3. A stop silences the sound within a few seconds, also while a start hangs. After a start and then a stop the loop is off. No stop is ever dropped.
4. An action waits at most 30 s for the tracker, counted from when it arrived, on a clock that goes on while the phone sleeps. A start whose turn comes later plays nothing, records nothing and fails; the next action isn't held up by it. A tracker that arrives late is let go.
5. Tests with a closure and with a player that never return, and with ones that return late.
- **Tests.** `HangingPlayerAcceptanceTests` (4), with the real limits, so each takes some seconds. Type-checked, not run.
- **Yours to test.** Criterion 4, with a shorter limit in place of the 30 s: an access that never returns, and one that returns late; a start and then a stop behind it; the tracker that came late is let go.
  And from the audit of 3d: the folder's sync fails after the main file has gone. `erase` throws, the `-wal` file is still there, `isEraseDue()` is true, and the next opening finishes it. The old test `nothingIsRemovedIfTheMarkCannotBeWritten` gets a name that is true now.
- **May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task. **Audit:** yes, sound.
- **Not ws1's part** (ws0, 2026-12-24): a late loop behind an error of ws0's gate is closed by ws0's task 12e, before its task 14. That a start which was overtaken never begins to play is a requirement in ws2's brief. The tracker silences only a late start that comes back without an error.
- Rejected: a stop that goes round the tracker straight to the player, as start and stop could then change places. Rejected: relying on ws2's own limits (5 s and 1 s) alone.
- **Main risk.** A late start that is silenced takes the loop of a newer one with it.
- Accepted, not changed (ws0 agrees): a second stop succeeds while the end of the first isn't saved yet. The end stays noted, and the next call tries again.

**Plan (implementer, 2026-12-24)**
- **Files:** `PatientPlayer.swift` (new), `TrackerAccess.swift`, `StudyIntents.swift`, `SessionTracker.swift`, `PatienceTests.swift` (new), `EraseTests.swift`. No contract change and no file outside my paths.
- **1 to 3:** the tracker talks to the player only through `PatientPlayer`. After 5 s it gives up on a start and stops the player at once, as the loop may play without the call ever coming back. A start that comes back later is stopped if no loop is wanted then: also if a newer one was started and stopped meanwhile.
- **The main risk:** a new start first says that a loop is wanted, and then waits for a late start's stop that is already on its way. So that stop can't hit the new loop.
- **Added to the spec:** asking `isPlaying` waits at most 1 s and then counts as false. A player that hangs may not answer that either, and every call asks it first.
- **4:** the 30 s count from the arrival. A start that didn't get the tracker by then does nothing, ever. **A stop fails for iOS too, but is still done when the tracker comes,** as no stop may be dropped, unless a newer start got the tracker before: that has ended everything already.
  Nobody knows then when the app was closed, so its end isn't confirmed.
- **What could go wrong:** a stop of the player that hangs for more than 2 s and then works could silence the next loop. That is silence, never a sound, and is left as it is. A slow phone could reach a limit without any fault; the session then goes on in silence.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `PatientPlayer.swift` (new), `TrackerAccess.swift`, `StudyIntents.swift`, `SessionTracker.swift`, `PatienceTests.swift` (new, 13 tests), `EraseTests.swift` (1 new test, 1 new name); this log.

*Commands* (3777efb, on NC-ws1, one at a time; lowest free space 17,058,512 KB)
- `xcodebuild test -scheme Features-Package`: exit 0, 269 tests: 145 unit and 118 acceptance tests of Sessions, and 6 placeholders. The two new tests of `EraseCutShortAcceptanceTests` are among them.
- 18 suites (tracker, watch, day, actions, setup guide, `HangingPlayerAcceptanceTests`, the new ones) with `-test-iterations 30`: exit 0, 2,040 unit and 2,100 acceptance tests.
- `EraseTests`, `EraseCutShort…` and `DamagedStoreAcceptanceTests` with `-test-iterations 30`: exit 0, 480 unit and 330 acceptance tests.
- The suites with short limits and those of the actions 40 times with the Mac busy: exit 0, 520 unit and 480 acceptance tests.
- `swift format lint`: clean. `check-privacy.sh`: 80 files, `check-imports.sh`: 54 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay.

*Do the tests notice a fault?* Eight faults put in one by one, run on the Mac with `PatienceTests` and `HangingPlayerAcceptanceTests`. Seven were found: a new start that doesn't wait for the stop of a late one; a late start never silenced, or always; no stop at the limit; a late stop dropped, done after a newer start, or confirmed.
**Not found:** the last look whether a start is still in time, just before it calls the tracker. It only counts if the tracker comes in the same moment in which the 30 s end, which I can't bring about in a test.

*What the limits are now*
| | Longest wait |
| --- | --- |
| the player: start, stop, whether it plays | 5 s, 2 s, 1 s |
| a stop behind a start that hangs, if the player still answers the rest | about 5 s |
| the same if the player answers nothing | start up to 10 s (look 1, stop 2, start 5, stop 2), then the stop up to 3 s |
| an action, for the tracker | 30 s from its arrival |

*Night edge cases:* 6 (iOS ends the app): a stop that is still waiting for the tracker is lost with the app; the loop is off then too, and the open session ends as a leftover. The tracker's `settle()` gets its turn after the times above, and a loop that comes later is silenced. (Manager: Start Night itself also waits for ws0's gate. From ws0's task 12f on it fails with an error if the player still hangs 10 s after the gate was closed.) A first start in the evening that hangs can't sound in the night by itself.

*Known gaps*
- A stop of the player that takes over 2 s and works later could silence the loop of the next session.
- While the player hangs without answering, a sound that it already plays can't be stopped by the tracker.
- A store that hangs, not the player, still holds up the tracker. A start that has the tracker already waits for it without a limit, and later actions fail after 30 s; stops behind it are done afterwards.
- A late stop counts from when it is done, so a session that was watched ends unconfirmed at the last moment it was seen, and Ryan is asked.
- An older start that comes back while a newer loop plays is left alone, as the spec says. That it doesn't play is up to ws2's player.

*Not verified:* everything on the iPhone, a real player that hangs, and whether iOS lets an action wait for 30 s.

### Task 7, a question before any Stop button (from ws0, 2026-12-24)
In which process does a plain `AppIntent` run from a widget or a control? If it is the extension, no access is registered there and the loop plays on. Apple's text names `AudioPlaybackIntent` as running in the app from a widget, and says nothing for controls. The likely answer is to make the stops `AudioPlaybackIntent` too; it needs a source or
the iPhone. The extension never registers an access that gives a tracker.

**What the researcher found (2026-12-25)**
- Widget: Apple documents that `AudioPlaybackIntent` runs in the app's process and a plain `AppIntent` in the extension's (WidgetKit, "Adding interactivity to widgets and Live Activities").
- Control: open. The page "Configuring the runtime behavior of your app intents" says a control's intent runs "from the extension in the background". The page of `LiveActivityIntent` gives a control as an example of launching the app. Nothing names `AudioPlaybackIntent` in a control.
- A plain `AppIntent` that app and extension both contain: Apple's texts and developers' reports contradict each other. **So our plain stops could also go to the extension when an automation runs them**, once the extension links NightcueSessions. In S1 only the app had the types.
- Whether `App.init` is finished before `perform()` isn't documented. A missing `@Dependency` is reported as an error or a crash.
- Locked phone: the default policy allows it, but the widget article says buttons are inactive until the phone is unlocked. Reports of controls that ask for Face ID are weak.
- Choosing the process (`allowedExecutionTargets`) is documented for iOS 27 only.

**Until 7a has settled it (ws0, 2026-12-25):** the widget extension linked NightcueSessions since the project was made, unused. ws0's 14a takes it out, and a test keeps it out.

### Task 7a: a trial app for the buttons (handed out 2026-12-25)
**Goal.** Know, before the widget is built, in which process a start and a stop run from each place, and whether an automation runs an action of the new shape by itself. The code is thrown away.

**Where.** `Spikes/S1-intent-audio/Buttons/`, a project of its own with its own bundle id. S1's app stays as it is: trial 5 needs its signed build. What the implementer kept from the Shortcuts trial app may be used.

**Criteria**
1. An app and a widget extension, both linking one local Swift package that holds the actions, without `AppIntentsPackage`, as Nightcue (changed in round 1). That is the shape Nightcue will have.
2. Three actions without a parameter: Start (`AudioPlaybackIntent`), Stop A (`AudioPlaybackIntent`), Stop B (plain `AppIntent`). No dialog, no value, not opening the app, no `@Dependency`.
3. Each action notes: which one, app or extension process, whether `App.init` had finished in that process, whether the phone was locked as far as the process can tell, and whether the sound started or stopped. If it can't tell something, it notes that and doesn't guess.
4. The notes are readable without an App Group, which would need a new registration in Ryan's developer account: each process keeps its own. The app shows its own; the widget shows the extension's last ones.
5. A widget for the Home Screen and one for the Lock Screen, and one control for each action.
6. The sound is S1's soft loop, mixed with other audio, through headphones only, and ends by itself after 60 s, however it was started. An action that lands in the extension makes no sound and says so.
7. The app has a screen with the trials as a short checklist in plain words, and one button that clears its notes. No subject names. Nothing leaves the phone.
8. It builds for the simulator without warnings from our sources, opens on NC-ws1, and Start and Stop A work from the app's process there. The privacy and import checks pass. A new kind of file: ask first.
9. No Team ID in any file; signing only through the ignored `Config/Local.xcconfig`. No signed build and no install in this task.

**The trials** (manager with Ryan, after the review and Ryan's OK): each action from the widget, the control and an automation, with the app closed by force and with it in the background; then with the phone locked.

**Added after ws0's audit of pull request 40:** nobody knows what a stop of the audio kind does to other audio when nothing of ours plays, such as Spotify when Docs closes. So music plays first in the two steps "App closed: Stop A", from the widget and from the control, and Ryan says whether it went on. The manager says so in the sitting; the app doesn't change. If the music pauses, the stops need another way.

**What the answers decide.** Stop A runs in the app everywhere: all stops become `AudioPlaybackIntent`. Stop A runs in the extension from a control: no Stop in Control Center for now, only in the widget and the app. Start doesn't run from an automation: back to the shape of S1's Start.

**Rejected:** building the widget first and trying it in Nightcue, as a stop that lands in the wrong process leaves the loop on without a sign, and Nightcue has no player yet. `LiveActivityIntent` for the stops, as they change no Live Activity.

**Out of scope:** Nightcue's sources, the look of the widget, `@Dependency`, timing measurements.

**Main risk:** the trial app differs from Nightcue in how the types are linked, and the answer doesn't carry over. Criterion 1 is there for that.

**Plan (implementer, 2026-12-25)**
- **Files,** all in `Spikes/S1-intent-audio/Buttons/`: a project with an app and a widget extension, and the local package `ButtonsKit` with the three actions, the notes and the player. Both targets link the package statically, as Nightcue's do with NightcueSessions. No new kind of file, no entitlement, no App Group.
- **Criterion 1, no `AppIntentsPackage`:** in task 1b iOS on the simulator refused all actions of the app with it, rule 7 of task 6a excludes it, and `ws1-sessions-s1-check.py` refuses it in this folder. Nightcue has none, so without it the shape is Nightcue's. On the simulator I look at what the system lists.
- **Notes:** two lines for each action, the first before the sound is touched, so an action that is ended halfway still leaves one. "Locked" comes from the app's protected files; just after locking and without a passcode they are still open, and the note says so. An extension can't ask that, so it notes "can't tell".
- **`App.init`:** its last line sets a mark, which each action reads.
- **What could go wrong:** the simulator has no headphones, so there the check for them is off. In a Debug build Shortcuts on the iPhone listed nothing in S1; the trials should use a Release build.

**Report (implementer, 2026-12-25): ready for review**
- **Changed:** only `Spikes/S1-intent-audio/Buttons/` (new) and this log. S1's app is untouched.
- **Builds,** NC-ws1 (iOS 26.5): Debug and Release succeeded, no warning from our sources. Xcode gives one of its own, "not stripping binary because it is signed", for the embedded extension. Release for iOS without signing: succeeded, no warning.
- **Tests:** `ButtonsKitTests`, 5 of 5. Lint 0, `check-imports` and `check-privacy` no violations, `ws1-sessions-s1-check.py Source` 6 of 6, `test_task17_privacy.py` OK. The team comes only from the ignored file.
- **Actions listed:** Shortcuts on NC-ws1 lists all three without an `AppIntentsPackage`; app and extension both have them in their metadata.
- **Where they ran on NC-ws1,** Release build, driven by a UI test in the scratch folder:

  | From | App | Start | Stop A | Stop B |
  | --- | --- | --- | --- | --- |
  | App's own buttons | in front | app, sound | app, stopped | app, stopped |
  | Widget | not running | app, sound | app | **extension** |
  | Widget | background | app, sound | app, stopped | **extension, sound went on** |
  | Control | not running | app, sound | app | **extension** |
  | Control | background | app, sound | app, stopped | **extension** |
  | Shortcuts, play button | not running | app, sound | app | **extension** |

  `App.init` had finished each time in the app. "Not running" means ended by the test, not swiped away. "Sound" means that the player's position moved. "Sound went on" is shown by the next Stop A, which still found it playing. After 60 s in the background the sound ended by itself.
- **What that suggests, on the simulator only:** a plain `AppIntent` that both targets contain goes to the extension, also from Shortcuts. So Nightcue's plain stops may stop working as soon as the extension links NightcueSessions. As `AudioPlaybackIntent` they ran in the app everywhere. The iPhone decides.
- **Not verified:** an iPhone, an automation that runs by itself, a locked phone, real headphones and the check for them, taps on the Lock Screen widget (iOS made its placeholder, nothing more was seen).
- **Known gaps:**
  - On the simulator the extension's notes went to the simulator's own Library folder, not into the extension's container. If an iPhone refuses to write there, the widget says "Not saved, write it down".
  - The app can't clear the notes of the extension. They have times, and go with the app.
  - The widget shows 2 lines of notes in the medium size, 10 in the large. For the trials the large one is better.
  - Headphones means wired, Bluetooth and Bluetooth LE. A USB adapter could be refused.
  - *Night edge cases:* 6 (iOS ends the app): the sound goes with it. The others don't apply, as the app has no night.
- **For the trials:** a Release build. The first signed build registers two new bundle ids in Ryan's developer account, for the app and its extension.

### Task 6f: the stops change their kind (written 2026-12-25; before the first install on Ryan's iPhone)
**Goal.** A stop reaches the app also when the widget extension contains the actions, and Ryan sets up the automations only once.

**Criteria**
1. The four stops conform to `AudioPlaybackIntent`. Names, titles, modes and the way they run stay. Test: `theActionsAreWhatTheSetupGuideSays`.
2. The time of a start or stop is read as the first thing in `TrackerAccess.start` and `stop`, before the step to the line's actor (audit of 6e, 1). The place in the line is still given on the actor. Two calls whose times and places disagree, as they came at the same moment, leave no loop on without a session and drop no stop that is in time.
3. The documentation of `SessionTracker` says 2 s for a look, as it is asked twice (audit of 6e, 2).
4. The real 30 s of the public init are guarded. Test: `aTapWaits30SecondsForTheStores`. The implementer guards the player's 2 s for a stop and 1 s for a look against being shorter (ws0's review of pull request 37).

**Why now, before the trials of 7a:** Apple says of `AudioPlaybackIntent` that it "plays, pauses, or otherwise modifies audio playback state", which is what our stops do. S1's Start has that kind and ran by itself from Ryan's automations. No Nightcue with these actions has been on the iPhone, so no stop set up earlier has to survive the change. If 7a shows otherwise for the stops, this is taken back before the install.

**Rejected:** leaving them plain and keeping the extension without the actions for good, as the widget needs them. `LiveActivityIntent`: they change no Live Activity.

**Out of scope:** the widget, the lock rule, the direct calls of `SessionTracker`, whose time is still read on the actor.

**Main risk:** the time is now read outside the line, so a start could carry a later time than a stop that is behind it, and the late stop would spare it.

**Plan (implementer, 2026-12-25)**
- **Kind:** the four stops become `AudioPlaybackIntent` in `StudyIntents.swift`, nothing else in them.
- **Time:** `TrackerAccess.start` and `stop` read the clock first and hand the time to the line. The place still comes from the actor, and the 30 s count from the time.
- **Main risk:** a stop behind a start whose time is later by less than 1 s passes for one of the same moment. The tracker gets the time of the start for it, for the comparison and for its own count of the 30 s, which so begins less than 1 s later. The limit of the access still counts from the time of the stop. So it ends that session also when it is late. With a longer distance the start really is newer (iOS suspended the app between time and place), and a late stop spares it as before. A stop in time ends whatever is before it in the line anyway.
- **Tests:** both orders of a start and a stop whose times and places disagree, in time and late; an hour between them; the time is read outside the line; 2 s for a stop and 1 s for a look, not less.
- **What could go wrong:** the added 1 s is a guess at "the same moment". A start tapped less than 1 s after the study app closed, that also gets its place before the stop, is ended if the stop is late. When in doubt, stop.

**Report (implementer, 2026-12-25): ready for review**
- **Changed:** `StudyIntents.swift`, `TrackerAccess.swift`, `SessionTracker.swift` (documentation only), `PatienceTests.swift`, this log. All four criteria are done as planned.
- **Runs on NC-ws1** (iOS 26.5): `Features-Package` succeeded, 173 unit, 132 acceptance and 1 placeholder test, among them `theActionsAreWhatTheSetupGuideSays` and `aTapWaits30SecondsForTheStores`. 20 repeats of the four suites of the access, the player and the actions: 700 and 280 passed. Scheme `Nightcue` succeeded, 30 and 20.
- **In the built app** the metadata of all four stops carries the same audio protocol as the starts (`AudioStarting`).
- **Planted faults,** on the Mac: the stop's time not matched to the start, matched at any distance, the time of a start or of a stop read on the line, a stop limit of 1.5 s, a look limit of 0.5 s. Each was found by a new test. The first version of the test for the reading missed starts, and was changed.
- **Checks:** lint 0, `check-imports` and `check-privacy` no violations, `test_task17_privacy.py` OK.
- **Night edge cases:** the night isn't touched. Suspended app, late tracker and the two orders of a start and a stop are covered above.
- **Not verified:** an iPhone, so also a stop from a real automation or on a locked phone. `swift test` of `Packages/Shared` and `Tools/replay` not run, as nothing there changed in this task.
- **Known gap:** the 1 s for "the same moment", as in the plan.
- **Repair of `theTimeIsReadBeforeTheLine`, 2026-12-25:** it waits up to 2 minutes, counts in one step, runs its cases one after the other, and blocks only threads of its own. Both planted faults are still found. `TrackerAccessTests` 50 times with 24 `yes`: 1050 of 1050. `Features-Package`: 173, 132 and 1 passed.

### Task 6g: which came first (handed out 2026-12-26)
**Goal.** iOS can hold up a start or stop between the look at the clock and its place in the line. Then the later one is done first, and today a loop can go on with the study app closed, or a session that was just begun ends in silence. From ws0's review of pull request 40, points 1 to 3; it has to be on main before ws2's player is connected.

**Criteria** (tests: `OrderOfTapsAcceptanceTests`, tried on a rough solution)
1. A start that was asked for 1 s or more before a stop that already has its place is refused with `tooLate`, if the stop was for the same app or for any. No sound, no session. A stop of another app refuses nothing.
2. A start that was asked for 1 s or more before another start that already has its place is refused too, also if that one failed.
3. A stop, in time or late, ends no session that was asked for 1 s or more after it.
4. Less than 1 s apart, the places decide, for starts and stops, as since 6f.
5. The documentation of `TrackerAccess` says all this, and only this.

**A hint, not a must:** compare the stop with the time of the session that is running, in the tracker, and not with the last start in the line. Then the adjusted time of 6f isn't needed any more, nor whether the stop is late.

**Unit tests, by the implementer:** exactly 1 s, and just below; a refused start leaves the times as they were for the next; a late stop whose tracker comes late (`stopLate`) with both orders; a sleep of the phone between the look and the place.

**Rejected:** sorting the line by time, as one would have to wait for calls that may never come. Recording a refused start as a session: it lasted less than 30 s, and sessions under 5 minutes don't count.

**Out of scope:** the direct calls of `SessionTracker` by the screens, whose time is read on its actor; the store.

**Main risk:** a start that should play is refused: Docs is closed and opened again quickly, and the times get mixed up. A start with a later time than the stop must always go on.

### Task 6h: a brief false of the player (written 2026-12-26; handed out after 6g)
**Why.** ws2's real player says false for a moment while its loop goes on: if iOS needs more than 0.4 s to tell the outputs, and for up to 2 s while the loop moves to other headphones. The contract allows both. ws2 hasn't measured how often. Read and shown by tests: one false at a stop leaves the end of a Docs or Quizlet session unconfirmed; one false at a change of the subject stops the loop, and the new sound doesn't start. Found by the manager besides: two checks in a row that each get one false make the session count as silent for good.

**Criteria** (tests: `BriefSilenceAcceptanceTests`, tried on a rough solution; take `.disabled` away)
1. If the player says false where the answer decides something, it is asked again until it says true, or until about 2.5 s have passed. True within that time counts as if it had been the first answer. This holds for a stop, a change of the subject and a check.
2. The time of the end is that of the first look, not of the last answer.
3. A loop that is gone stays gone: the end isn't confirmed, and no sound starts with another subject.
4. Nobody asks again where the answer changes nothing: a session on paper, one without a loop, one that is lost already, a late stop, Start Night, the overview.
5. The asking ends also if `uptime` stands still or the player hangs, after 10 s at most.
6. The limit of 30 s for a start of the new subject's sound holds as before, counted from the call.

**Why a later true is good evidence:** by the contract a loop that has stopped comes back by itself only after a change of headphones, and in its turn no other call can start one.

**Rejected:** asking once more after a little over 2 s, as ws2 suggested: with one slow answer the sound would go on for 2 s after the app was closed, instead of about half a second. Stopping the sound first: then nobody can tell any more whether it was playing. Believing the last check instead: earbuds taken out since then would pass for a confirmed end.

**Unit tests, by the implementer:** true at the last question; the time of the end with a clock that goes on; a player that hangs on each question; a late stop asks once.

**Out of scope:** the player; `PatientPlayer`'s own limits.

**Main risk:** a stop now takes up to about 2.5 s longer if the sound is really gone, and a start behind it waits as long.

### Task 5f: small repairs of the tracker (not handed out; goes with 5d)
0. From the audit of 6a: a stop that worked reports an unrelated older end that can't be saved. It should throw only for the end it made itself, as its documentation says.
1. An end that was noted, whose row is damaged before the save, no longer makes every start throw until the app is started again. The tracker has to tell a damaged row from full storage (ws0's review of pull request 25).
2. The documentation of `overview` says that a session after the range, as when the date was set back, isn't shown (audit of 5e).
- Decided, not done: comparing a stored start with the one in the content. It would show damaged start bytes that still give a date, but decodes every row at every read. The sentence that they "can't be told from good ones" holds only if the content is damaged too.

### Task 8: what to set up in Shortcuts, as data (handed out 2026-12-23)

**Goal.** ws5 can show Ryan the exact steps, without inventing any wording.
**Acceptance criteria**
1. `public enum SetupGuide` with `automations: [Automation]`, `airPodsOnIPad: [String]`, `startActionTitle` and `stopActionTitle`. `Automation` is `Identifiable`, `Hashable` and `Sendable`, with
   `id: String`, `app: StudyApp`, `trigger` (`.opened`, `.closed`), `action` (`.start`, `.stop`) and `steps: [String]`, one thing to do per step.
2. Four automations: Google Docs and Quizlet, each opened → start, then closed → stop. "Run Immediately". None for GoodNotes (8b), paper or the flashcards.
3. The order and the words are those of Shortcuts on Ryan's iPhone: Automation, App, the app, Is Opened or Is Closed, Run Immediately, then the action. Seen there in S1: App, Is Opened, Run Immediately and the action.
   Every other word comes from an Apple source, or the report lists it as not checked. In a start automation the last step says which app to choose in the action.
4. The action titles are "Start Study Session" and "Stop Study Session". Task 6 uses these two constants for the intents, so that the guide can't name an action that isn't there.
5. `airPodsOnIPad`: the setting from the brief, only for Ryan's AirPods with automatic switching.
6. No subject name, no web address, no claim that something is set up: iOS doesn't tell the app.

**Tests.** `SetupGuideAcceptanceTests`, 5 tests. Not run yet.
**Builds.** Not before the manager says so, probably after 9 pm.
**May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task.
**Out of scope.** Any screen; the intents; the Focus "Study".
**Main risk.** A step that names something Ryan can't find on the screen. Ryan follows the steps on the iPhone in task 9.
**No audit:** fixed texts only, no data, sound or permission. The audit before the pull request covers them.

**Plan (implementer, 2026-12-23)**
- **Files:** `SetupGuide.swift` and `SetupGuideTests.swift`.
- The four automations are made by one function from app, trigger and action, so that their texts can't drift apart.
- **What Apple's guide says** (read 2026-12-23 through a page reader, support.apple.com/guide/shortcuts):
  - iOS 26, `apdfbdbd7123/9.0/ios/26` and `apde31e9638b/9.0/ios/26`: Automation, the plus icon in the upper-right corner, a trigger, its options, Next, a blank automation, Add Action, Done. For the trigger App: "Tap Choose, then select
    an app from the list", "Is Opened", "Is Closed". It still says "Create Personal Automation" and "Ask Before Running", where Ryan's iPhone showed Run Immediately. So its text is older than the screen.
  - **iOS 27, `apdfbdbd7123/ios/27`, is another way altogether:** open or make a shortcut, tap Edit, then Automation, choose a trigger. No "Run Immediately" on that page; instead "Allow Running When Locked" behind the Info
    button, under Privacy. The log doesn't say which version Ryan's iPhone has. These steps are for iOS 26.
- **"Is Opened" and "Is Closed"** get a step each: one is turned on, the other off.
- **What could go wrong:** the words between Run Immediately and the action are the least sure. When ws1 has the build turn again, I look at Shortcuts on NC-ws1 (iOS 26.5) with a small UI test in the scratch folder that
  reads the labels, and correct the steps. The simulator isn't Ryan's iPhone, but it is the same app.
- No contract change and no file outside my paths needed.

**Report (implementer, 2026-12-23)**
- **Files:** `SetupGuide.swift`, `SetupGuideTests.swift` (3 tests).
- **Run on the final code,** on NC-ws1: `xcodebuild test -scheme Features-Package`: exit 0, 71 tests, 25 of them the acceptance tests, the 5 of this task included. `-scheme Nightcue`: exit 0, 3 tests. `swift format lint`,
  `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK. No compiler warnings. Not run: Shared, as nothing of mine there changed.
- **Where each word comes from.** Seen on Ryan's iPhone in S1 (iOS 26.5.2): App, Is Opened, Run Immediately. All the others were read on NC-ws1 (iOS 26.5), by a small UI test in the scratch folder that made an
  automation for Maps, and are **seen on the simulator only**:
  - Automation, New Automation, the plus sign, the search for App, Choose, Is Closed, Next, Create New Shortcut, Search Actions, and the two blue checkmarks.
- **What Apple's guide would have got wrong.** Its text for iOS 26 says Create Personal Automation, Add Action, Next and Done at the end. On the screen the button is New Automation the first time and a plus sign after
  that; then Create New Shortcut and Search Actions; and "Done" is only the name for VoiceOver: what Ryan sees is a blue checkmark, also after choosing the app.
- "Is Opened" has its checkmark from the start, and choosing "Is Closed" doesn't take it away. So the step that turns the other one off is needed.
- **Not checked:**
  - "In the action, choose Google Docs": the action doesn't exist before task 6. Its wording depends on how the intent shows its parameter. Task 6 has to look at it.
  - The names Google Docs and Quizlet in the list of apps: neither is on the simulator.
  - The six steps for the AirPods: from the brief and Apple's page 104988 (2026-10-07), which has these words. No iPad was looked at, and whether the setting helps is trial 10.
- **Known gaps:**
  - **iOS 27** adds automations in another way (Apple: open a shortcut, Edit, Automation, a trigger). These steps are wrong there.
  - Shortcuts in another language shows other words. The steps are in English only.
  - Shortcuts can keep an automation that was never finished: one left in the editor, after Create New Shortcut and without the checkmark, was in the list afterwards with "No actions" (seen once). Starting over then makes a second one. No step says so.
- **Left on NC-ws1:** nothing. The test automations and the test app are deleted.

## Decisions

- **D1. The iPhone: ws1 by day, ws2 overnight** (Ryan, 2026-12-23). S1 is off the phone before the evening.
- **D2. S1 is reviewed and audited before it goes on the iPhone.** It plays sound and keeps a list of events, so the audit gate applies. Rejected:
  no audit because it is thrown away, as it still runs on Ryan's own phone.
- **D3. S1 has one intent in the app and one in a package.** Rejected: only the package, since a failure would not show whether iOS or
  the package is the cause.
- **D4. The lock is read from the protected-data notifications.** Rejected: private lock-state signals, which Apple doesn't support.
- **D5. The S1 check is a script in docs/workstreams.** Rejected: the acceptance-test folder, as Swift tests there can't build another project.
- **D6. GoodNotes on the iPad reaches the iPhone through a shared Focus "Study"** (Ryan, 2026-12-23), if trial 10 passes. Fallback: widget or control. Rejected
  for now: an iPad app with iCloud sync. Our app sends nothing; the Focus state travels through Apple's own sharing and names no subject.
- **D7. GoodNotes counts as study away from this phone, so the lock rule skips it.** `StudySession` has no field for the device, and Ryan has no GoodNotes on
  the iPhone. Rejected: a contract change for one case.

- **D8. Only the app opens the store. The widget reads a small file of its own**, which holds a subject name only while Ryan's setting allows names. Reason:
  SQLite calls removing a file that another process has open undefined behaviour, and a reading widget can hold up the clean-up after a delete
  (sqlite.org). Rejected: one store opened by both, which Apple's sample does, but which makes `deleteAll()` depend on the widget; and store files deleted
  and made again while open, since no way to close a SwiftData container was found. This is how "readable from the widget extension" in the brief
  is met. Still to check: in which process each widget or control intent runs (tasks 6 and 7), as only the app may write.
- **D9. The way of deleting is chosen by an experiment, task 2a, before the store is built.** What the researcher found (2026-12-23):
  - Nothing documented says that deleting rows, `erase()` or `deleteAllData()` removes old text from the files. Deleted text left in the `-wal` file is
    reported by others. SwiftData keeps a change history by default, and no public way was found to vacuum or empty the `-wal` file.
  - To compare: `erase()`; deleting rows and history; the same, then vacuum and truncation over a separate SQLite connection. The last isn't documented as
    supported beside SwiftData. Each is judged by a search of the bytes of every file, with a short and a long text, then a save and a read in the same run.
  - No text gets `.preserveValueOnDeletion`, which keeps values after a delete.
  - Not documented for these files: the protection class of the side files, and what resets the backup mark. Both stay checks on the iPhone (task 9).
  - Rejected: trusting the documentation of `erase()`, which has no text on this.

- **D10. No stored field is text; every record is an id plus one block of data** (found by the implementer in task 2). Core Data writes the text of a row to the system log when it takes a failed
  save for a collision. Dates or numbers that a query needs may be fields of their own; task 3b found that a collision logs none of them. If SQLite refuses to insert a row,
  the date and the subject id are logged in plain text on the phone. The manager first accepted that and took it back after the audit the same day: a night's date
  shows that a night was recorded, and rule 10 allows no sleep data in logs. **Since task 3c every field is `Data`,** of which only the length was logged. Rejected: accepting it; and everything only inside the block
  of data, as every query would then decode every night.
- **D11. A record that can't be decoded makes the read throw.** Rejected: leaving it out in silence, since the plan would then miss a subject without anyone knowing. To keep it
  from happening after an update, task 3 adds a test that reads records in today's format from fixed bytes.

- **D12. The store lies in a folder of its own in the app's Application Support, not in the App Group** (proposed by ws1, agreed by ws0 as its D54, 2026-12-23). Only the app opens it (D8), and
  iOS can end an app that is suspended while it holds a file lock in a shared folder. The app shell passes the folder. Conditions: default file protection and out of backups, both
  checked in task 9 in the new folder, and whether that ending is gone. The widget's file stays in the App Group, out of backups; it holds a name only while the setting allows it, is
  written again when the setting is turned off, and goes with "delete everything" (task 7). If an intent has to write from the extension (tasks 6 and 7): ask ws0 first.
  Rejected: staying in the App Group with background tasks around each write, which only lowers the risk.
  The brief says so since 2026-12-23.

- **D13. The actions always start in the mode `overMusic`** (2026-12-24). Ryan wants the study sound to be heard over music, and an action can't know whether music plays. Rejected: a choice in Shortcuts, which Ryan would have to set for each automation and which would often be wrong;
  asking the audio session, which only ws2 may touch.
- **D14. No `AppShortcutsProvider`** (2026-12-24). It would offer the actions in Siri and Spotlight without any setup, which nothing here needs. S1's build 3 had one, so 6a checks on the simulator, and 9b on the iPhone, that the actions are listed without it. If not, it comes back, without any subject.

- **D15. One action for each app, without a parameter** (2026-12-24). An action with a parameter asked again on the simulator, an entity too; forum thread 827414 has much the same for buttons, by one reply on the simulator only. Without a parameter it works either way, the setup has a step less, and no automation can be saved
  without an app or with "Ask Each Time". It costs eight entries in Shortcuts. Rejected: waiting for a test on Ryan's iPhone, as a working parameter would still be the weaker shape; a text parameter, which ran, but a typed name can be wrong.

- **D16. Condition for the first change of a stored model** (from ws0, 2026-12-24). Since task 3d, store files without the main file mean a deletion that was cut short, and the next opening erases them. If SwiftData swaps the main file while it migrates, a kill in the middle would look the same, and what was saved would be lost.
  So before any `@Model` type changes: find out what the migration does with the files, from a source or by killing it in the middle, and only then change it. ws1 owns this. Every model has only `Data` fields (D10), so that a new value in the content needs no migration.

- **D17. `ConfirmSubject` is built only when something needs it** (2026-12-24). The app's screens call the tracker for it, a notification button is handled by the app, and a widget may name no subject, so it can't offer one to choose. Today nobody would run this action, and it would be one more place that must not leak a name. Decided again with task 7. Rejected: building it now because the brief lists it. The brief's privacy rules for it stay.

## Reviews

### Task 1, part A: ACCEPTED at d14fef5, round 1 (2026-12-23)
- Verifier: check script 9 of 9, S1Kit 19 of 19, Features 8 of 8, lint, privacy and import checks exit 0. No compiler warnings, also in a fresh build.
- Reviewer: PASS, no material findings. Paths: only the spike's folder and this log.
- Most likely remaining fault, a trial that gives a misleading answer: the manager read all the source and found no wrong record. Two things go
  into the trial steps: the "is closed" automation is made only for trial 8, since it could stop the loop at the lock in trial 5; and trial 4 is
  judged by the red rows after "Sound started", not by the longest gap, which also counts the time before GoodNotes opened.
- Criterion 5 changed, on the implementer's evidence: the launch event carries no app state, as it read "background" on the simulator for an app
  opened in front. "Screen opened" and the first beat show it instead. Rejected: keeping a value that misleads.
- Accepted gap: no test of a start whose activation fails. By reading, the step and code are logged and no sound is left.

### Audit of task 1, part A, at d14fef5 (2026-12-23)
0 critical, 0 high, 1 medium, 5 low. No privacy findings. The manager checked 1, 3 and 4 against the code read for the review: all three hold.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | The loop has no end; a forgotten automation could play into the night | Task 1a, before the trials. Deleting the spike the same day stays, and comes before S2's night |
| 2 | low | A start during a call is not refused | Logged, ws1: added to trial 7. The real rule comes with tasks 5 and 6 |
| 3 | low | A stop could log a false failure, and the test would miss it | Task 1a |
| 4 | low | A failed start leaves the session active | Task 1a |
| 5 | low | A write that fails halfway can store events twice | Logged, not fixed: throwaway code, and the screen warns. Tasks 2 and 3 must not copy it |
| 6 | low | The report says the loop stops for "other audio"; it stops only on an interruption | Corrected here: beside Spotify the loop is meant to go on |

The rest of the edge-case list is not built yet: ws1 tasks 2 to 5 and 9 for the store and session rules, ws2 to ws5 and ws0 for the night.

### Task 1a: ACCEPTED at 9365e2c, round 1 (2026-12-23)
- Verifier: check script 9 of 9, S1Kit 24 of 24, lint and privacy check exit 0; no warnings in a fresh build of S1Kit. The app target's warnings were not
  looked at again; its own files have not changed since the clean build at d14fef5.
- Reviewer: CHANGES NEEDED, one item. The player's count and the deadline are both exactly 1200 s, so the table can say "the player stopped by itself"
  instead of "our time limit". This breaks criterion 1 in a window of milliseconds.
- **Accepted all the same, by the manager.** The sound ends on time either way, and no trial lasts 20 minutes, so no answer can come out wrong.
  Rejected: another round, which would cost Ryan's daytime with the iPhone for a label in throwaway code.
- Most likely remaining fault, a limit that needs the beat: read and ruled out. The player's own count ends the sound without our code.
- Audit of 1ccd551..9365e2c: 0 critical, 0 high, 0 medium, 3 low. No privacy findings.
  1. A loop left from an earlier trial can end in the middle of the next: now in the rules for every trial.
  2. The same label fault as the reviewer's: logged above, ws1, not fixed.
  3. No test covers the deadline check on a start or a beat: logged, ws1, not fixed, throwaway code. Task 5's 2-hour limit gets such a test.

### Task 1b: ACCEPTED at dfdde55, round 1 (2026-12-23)
- Verifier, at b7c0529 (same spike code): check script 12 of 12, S1Kit 24 of 24, lint and privacy check exit 0, no compiler warnings seen.
- Installed on Ryan's iPhone: the old app removed first, then the first version, build 2. The signed build held all three actions and no `extract.packagedata`.
  Not known yet: whether Shortcuts on the iPhone lists them. Task 1b's goal is met only when Ryan sees them there.
- Reviewer: PASS, no criterion failure. The two versions differ only in the package's intent. Paths: only the spike and this log.
- Most likely remaining fault, a wrong cause: the manager read the evidence. Removing only `extract.packagedata` from the refused app made all three actions
  appear, which points at the declaration and at nothing else. It is shown on the simulator only.
- The check script now refuses an `AppIntentsPackage` declaration (ec5b98c), since the built metadata looks complete either way.
- For trial 9: if only "S1 Start from package" is missing in Shortcuts, that doesn't show that intents can't live in a package. It is also the only one without an App Shortcut.
- Audit of effb864..dfdde55: 0 critical, 0 high, 0 medium, 2 low. No data leak.
  1. S1 Start can now also be started from Siri or Spotlight, perhaps on a locked phone. Fixed by procedure, Ryan: in the evening the **app** is deleted, not only the
     automations. For task 6, ws1: the rule "no sound from the hearing check until the night ends" covers these ways in too, with a test.
  2. Both versions build to the same file name. Fixed by procedure, manager: each iPhone build gets its own empty folder, its actions are read before the
     install, and the second version gets build number 3.

### Task 2a: ACCEPTED at 37c05fc, round 1 (2026-12-23)
- Verifier, at 6d29a72 (same code): 15 of 15 tests, lint, privacy and import checks exit 0, no compiler warnings. The chosen method was clean in 20 of 20 runs, the other model's row kept.
- Reviewer: PASS on criteria 1 to 7; two gaps between a claim and its evidence, neither changes the answer. Paths: only `NightcueSessionsTests` and the log.
  1. The report doesn't say how many history entries were left after the history was deleted. The verifier's run: 0 in all 20, so the history is really deleted.
  2. The test of an open reader checks "busy", but not that the truncation, and not the vacuum, was the step that failed. The verifier's run: it was the truncation.
- Most likely way it is still wrong, a search that misses the text: read and ruled out. Every current text must be found whole before each delete, and
  the two weaker methods show that it finds leftovers after one.
- No audit: only test code with made-up texts, no change to what the app does. The audit comes with the real store.
- For the store's spec: `deleteAll()` while another context of the same container is alive or reading, then a save from that context and a new search;
  a mark for an unfinished clean-up, checked at launch; every result code checked; the clean-up tried again when busy.

### Task 2: ACCEPTED at 05ecaee, round 1 (2026-12-23)
- Verifier: 34 of 34 tests, the Sessions tests 3 more times without a failure, lint, privacy and import checks exit 0, no compiler warnings, no `try!` or logging in Sources. No made-up name in
  any line of the output, Core Data's errors included.
- Reviewer: PASS, no findings on criteria 1 to 8. Paths: only the module, its unit tests and this log. The manager read all of the code.
- Most likely way it was still wrong: a second `deleteAll()` on the same open store after a blocked clean-up, which the code promised and no test showed. Added as
  `deletingAllAgainAfterABlockedCleanUpFinishesIt`; it passes, with the other 8.
- For task 9, on the iPhone: go to the background during `deleteAll()`. iOS can end an app that is suspended while it holds a file lock in a shared folder (Apple, 0xdead10cc). The mark covers the recovery.

### Audit of task 2, e8ea34c..05ecaee (2026-12-23)
0 critical, 0 high, 1 medium, 4 low. No way found for data to leave the phone, and no path that reports success after a failed step. The manager checked 1, 4 and 5 against the code: all three hold.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | A damaged store can't be opened, so nothing in the app can delete it | Task 2c, before any other store work |
| 2 | low, not proven | The error may not tell "locked since the restart" or "storage full" from "damaged" | ws1, task 9: note the code for each on the iPhone. **Until then no screen offers erasing after a failed opening alone**; ws0 has taken this over for the app shell and ws5's brief |
| 3 | low, not proven | iOS may end the app when it is suspended during an ordinary save too, not only during `deleteAll()` | ws1, task 9 checks both. The store moves to a private folder of the app (D12) |
| 4 | low | A clean-up that failed again, or a deletion cut short before it began, isn't visible to anyone | Task 2c |
| 5 | low | The test against text fields names one model by hand and misses enums with a text value | Task 2c |

Night edge cases: 6 and 10 are handled for subjects as far as a simulator can show; 5, 7 and the rest of 6 wait for task 9; the others aren't built yet or don't touch the store.

### Task 2c: ACCEPTED at f7a9c29, round 1 (2026-12-23)
- Verifier: 47 of 47 tests, the Sessions tests 3 more times without a failure, lint, privacy and import checks exit 0, no compiler warnings, no made-up name in the output.
- Reviewer: PASS, two low findings, neither breaks a criterion. Both go into task 3, ws1:
  1. The removal of the erase mark isn't synced. After a loss of power the mark could come back beside a new store, and the next opening would erase what was saved since. One more sync.
  2. An opening that meets an erasing cut short by another caller reports the step `open` instead of `erase`.
- Most likely way it is still wrong, a healthy store erased because it looks closed: with two openings and one let go, no test showed the refusal. Added as
  `erasingIsRefusedWhileOneOfTwoOpeningsIsLeft`; it runs for the first time with task 3.
- `wasCleanUpDueAtOpening` doesn't count an erasing that was cut short: agreed, as that is finished before the store opens, or the opening throws.
- Paths: only the module, its unit tests and this log.

### Audit of task 2c, 2219a32..f7a9c29 (2026-12-23)
0 critical, 0 high, 2 medium, 4 low. No way found for data to leave the phone, and no path that erases a store open in this process.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | `stat()` needs a declared reason, and CI's manifest check fails. Confirmed by the manager: `test_task17_privacy.py` fails with `FileTimestamp` | Task 3, part A. The manager's verifier now runs that script each time; it had been left out |
| 2 | medium, not proven | The removal of the erase mark isn't synced, and a plain `fsync` isn't enough when the power goes (`man fsync`) | Task 3, part A |
| 3 | low | A `deleteAll()` cut short before it deleted anything is known only to the next opening, which may be in the background | Logged for ws0: the app shell saves `wasCleanUpDueAtOpening` before anything else, until Ryan was told. Rejected: a second mark in the store, as `deleteAll()` never reported success |
| 4 | low, not proven | On a full phone, deleting everything may fail, as it writes a mark first | ws1, task 9, in the check with full storage |
| 5 | low, not proven | A store that was just let go may not be closed yet when it is erased; the test would pass without a single erasing | The test: task 3, part A. The rest is logged: the old connection holds only the removed files |
| 6 | low | The wrong step in an error; a cancelled `erase` | Task 3, part A |

### Task 3: ACCEPTED at aeb6efe, round 1 (2026-12-23)
- Verifier: 63 of 63 tests, the Sessions tests 3 more times without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings, no made-up name in the output.
- Reviewer: PASS, no findings on criteria 1 to 9. Paths: only the module, its unit tests and this log. The manager read all of the changed code.
- Logged, not fixed, both without an effect in practice: after any error of the full sync, not only a refusal, a plain `fsync` counts; a score with a date that is not a number
  is found by a search from the beginning of time. No test makes an erase mark appear between the two looks of an opening; the step it reports was checked by reading.
- Most likely way it is still wrong: the same night or day kept twice, if the time zone changes and the start of the day is worked out again. For ws0 and ws5: work out `plan.night` once per night and keep it;
  for scores, task 4 says how a day is found again. Contract changes to a stored type need a look at old records (D11).

### Audit of task 3, 8a9fddc..aeb6efe (2026-12-23)
0 critical, 0 high, 0 medium, 4 low. No way for data to leave the phone, no success reported after a failed step, no path that loses a saved night.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | "Delete everything" made of several `deleteAll()` calls, cut short between two kinds, leaves no trace | Told ws0, for its task 15: use `erase(folder:)`, whose mark covers all kinds, or a mark of its own. ws1 says so in the comment of `wasCleanUpDueAtOpening`, task 3b |
| 2 | low, not proven | Dates and ids in fields of their own may reach the system log when two saves collide | ws1, task 3b, as in D10 |
| 3 | low | SwiftData's change history is never trimmed, and a night may be saved once a minute | ws1, task 3b: delete old history at opening, and measure a year of nights |
| 4 | low | A folder that is moved while the store is open isn't recognised by `erase` | ws1, task 3b: one line in the comment. No code moves it. The plan of task 3 says "refuses more, never less", which is wrong for this case |

### Task 8: ACCEPTED at 270c266, round 1 (2026-12-23)
- Verifier: 71 of 71 tests, lint, privacy, import and manifest checks exit 0, no compiler warnings in ws1's code. Reviewer: PASS, 4 low remarks. Paths: only the module, its unit tests and this log.
- For task 6, when the actions exist: (a) the last start step holds two things to do, which comes from criterion 3 and the manager's test; split it, and test that every automation ends with the blue checkmark.
  (b) "Turn on Is Opened" becomes "Make sure Is Opened has a checkmark", as it has one from the start. (c) A test compares each intent's title with its constant here. (d) The sentence that the
  AirPods steps are only for AirPods that switch by themselves becomes part of the data. (e) Say what to do with an unfinished automation in the list.
- Most likely way it is still wrong: choosing the app inside the action, which nobody has seen yet. Tasks 6 and 9 check it.

### Task 3b: ACCEPTED at ae94318, round 1 (2026-12-23)
- Verifier: 75 of 75 tests, the Sessions tests 3 more times without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings, no made-up name in the output. Reviewer: PASS, no findings.
- **For task 9, before the pull request to main:** with really full storage, on the iPhone: the first save of a night and of a score, and `begin` and `finish` of a session, also while a night is running. One kind of refused insert ends the app, another is thrown as it should
  be; which one a full phone gives isn't known. If the app ends, that stops the night's sound: ws1 then needs another way to save, and tells ws0.
- **For task 3c:** (a) a night saved many times is the same after an opening that trims (missing test, from the reviewer). (b) In the tests' output SQLite warns that store files are removed while in use, in four test
  folders. It fits tests that remove their folder at the end. Not ruled out: an `erase` right after the last opening was let go, while SQLite is still closing. Find out which, and make `erase` wait if it is that.
- Most likely way it is still wrong: the time an opening takes on an iPhone with a long history. Task 9 measures it.

### Audit of task 3b, 276881b..ae94318 (2026-12-23)
0 critical, 0 high, 1 medium, 3 low. The trimming can't lose a row or hide an unfinished clean-up, by reading.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium, not proven for a real failure | A refused insert logs a night's date and a subject id, and ends the app | The log: ws1, task 3c. The app ending: ws1, task 9, with really full storage; **no pull request to main before that check** |
| 2 | low, not proven | If a full phone made Core Data end the app while the history is deleted, it would end at every launch | ws1, task 9: also open an existing store with full storage, and delete everything there |
| 3 | low | The trimming has no time limit if another process holds the store | ws1, task 3c: the comment. Tasks 6 and 7: nothing outside the app's own process opens the store (D8) |
| 4 | low | Two new tests prove less than they seem to | ws1, task 3c, criterion 5 |

### Task 3c, round 1 at 9badb09: CHANGES REQUESTED (2026-12-24)
Verifier: 83 of 83 tests, the Sessions tests 10 more times without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings, no "SQLite bind" line. Reviewer: no fault in the code of the app; two points about tests, both agreed after reading.
1. Criterion 5, `openingWhileAnotherOpeningSavesLosesNothing` (StoreTests.swift): each round saves the same values, so a lost save is put back by the next round and stays unseen. And if an opening throws, the loop never ends.
   Save something new in every round, check that all of it is there, and end the loop on an error too, so that the test fails with that error.
2. Criterion 6: no test shows that `erase` waits and then succeeds. Start `erase` while a second connection is open, close it after about 100 ms, expect success and no files. `erasingWaitsUntilSQLiteHasClosedTheFile` stays, for the refusal.
Everything else is accepted: reading whole rows (criterion 2) with the times measured, and the cause of the SQLite warning (criterion 6).

**Reply (implementer, 2026-12-24).** Both changed, in `StoreTests.swift` only; the code of the app is as at 9badb09.
1. Each save is now a new subject, so a lost one stays lost. The saving ends when the 20 openings are over or one throws, and the error then fails the test.
2. New: `erasingGoesOnOnceSQLiteHasClosedTheFile`. The connection closes after 100 ms, `erase` ends after that, and no file is left. If the test itself is too late under load, it tries again, at most 10 times, and
   fails if it never was in time.
- **Do they fail when they should?** Tried once, then undone: without `isInUse` in `erase`, test 2 fails; with an opening that throws, test 1 ends and fails with that error. A lost save itself I didn't provoke.
- **Run on the final code,** on NC-ws1: `-scheme Features-Package`: exit 0, 84 tests, 27 of them the acceptance tests, no compiler warnings. The store tests 10 times: exit 0, 67 tests each time, no failure.
  `swift format lint`, `check-privacy.sh`, `check-imports.sh`: exit 0; `test_task17_privacy.py`: OK. Not run: `Nightcue` and Shared, as only a unit test changed.
- **Cleaned up:** build files deleted, NC-ws1 shut down.

### Task 3c: ACCEPTED at c99608c, round 2 (2026-12-24)
- Verifier: 84 of 84 tests, five times each (510 runs) without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings. Only a unit test and this log changed since round 1; the manager read
  both changes, and each closes its point. No second reviewer, as the code of the app is the one reviewed at 9badb09.
- Two bugs found and fixed on the way: after a failed save and a good one, SwiftData held the store open and `erase` was refused until a restart; and `erase` could remove files while SQLite was still closing.
- Most likely way it is still wrong: a failure other than a refused insert that logs the bytes. It is criterion 6 of task 2b.

### Audit of task 3c, 6b41963..c99608c (2026-12-24)
0 critical, 0 high, 0 medium, 2 low, neither proven.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | A failed lookup may log the bytes of a date or an id, as only refused inserts were tried | ws1, task 2b, criterion 6 |
| 2 | low | The rollback after a failed write is missing where the history is deleted, so `erase` may be refused until a restart | ws1, task 2b, criterion 7 |

### Task 2b: ACCEPTED at da891e5, round 1 (2026-12-24)
- Verifier: 97 of 97 tests, five times each (575 runs) without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings, no made-up name and no "SQLite bind" line in the output.
- Reviewer: PASS. It missed a check that nights survive `sessions.deleteAll()`: added to the manager's test, which passes. Paths: only the module, its unit tests and this log. The manager read all of the changed code.
- Failed lookups log no value (12 cases), so the predicates stay. `erase` isn't refused after a history that can't be deleted.
- **For ws0:** `FakeStudySessionStore.finish` compares dates with `>=`, which lets an end through that isn't a number, by reading. The real store refuses it with `endBeforeStart`. The conformance suite doesn't cover it.
- Most likely way it is still wrong: only one process may write. If an intent ever runs in the extension, D8 is broken; task 6 has to show where intents run.

### Audit of task 2b, a637f90..da891e5 (2026-12-24)
0 critical, 0 high, 1 medium, 3 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium, not proven | With a full phone, saving a session during a night might end the app, and the night's sound with it | ws1, task 9: added to the check with full storage. **No pull request to main before that check** |
| 2 | low | No test that a session write refused by SQLite is thrown and changes nothing | ws1, task 4a, criterion 5 |
| 3 | low | No test that nights survive `sessions.deleteAll()` | fixed at fef0e2b |
| 4 | low | The fake accepts an end that isn't a number | told ws0 on 2026-12-24 |

### Task 4a: ACCEPTED at adac047, round 1 (2026-12-24)
- Verifier: 125 of 125 tests, three times each (429 runs) without a failure, lint, privacy, import and manifest checks exit 0, no compiler warnings. Reviewer: PASS, no findings. Paths: only the module, its unit tests and
  this log; the iPhone test in the range is the manager's. The manager read all three rules.
- **Decided for task 5:** (a) an estimated end is never later than the last moment that was observed, so that continuing a session within 2 minutes can't add minutes nobody saw. (b) Starting a session always ends the one before,
  whatever its app, and calls `stop()` for its loop first. So no two sessions are open at once; if it happens all the same, settling at Start Night stops the loop and leaves no session open. (c) The caller of
  `SessionOverview` reads the store from the distant past, and the caller of `sessionToContinue` leaves out no session in between.
- Test to add in task 5: the earlier session is playing while a later one on paper is open.
- Most likely way it is still wrong: a wrong guess from a class time while Ryan studies something else. It stays a guess until confirmed, but its minutes count for that subject.

### Task 9a: ACCEPTED at c1c29df, round 1 (2026-12-24)
- The manager counted all 324 cases again from the raw results: every number in the report holds. Reviewer: PASS on all six criteria. No verifier and no audit, as no code changed; the store itself was verified at adac047.
- **Corrections to the report, from the review** (none changes the answer): two cases of the second pass (`deleteAll` with 65 and 100 KB left) stopped on a read in the experiment before the check with room; both were right in the third pass.
  Checking the free space first "wouldn't be reliable", rather than "wouldn't have helped". An existing store does open with 160 to 400 KB left. The reviewer searched the logs more widely than the report: nothing of the store's content.
- **Decided: no test with full storage on Ryan's iPhone.** The simulator has shown the real error with the same frameworks, always thrown. Rejected: filling the iPhone, which touches everything on it, to learn only whether iOS frees space in time.
  This settles finding 1 of task 2b's audit: that part no longer holds up the pull request.
- **Decided: the backup mark is set at every opening, as before.** Setting it only if it is missing would open a store in a narrow band of free space at most, and a store without the mark would be in the backups.
- **For ws4, ws5 and ws0:** see "Open with ws0". Not tried: iOS ending the app while the storage is full, above all during `deleteAll()` or `erase`. Owner: ws1, task 9b, as a test on the simulator's small disk or a reason why not.
- Most likely way it is still wrong: the small disk behaves in its own way. So no amount of free space from it is used anywhere.

### Task 5a: ACCEPTED at fda56a6, round 1 (2026-12-24)
- Verifier: Shared 228, replay 7, Features 163, Nightcue 2 (2 need an iPhone), all passed; the tracker's 38 tests 20 times without a failure; lint, privacy and imports exit 0; no compiler warnings. Reviewer: PASS on all nine criteria,
  1 medium and 4 low, all in the table below. Paths: only the module, its tests and this log. The manager read the tracker. The implementer's five readings of the spec are accepted.
- Most likely way it is still wrong: nothing calls `check()` yet, so there is no 2-hour limit in the app. **Nothing may start a loop in the app before 5b** (task 6 waits for it).

### Audit of tasks 4a and 5a, fef0e2b..fda56a6 (2026-12-24)
0 critical, 0 high, 1 medium, 8 low. Privacy: no finding. With the review's points:

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | The tracker overwrites an end that Ryan gave (the manager found it too) | 5c, criterion 1. Until then nothing may save an answer |
| 2 | low | `overview` leaves out ends that aren't saved yet | 5c, criterion 3 |
| 3 | low (review: medium) | A continued paper or GoodNotes session, then iOS ends the app, then a stop: the stop is lost. The end stays open and Ryan is asked, with an estimate that is too early | logged, owner ws1: the contract can't take an end back, and after a new start such a session looks like one that was settled. Safe side. Rejected for now: a contract change for this rare case. Ryan is asked if trial 10 shows that it happens often |
| 4 | low | A start that fails takes away a confirmed end | 5c, criterion 4 |
| 5 | low | "Delete everything" doesn't reach the tracker: the sound goes on, or `erase` finds the store open | 5c, criterion 8; ws0's delete action: see "Open with ws0" |
| 6 | low | A continued session keeps a deleted subject, and its old mode in the store | subject: 5c, criterion 5. Mode: logged, the contract can't change it and nothing uses it yet |
| 7 | low, suspected | A late or false "closed" of the same app ends the session as confirmed | S1's trials, task 6 |
| 8 | low, suspected | A stop can't cut short a start that waits up to 3 s for headphones, so the sound may begin and stop at once | accepted: it always stops. Heard on the iPhone with ws2's player, task 6 |
| 9 | low | Two tests prove less than they say | the manager's: a test of `settle` alone, with 5c. The implementer's: 5c, criterion 9 |
| 10 | low (review) | A confirmed end can be up to 60 s over 2 hours if the clock was set | 5c, criterion 6 |
| 11 | low (review) | `settle` leaves older open sessions if the first save fails | 5c, criterion 7 |
| 12 | low (review) | The order of two calls that arrive at the same moment isn't promised by Swift | task 6: intents call the tracker at one priority |

### Task 5c, round 1 at 6d15319: CHANGES REQUESTED (2026-12-24)
Verifier, on 5233989 (this code with main merged): Shared 317, replay 7, Features 188, Nightcue 2 (2 need an iPhone), the tracker's 63 tests 20 times, all passed; lint, privacy, imports and the CI scripts without a build exit 0. Reviewer: PASS on all nine criteria, 5 low.
Auditor, origin/main...5233989: 0 critical, 0 high, 1 medium, 4 low; no privacy finding. Three items for this round:
1. **After `settle()` no session from before it is continued** (audit, medium). Else a look at Docs within 2 minutes of closing it, with Start Night open, takes confirmed minutes out of the night's plan. Test: `afterSettlingNothingIsContinued`. The rule lasts only for this start of the app; say so in the report.
2. **`stop` after a new start of the app notes its end before it saves any other** (review, low). Else full storage loses that stop. Test: `aStopIsKeptAlsoIfAnEarlierAnswerCannotBeSaved`.
3. **A valid answer about a session that isn't running, refused once, is saved by the next call:** the code does it, no test did. The same test covers it, and `overview` in between. Nothing to do in the code.

| Other finding | What is done |
| --- | --- |
| One night that can't be decoded stops every later Start Night, as the plan reads 365 nights (audit, low; follows from D11) | told ws0; ws0 and ws5 decide with Ryan what the screen offers. Not skipped in silence |
| Two sessions can overlap if Ryan gives an end after the start of the next one: minutes count twice (audit, low) | told ws0 for ws5's screen: no end later than the start of the next session |
| Reading 365 nights was never measured, only 30 (audit, low) | ws1, task 9b, on the iPhone |
| This log didn't show 5c's review (audit, low) | done here |
| A second, impossible answer can remove a valid one that waits for room (review, low) | logged: two refused saves and a time that ws5's screen doesn't offer |
| A test of the manager's proved less than it said (review, low) | `aStartRefusedAtNightIsRecordedAndSilent` now chooses the subject after 9 minutes |
| A continued session keeps a deleted subject's id if nothing can be guessed (review, low) | told ws0 for ws5: an unknown subject id counts as "no subject" |

### Task 5c: ACCEPTED at 9e94dd7, round 2 (2026-12-24)
- Verifier at 9e94dd7: Shared 317, replay 7, Features 193, Nightcue 2 (2 need an iPhone), the tracker's 68 tests 20 times, all passed; lint, privacy, imports and all CI scripts, with the Debug and Release builds, exit 0; no compiler warnings. No second reviewer: the manager read the
  24 changed lines, and the auditor read the whole tracker again. Paths: only the module, its tests and this log.
- Most likely way it is still wrong: everything about sound and headphones is tested with fakes. The real player and the real store together with the tracker come in 5b.

### Audit before the first pull request, 9e94dd7 (2026-12-24)
0 critical, 0 high, 0 medium, 4 low. Privacy: no finding. The medium finding of round 1 is fixed. Only this log changed after 9e94dd7.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | A GoodNotes or paper session that begins while Start Night is already open, ends, and is continued within 2 minutes loses its confirmed end just before the night starts | logged, owner ws1, 5b: correct the text at `settle()`. Told ws0: the screen can say that a session is still running. Safe side: Ryan is asked later |
| 2 | low | No test refuses the save of a stop after a new start of the app itself | ws1, 5b: `refusedEnds: 3` in the manager's test |
| 3 | low | An impossible answer that waits for room keeps `settle()` from ending that session | ws1, 5b: the same condition as in `stop` |
| 4 | low, suspected | The tracker may call the player's `stop()` during a night. If that switched off the shared audio, the night's sound and microphone would end | asked ws2: `stop()` during a night changes nothing, with a test. **Before the player is connected to the tracker** |

### Task 5b: ACCEPTED at 5a14051, round 1 (2026-12-24)
- Verifier: Features 204, Nightcue 2 (2 need an iPhone), 80 tests of the tracker 20 times, all passed; lint, privacy and imports exit 0; no compiler warnings. Reviewer: PASS on all eight criteria, 3 low (5e, criteria 5 to 7). Paths: only the module, its tests and this log. The manager read the changes.
  The implementer's three readings are accepted. ws2 has tested on pretend hardware that `stop()` leaves a hearing check and a night alone.
- **With this the 2-hour limit works by itself, so task 6 may start a loop in the app,** once ws2's player has been checked on the iPhone.
- Most likely way it is still wrong: iOS doesn't let the watch run on time in the background. S1 kept its loop and its once-a-second log going behind another app; the tracker itself is checked in 9b.

### Audit of task 5b, 02b8d7d..5a14051 (2026-12-24)
0 critical, 0 high, 0 medium, 2 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low, suspected | At the 2-hour limit the sound stops before the end is saved. With the sound off iOS may suspend the app in between, and if it then ends the app, the session ends at its start, not confirmed | ws1, task 9b: loop playing, phone locked, limit reached, app ended, then read the end. If it is lost: a short background task around that one save, which the manager then allows. Safe side: the sound is off and Ryan is asked |
| 2 | low | An answer whose time isn't a number passes as possible while it waits | 5e, criterion 4 |

### Task 5e, round 1 at b9b85cd: CHANGES REQUESTED (2026-12-24)
Verifier: Shared 413, Features 215, Nightcue 2 (2 need an iPhone), 90 tests of the tracker 20 times, all passed; lint, privacy and imports exit 0; no compiler warnings. Reviewer: PASS on all seven criteria, 5 low. Auditor, origin/main...b9b85cd: 0 critical, 0 high, 1 medium, 0 low; no privacy finding. Two items for this round:
1. **`overview` never leaves out the running session** (audit, medium; review, low). With damage in the week before the range, a session that began before it disappears while its loop plays. The tracker adds the one it knows. When it reads in steps, the first step is 3 hours, so that a GoodNotes or paper session after a new
   start of the app is found too. Test: `aRunningSessionFromBeforeTheRangeIsNeverLeftOut`.
2. **No last-confirmed guess from before a week that can't be read** (review, low). Else a subject from weeks ago is played and counted, as the choice since then is in the damaged week. A class time still gives a guess. Test: `noGuessIsMadeFromBeforeADamagedWeek`. The manager's sentence "never counted wrongly" was wrong without this.

| Other finding | What is done |
| --- | --- |
| A session whose end is noted and whose row is damaged before the save blocks every start until the app is started again (review, low) | logged, owner ws1: needs damage within seconds of the save. Full storage looks the same to the tracker, so no simple fix |
| With damage in the last 3 hours `settle` leaves an open session of these hours open (review, low) | the implementer's reading is right: such a session counts for no plan, and the next start or Start Night ends it |
| Damaged start bytes that still give a date can hide a session (review, low) | logged: comparing with the content would decode every row at every read |
| A damaged session inside the study day stops Start Night until the next study day (audit, for the log) | told ws0, for what the screen says; safe, as nothing plays |

**Plan (implementer, 2026-12-24)**
- **Files:** `SessionTracker.swift`, `SessionTrackerTests.swift`. No contract change and no file outside my paths.
- **1:** `overview` adds the session the tracker is running if the reads didn't give it. In steps, `overview` reads the first week as its last 3 hours and the rest, so the edges of the weeks stay and it is 13 steps.
  Only `overview`: `start`, `stop` and `settle` have read their last 3 hours strictly already. In my first version (3077191) they had this step too, and `anOldDamagedSessionBlocksNothing` failed, as it expects a session of 5 hours ago in a damaged week to stay open.
- **2:** the function for the older weeks also says from when on nothing is left out. `start` guesses only from sessions since then. Sessions without an end are still found on both sides of a damaged week.
- **What this costs:** the weeks count back from now, so a damaged session less than a week old hides all that Ryan chose in that week, and there is no guess from the last choice until it is a week old. Class times and choosing by hand still work.
- **What could go wrong:** a session shown twice, or in a range it isn't in. Both are tested.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `SessionTracker.swift`, `SessionTrackerTests.swift` (2 new tests, `nothingIsReadTwiceOrLeftOutAtAnEdge` also at the 3 hours); this log.

*Commands* (a83bd89, on NC-ws1, one at a time; lowest free space 16,802,432 KB)
- Sessions tests only: at 3077191 exit 65, `anOldDamagedSessionBlocksNothing` failed (see the plan). At a83bd89 exit 0, 117 unit and 96 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 219 tests: these 213 and 6 placeholders.
- The same 11 suites with `-test-iterations 30`: exit 0, 1,350 unit and 1,470 acceptance tests passed. `RealSleepTests` not repeated; it passed in the two runs above.
- `swift format lint`: clean. `check-privacy.sh`: 73 files, `check-imports.sh`: 51 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Not run: the Nightcue scheme (not needed, says the manager), `swift test` for Packages/Shared and Tools/replay.

*Night edge cases:* 6 (iOS ends the app): a GoodNotes or paper session is found again also with damage in the week before the range. 12 (several subjects): with damage no subject from before it is played. Nothing else changed.

*Known gaps*
- No guess from the last choice while a damaged session is less than a week old, also after Ryan has chosen again, unless that choice is in the last 3 hours. Then only class times and choosing by hand give a sound.
- After a new start of the app, a GoodNotes or paper session is still left out of `overview` if the damaged one is in the same 3 hours before the range.
- `overview` reads the store up to 15 times with damage, `start` 14 times. Without damage both read it twice, as before. The time wasn't measured again.

### Task 5e: ACCEPTED at 17898f8, round 2 (2026-12-24)
- Verifier: Features 219, Nightcue 2 (2 need an iPhone), 94 tests of the tracker 20 times, all passed; Shared 413 at b9b85cd, unchanged since; lint, privacy and imports exit 0; no compiler warnings. No second reviewer: the manager read the changed lines and the auditor both fixes.
  Paths: only the module, its tests and this log. Right to leave out the 3-hour step in `start`, `stop` and `settle`: they read those hours strictly.
- Most likely way it is still wrong: an error that isn't damage, such as a phone short of memory, makes an older week disappear for one call. The next call reads it again.

### Audit of task 5e, origin/main...17898f8 (2026-12-24)
0 critical, 0 high, 0 medium, 1 low. Privacy: no finding. The medium finding of round 1 is fixed. Only this log changed after 17898f8.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | If the date is set back past the end of the study day while a session runs, today's `overview` doesn't show it, as it starts after the range | logged, owner ws1: a sentence in the documentation with the next change of the tracker. The sound still ends after 2 hours, and `settle()` still ends the session |

### Task 6a, round 1 at d13e7b2: CHANGES REQUESTED, the shape of the actions changes (2026-12-24)
Built as specified; the specification was wrong. On NC-ws1 (iOS 26.5), Debug and Release, an action with a chosen app still asks "Which one?" and starts nothing by itself. Actions without a parameter ran without a question, with the app not running before, and got the `TrackerAccess` registered in the app's `init`.
Both are listed without an `AppShortcutsProvider`. Reviewer, verifier and auditor run on round 2. These replace criteria 2 to 5 and 8 of the task:
1. Eight public actions, each with `init()` and `run(with: TrackerAccess) async throws` and no parameter: `StartGoogleDocsSession`, `StopGoogleDocsSession`, and the same for `Quizlet`, `GoodNotes` and `Paper`. Titles "Start Google Docs Session", "Stop GoodNotes Session" and so on. `StartStudySession`, `StopStudySession` and `StudyAppChoice` go.
   What they do is written once; only what Xcode has to read from the source is written for each.
2. The rest of criteria 2, 3 and 5 stays: start actions are `AudioPlaybackIntent`, mode `overMusic`, background, always allowed, discoverable, no dialog and no value.
3. `SetupGuide.Automation` has `actionTitle: String`; `startActionTitle` and `stopActionTitle` go. The last but one step finds the action by its title, the last taps the blue checkmark. Nothing is chosen in the action.
4. On NC-ws1, Release: all eight are listed; one start and one stop run with the app not running before, without a question.
Tests: `StudyIntentsAcceptanceTests` and `SetupGuideAcceptanceTests`, changed; type-checked against a stand-in, not run.

**Plan (implementer, 2026-12-24)**
- **Files:** `StudyIntents.swift`, `SetupGuide.swift` and their unit tests; `StudyAppChoice.swift` goes. No contract change and no file outside my paths.
- What the actions do is written once, as `start` and `stop` on `TrackerAccess`. Title, description, modes, policy and the dependency are written out for each, as Xcode reads them from the source.
- A test holds the names of the eight types fixed: Shortcuts keeps them in what Ryan sets up.
- **The look at Shortcuts,** Release: all eight listed; one start and one stop with the app not running before; and a start whose access throws an error with a made-up subject and path in it (added by the manager), to read the text iOS shows.
- **What could go wrong:** a pair mixed up while copying. Your `eachActionIsForItsOwnApp` covers it.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `StudyIntents.swift`, `SetupGuide.swift`, `StudyIntentsTests.swift` (6 tests), `SetupGuideTests.swift` (3 tests); `StudyAppChoice.swift` deleted; this log. `SessionWatchTests.swift` went in on its own before (1555e44).

*Commands* (d78599c, on NC-ws1, one at a time; lowest free space 18,279,908 KB)
- Sessions tests only: exit 0, 123 unit and 106 acceptance tests.
- `xcodebuild test -scheme Features-Package`: exit 0, 235 tests: these 229 and 6 placeholders.
- The suites of the actions, the setup guide and the watch with `-test-iterations 30`: exit 0, 420 unit and 420 acceptance tests passed. The tracker's other suites weren't repeated: the tracker didn't change.
- `RealSleepTests` and `SessionWatchTests` under load, before part B: 22 and 100 times, all passed (load about 41 on 10 cores).
- `xcodebuild test -scheme Nightcue`: exit 0, 4 tests ran, 2 skipped (need an iPhone). The metadata of the built app holds the eight actions, no parameter and no enum.
- `swift format lint`: clean. `check-privacy.sh`: 75 files, `check-imports.sh`: 53 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- `swift test` for Packages/Shared and Tools/replay: not run, nothing there changed.

*The look at Shortcuts* (NC-ws1, iOS 26.5, Release, the throwaway app with the real module and store and a silent player)
- All eight actions are listed in the search of a new automation, without an `AppShortcutsProvider`.
- Start Google Docs Session and Stop Google Docs Session, run with the play button of the editor: no question, with the app not running before. The first recorded a session, the second ended it. So both got the access registered in the app's `init`.
- Start Quizlet Session with an access that throws an error with a made-up subject and path: iOS shows "The study session couldn't be started. Open Nightcue to check." in a dialog and above the action, and nothing of the error beneath. No session was recorded.

*Night edge cases:* as in the first report. An error can now be seen on the screen, and its text names no subject.

*Known gaps*
- Until the app registers an access, running an action in a build of Nightcue should end the app. An access that throws, as ws0 plans, is enough.
- An automation that runs by itself wasn't shown: only the play button was used. How iOS shows the error of an automation, and on a locked phone, was not seen.
- If the name of one of the eight types is ever changed, what Ryan has set up should stop working. A test holds the names.

*Not verified:* everything on the iPhone, real sound, controls and widgets. The text of a failed stop was not seen on the screen.

### Task 6a, round 2 at 8ed99b5: CHANGES REQUESTED (2026-12-24)
Verifier: Shared 432, Features 235, Nightcue 31 (3 need an iPhone), 105 tests 20 times, all passed; the built app holds the eight actions, none with a parameter; lint, privacy and imports exit 0. Reviewer: PASS on all criteria, 4 low. Auditor, 4a82706..8ed99b5: 0 critical, 0 high, 1 medium, 2 low; no privacy finding.
1. **Actions run one after the other, in the order in which they came** (audit, low; also the open point 12 of the audit of 5a). While the store is opening, a stop can overtake the start before it, and the loop plays on without the app. `TrackerAccess` gives each run its turn, from asking for the tracker to the end of the call. Test: `aStopNeverOvertakesTheStartBeforeIt`.
2. **A stop that has nothing to stop reports no old end that can't be saved** (audit, low). It stays noted, and the next call or the watch tries again. A stop that can't read the last hours still throws. Test: `aStopWithNothingToStopReportsNoOldEnd`.
3. **A unit test calls `perform()` of all eight actions** (review, low). It is what iOS calls, and only the Google Docs pair was covered.

| Other finding | What is done |
| --- | --- |
| **Medium: after iOS ends the app in a night, a start action can play the study loop beside a sleeping person,** as the refusal is only kept in memory | ws0, its task 12d: the sleep file says that a night is open. **A condition for ws0's task 14: before it, nothing registers an access that gives a real tracker** |
| No access is registered yet, so an action in a Nightcue build should end the app (review, low) | ws0 registers one that only throws once 6a is on main; no Nightcue build on the iPhone before task 14 |
| The descriptions promise a sound also without headphones (review, low) | accepted: the setup guide and ws5's screens are the place to say it |
| Old action names in ARCHITECTURE.md and ws0's brief (review, low) | told ws0, which has noted it |

**Plan (implementer, 2026-12-24)**
- **Files:** `TrackerAccess.swift`, `StudyIntents.swift`, `SessionTracker.swift` (`stop`), `StudyIntentsTests.swift`. No contract change and no file outside my paths.
- **1:** `TrackerAccess` has a `Turns`. Copies of one access share it, two accesses don't. `add(dependency:)` takes its argument as an autoclosure, so ws0 has to make the access once, in a constant, and register that. The documentation says so.
- **2:** the two ways out of `stop` with nothing to end leave out an error of saving. If the last hours can't be read, that error is thrown, as before.
- **What could go wrong:** an opening that never ends would hold up every later action. The tracker's own turns have the same risk (gap of 5a).

**Report (implementer, 2026-12-24): ready for review**

*Files:* `TrackerAccess.swift`, `StudyIntents.swift`, `SessionTracker.swift` (`stop` only), `StudyIntentsTests.swift` (7 tests, 1 new); this log.

*Commands* (8c0cd29, on NC-ws1, one at a time; lowest free space 18,164,840 KB)
- `xcodebuild test -scheme Features-Package`: exit 0, 238 tests: 124 unit and 108 acceptance tests of Sessions, and 6 placeholders.
- 15 suites (tracker, watch, day, actions, setup guide) with `-test-iterations 30`: exit 0, 1,650 unit and 1,980 acceptance tests passed. `RealSleepTests` not repeated; the watch didn't change.
- **The first repeats, at d584611: exit 65,** `performDoesTheRun` failed once in 30. See below. After the fix also the two suites of the actions 300 times with the Mac busy: exit 0, 2,100 unit and 2,400 acceptance tests.
- `swift format lint`: clean. `check-privacy.sh`: 79 files, `check-imports.sh`: 53 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Not run: the Nightcue scheme and the look at Shortcuts (not needed, says the manager), `swift test` for Packages/Shared and Tools/replay.

*Why it failed once:* **an access that is set by hand on one action is set for every action in the process.** Shown on NC-ws1 with a test that I removed again: three actions, of two types, got one access each, and all three used the last one. My new test for all eight ran beside the old one and set another access in between.
The suite now runs one test at a time, and no other suite sets an access. In the app nothing sets one by hand, so only the tests were wrong.

*Night edge cases:* 6 (iOS ends the app): the actions wait for the opening of the store in the order in which they came. 10 (full disk): a stop with nothing to stop no longer reports an old end; it stays noted, and the watch and the next call try again. Nothing else changed.

*Known gaps*
- **For ws0:** make one `TrackerAccess`, keep it in a constant and register that. Two accesses don't wait for each other.
- An opening or a call that never ends holds up every later action until the app is started again.
- A stop that is tried again after its end couldn't be saved now succeeds in silence while that end still waits.
- Those of round 1 stay.

*Not verified:* everything on the iPhone; that iOS hands over two actions in the order in which the apps were opened and closed.

### Task 6a: ACCEPTED at 978a7dc, round 3 (2026-12-24)
- Verifier: Features 238, Nightcue 31 (3 need an iPhone), 109 tests of the actions and the tracker 20 times, all passed; Shared 432 at 8ed99b5, unchanged since; lint, privacy and imports exit 0; no compiler warnings. No second reviewer: the manager read the changed lines, and the auditor checked both fixes.
  Paths: only the module, its tests and this log. Bringing in main (e29c5c5) changed no file.
- Most likely way it is still wrong: an automation on Ryan's iPhone doesn't run the action by itself. No simulator showed one doing so. It needs a trial app on the iPhone, with Ryan's OK, before anyone relies on it.

### Audit of task 6a, 8ed99b5..978a7dc (2026-12-24)
0 critical, 0 high, 0 medium, 2 low. Privacy: no finding. The two low findings of round 2 are fixed.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | The tests that no action keeps the tracker make a new access for each run, so they wouldn't see the access itself keeping it. Today's code doesn't | with task 3d: one access for the whole test, also in the manager's |
| 2 | low | A stop that worked can still report an unrelated older end that can't be saved | task 5f, point 0 |

### Task 6c: CHANGES REQUESTED at 208b7ba, round 1 (2026-12-24)
Verifier: not green. Features-Package 266 of 270; four of `TrackerAccessTests` failed, and one of them again in 2 of 20 repeats. Nightcue 31 passed, 3 need an iPhone; lint, privacy and imports passed. Reviewer: criteria 2 and 4 fail in one order each. Audit: 0 critical, 0 high, 1 medium, 3 low; no privacy finding. The four decisions in the report are accepted.
1. **Criterion 4, medium: "in time" has to look at the clock.** `TrackerAccess.swift:96` only asks whether the timer has fired. After iOS suspended the app, the answer and the timer are ready together, and either may go first. So also compare the time with the deadline there: too late means that a start throws and a stop is done as a late one, unconfirmed.
2. **Criterion 4, medium: the same inside the tracker.** The app can be suspended after a start got the tracker, while it reads the stores. If more than 30 s have passed since the call began its work, on `uptime`, it goes on in silence, with no `player.start`. The same for the sound after `confirm(subject:for:)`, where Ryan is looking at the phone: only if it needs no more than that line, else say so in the report. Test: `aStartThatIsHeldUpOnTheWayPlaysNothing`.
3. **Criterion 2, low: a newer start that fails has not taken the place of the late one.** `PatientPlayer.swift:86-89` stops the player then too, as its comment says. Test: `aLateStartIsSilencedIfTheNewerOneFails`.
4. **Criterion 5: the tests must not depend on how fast the machine is.** With real limits of 200 and 300 ms, a slow machine lets the time pass before an action gets its turn (`host.asked → 0`, `.notStarted`, and one that waits for good). Let the test decide when the limit passes, for example with a clock and a sleep that are passed in, as `SessionTracker` has them. Point 1 then has a test as well.
- **Done when:** `Features-Package` and 30 repeats of the suites with limits pass, also with the Mac busy during the simulator run.
- The manager's test `startNightAndTheLimitWorkWhileAStartHangs` promised more than it checked (audit). It is two now, `settlingWorksWhileAStartHangs` and `theLimitEndsASessionWhoseStartHung`. The new tests for points 2 and 3 fail on 208b7ba, and passed 5 of 5 times on the Mac with both fixes in a scratch copy.

| # | Severity | Finding of the audit | What is done |
| --- | --- | --- | --- |
| 1 | medium | A start can begin to sound hours late, and a late stop can count as confirmed | points 1 and 2 |
| 2 | low | Start Night and "Delete everything" wait for good in ws0's gate if the player never answers | ws0's task 12f, before its task 14; the sentence in the report is corrected |
| 3 | low | A newer start that throws leaves a late loop on | point 3 |
| 4 | low | A test of the manager checked neither Start Night nor the limit | fixed, see above |
| review | low | A start right behind an action that hangs has hardly any of its 30 s left | accepted: it fails with a message, and plays nothing |
| review | low | The longest start is about 12 s, not 10: it may wait 2 s for the stop of a late one | noted here |

**Plan (implementer, 2026-12-24)**
- **Files:** `PatientPlayer.swift`, `TrackerAccess.swift`, `SessionTracker.swift`, `PatienceTests.swift`.
- **1:** the race sits in `within`, which every limit uses, so also the 5 s of the player: a start that comes back after hours could count as in time. There the clock decides now. `TrackerAccess` reads it once more just before it uses the tracker.
- **2:** `start` and `confirm(subject:for:)` note when their work begins, and start no sound more than 30 s later. For `confirm` it is the same line; a loop of the old subject is stopped then.
- **3:** every start that doesn't end with a loop stops the player.
- **4:** the clock and the sleep of the limits can be passed in. In the tests time passes only when they say so, with the real limits. A timer can also be told not to end, which gives point 1 its tests.
- **What could go wrong:** the tracker's own player keeps to real time in the tests of the actions, so two of them take 5 s.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `PatientPlayer.swift`, `TrackerAccess.swift`, `SessionTracker.swift`, `PatienceTests.swift` (18 tests); this log.
1. In `within` and just before the tracker is used, the clock is compared with the deadline. Tests: `aStartIsTooLateAlsoIfTheTimerIsLater`, `theClockDecidesWhetherAnActionIsInTime`, `theClockIsReadAgainBeforeTheTrackerIsUsed`.
2. A start or an answer held up for over 30 s starts no sound. For `confirm(subject:for:)` it needed no more than that line. Tests: yours, and `HeldUpAnswerTests` (2).
3. A start that fails stops the player. Your test passes.
4. In `PatienceTests` the limits run on a clock that the test moves, so a slow machine can't pass one.

*Commands* (on NC-ws1, one at a time; lowest free space 18,041,460 KB)
- `xcodebuild test -scheme Features-Package`, at 07ab83a: exit 0, 278 tests: 150 unit and 122 acceptance tests of Sessions, and 6 placeholders.
- 16 suites (tracker, watch, day, actions, `HangingPlayerAcceptanceTests`, the ones with limits) with `-test-iterations 30`, at 6314873: exit 0, 2,040 unit and 1,980 acceptance tests. After it only `HeldUpAnswerTests` was added.
- With the Mac busy (24 `yes`, load up to 45 on 10 cores): all of Features-Package once, at 6314873: exit 0, 276 tests. The suites with limits and those of the actions 30 times, at 07ab83a: exit 0, 540 unit and 450 acceptance tests. All `yes` are ended.
- `swift format lint`: clean. `check-privacy.sh`: 80 files, `check-imports.sh`: 54 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay.

*Do the tests notice a fault?* Eight faults put in one by one, on the Mac: each point undone, the ticket ignored, a late stop dropped or done after a newer start. All eight were found, also the one that was missed last time.

*Known gaps*
- **A stop that is held up inside the tracker** can still count as confirmed: if iOS suspends the app after the stop got the tracker, Paper's session would end, confirmed, at the time the app goes on. As before this task; the audit only named the way before that. One line could settle it, if you want it.
- If a start fails, the player gets one more `stop()`. Nothing plays then, so it changes nothing.
- The others of the first report stay.

*Not verified:* everything on the iPhone, and a real suspension by iOS: the tests only let the time pass.

### Task 6c: CHANGES REQUESTED at 9455609, round 2 (2026-12-24)
Verifier: green. Features-Package 278, Nightcue 31 (3 need an iPhone), 144 tests of the tracker, the actions and the damaged store 20 times, 40 of them 20 times with the Mac busy; lint, privacy and imports passed. Reviewer: all criteria and the four points of round 1 are met as worded. Audit: 0 critical, 0 high, 1 medium, 2 low; no privacy finding. Reviewer and auditor found the same hole:
1. **Criterion 4, medium: the 30 s have to count from when the call reached the tracker.** `begun` is read only when the call has its turn (`SessionTracker.swift:232`), so a suspension while it waits behind another call isn't seen, and the sound begins hours late. Read `uptime()` in the public `start`, `confirm(subject:for:)` and `stop` before `turns.run`. A stop that is older than 30 s when its turn comes is done as a late one: its end isn't confirmed. That also settles the implementer's question about Paper. Tests: `aStartThatIsHeldUpInTheQueuePlaysNothing`, `aStopThatIsHeldUpInTheQueueConfirmsNoEnd`.
2. **The same in `PatientPlayer.start`, low:** its 5 s begin only after the wait for `silencing`. Let the 5 s begin before that wait and look at the clock after it: too late means no start of the player. Only if it stays that small, else say so and it is logged.
- **Done when:** `Features-Package` passes, and the suites with limits, the tracker and the actions pass 30 times. A run with the Mac busy isn't needed again.
- Both tests fail on 9455609, and passed 5 of 5 times on the Mac with point 1 done in a scratch copy.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| audit 1 | medium | A start that waits in the tracker's queue can sound hours late | point 1 |
| audit 2 | low | A late stop knows only of newer starts that came through `TrackerAccess`. A start by a button in the app could be ended by it | **a condition for the first start button in the app** (ws5, wired by ws0): either it goes through the one `TrackerAccess`, or the tracker compares the times first. ws1 does it with task 5f |
| audit 3 | low | The player's 5 s begin only after an earlier wait | point 2 |
| review | low | `runBehindSlowStart` in the unit tests still needs the machine to be faster than 5 s | accepted: passed 20 of 20 times with the Mac busy |

**Plan (implementer, 2026-12-24)**
- **Files:** `SessionTracker.swift`, `PatientPlayer.swift`, `PatienceTests.swift` (1 new test).
- **1:** `start`, `confirm(subject:for:)` and `stop` read `uptime()` before `turns.run`. A stop looks at it together with the time that it takes as the end, so a suspension while the player is asked counts too, not only one in the queue.
- **2:** the 5 s begin before the wait, with one look after it. It stays that small.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `SessionTracker.swift`, `PatientPlayer.swift`, `PatienceTests.swift` (2 new tests); this log. Both points are done as in the plan.

*Commands* (on NC-ws1, one at a time; lowest free space 18,203,852 KB)
- `xcodebuild test -scheme Features-Package`, at d284486: exit 0, 282 tests: 152 unit and 124 acceptance tests of Sessions, and 6 placeholders.
- 17 suites (limits, tracker, watch, day, actions) with `-test-iterations 30`, at 8ec2bee: exit 0, 2,130 unit and 2,040 acceptance tests. After it only `HeldUpStopTests` was added; that and `PatientPlayerTests` 30 times at d284486: exit 0, 270 tests.
- `swift format lint`: clean. `check-privacy.sh`: 80 files, `check-imports.sh`: 54 files, no violations. `test_task17_privacy.py`: 43 tests OK. No compiler warnings from Swift files.
- Four faults put in one by one, on the Mac: no look after the wait for a stop; a stop never late, for a running session and for a leftover one; no call ever late. All four were found, the third only after I had added `HeldUpStopTests`.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay, a run with the Mac busy.

*Known gaps*
- A stop that waits over 30 s behind other calls without any suspension also ends unconfirmed, and Ryan is asked.
- A suspension just before the call reaches the tracker, or between its last look at the clock and the store, isn't seen.
- The others of the first two reports stay, without the one about a stop inside the tracker, which is settled.

*Not verified:* everything on the iPhone, and a real suspension by iOS.

### Task 6e: the app's buttons, and the last gap for a late start (handed out 2026-12-24)
**Goal.** A button in the app starts and stops a session in the same line as the actions from Shortcuts, so that neither overtakes the other. ws0 needs it for its task 15, ws5 for its screens. And no start sounds late if iOS suspends the app between the tracker and the player.
1. `TrackerAccess` gets two public calls:
   `@discardableResult public func start(app: StudyApp, mode: ListeningMode) async throws -> StudySession` and `public func stop(app: StudyApp?) async throws`. Nil ends any session.
2. They take their turn with the actions, with the same 30 s from their arrival and the same rules for what comes late. A stop that arrived after a tap ends that session, also if the stores were still opening; a tap after a stop goes on.
3. They throw the error as it is, for the app's own screen. If the tracker came too late they throw a public error of their own. The actions still throw only `StudyIntentError`.
4. From the audit of 6d: the tracker's own look at its 30 s is asked again as the last step before `player.start`, in the same place as the look at the 7 s, for `start` and for `confirm(subject:for:)`. A test lets `uptime` jump right after the tracker's own look.
5. `anAnswerThatWaitedInTheQueueStartsNoSound` reads the time before it counts the look.
6. From ws0's review of pull request 36: a call through `TrackerAccess` brings its arrival along, and the tracker counts its 30 s from that, for the sound of a start and for the confirmed end of a stop. So no fresh 30 s begin on the way from one actor to the other, and there is one limit for the whole way, not two that add up. Tests: the time jumps on that way, for a start and for Paper's stop.
7. A test in which a late stop arrives at exactly the instant at which the running session was asked for: it stops. `>=` in place of `>` must fail it.
8. **No limit runs on real time in a test** (CI of pull request 36, run 51725374973: a very slow machine, at least 8 tests in 4 suites failed). The limits for the player inside `SessionTracker` count on its `uptime`. `TrackerAccess` gets the same clock: `public init(uptime: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }, _ tracker: …)`; its arrival is compared with the tracker's times, so both have to be one clock.
   A timer that wakes before that clock has reached the deadline waits on. So no limit passes while the clock stands still. The unit tests follow: those of the limits check order and outcome, the others can't reach a limit.
9. **A look that came back too late says nothing about the loop** (question of ws0). iOS may have suspended the app in the middle of it. Measured on the Mac: with one look only, a stop in Docs then loses its confirmed end, although the loop played. So the tracker looks once more before it takes the loop for gone. A player that never answers still counts as not playing, after two looks. Test: `aLookThatIsHeldUpDoesNotCountAsSilence`.
- **Tests.** `AppButtonAcceptanceTests` (5). `HangingPlayerAcceptanceTests` is rewritten for a clock that only the test moves, and `StudyIntentsAcceptanceTests` hands over the same clock. They compile with point 8. On a trial version of points 8 and 9 on the Mac, the 75 tests of the tracker, the actions and the buttons passed 10 of 10 times, and 25 of 25 with the Mac busy, in under a second each. The time limits of the suites are 5 minutes now, only as a guard.
- **May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task. No contract change. **Audit:** yes, sound.
- **Out of scope.** The buttons themselves (ws5), their wiring (ws0), the widget (7).
- **Main risk.** A second way to do the same: the calls for the buttons must not get a line of their own.
- Rejected: buttons that call `SessionTracker` directly, see the audit of 6d.

**Plan (implementer, 2026-12-24)**
- **Files:** `TrackerAccess.swift`, `StudyIntents.swift`, `SessionTracker.swift`, `PatientPlayer.swift`, `PatienceTests.swift`. No contract change and no file outside my paths.
- **1 to 3, one line for all:** the actions call the two new public calls themselves and only replace the error, so there is no second way. The new error is `TrackerAccessError.tooLate`.
- **4:** the look at the 30 s moves into the player's closure, beside the one at the 7 s, and replaces the earlier one, as in 6d. A start that is too late then costs one more `stop()` of the player. The test suspends the app after each look in turn, not only after one.
- **6:** the arrival of a call is the only beginning of its 30 s. A direct call to the tracker arrives when it is made. So one moment decides about the sound, the confirmed end and which stop is older. **7:** a case of the test for an older session.
- **8:** `LimitClock(uptime:)` serves the tracker and the access. Its timer sleeps for the time that is left, and again if `uptime` isn't there yet, so it never polls. On a clock that a test moves, a timer therefore ends up to its limit later (7 s for a start). My unit tests hand over timers of their own, through an internal `init` of the tracker, and don't wait.
- **9:** `PatientPlayer.isPlaying` asks a second time after an answer that came too late or not at all. A player that hangs costs 2 s then, not 1.
- **What could go wrong:** the error of a button is passed on as it is, so it may name a file. The documentation says to show words of one's own; ws5 has to know it.

**Report (implementer, 2026-12-25): ready for review**, code at fe8d8f1
- **Changed:** in Sources `TrackerAccess.swift`, `SessionTracker.swift`, `PatientPlayer.swift`, `StudyIntents.swift`; in the unit tests `PatienceTests.swift`, `StudyIntentsTests.swift`, `SessionWatchTests.swift`, `TrackerDayTests.swift`.
- **Points 1 to 9** are done as in the plan. In `RealSleepTests` I took out the upper bound of 60 s of real time; the lower one stays. The time limits of my timed suites are 5 minutes, only as a guard.
- **Features-Package**, once, NC-ws1 (iOS 26.5): passed, 166 unit and 131 acceptance tests, and 6 placeholders.
- **30 repeats with 24 `yes` running** (load average 54.81 right after the run): `TrackerAccessTests`, `PatientPlayerTests`, `HeldUpAnswerTests`, `HeldUpStopTests`, `SuspendedOnTheWayTests`, `StudyIntentsTests`, and the acceptance suites `HangingPlayer`, `StudyIntents`, `AppButton`, `SessionTracker`: all passed, 1230 and 720 test runs.
- **Planted faults**, on the Mac, all eight found: one look only; a timer that ends early; the player on real time; no look at the 30 s before the player; that look only before the closure; fresh 30 s for a start; the same for a stop; `>=` for `>`. For three of them, tests fail only by the time limit of their suite. I ran those with 1 minute in place of 5 for `PatienceTests`.
- **Earlier failure:** at 4b4fb63 `aLateStopOfTheEarlierAppChangesNothing` failed every time, because access and tracker were on two clocks. The acceptance tests of 9928a6d hand over one, and it passes.
- **Checks:** `swift format lint` 0; `check-imports` 55 files and `check-privacy` 81 files, no violations; `test_task17_privacy.py` 43 OK.
- **Not run:** `swift test` for Shared and replay, the Nightcue scheme, CI, anything on an iPhone. How long iOS really suspends the app on the way is not measured.
- **Known gaps:**
  - The acceptance tests that let a limit pass take 6 to 7 s each, as the timer sleeps for the time that is left on its own clock. That is a wait, not a limit: a slow machine only makes them slower.
  - If the app is suspended after the very last look, the player is still called. The start then comes back too late and is stopped, so a loop can be heard for a moment.
  - A player that hangs costs 2 s for each look.
- **For ws0 and ws5:** the access and the tracker need the same `uptime`; with the defaults they have it. An error of a button is passed on as it is and may name a file, so the screen shows words of its own.

**Report of the repair (implementer, 2026-12-25)**, tests at 83e1150, no sources changed
- Every tracker in the unit tests has a `sleep` that never ends by itself (`untilCancelled`, in a `NoWatch.swift` of their own), except in `SessionWatchTests.swift`, which is about the watch. The access in `StudyIntentsTests` that had no `uptime` now has the clock of its rig.
- New: `aStopThatGetsLateInTheTrackerSparesOnlyANewerSession`, for an older and a newer session. Without the new half of the condition in `stopNow` it fails (planted on the Mac).
- Features-Package once on NC-ws1 (iOS 26.5) with 24 `yes` running, load average 140.21 right after: passed, 167 unit and 131 acceptance tests, and 6 placeholders. No repeats, as asked.
- `swift format lint` 0, `check-imports` and `check-privacy` no violations, `test_task17_privacy.py` OK. Not run: Shared, replay, the Nightcue scheme, CI, an iPhone.

### Task 6d: CHANGES REQUESTED at 2ae6a31, round 1 (2026-12-24)
Verifier: green. Features-Package 287, Nightcue 32 (3 need an iPhone), 147 tests of the limits, the tracker and the actions 20 times; lint, privacy and imports passed. Reviewer: PASS on all four criteria, 5 low. Audit: 0 critical, 0 high, 1 medium, 2 low; no privacy finding. Small points, the first from ws0's audit of pull request 34:
1. **Low, but it can be heard.** iOS can suspend the app between the last look at the clock in `PatientPlayer.start` and the call of the player. Look at it once more as the first step inside the work closure: too late means no `player.start`. With a test.
2. `HeldUpAnswerTests` lets the time pass inside the turn, so it wouldn't notice if `begun` moved back there. One case with the wait in the queue.
3. A test for a session that was continued: start, stop, a second stop that comes late, and a start directly on the tracker within 2 minutes that continues the same session. The late stop leaves it alone, and a later one ends it.
4. `PatienceTests.swift:44-46`: the comment about the timers belongs above `sleeping`.
- **Done when:** `Features-Package` passes once, and the suites with limits 30 times.
- The manager's `HangingPlayer` kept only the last of several held calls (ws0's review); it keeps all of them now.

| # | Severity | Finding of the audit | What is done |
| --- | --- | --- | --- |
| 1 | medium | A button that waits for the stores calls `start` late, and that moment counts as the tap. A stop that arrived meanwhile is dropped, and the loop plays on | No such button exists. **Condition, owner ws1: no button in the app starts a session before ws1 has given `TrackerAccess` a public start and stop for it.** Every start button uses those, never `SessionTracker.start`. Point 3 of the task alone doesn't settle it. Told ws0, for ws5's brief |
| 2 | low | An older start that waited can give a button's newer session its older time, and a late stop then ends it | silence only; the same condition settles it |
| 3 | low | A comment in a test is in the wrong place | point 4 |
| review | low | A stop that got its tracker in time still ends a newer session of a button | the same condition settles it |

- **The 10 s of ws0's task 12f** cover only the player's own answers. Start Night waits for them first and calls `settle()` only after that, with no limit around both (ws0, 2026-12-24). So 7 s are fine, and the 12 s of `settle()` can't come up while the player answers nothing.
- Rejected: the time of the tap as a parameter of the public `start`, as each button would then have to get it right.

**Plan (implementer, 2026-12-24)**
- **Files:** `PatientPlayer.swift`, `PatienceTests.swift`.
- **1:** the look at the clock moves into the work closure, right before the player is called. It replaces the look before the closure: whatever that one saw, this one sees too.
- **2 to 4:** as asked. For 2 the test counts how often the tracker reads its clock, so it knows that the answer waits in the queue.
- **What could go wrong:** iOS can still suspend the app inside the player's own `start`. That is the player's part; the tracker silences it when it comes back.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `PatientPlayer.swift`, `PatienceTests.swift` (3 new tests); this log.
1. `aStartThatIsSuspendedOnTheWayToThePlayerNeverGetsThere`. The new look replaces the one after the wait for a stop; that one's test still passes, and fails without the new look.
2. `anAnswerThatWaitedInTheQueueStartsNoSound`.
3. `aLateStopLeavesASessionAloneThatWasContinued`.
4. The comment is above `sleeping`.

*Commands* (2a79372, on NC-ws1, one at a time; lowest free space 17,649,952 KB)
- `xcodebuild test -scheme Features-Package`: exit 0, 290 tests: 159 unit and 125 acceptance tests of Sessions, and 6 placeholders.
- The 5 suites with limits with `-test-iterations 30`: exit 0, 810 unit and 300 acceptance tests.
- `swift format lint`: clean. `check-privacy.sh`, `check-imports.sh`: no violations. `test_task17_privacy.py`: OK. No compiler warnings from Swift files.
- Three faults put in one by one, on the Mac: no look right before the player; `begun` of an answer read in its turn; a late stop that compares with the first start of a continued session. Each was found by the new test for it.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay, a run with the Mac busy.

*Known gap:* between that look and the first line of the player there is still a moment, only much shorter. The others of the first report stay.

*Not verified:* everything on the iPhone, and a real suspension by iOS.

### Task 2d: ACCEPTED at 4ae26f5, round 2 (2026-12-26)
Verified at d26aa8e, which is 4ae26f5 with main (7f83da5) merged in: Shared 512, Features-Package 336, Nightcue 47 and 3 that need an iPhone, 116 tests of the store 20 times with the Mac busy: all passed. Lint, privacy and imports pass, no compiler warnings. The manager read the repairs: the three points are done, with unit tests. No report of round 2 by the implementer, whose session was waiting.
Final audit at d26aa8e: 0 critical, 0 high, 0 medium, 1 low, no privacy finding. It also looked at the work together with ws0's `removeNight`: fits.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | A night whose date field is damaged but still gives a date is saved a second time. If that date is later, a second restart in one sleep could count its cue time from the old row and pass `maxCueTime`. The ceiling holds | **owner ws1, with the next task on the store:** if no row matches by the field, compare the date in the content of every row that decodes. Together with the damaged id of a session (below). Needs bytes that happen to be a date, and two restarts in one sleep |

- Known gap 1 of the implementer's report is closed by repair 1. Gaps 2 and 3 stay.
- Most likely way it is still wrong: how long `damagedEntries()` and a night's first save take after a year of long nights. Not measured; each decodes all of them.

### Task 2d: CHANGES REQUESTED at ae94e2d, round 1 (2026-12-25)
Reviewer: the seven criteria pass, no way found in which a healthy entry is named or deleted. The verifier runs on the repaired state. Paths: only ws1's. **To repair:**
1. **`save` of a night whose date field is damaged replaces that row** (contract: "replacing any with the same `plan.night`"). If no row matches by the field, look at the rows whose field can't be read or isn't a number, by their content, and write the content; the field is put right with it. Test: `savingANightWithADamagedDateReplacesIt`. Found by the implementer, reviewer and auditor: since 2d such a night is read again, so a night started again could count its cue time from the old record and pass `maxCueTime`.
2. **A note that failed half way doesn't stay** (criterion 5): if `noteCleanUpDue()` throws and nothing was due before, the mark goes again. A unit test with a failing sync.
3. **Comments:** an entry whose date field is damaged too makes every range fail, not only its own. The fingerprint isn't of "all that is stored".

### Audit of task 2d, ae94e2d (2026-12-25)
0 critical, 0 high, 1 medium, 2 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | A night is there twice after its date field was damaged, and the cue time may be counted from the old record | repair 1 above, before the merge |
| 2 | low | A session whose id field is damaged can't be ended or answered: the tracker takes "not found" for "deleted", and the session is asked for up to 12 weeks | **owner ws1, with the next task on the store:** look it up by its content, as with the date. Minutes are lost, nothing sounds |
| 3 | low | A note that failed half way stays | repair 2 above |
| reviewer | low | An older build after a newer one takes contents that it doesn't know for damaged | **condition for ws0:** never install an older build over a newer one while entries can be deleted |
| reviewer | low | The description of an entry shows its date | callers don't log it (rule 10); told ws0 |

Deleting tonight's own record would give it fresh cue time: that is ws0's task 20a.

### Task 6f: ACCEPTED at 711b99e, sources at 8a23da8 (2026-12-25)
Verifier: Shared 489, Features-Package 311, Nightcue 47 and 3 that need an iPhone, 171 tests 20 times with the Mac busy: all passed. In the built app all eight actions carry the audio protocol; the extension lists none. Lint, privacy and imports pass. Reviewer: the four criteria and the main risk pass. Paths: only ws1's.
- The implementer's rule of 1 s is accepted: always the place would let a stop that was held up end a newer session, and always the time would leave the loop on.
- **Repaired at 711b99e, test and comments only** (Features-Package 306 passed and `TrackerAccessTests` 1050 of 1050 under load, run by the implementer; CI is the second run): `theTimeIsReadBeforeTheLine` could fail on correct code: a real limit of 5 s, a count that can lose one, and threads of the shared pool blocked by both cases at once. Reviewer and auditor found it independently.
- Two texts are made exact with it: `TrackerAccess`'s "never ends a session that was started after it" (not within 1 s, if the start is ahead), and the plan's "for the comparison only".

### Audit of task 6f, 8a23da8 (2026-12-25)
0 critical, 0 high, 1 medium, 3 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | medium | S1's Stop is still a plain `AppIntent`, so S1's trials 8 and 10 would test another kind than Nightcue uses, trial 10 on a locked phone | **owner ws1: S1's Stop gets the audio kind before trial 8 or 10. Until trial 10 passed that way, the Focus bridge isn't offered with a real player (8b).** Trial 5, the lock test, runs no Stop action and isn't touched |
| 2 | low, suspected | A start that was held up before the line for some seconds, with its stop ahead of it, still plays with the study app closed | accepted: a window of a few instructions, headphones only, the 2-hour limit. Not made worse by 6f |
| 3 | low | ws0's list for the install doesn't name 6f and 7a | told ws0; the order was agreed today: 7a's sitting, 6f on main, then the install |
| 4 | low | the test above | repaired before the merge |
| reviewer | low | A stop that was held up for seconds, but is in time, ends a session started after it. A late stop is compared only with the last start in the line | accepted: errs towards silence, or needs three calls out of order with a failed start |

**From ws0's review of pull request 40 (PASS, audit 0/0/0/1), all rare:**
1. A start that was asked for 1 to 30 s before a stop, but has its place behind it, still plays until the 2-hour limit, and the comment at `TrackerAccess` is wrong for that. The same as audit 2 above, which was accepted; ws0 asks for a repair. **Owner ws1: repaired before ws2's player is connected**, by remembering the time of the last stop, with a test and the comment. Goes with 5f, or alone if the player comes first.
2. A stop in time can end a really newer session and save that end as confirmed: wrong data, no sound. Same repair, or logged there with a reason.
3. The rule of 1 s looks only at the last start in the line, also if that one failed. Same.

### Task 7a: ACCEPTED at c4619dd, round 3 (2026-12-25)
Verifier: 15 package tests, the Release build for the simulator and the unsigned one for iOS, lint, privacy and imports all pass; app and extension list the same three actions. The manager read the last diff against the five points of round 2: all done. No new audit, as it changes only texts and warnings of the checklist: the player, the actions and the project file are those of the audited 171c548. Paths: only ws1's.
- **On the simulator (iOS 26.5):** a plain stop ran in the extension from the widget, the control and Shortcuts. A start and a stop as `AudioPlaybackIntent` ran in the app from everywhere.
- **Left for Ryan's iPhone:** the 17 steps. The first signed build registers two bundle ids in Ryan's developer account, so Ryan is told that before saying yes.
- Most likely way it is still wrong: the simulator starts processes differently from an iPhone. That is what the trials are for.
- Known: "It didn't", answered more than 60 s after the start, offers the step again though the answer was right.

### Task 7a: CHANGES REQUESTED at 171c548, round 2 (2026-12-25)
Reviewer: all of round 1 and the criteria pass, except that an old line of the widget can be taken for the result of a step. Audit: 0 critical, 0 high, 1 medium, 4 low, no privacy finding. The verifier runs once, on the final state. **Last changes:**
1. **Which line of the widget counts (wrong conclusion):** the question names the action and the time the step began, also after "Do this step again": only a top line with that action and a later time counts. If "Drawn" is earlier than the tap, wait and look again. Answers: "Widget says extension", "Nothing new in the widget", "Can't tell". A test with an older line.
2. **Stopping early (audit, medium):** every step up to the last shows one line: "Stopping for today? Delete the Calculator automation if you made it, then this app." The same after "No" in step 0.
3. **A stop that proves nothing says so:** a stop that found no sound on, or a beat that ended by its 60 s or by its headphones within the step, gives a warning and offers the step again. "Start the beat" shows on the step whether it started.
4. **Warnings that are right:** a closed step counts if any matching line of the step started the app. "Can't tell if locked" gets words of its own. A background step whose action started the app says that the app was closed.
5. **"Automation: Start" with this app swiped away first**, as Nightcue will often be closed then. It is marked as a closed step. The two stops stay in the background, as a beat has to be on.

Logged, not changed: "Clear notes" doesn't ask again (the last step should name the button to leave alone); one question about unlocking for two taps in the locked stop; the 5 s after `App.init`.

**Report (implementer, 2026-12-25): ready for review, round 2**, code at d576069
- **Changed:** only `Spikes/S1-intent-audio/Buttons/` and this log. Points 1 to 5 are done as asked.
- **How it decides:** for a stop that the app noted, its own outcome counts: "no sound was on" gives the warning. For one that the app didn't note, a beat must have been started in the step and not have ended by itself before the answer.
- **More than asked:** a warning stands above the question about the widget. A step done again begins at its top. The last step says not to tap Clear notes.
- **Builds:** Debug and Release for NC-ws1 (iOS 26.5) and Release for iOS without signing succeeded, no warning from our sources; Xcode's own "not stripping binary because it is signed" as before.
- **Tests:** `ButtonsKitTests` 15 of 15, new ones for an older line of the widget, a stop without a beat, an app that was closed in a background step, and the line of the button. Lint 0, `check-imports` and `check-privacy` no violations, `ws1-sessions-s1-check.py Source` 6 of 6, `test_task17_privacy.py` OK.
- **Seen on NC-ws1,** Release build, by UI tests in the scratch folder:
  - On d576069, steps 1 to 8: a closed app in a background step, a stop without a beat, and Stop B tapped in place of Stop A each got the right words, the last one with the time of the second try.
  - On the version before, steps 1 to 12 with their taps and 12 to 17 only answered. "It didn't" for Stop B in the control: the beat still played, and the newer of two lines in the widget was the one that counted.
  - "Clear notes" left the notes in one run of that version, where the test tapped right after scrolling. On d576069 it cleared them, also after a restart. I take the first for a missed tap, but didn't prove it.
- **Not verified:** as in round 1: an iPhone, real headphones, a locked phone, an automation that runs by itself. The warnings for a locked phone and for a beat that ended by itself only in unit tests.
- **Known gap:** if Ryan answers "It didn't" more than 60 s after the start, the beat has ended by then and the step is offered again, although the answer was right.

### Task 7a: CHANGES REQUESTED at f498de6, round 1 (2026-12-25)
Verifier: builds for the simulator and the unsigned Release for iOS succeed without warnings from our sources, 5 package tests pass, app and extension each list the three actions, lint and checks pass. Reviewer: the actions, the player and the process detection are sound; criteria 4 and 7 fail in practice, as the notes can't be matched to the trials and some steps can't be followed. Audit: 0 critical, 0 high, 1 medium, 3 low, no privacy finding. Paths: only ws1's.

The trials are cut from 27 combinations to the 14 below. **Changes:**
1. **Checklist (criterion 7): one fixed order, one step on the screen at a time, each with what to do and what should be heard.** The answers are "Beat started" or "Beat stopped", "It didn't", and "Can't tell". An answer is kept with its time.
   - Step 0: Shortcuts lists all three actions. If not, stop: that says nothing about processes.
   - App swiped away before each tap: widget Start, Stop A; control Start, Stop A.
   - App in the background: the same four, then control Stop B.
   - Automation "app is opened, Run Immediately", with a harmless app, one step each: Start, Stop A, Stop B. The setup is on the screen, step by step, for one automation whose action is exchanged.
   - Phone locked: control Start, Stop A. The face kept away from the phone, the padlock closed at the tap, and the question whether it asked to unlock.
   - Every stop within 10 s of its start. If the beat goes on, Stop A before the next step.
2. **Notes (criterion 4):** one line for each action, and a mark on the first action of a new process, so that "app closed" can be checked. The widget shows ten lines and the time it was drawn. After each answer the app says which action it noted since the step before, or "nothing noted in the app: look at the widget", with a field to choose "widget says extension" or "widget says nothing".
3. **Start's note (criterion 3):** the wait runs in a task of its own, as in S1, so that a cancelled action isn't noted as a failed sound. "Stopped while starting" is an outcome of its own.
4. **Can't be mistaken for S1 and doesn't stay (audit, medium):** another pitch than S1's. The first step says to disconnect Bluetooth speakers. The last step says to delete the automation, then the app, the same day; never a time of day or a Focus as the trigger.
5. **The scheme's Run uses Release.** The app is opened from the Home Screen for the trials.

Logged, not changed: a Bluetooth speaker counts as headphones (as in the contracts); a note waiting for a full disk is lost when the app is closed; "60 seconds over" can carry a late time. "Clear notes" also clears the answers, as part of 1.
No `AppIntentsPackage`: accepted, as Nightcue has none (task 6a, task 1b). Criterion 1 is changed to that. The locked automation is left out: Nightcue's automations run when an app opens, on an unlocked phone. The one from the Focus is S1's trial 10.

**For the change of the stops, after the trials (from ws0):** the names of the types stay, and a stop that was set up in Shortcuts before the update goes on working after it. To be checked on the simulator. (Later the same day: not needed, as ws0 installs only after the change, task 6f.)

**Plan (implementer, 2026-12-25)**
- **1 and 2:** the answers go into the same list of notes as the actions, so "since the step before" is their order in one file, and an app that is closed between two steps goes on at the right one. The steps and the check of the notes are in `ButtonsKit`, with tests. An action is one line on the screen, but two in the file, so that one that is ended halfway is seen.
- **More than asked:** each line says how long the app had run. A "first" action alone doesn't show that the app was closed, as Ryan may have opened it before. For a closed or a locked step the app says so if its note contradicts that, and offers the step again.
- **Start before a stop:** for the stops in the background and of the automation a button in the step starts the beat. It is no action and has a line of its own, so it can't be taken for one. Answering a step ends a beat that still plays.
- **A closed app and Stop A:** closing the app ends any beat, so nothing can be heard to stop. The answers are "Stayed silent", "A beat came" and "Can't tell" there.
- **3 to 5** as asked. The new pitch is 990 Hz, S1's is 660. The widget comes in the large size only, for its ten lines.

**Report (implementer, 2026-12-25): ready for review, round 1**
- **Changed:** only `Spikes/S1-intent-audio/Buttons/` and this log. New in `ButtonsKit`: `Step.swift` (the steps), `Checklist.swift` (how far Ryan is, and what the notes prove), `Line.swift` (one line for each action).
- **Points 1 to 5** are done as in the plan. 17 screens: get ready, step 0, the 14 trials, clean up.
- **Builds:** Debug and Release for NC-ws1 (iOS 26.5) and Release for iOS without signing succeeded, no warning from our sources. Xcode's own "not stripping binary because it is signed" is still there on the simulator.
- **Tests:** `ButtonsKitTests` 11 of 11. Lint 0, `check-imports` and `check-privacy` no violations, `ws1-sessions-s1-check.py Source` 6 of 6, `test_task17_privacy.py` OK.
- **Seen on NC-ws1,** Release build, driven by UI tests in the scratch folder:
  - All 17 screens in their order. The widget and control trials (the first nine) were done for real, the rest only answered.
  - Closed app: "FIRST in this process, app init done 0.4 s before", for the widget and the control. When the test left the app open, it said so and offered the step again.
  - Stop B in the control in the background: nothing noted in the app, the beat went on, and the widget showed the line of the extension.
  - Ten lines fit into the widget, with the time it was drawn. "Clear notes" goes back to step 1.
- **Found and fixed on the way:** a new step kept the scroll position of the one before, so its first lines were hidden.
- **Not verified:** an iPhone, real headphones, a locked phone (the check for it only in a unit test), the new pitch by ear, `Stopped while starting` with a real sound. A cancelled action was not tried.
- **Automation:** made with Trial Start and Trial Stop A, "Maps is opened, Run Immediately", but on the simulator none ran when the test opened Maps. For Stop B the test didn't find the action, so that one says nothing. The iPhone decides.
- **Known gaps:**
  - "This app was still running" goes by 5 s between the app's `init` and the action. An iPhone that needs longer would be told so wrongly; the line shows the seconds.
  - The first action of an extension's process shows only that iOS had started the extension anew, not that the app was closed.
  - The trials of the automation leave the app in the background. Whether one also starts a closed app is not asked.
- **Team id:** it stood in 18 of my own old build logs in the scratch folder, never in git. Replaced in all, and each new log is cleaned after its run.

### Task 6e: ACCEPTED at 9601440, sources at 4824bbd (2026-12-25)
- 4824bbd is fdb2861 with main (38c7dc4) merged in. Verifier: Shared 481, Features-Package 303, Nightcue 35 (3 need an iPhone), 163 tests of the limits, the tracker, the watch, the actions and the buttons 20 times with the Mac busy: all passed. Lint, privacy and imports passed, no compiler warnings. Reviewer: PASS on all nine points and the main risk, 6 low. Paths: only ws1's.
- **Why the tests need a repair:** in CI of pull request 36 a quick test took up to 41 s. All that failed there came from three real limits, and 6e takes all three off real time. The next would be the tracker's own check every 15 real seconds, in the middle of a test that doesn't expect it. So trackers in tests that aren't about the watch get a sleep that never ends by itself: the acceptance tests by the manager (`untilCancelled`), the unit tests by the implementer.
- The implementer also adds: a stop that is in time at the access but passes its 30 s in the tracker's queue, with an older and with a newer running session.
- `aLookThatIsHeldUpDoesNotCountAsSilence` passed without the change in one of its two cases (reviewer). It has two held up checks there now, and both cases fail with one look only.
- The repair is done at 9601440, tests only. Run by the implementer, not again by the verifier: Features-Package 304 tests with the Mac under heavy load, all passed. CI of the pull request is the second run.
- Most likely way it is still wrong: ws0 gives the tracker and `TrackerAccess` two different clocks. Told ws0: `parts.uptime` for both.

### Audit of task 6e, 4824bbd (2026-12-25)
0 critical, 0 high, 0 medium, 2 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low, suspected | The arrival is read on the actor, not where the call is made. If iOS suspends the app on that one step, a start gets fresh 30 s. The same for the direct calls of `SessionTracker` | **owner ws1, with the next task that changes the module.** The time and the place in the line must still agree then. Doesn't hold up a build on the iPhone: one step, headphones only, and ws0's gate holds at night |
| 2 | low | The documentation says 1 s for whether the player plays; it is 2, as it is asked twice. `settle()` behind a player that answers nothing takes about 13 s | with the same task; ws0 has the number |
| ws0's review of pull request 37 | low | No test fails if the real 30 s of `TrackerAccess` change: they stand only in the public init | with the same task, by the manager: the public init, a tracker that never comes, still waiting at 29 s, `tooLate` at 30 |
| ws0's review of pull request 37 | low | The 2 s for a stop of the player and the 1 s for a look are guarded against being longer, not shorter | with the same task, by the implementer |

### Task 6d: ACCEPTED at 71533ef, round 2 (2026-12-24)
- Verifier: Shared 480, Features-Package 290, Nightcue 32 (3 need an iPhone), 137 tests of the limits, the tracker and the actions 20 times: all passed. Lint, privacy and imports passed, no compiler warnings. Reviewer: PASS on all four points, 3 low, all in tests. Paths: only ws1's.
- Most likely way it is still wrong: ws2's real player doesn't keep to its own 5 s, or iOS suspends the app inside it. Task 9b and ws2's own tests.

### Audit of task 6d, origin/main..71533ef (2026-12-24)
0 critical, 0 high, 0 medium, 2 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | The tracker looks at its 30 s and then goes over to `PatientPlayer`, which begins its 7 s only there. If iOS suspends the app on that short way, the start gets fresh 7 s and the loop plays on, hours late | **owner ws1, task 6e, before anything of ws0's task 14 goes on Ryan's iPhone:** the tracker's own look is asked again beside the one in the work closure, for `confirm` too |
| 2 | low | In the app the player behind the tracker is ws0's gate. It reads the sleep file before it calls the real player, so the moment that is left after our last look is longer than the report says | told ws0, which had planned a look at the clock there |
| review | low | `anAnswerThatWaitedInTheQueueStartsNoSound` counts the look before it reads the time, so a paused machine could make it fail | with task 6e: read the time first |
| review | low | `aStartThatIsSuspendedOnTheWayToThePlayerNeverGetsThere` also passes if the look stands before the closure. It doesn't guard the place | noted; the comment in the code says why it stands there. Better with point 1 |
| review | low | Some checks ask `isPlaying` through the real 1 s limit | accepted; passed 20 of 20 times |

### Task 6c: ACCEPTED at 2bc1e52, round 3 (2026-12-24)
- 2bc1e52 is 18afa96 with main (c28578c) merged in; ws1's files are the same in both. Verifier: Shared 470, Features-Package 282, Nightcue 32 (3 need an iPhone), 142 tests of the limits, the tracker and the actions 20 times: all passed. Lint, privacy and imports passed, no compiler warnings. Reviewer: PASS on every criterion and both points, 4 low. Paths: only ws1's.
- After that the manager changed only HangingPlayerAcceptanceTests, run 8 times on the Mac: two tests now wait for the stop that silences the late loop, and the one for Paper's stop also waits 13, 30 and 31 s. It is called `aStopThatWaitsTooLongInTheQueueConfirmsNoEnd` now, and it fails if the 30 s are cut to 5.
- Most likely way it is still wrong: iOS suspends and wakes the app in another way than a clock that jumps. Task 9b, on the iPhone.

### Audit of task 6c, origin/main..2bc1e52 (2026-12-24)
0 critical, 0 high, 0 medium, 4 low. Privacy: no finding.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | The tracker waits 5 s for a start, and ws2's player may take just as long for Bluetooth headphones. A good start of 4.9 s can be cut off, and the session stays silent | task 6d |
| 2 | low | If ws0's gate stops a late loop itself, a new start doesn't wait for that stop, which could end the new loop. Silence only | told ws0 and ws2 |
| 3 | low | A late stop keeps the tracker while it waits, so one "Delete everything" can fail and has to be tried again | task 6d |
| 4 | low | Two tests of the manager could end before the late loop began | fixed, see above |
| audit | note | ws2's own 5 s have to count while the phone sleeps, and be looked at before any sound | told ws2, through ws0 |
| review | low | The 30 s of the action and the 30 s in the tracker add up, so a sound can begin about 60 s late at most | accepted |
| review | low | A new start behind the stop of a late one has less than 5 s | better with task 6d |
| review | low | The documentation of `start`, `stop` and `confirm` doesn't mention the 30 s | task 6d |

### Task 6d: repairs from the audits of 6c (handed out 2026-12-24; before ws0's task 14)
1. The tracker waits 7 s for `player.start` instead of 5, so that a player that takes its full 5 s isn't cut off. All that depends on it stays below the 10 s of ws0's task 12f, counted from the closing of the gate.
2. A late stop holds the tracker weakly while it waits. If the tracker is gone, there is nothing to stop.
3. A late stop never ends a session that began after the stop arrived, also if a button in the app started it and not a `TrackerAccess`. That settles the condition for the first start button.
4. The documentation of `start(app:mode:)`, `stop(app:)` and `confirm(subject:for:)` names the 30 s.
- **Tests.** `aStartThatNeedsAllOfThePlayersTimeStillPlays`, type-checked, not run; it fails on today's code by reading. Yours: 2 (a tracker that is let go while a late stop waits) and 3 (a session begun directly on the tracker, after the stop arrived), with the clock that the test moves.
- **May change.** `Packages/Features/Sources/NightcueSessions/`, `Packages/Features/Tests/NightcueSessionsTests/`, and the plan and report under this task. **Audit:** yes, sound.
- **Main risk.** A late stop that is dropped although its session still runs: with point 3 a sound would play on. When in doubt, stop.
- Rejected for 1: 4 s in ws2's brief, as slow headphones need the time.

**Plan (implementer, 2026-12-24)**
- **Files:** `PatientPlayer.swift`, `TrackerAccess.swift`, `SessionTracker.swift`, `PatienceTests.swift`. No contract change and no file outside my paths.
- **1 and 4:** the number and the documentation. **2:** the late stop holds the tracker weakly in the line.
- **3:** a late stop carries the time of its arrival, and a running session the time at which its start was asked for. If that is later, the session goes on; at the same moment it stops.
- **The main risk:** a start through `TrackerAccess` can wait for the tracker, and so reach it after a stop that arrived later. Compared with that moment, the stop would be dropped and the loop would play on. So such a start brings its own arrival along. The 30 s in the tracker still count from the call.
- **What could go wrong:** both times have to come from one clock. In the app both are the `ContinuousClock`; a test has to link them.

**Report (implementer, 2026-12-24): ready for review**

*Files:* `PatientPlayer.swift`, `TrackerAccess.swift`, `SessionTracker.swift`, `PatienceTests.swift` (4 new tests, 2 changed: there the app keeps its tracker, as a late stop doesn't any more); this log. All four points are done as in the plan.

*Commands* (62ca254, on NC-ws1, one at a time; lowest free space 17,902,884 KB)
- `xcodebuild test -scheme Features-Package`: exit 0, 287 tests: 156 unit and 125 acceptance tests of Sessions, and 6 placeholders.
- 18 suites (limits, tracker, watch, day, actions) with `-test-iterations 30`: exit 0, 2,280 unit and 2,070 acceptance tests.
- `swift format lint`: clean. `check-privacy.sh`: 81 files, `check-imports.sh`: no violations. `test_task17_privacy.py`: OK. No compiler warnings from Swift files.
- Five faults put in one by one, on the Mac: 5 s instead of 7; a late stop that keeps the tracker, that ends any session, that ends none; a start compared by the moment at which it reached the tracker. All five were found.
- Not run: the Nightcue scheme, `swift test` for Packages/Shared and Tools/replay, a run with the Mac busy.

*For ws0's 10 s* (added up from the limits, not measured). Start Night comes while a start hangs in the player:
| | Longest wait of `settle()` |
| --- | --- |
| only the start hangs, the player answers the rest | about 7 s |
| the player answers nothing any more | **about 12 s:** start 7, its stop 2, look 1, stop 2 |

So the second case goes over the 10 s; with 5 s it was just at them. Other calls that already wait in the tracker's queue, and a slow store, come on top in both cases. No change made: a shorter limit for stopping would be the place to save time, if ws0 needs it.

*Known gaps*
- A button's session that was asked for in the same moment as the stop arrived is ended. When in doubt, stop.
- Only a stop that comes late from `TrackerAccess` compares the times. One that got its tracker in time ends the running session of its app, also if a button started that while the stop waited, for at most 30 s.
- The others of 6c stay.

*Not verified:* everything on the iPhone, and real headphones that need all of the 5 s.

### Task 3d: ACCEPTED at db22dbb, round 1 (2026-12-24)
- Verifier: Features 249, Nightcue 31 (3 need an iPhone), 87 tests with the real store 30 times, all passed; lint, privacy and imports exit 0; no compiler warnings. Reviewer: PASS on all six criteria, 4 low. Paths: only the module, its tests and this log.
- The manager's four tests also pass on the old code; the implementer's unit tests show the change. Two more tests by the manager since then, `theNextOpeningRemovesEveryFileOfTheRest` and `aFolderThatCannotBeReadLosesNothing`: run on the Mac 10 times, and each failed when its fault was put in. They run on the simulator with 6c.
- Most likely way it is still wrong: the iPhone treats a full disk differently from a 20 MB image. 9b.

### Audit of task 3d, f6dcea2..db22dbb (2026-12-24)
0 critical, 0 high, 0 medium, 3 low. Privacy: no finding. No way was found to erase a healthy store, or to report success while a file is left.

| # | Severity | Finding | What is done |
| --- | --- | --- | --- |
| 1 | low | On a full phone, a deletion that fails before the main file goes, as someone still holds the store, is forgotten at the next start of the app | told ws0: its error text has to say that nothing is deleted yet, and its own documentation promises more |
| 2 | low | No test for a folder sync that fails after the main file has gone | with task 6c |
| 3 | low | Texts of ws0 and ws5 still say that nothing is deleted on a full phone | told ws0 |
| review | low | If half a mark is written and then nothing at all can be removed, the mark stays, and the store stays closed until files can be removed; then it is erased | accepted: Ryan asked for the deletion |

- **A test that was wrong** (from CI of pull request 29): a store's file changed after a test had damaged it. Measured on the Mac: opening a damaged store never changes it (0 of 90); the old store that was still closing did (60 of 60). The tests now wait with `untilClosed`.
- **From ws0's review of pull request 31** (2026-12-24): a damaged main file beside a `-wal` file with content, and no mark. The opening throws, and both files stay as they were. Test by the manager: `aDamagedMainFileBesideASideFileIsLeftAlone`, 15 times on the Mac; on the simulator with 6c.
- **Not explained:** `theFolderIsLeftOutOfBackupsAtEveryOpening` failed once on the Mac, never on the simulator. Looked at again on the iPhone in 9b.

## Needs Ryan

- **Closed (2026-12-23):** `Config/Local.xcconfig` is in this worktree, and Ryan gave ws1 the iPhone for the daytime.
- **Closed (2026-12-23):** Ryan freed disk space; ws0 coordinates builds. Ryan approved installing S1 on the iPhone if the audit is clear: that
  means after 1a, which fixes its one medium finding.
- **Open (2026-12-23):** the trials of task 1, part B, in the daytime. Build 2, with the fix of task 1b, is installed. Before the evening the app and its automations
  are deleted.
- **Closed (2026-12-23):** GoodNotes is on Ryan's iPad. See D6, and the brief.

- **Open (2026-12-23):** trials 1 to 4 are done. **Ryan deleted the S1 app, its automations and shortcuts (2026-12-23)**; S1 is installed again for the rest. Left, most important first: 5, 10, 9, 6, 7, 8. ws2 repeats the second AirPods case in S4, which records the output type. All with the earbuds as Ryan
  really uses them. S1 can be deleted for ws2's night and installed again.
- **Closed (2026-12-23):** Ryan confirmed that the study sound plays only through headphones, and that the session is recorded silently without them. In the brief.
- **Open (2026-12-23):** Ryan's AirPods switch by themselves between iPhone and iPad. ws1 takes ws2's test of this with S1's Start button, before S1 is deleted: iPad
  silent, iPad playing a video, and a video started while S1 plays. Trial 10 passes only if the sound is heard in the AirPods. S1 doesn't log the type of
  the output; ws2 plans that with its own code.
- **Open (2026-12-23), Ryan's plan for tonight:** if the actions are listed by about 7 pm, trials 1 to 4. If not, Ryan deletes S1, S2 runs tonight, and S1 is
  installed again tomorrow. ws0 and ws2 are told which.

- **Open (2026-12-23):** the setup steps of task 8 are for iOS 26, which Ryan's iPhone has. Apple's guide for iOS 27 describes another way to add an automation, without "Run Immediately" (implementer's
  source in the plan of task 8). If Ryan updates to iOS 27, tell ws1 first: the steps, and whether the automations still run by themselves, have to be checked again.

## Contract Change Requests

### CCR-12, approved by Ryan (2026-12-23, told by ws0's manager): a session knows whether its end is confirmed

**Change**
- `StudySession` gets `endConfirmed: Bool`. False while it runs and when the end is only our estimate; true when the end was observed or Ryan gave it.
- `finish(_ id: UUID, at time: Date, confirmed: Bool)` replaces `finish(_:at:)`. A repeated call replaces both the end and the flag. No default value, so that each
  caller has to decide. `begin` returns false. `assign` leaves the flag as it is. A refused `finish` changes neither.
- Contract text: a session counts for a plan or a report only if `end` is set and `endConfirmed` is true.

**Why.** An end by the 2-hour limit, by Start Night, or after a loop that stopped unseen has to be asked for, also after the app was closed and opened again. Today
such an end looks the same in the store as an observed one, so a guessed length would count as studied minutes in the night plan.

**How ws1 uses it.** Observed: "closed" or "Focus off" runs Stop, a manual stop, a lock seen while the loop is known to play. Not observed: all the rest. When a
session continues within 2 minutes, ws1 calls `finish` again with the old end and `confirmed: false`: if the app is then killed, the old end doesn't
pass for the real one.

**Rejected**
- `end` stays nil until confirmed: then a running session and one that waits for an answer look the same, and the estimate to offer Ryan is lost.
- The flag only in ws1's own store: ws0 and ws5 need it to leave the session out and to ask, so it would be a private copy of a shared fact.
- A list of reasons for the end instead of yes or no: nothing in the plan, the report or the question uses the reason.

**What it touches.** ws0: Core, docs/CONTRACTS.md, the fake store and its call log, the conformance suites (new: the flag after `begin`, after `finish` both ways, replaced by a second
`finish`, untouched by `assign` and by a refused `finish`) and tests that make a `StudySession`. ws4: its planner tests make sessions, in pull request 7; the planner's rule
doesn't change if ws0 passes only the usable sessions. Stored data: none yet.

**Agreed with ws0 (2026-12-23).** The initializer of `StudySession` takes `endConfirmed` last, false by default, so that existing tests build. `finish` has no default.

**CCR-11, `StudySoundPlayer.isPlaying`, is enough for ws1, with two rules for tasks 4 and 5:**
- It is read at every event (start, stop, lock, settling), before anything is changed. If it is false, a lock may have been missed, so the end isn't confirmed, also when
  Stop then arrives.
- It can be true again after a call while the app was suspended in between. So the tracker also notes the time at short intervals: a gap means the
  app didn't run, and the end isn't confirmed. Tests: stopped and not started again; stopped, suspended and playing again.
- `isPlaying` false can be relied on; true doesn't prove that Ryan hears the sound (ws0 and ws2, second wording of CCR-11). So true never makes an end observed by
  itself: that takes a stop or a lock that was seen, `isPlaying` true, and no gap in the noted times. Open until ws2's test on the iPhone: AirPods that the iPad
  takes over, and a start during a call.
- Rejected: asking for a stream of stop events. A suspended app wouldn't get them in time either.

**State (2026-12-23).** Built and accepted on ws0's branch, which ws1 doesn't merge. It reaches main together with CCR-13, after Ryan's OK. CCR-13 lets the study loop go on in other headphones within 2 s: `isPlaying` is
false in between, so task 5 may not take one false answer as the end of the loop until those 2 s are over.

**Until it is in main.** ws0 builds CCR-11 and CCR-12 in a pull request after number 8 and tells ws1. The spec and tests may be written against the approved text; code that needs
it waits for the merge. ws0's rule holds in any case: a session not seen to end needs confirming, also when the
settling call ends it, and so does a silent one in an app. "Started" doesn't count as "playing".

## Open with ws0

- **For task 14, from task 6a (2026-12-24):** make one `TrackerAccess`, keep it in a constant and register that; two of them don't wait for each other. Before ws0's 12d is on main, it may only throw. No Nightcue build on Ryan's iPhone before task 14.
- **For the log, from ws0 (2026-12-24):** the 2-hour limit on a locked iPhone with the real player is ws0's task 14. Until it is shown, Ryan uses the study sound only for tests. ws0 keeps one tracker while the app runs.
- **For ws0's composition root, from task 5a (2026-12-24):** only one `SessionTracker` in the app. Start Night calls `settle()`: if it throws, the sound is off all the same; it must not stop the night. It isn't called again (corrected 2026-12-24): the tracker saves the ends that are left with its next call. Between `settle()`
  and the hearing check only ws0's action refuses a new study sound. "Delete everything": refuse new starts, `settle()`, go on if it throws, let go of the tracker, then `erase(folder:)`.
- **Agreed with ws0 (2026-12-24, its briefs at dab158e):** the tracker's player is ws0's `studySound`, which refuses each start from the moment Start Night opens until the night is over. Such a start is recorded and silent. If the day's sessions can't be
  read, `overview` throws and the night doesn't start. Both have a test in `SessionTrackerRepairAcceptanceTests`.
- **For ws5's screens, by way of ws0, from task 5c:** an answer about an end or a subject goes through the tracker (`confirmEnd(of:at:)`, `confirm(subject:for:)`), never straight to the store. The screen for the end offers no time in the future.
- **For ws0's composition root, ws4 and ws5, from task 9a (2026-12-24):** with full storage every call to a store may throw, reading too, and an existing store may not open; all of it works again once there is room. So the night goes on
  without the store, and its summary is kept and saved again later. An opening that failed doesn't mean damage: ws0's rule "no erasing after a failed opening" covers this case too.
- **For task 5, from task 4a:** if the clock is set back, `SessionOverview` keeps a session running for longer by that much, so that a small correction asks Ryan nothing. So the 2-hour limit of the sound may not rest on the clock on the
  wall: the tracker measures it with a clock that can't be set, and stops the loop with it. Test it with a clock that goes back an hour.
- **ws0 gave ws1 one more file (2026-12-24):** `Tests/AppAcceptanceTests/SessionsStoreOnPhoneTests.swift`, owned by the ws1 manager, for the iPhone checks of task 9b. It is written, not compiled or run yet, and skipped on the simulator.
- **Rule for tasks 4 and 5, from ws0's audit of pull request 11 (2026-12-23):** to end a study sound, always call `stop()`, also when `isPlaying` is false. After a switch of headphones the loop
  can be silent and come back within 2 s, and only `stop()` ends that wait. Never "if it is playing, stop it": not at the 2-hour limit, a lock, the end of a session, Start Night or the hearing check.
  Acceptance tests of task 5, one for each of those ends that ws1 makes itself, with ws0's fake: `switchHeadphones()`, then the end, then `resumeInOtherHeadphones()`. Nothing may play.
- **Session rules for task 4, from ws0's manager (2026-12-23).** They replace what the brief in pull request 6 says; the text follows in ws0's next
  pull request. Check the brief in main against this before writing task 4.
  1. Two calls. One settles the running session, and ws0 calls it only at Start Night. The other only reads and changes nothing: it takes `from`
     and `to`, and returns the usable sessions, those whose end needs confirming, and the running one. ws0 passes the study day, 04:00 to 04:00 local.
  2. A session's sound stops at 2 hours, answered or not, also for paper. A start after that is a new session with its own 2 hours, even
     within the 2-minute reopen window.
  3. An end made by the 2-hour limit is unconfirmed until answered. That includes exactly 2 hours: an edge test.
  4. The 2-minute lock rule is only for study in an app. Paper goes on with a locked phone.
  Open: `StudySession` can't hold "unconfirmed end" or "confirmed". Whether that needs a change request is settled before task 4.
- Task 9 checks the real store in the App Group folder. The place for that is `Tests/AppAcceptanceTests/`, which ws0 owns.
