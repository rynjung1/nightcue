# ws2-audio log

## Tasks

Approved by Ryan on 2026-12-23. Full criteria are written per task, just before it starts. Work runs on the simulator first; the
iPhone is used only overnight (D1).

| # | Task | Status |
| --- | --- | --- |
| 1 | S2 app, part 1: signed throwaway app, noise at most -30 dBFS, mic levels to a file outside backups, everything stops on an output change or interruption | to do |
| 2 | S2 app, part 2: hearing check, 1 a.m. test tone, volume watch, and the limits shown to Ryan by day | to do |
| 3 | Short device test: microphone permission, calls, alarm, restart from the background, volume buttons, earbuds | to do |
| 4 | S2 night and report. The volume result goes to ws0 for CCR-10 | to do |
| 5 | Signature sounds: 8 loops and a control sound, with the published IDs | to do |
| 6 | Levels: dBFS and gain, clamping, refusals, a ceiling that only falls, ramps measured on rendered audio | to do |
| 7 | Audio session owner and StudySoundPlayer | to do |
| 8 | HearingCheck, with the speed guess for each sound source | to do |
| 9 | NightAudioEngine, part 1: noise, cues, ceiling, microphone levels, streams | to do |
| 10 | NightAudioEngine, part 2: output changes, interruptions, microphone restart, media services reset | to do |
| 11 | Device checklist, edge-case table, final audit, pull request to main | to do |

**Waits for others.** Tasks 8 to 10 can't be accepted before ws0's task 19 (conformance suites: sounds of 5 s, noise after an
interruption). No real night with cues before CCR-10 is settled.

## Decisions

- **D1. iPhone only overnight, simulator first** (Ryan, 2026-12-23). ws1 has the iPhone during the day. Every task is built and tested on
  `NC-ws2` first, and what needs the iPhone (tasks 3, 4 and part of 11) is collected for the night. Showing Ryan the limits of the S2
  app happens in the evening, before its first night. Tasks that don't depend on S2's result don't wait for it, so tasks 5 and 6 may
  run before the S2 report. Rejected: sharing the iPhone by day, which would disturb ws1's tests.

## Reviews

None yet.

## Needs Ryan

- **Open (2026-12-23), blocks the first iPhone run, not the simulator work:** copy the ignored `Config/Local.xcconfig` into this worktree.
- **Closed (2026-12-23):** tasks 5 and 6 may run before the S2 report (D1).

## Contract Change Requests

None from ws2 yet. CCR-10 (volume buttons) is ws0's, after S2. Known gap to go with it: `NightAudioError`, `HearingCheckError` and
`StudySoundPlayer` name no error for a forbidden microphone, for another app playing, or for a study sound refused during a check or a night.
