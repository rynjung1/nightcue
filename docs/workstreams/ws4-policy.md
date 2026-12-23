# ws4-policy: Night planner and cue controller (pure Swift)

The brain of the night. Foundation only, no Apple-only frameworks, no system clock, no I/O,
so everything is testable in milliseconds and replayable on logged nights.

## Owns
- `Packages/Shared/Sources/NightcuePolicy/`
- `Packages/Shared/Tests/NightcuePolicyTests/` (implementer)
- `Packages/Shared/Tests/NightcuePolicyAcceptanceTests/` (manager)
- `Tools/replay/` (command-line replay runner)
- Logs: `docs/workstreams/ws4-policy-log.md`

Depends on: NightcueCore only. No simulator needed: `swift test --package-path Packages/Shared`.

## Delivers
1. **NightPlanner: NightPlanning.**
   - First night ever, or after 7 nights off: adaptation night (control sound only).
   - Cue only subjects studied today with at least 10 minutes total. Weight by minutes studied.
   - If 2+ subjects qualify, leave exactly one uncued as the control: the one that has waited longest,
     using history. With two subjects each is uncued about half its nights; with more, less often.
   - Defaults: window 15 min to 3 h after onset, interval 10 s, max 30 min of cueing.
2. **CueController: CueControlling** (a struct with mutating methods):
   - Plays only when onset is known, inside the window, `pDeep` averaged over the last 4 minutes
     ≥ 0.9 and the latest `pDeep` ≥ 0.85 (SleepStim's thresholds), not stirring, signal OK, and
     ≥ interval since the last cue.
   - Rotates signatures by weight (deterministic order, no randomness).
   - On stirring while cueing: `.stopCues(.stirring)` and `.lowerCeiling(byDecibels: 3)`; every
     later `.play` stays at or below `plan.ceiling` minus all reductions so far tonight; resume
     only after 5 minutes without stirring.
   - Lower by 3 dB once per bout of stirring: at the first stirring estimate, if it comes within 60 s of a cue, or within one
     `cueInterval` if that is longer, in observed time (ws4's D6 and D14). Further ones only repeat the stop, as stirring
     can last for as long as the phone is unlocked. Test 10 minutes of stirring without a break.
   - On signal loss, route change, interruption: stop. After a route change, no more cues tonight.
   - Every stirring, signal loss, route change and interruption gets a `.stopCues` in the same call, even before
     the first cue, after the last one, or when it repeats. Never return a `.play` beside any stop.
   - Stops for good at the cue cap or window end. Cue time is counted as cues × `cueInterval`, so
     the default cap is 180 cues. Control cues on an adaptation night count too.
   - Between `.interruptionBegan` and `.interruptionEnded` there is no `.play`. After it, wait as after stirring: 5 minutes without
     stirring.
   - A night without subjects plays nothing, also not the control sound, unless it is an adaptation night.
   - Two subjects may share a signature if there are more than 8. Never cue a signature that tonight's uncued control also has.
   - "Today" is what the planner is given: ws0's coordinator passes the sessions of the study day, which runs from 04:00 to 04:00.
     Don't cut at midnight.
   - Leave out any record in `history` with the same `night` as the one being planned: it is tonight's own.
   - Count nights off by rounding to whole days: a night is 23 or 25 hours when the clocks change. Test both.
   - Only nights with at least one cue count as history, for the adaptation night and for alternating the control.
3. **Optional, do last: NightTuner.** Only useful once a tracker provides Health stages (Ryan has none). From past NightSummaries with Health stages, suggest the next window offset
   (shift toward when deep sleep actually happened relative to onset). Bounded change per night.
4. **ReplaySimulator + `Tools/replay` CLI:** feed a recorded night (SleepEstimate and AudioEvent
   JSON + Health stages, never microphone levels) through CueController and print: cues, stops, and the share of cues that
   landed in Health-deep sleep.

## Acceptance criteria (property tests over thousands of generated estimate streams)
- Each night edge case in `.claude/agents/auditor.md` that this module can meet has a test, or a line in the log saying
  who handles it.
- No `.play` level above the current ceiling, ever.
- No `.play` before onset, outside the window, or closer than the interval to the previous cue.
- Cues × `cueInterval` ≤ `maxCueTime`. Same input → same output.
- Pass the CueControlling and NightPlanning conformance suites. The planner suite can't show these, so test them here:
  the planner really cues on an ordinary day, uses the default window, interval and cap, and breaks ties in a fixed
  order (never by `Set` or `Dictionary` order, which changes at each launch).
- `.stopCues` in the same call as stirring, signal loss, route change, interruption.
- After a route change, zero `.play` for the rest of the night.

## From the app shell
The control sound's `SignatureID` comes in through the planner's initializer. The "max cue time" setting doesn't reach
the planner: ws0's coordinator lowers `plan.maxCueTime` before the night starts.

## Out of scope
Producing estimates (Sensing). Playing audio (Audio). Persistence.
