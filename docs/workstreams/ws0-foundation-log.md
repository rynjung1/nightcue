# ws0-foundation log

Status: Phase A plan proposed 2026-12-21. Waiting for Ryan's go. No task sent.

## Tasks

| # | Task | Status |
| --- | --- | --- |
| 1 | Both packages with all targets and test targets, format config, make-simulators.sh, sideways-import check | proposed |
| 2 | NightcueCore: docs/CONTRACTS.md as code | proposed, needs answer Q1 |
| 3 | FakeClock and a scriptable, call-recording fake per protocol | proposed |
| 4 | Conformance suites: 3 stores, StudySoundPlayer, NightAudioEngine, HearingCheck | proposed |
| 5 | Conformance suites: SleepSignalSource, SleepHistoryProvider, NightPlanning, CueControlling | proposed |
| 6 | Xcode project: app, widget extension, capabilities, shared scheme | proposed, needs answer Q3 |
| 7 | GitHub Actions CI, exact Verify commands in CLAUDE.md, ws.sh test | proposed, needs answer Q2 |
| 8 | Fresh-clone check, contract diff, PR to main; after merge, tag v0-contracts | proposed |

Full specs are written one at a time, when each task starts. Phase B is split after the tag.

## Decisions

None yet.

## Reviews

None yet.

## Needs Ryan

- Q1 (blocks task 2): fix these contract gaps before the freeze?
  - a. `CueAction.lowerCeiling` has no matching `NightAudioEngine` method, so after stirring the
    engine's second guard still allows the original, louder ceiling.
  - b. `maxCueTime` caps total cue time, but nothing in Core gives a cue's duration, so
    CueController cannot count it.
  - c. ws5 needs "delete all data" and a self-check score per subject. No protocol covers
    deleting sessions or nights, or storing scores.
- Q2 (blocks task 7): README says Xcode 27; this Mac has Xcode 26.6 with only an iOS 26.5 runtime.
- Q3 (blocks task 6): bundle ID prefix and Apple developer team. This Mac has no signing identity.
- Q4 (blocks no ws0 task): the GitHub repo is public. ws3 plans to commit level-only recordings of
  real nights, which also conflicts with CLAUDE.md rule 8 (synthetic fixtures only).

## Contract Change Requests

None. Q1 is before the freeze.
