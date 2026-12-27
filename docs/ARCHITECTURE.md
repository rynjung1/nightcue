# Nightcue architecture (prototype v0)

## Shape in one sentence
Modules that meet only through one contract module (NightcueCore), so each can be
built and tested in parallel against fakes, then wired together in the app shell.

```
                    App shell (composition root)  [ws0]
        ┌────────────┬────────────┬────────────┬────────────┐
   Sessions [ws1]  Audio [ws2]  Sensing [ws3]  Policy [ws4]  UI [ws5]
        └────────────┴────────────┴─────┬──────┴────────────┘
                         NightcueCore (contracts, fakes)  [ws0]
       The app shell also links NightcueNight (NightCoordinator)  [ws0]
```

## Modules

| Module | Package | Owner | Apple frameworks | Responsibility |
| --- | --- | --- | --- | --- |
| NightcueCore | Shared | ws0 | Foundation only | Types and protocols in docs/CONTRACTS.md |
| NightcueTestSupport | Shared | ws0 | Foundation only | A fake for every protocol, conformance test suites, fake clock |
| NightcuePolicy | Shared | ws4 | Foundation only | NightPlanner, CueController, NightTuner, ReplaySimulator |
| NightcueNight | Shared | ws0 | Foundation only | NightCoordinator: starts, runs and ends a night, and keeps the study sound silent around it |
| NightcueSessions | Features | ws1 | SwiftData, App Intents, WidgetKit | Stores (SubjectStore, StudySessionStore, NightLogStore, SelfCheckStore), study session rules, intents, widgets and Control Center controls |
| NightcueAudio | Features | ws2 | AVFoundation | Audio session owner: study loop, night engine, hearing check, mic levels |
| NightcueSensing | Features | ws3 | HealthKit, UIKit notifications | Sleep onset and sleep estimates from mic levels and phone use; Health sleep stages |
| NightcueUI | Features | ws5 | SwiftUI, Swift Charts | Onboarding, subjects, today, start-night flow, morning report, settings |
| App shell | Xcode project | ws0 (integrator) | all | Gives the real implementations to NightCoordinator and the screens; capabilities, extension host |

Why two packages: Shared has no Apple-only frameworks, so `swift test` runs it in
seconds on a Mac or Linux CI. Features needs iOS frameworks (AVAudioSession is iOS-only),
so it is tested on the simulator.

## Rules that make parallel work safe
1. **One owner per path.** The brief lists owned paths. The reviewer flags any change outside them.
2. **No sideways imports.** Feature modules depend on NightcueCore only. They meet in the app shell.
   One exception: NightcueUI may import NightcueTestSupport inside `#if DEBUG`, for previews only.
3. **Frozen contracts.** After WS0 tags `v0-contracts`, Core changes go through a Contract
   Change Request (CCR) in the requesting workstream's log, approved by Ryan, made by ws0,
   announced to every workstream.
4. **Fakes first.** Every protocol has a fake in NightcueTestSupport, so no workstream waits on another.
5. **Single audio owner.** Only NightcueAudio configures AVAudioSession. Sensing gets mic
   levels as `AsyncStream<MicLevelSample>`; Sessions starts the study loop through `StudySoundPlayer`.
6. **Pure decisions.** Every decision about when and how loud to cue lives in NightcuePolicy as
   pure functions of inputs and a clock, so it can be tested exhaustively and replayed on logged nights.
7. **Separate simulators and DerivedData.** Each worktree builds in its own directory; each
   workstream tests on its own simulator.

## Day flow
1. A Shortcuts automation "When GoodNotes / Google Docs / Quizlet is opened" runs the
   start action of that app, such as `StartGoogleDocsSession` (an App Intent, `AudioPlaybackIntent`), which runs without opening Nightcue.
2. Sessions records the session, guesses the subject (class schedule, else last subject for that
   app), and asks Audio to start the subject's signature loop (`.playback` + `.mixWithOthers`, so
   Spotify or Apple Music keeps playing).
3. "When ... is closed" runs the app's stop action, such as `StopGoogleDocsSession`. Because that trigger is unreliable on recent iOS,
   Sessions also ends a session on device lock (after a 2-minute grace), merges a reopen within
   2 minutes, drops sessions under 5 minutes, and asks to confirm sessions over 2 hours.
   A widget and a Control Center control give manual Start and Stop.

## Night flow
1. User taps Start Night in the app (foreground; needed so the mic can keep recording in the background).
2. UI: pick sound source (earbuds, nightstand, dresser, across the room) → hearing check sets the ceiling.
3. NightPlanner builds tonight's NightPlan from today's sessions and past nights.
4. NightCoordinator (NightcueNight) starts Audio's night engine (pink noise), feeds `micLevels()` into
   Sensing's `SleepSignalSource`, feeds each `SleepEstimate` and every `AudioEvent` into
   CueController, and executes its `CueAction`s on the audio engine.
   The NightSummary is saved at the start and again as the night goes on, so a night that iOS kills is not lost.
   A small file outside the store keeps when the last sleep was first started and which study day it belongs to (`SleepStart`), so that a later start can continue it.
   It also keeps when a night started that nobody has ended yet. If iOS closed the app during that night, an automation can't start the study sound beside someone who sleeps.
   If the user deletes a night's record because it can't be read, the file keeps that night's date, so that this night gets no more cues.
   A start notes the same if the file was there but unreadable and no record tells what was used, if the last sleep is known but its record is missing, or if the record was planned without cues. That costs the study day its cues, not the noise.
   It is left out of backups, has the default file protection, and goes with "Delete everything".
5. Morning: Sensing reads Health sleep stages (if a tracker such as Apple Watch wrote them);
   the final NightSummary is saved; NightTuner adjusts tomorrow's window; UI shows the report.

## Safety layers for night sound
1. CueController never emits a level above tonight's current ceiling, which starts at
   `plan.ceiling` and can only go down during the night. It stops on stirring, signal loss,
   route change, or interruption.
2. NightAudioEngine clamps every cue to its own ceiling. That starts at the value given in
   `beginNight`, and `lowerCeiling` can only lower it during the night. `beginNight` is refused
   while a night is in progress, so a restart can't raise it.
3. On any audio route change (earbuds disconnect) the engine stops all cues and the pink noise
   immediately, before reporting the event. For the rest of the night it refuses new cues and the
   noise stays off. An interruption also stops cues, and blocks new ones until it ends. A stopped
   cue never resumes, and a new cue replaces one that is still sounding, so two cues can't add up
   to more than the ceiling.
4. Ceiling comes from tonight's hearing check, never from a stored or default value. Every
   `beginNight` needs a new hearing check: the coordinator never ends and restarts a night with the
   old ceiling. If the output device has changed since the last completed check, the engine itself
   refuses `beginNight`, so a ceiling measured on earbuds can't reach a speaker. A change of output
   or an interruption also cancels a running check, and none can start until the interruption ends.

## Known platform risks (each has a spike in its owner's brief)
- S1 (ws1): Starting the study loop from a Shortcuts automation while another app is in front,
  with Spotify playing.
- S2 (ws2): Mic recording plus playback all night in the background, battery and stability.
- S3 (ws3): Detecting stirring from mic levels with pink noise playing.
- "App Is Closed" automation reliability changes between iOS releases (mitigated by rules above).
