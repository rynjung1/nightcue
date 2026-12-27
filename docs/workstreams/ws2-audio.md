# ws2-audio: All sound in and out

NightcueAudio is the only module that touches AVAudioSession. Getting this wrong wakes Ryan up
or blasts a speaker, so safety tests come before features.

## Owns
- `Packages/Features/Sources/NightcueAudio/` (including bundled signature sounds)
- `Packages/Features/Tests/NightcueAudioTests/` (implementer)
- `Packages/Features/Tests/NightcueAudioAcceptanceTests/` (manager)
- `Spikes/S2-night-audio/`
- `Spikes/S4-study-audio/` (agreed with ws0, 2026-12-23; log, task 7c)
- Logs: `docs/workstreams/ws2-audio-log.md`

Depends on: NightcueCore only. Simulator: `NC-ws2`

## Delivers
1. **Spike S2 first (device, one night).** Throwaway app: start in foreground, then lock the phone
   and run all night: pink noise playing, mic tap producing 100 ms RMS levels to a file, a barely
   audible test tone (set with a hearing check that evening) every 10 s for 10 minutes at 1 a.m. Record: did it survive until morning, battery used
   while charging, any interruption, does the mic level show the tone (so `cuePlaying` gating is
   needed). Report before task 2. Part of the night runs in Low Power Mode.
   **This spike plays sound next to a sleeping person, so it is held to the night's limits, and shows Ryan that they work before the first
   night:** noise at most -30 dBFS; the check starts at -80, rises by at most 5 dB per second and stops at -20; the tone is never above
   that evening's check, and lasts at most 5 s. Any change of output, and any interruption, stops the tone and the noise at once
   for the rest of the night; recording goes on. It never starts sound by itself after a restart. Ryan doesn't touch the volume after
   the check. A larger volume than at the check, if the app can see it, stops the tone too.
   Signing: the spike's project includes the ignored `Config/Local.xcconfig`, as `Config/Base.xcconfig` does. A new worktree doesn't
   have that file: ask Ryan to copy it. Push the project only with the check before each push switched on (CLAUDE.md rule 10).
2. **Signature sounds:** 8 original, distinct, soft loops (2–4 s) plus one control sound, generated
   in code or bundled; no copyrighted audio. Each gets a SignatureID. Publish the list of
   subject IDs and the control ID: the app shell passes them to ws4's planner and ws5's screens.
3. **StudySoundPlayer:** `.playback` category with `.mixWithOthers`; loops the signature softly;
   both listening modes; stops cleanly; clearly audible over music (Ryan, 2026-12-23); never pauses other apps, and lowers
   them only briefly, if Ryan chooses that (log, D14).
4. **NightAudioEngine** on AVAudioEngine: pink noise bed, cue player node, level control in dBFS,
   10 ms fades to avoid clicks, mic tap → `micLevels()` with `cuePlaying` set when a cue overlaps.
   Clamp every cue to the current ceiling. `lowerCeiling(byDecibels:)` lowers it at once, including
   for a cue already sounding; a negative or non-finite value throws and changes nothing. Only the
   next night's `beginNight` can set a higher ceiling; during a night it throws. Levels that are NaN,
   infinite or above 0 are refused, and digital silence is reported as -160 dBFS. On route change or interruption: stop cues first, then emit the
   event. A route change also stops the pink noise until the next `beginNight` (CCR-8). `play` then throws `.cuesBlocked`: until the interruption ends, or for the rest of the night after
   a route change. Handle media services reset.
5. **HearingCheck:** slow fade-in from silence (CCR-7: starts at -80 dBFS or below, rises by at most 5 dB per
   second, no jumps; CCR-9: never above -20 dBFS, and it ends by itself within 10 s of reaching that); `heard()` returns the level, or throws if
   no check is running; works for earbuds and speaker. A change of output device or an interruption cancels a running
   check, and `begin` throws `.interrupted` while an interruption is in progress. If the output device has changed since the last completed check, `beginNight` throws
   `.hearingCheckNeeded`. Route notifications that don't change the device (for example, our own
   category change) must not count; the researcher confirms how to tell them apart.
6. **Starting level guess** for each SoundSource (about 6 dB more per doubling of distance) used
   only to choose how fast the hearing check rises, within CCR-7's limit. Never its starting level, and never the
   ceiling.

## Safety rules from the first audit (2026-12-23)
- **Recorded nights:** on the phone, the file of levels lies in a folder with `isExcludedFromBackup` set. In the morning, copy it by
  cable to `Fixtures/private/` on the Mac, which git ignores, and delete it from the phone. Never by AirDrop or iCloud.
  On 2026-12-23 this Mac's Desktop was not synced to iCloud. Check again before the first recorded night: iCloud ignores .gitignore.
- **No call hangs:** after `cancel()`, a `begin` or `heard()` still on its way returns soon; `beginNight` returns or throws within a fixed time, and ends without a
  night if `endNight` comes while it is going. Test each. If one never returned, End Night and the study sound would wait for it.
  `play`, `lowerCeiling` and `stopCues` return or throw within a second, and `play` returns when the cue starts, not when it ends: the coordinator does one thing at a
  time, so a stop for stirring waits behind them. Test each before the real engine is connected.
