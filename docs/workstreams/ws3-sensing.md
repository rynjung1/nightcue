# ws3-sensing: Sleep onset, sleep estimates, Health history

The prototype has no headband. Sensing turns phone signals into a rough `SleepEstimate`, and
reads Apple Health sleep stages each morning so the system can check itself.

## Owns
- `Packages/Features/Sources/NightcueSensing/`
- `Packages/Features/Tests/NightcueSensingTests/` (implementer)
- `Packages/Features/Tests/NightcueSensingAcceptanceTests/` (manager)
- `Spikes/S3-stirring/`, `Fixtures/nights/` (synthetic only, with every time before 2026: the privacy check refuses later ones, as a real
  night would have)
- `Fixtures/private/` (gitignored: anything recorded on a real night; never committed)
- Logs: `docs/workstreams/ws3-sensing-log.md`

Depends on: NightcueCore only (mic levels arrive as `AsyncStream<MicLevelSample>`, always finite;
digital silence is -160 dBFS).
Simulator: `NC-ws3`

## Delivers
1. **Spike S3 (uses S2's recordings or its own throwaway recorder).** Three nights of mic RMS levels
   with pink noise playing, plus Health sleep stages from Ryan's tracker if he wears one. Can
   rustling/turning over be separated from steady noise? Output: a recommended stirring threshold.
   On the phone, recorded levels lie in a folder with `isExcludedFromBackup` set. Copy them by cable to `Fixtures/private/`, then
   delete them from the phone. A recorder of your own keeps every limit and rule in ws2's brief for
   spike S2 and recorded nights, is signed the same way, and plays no cue.
   The repo is public: real-night data, including level-only recordings, stays in
   `Fixtures/private/`. Log conclusions only, not the recorded data.
2. **StirringDetector** (pure): from MicLevelSample stream, flags stirring when level rises above a
   rolling baseline by a threshold for a minimum duration; ignores windows with `cuePlaying`.
3. **SleepOnsetDetector** (pure): onset = start of the first 10 minutes after lights out with no
   phone use and no stirring. Phone use comes from lock/unlock notifications.
4. **PhoneSleepSource: SleepSignalSource.** Combines onset, time since onset, and minutes since
   last stirring into `pDeep` (a documented heuristic, tuned by ws4's NightTuner later), sets
   `signalOK = false` if mic samples stall for 10 s.
   Take every time from the samples (`sample.time`), never from the clock: estimates are stamped and paced by the
   samples, so a logged night can be replayed at once and the conformance suite, which sends 45 minutes at once, works.
   A stall is the exception: noticing that samples stopped needs a timer.
   Digital silence counts as a stall: after 10 s of samples at -160 dBFS, `signalOK = false`. A real room is never that quiet; a
   muted or forbidden microphone is.
   **Using the phone means awake.** An unlock at any time of the night counts as stirring, and `stirring` stays true for as long as the
   phone is unlocked. The calm period starts again at the lock. The night begins with an unlocked phone, so read the state at the start; don't
   wait for a notification. What iOS reports is whether protected data is available: it needs a passcode, and comes some seconds after
   the lock (ws1's research).
   A gap counts as a stall too: more than 10 s between two `sample.time` values, as after a call: the calm period starts again.
   Then make synthetic nights in `Fixtures/nights/` for ws4's replay: run synthetic levels through this source, and write its estimates, some
   audio events and a made-up plan as JSON, in the form that ws4's log gives (task 5). Don't import NightcuePolicy; ws4 tests that it can read them.
5. **Optional, do last: HealthKitSleepHistory: SleepHistoryProvider.** Ryan has no sleep tracker, so this only matters if he adds one later (for example an under-mattress sensor that syncs to Health). Reads sleep analysis samples (core, deep, REM,
   awake) for a time range; handles no tracker, denied permission, and overlapping sources.
6. **Optional, personal build only:** a watch heart-rate/motion source. Not for the first milestone.

## Acceptance criteria
- Each night edge case in `.claude/agents/auditor.md` that this module can meet has a test, or a line in the log saying
  who handles it.
- Pure detectors have table-driven tests with synthetic level streams, including a cue overlap,
  a 15 s stall, and a phone unlock mid-night: `stirring` is true in every estimate until the lock, also in a silent room. The same for a night that
  starts unlocked.
- `signalOK` goes false within one estimate of a 10 s stall, and of 10 s of samples at -160 dBFS. Neither ever counts as calm
  sleep for onset or `pDeep`.
- If built, the HealthKit reader passes the SleepHistoryProvider conformance suite with a fake store and returns
  an empty array, not an error, when no stages exist.

## Honest limit
Without Health data from a tracker, nobody can confirm a cue landed in deep sleep. The morning
report must say "unverified" in that case rather than guess.

## Out of scope
Owning the audio session or mic (Audio does). Choosing cue timing (Policy).
