# ws2-audio log

## Tasks

Proposed on 2026-12-23, waiting for Ryan's go. Nothing has been handed out. Full criteria are written per task, just before it starts.

| # | Task | Status |
| --- | --- | --- |
| 1 | S2 app, part 1: signed throwaway app, noise at most -30 dBFS, mic levels to a file outside backups, everything stops on an output change or interruption | proposed |
| 2 | S2 app, part 2: hearing check, 1 a.m. test tone, volume watch, and the limits shown to Ryan by day | proposed |
| 3 | Short device test: microphone permission, calls, alarm, restart from the background, volume buttons, earbuds | proposed |
| 4 | S2 night and report. The volume result goes to ws0 for CCR-10 | proposed |
| 5 | Signature sounds: 8 loops and a control sound, with the published IDs | proposed |
| 6 | Levels: dBFS and gain, clamping, refusals, a ceiling that only falls, ramps measured on rendered audio | proposed |
| 7 | Audio session owner and StudySoundPlayer | proposed |
| 8 | HearingCheck, with the speed guess for each sound source | proposed |
| 9 | NightAudioEngine, part 1: noise, cues, ceiling, microphone levels, streams | proposed |
| 10 | NightAudioEngine, part 2: output changes, interruptions, microphone restart, media services reset | proposed |
| 11 | Device checklist, edge-case table, final audit, pull request to main | proposed |

**Waits for others.** Tasks 8 to 10 can't be accepted before ws0's task 19 (conformance suites: sounds of 5 s, noise after an
interruption). No real night with cues before CCR-10 is settled.

## Decisions

None yet.

## Reviews

None yet.

## Needs Ryan

- **Open (2026-12-23), blocks task 1 on the iPhone:** copy the ignored `Config/Local.xcconfig` into this worktree.
- **Open (2026-12-23), doesn't block task 1:** may task 5 run while the device tests wait for a free evening? The brief asks for the
  S2 report before the signature sounds.

## Contract Change Requests

None from ws2 yet. CCR-10 (volume buttons) is ws0's, after S2. Known gap to go with it: `NightAudioError`, `HearingCheckError` and
`StudySoundPlayer` name no error for a forbidden microphone, for another app playing, or for a study sound refused during a check or a night.