- **A night's calls end with it:** a `play`, `lowerCeiling` or `stopCues` that is still on its way at `endNight` does nothing afterwards, also when the next night has begun
  by then: `play` and `lowerCeiling` throw. Otherwise a cue nobody asked for would sound in that night. Test it with a new night before the old call goes on.
- **Time of a level:** `MicLevelSample.time` follows the phone's clock, also after that was set or moved. The coordinator drops a cue whose estimate is more than 5 seconds off.
- **Microphone:** `beginNight` throws, and starts nothing, unless `recordPermission` is granted. Without permission iOS delivers
  silence, not an error.
- **Unplugged while studying:** when earbuds are unplugged or drop, the study loop stops. It never goes on from the phone's speaker.
- **Other sound during the check and the night:** the check doesn't start while another app plays, and is cancelled if one starts. Music
  would hide the signature, so Ryan would tap too late and the ceiling would be too high. The researcher confirms how to tell. During the
  night, other sound never raises ours; what else to do follows from the short device test.
- **Study sound:** `StudySoundPlayer.start` throws and plays nothing while a hearing check or a night is running, and starting a check
  or a night stops the study loop.
- **The study player never waits without a limit:** `start` returns or throws within 5 seconds, also while it waits for headphones or the system hangs, and `stop()` returns within 1 second with the sound off. A `start` that is still going when `stop()` comes plays nothing afterwards. A `start` that a later one has overtaken never plays either, and never takes the later one's place. Test all three. Otherwise one hanging start would hold up every later stop and the 2-hour limit.
  Count the 5 seconds on a clock that goes on while the phone sleeps (`ContinuousClock`), and look at it once more right before any sound: a start that iOS froze must not be heard for a moment on waking.
  A `stop()` that a new `start` has overtaken leaves the new loop alone.
- **`StudySoundPlayer.stop()` while no study loop is on,** also in an app that iOS has just started for it, never activates the audio session and changes nothing for other apps: Docs can close while Ryan hears music. Test it without a start before.
- **`StudySoundPlayer.stop()` during a night or a hearing check** changes neither the engine nor the audio session: ws1's tracker can call it then, for example when an app automation fires at night.
  Test it: noise, cues and microphone go on.
- **One cue ends by itself:** each `play` sounds the signature once, for at most 5 s. It never loops; only the study sound does.
- **What the engine suite can't see,** so it needs your own test or the device test: a longer sound is cut at 5 s; a short one plays only once; the
  permission is withdrawn during a night; an interruption whose end is never reported; `micLevels()` streams stay open after a start without
  the microphone; the noise stays off after a call in which the night began.
- **`cuePlaying`** is false again as soon as a cue has ended. No tail, for example for Bluetooth's delay; if S2 shows that one is needed, ask ws0.
- **Starting a night** stops a hearing check that is still running, as it does the study loop.
- **After an interruption:** the microphone starts again and levels arrive. The noise stays off (invariant 8). If the restart fails, try
  again; no levels arrive meanwhile, so Sensing reports a lost signal. iOS may never report the end: also try when other signs show
  that the audio is free, and when a hearing check begins, so that a call never blocks checks until the app starts again. Report `.interruptionEnded` only once the audio session is active and the microphone runs again. Handle `AVAudioEngineConfigurationChange` too.
- **Pink noise** is never louder than -30 dBFS, whatever `beginNight` is given.
- **The volume buttons** change every sound after the ceiling. Spike S2 also measures this, before the engine is built: does
  `outputVolume` report a change on a locked phone, on the speaker and on earbuds, by event and by asking each second? Reports say it
  may not. The result goes to ws0 for a change request (CCR-10). No real night with cues before that is settled; S2 itself is
  the one exception, within its limits above.
- **Short device test, with S2:** microphone never asked, denied, and revoked while running; a declined call, an answered call and an
  alarm on a locked phone, and whether the audio can start again from the background.

## Acceptance criteria
- Each safety rule above has a test, or a device check with what was seen.
- Each night edge case in `.claude/agents/auditor.md` that this module can meet has a test, or a line in the log saying
  who handles it.
- Pass the NightAudioEngine, StudySoundPlayer, HearingCheck conformance suites.
- A test of your own for CCR-7's 50 ms limit on fades and ramps, on rendered audio: the suites can't measure it.
- A test of your own: a hearing check that nobody answers and that ends by itself doesn't count as completed, so
  `beginNight` still throws `.hearingCheckNeeded` after a change of output. The engine suite doesn't check this.
- Unit tests for dBFS ↔ linear gain conversion and clamping, and for refusing NaN, infinite and
  above-0 levels.
- Tests prove the ceiling never rises during a night: negative, NaN and infinite reductions throw
  and leave it unchanged, and a cue already sounding drops to the new ceiling.
- A test proves `play` above the ceiling plays at the ceiling, and a route-change event stops cues
  before it is delivered.
- Device checklist (manual, logged by the implementer with what was actually observed): study loop
  over Spotify and Apple Music; earbuds unplugged mid-night stops cues; alarm interruption handled.

## Out of scope
Deciding when or how loud to cue (Policy). Sleep detection (Sensing). Any UI.
