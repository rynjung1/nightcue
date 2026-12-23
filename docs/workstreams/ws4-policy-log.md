# ws4-policy log

## Tasks

Proposed 2026-12-23, waiting for Ryan's go. Nothing has been sent to the implementer.

| # | Task | Status |
| --- | --- | --- |
| 1 | CueController: when to cue, rotation by weight, cap and window end, a stop on all four causes, silence after a route change | proposed |
| 2 | CueController: lower the ceiling on stirring, 5 calm minutes before cues return, property tests over generated nights | proposed |
| 3 | NightPlanner: who qualifies, minutes, weights, defaults, fixed order | proposed |
| 4 | NightPlanner: adaptation nights, alternating control, shared signatures | proposed, needs Q1 |
| 5 | ReplaySimulator: a logged night through CueController, share of cues in Health-deep sleep | proposed |
| 6 | `Tools/replay`: a thin command-line runner around task 5 | proposed |
| 7 | Milestone: edge-case table, final audit, pull request to main | proposed |
| - | NightTuner | parked: optional, and Ryan has no sleep tracker |

Baseline at c053222: `swift test --package-path Packages/Shared`, 92 tests passed.

## Decisions

None yet.

## Reviews

None yet.

## Needs Ryan

- **Q1, blocks task 4.** With one uncued control a night, a subject is uncued about half its nights only when two subjects qualify.
  With three it is a third, with four a quarter. Manager's proposal: keep one control, the subject that has waited longest.
  Alternative: leave out about half the subjects each night. `NightPlan.uncuedControl` holds one subject, so recording
  them all needs a Contract Change Request.
- **Q2, before task 1.** Does the decision authority Ryan gave the ws0 manager (2026-12-21) also cover this workstream?
- **Q3, before task 5.** The brief lets replay read `MicLevelSample`, but only ws3's code turns those into estimates, and this
  module may not import it. Manager's proposal: replay reads logged `SleepEstimate`s and `AudioEvent`s only.

## Contract Change Requests

None.
