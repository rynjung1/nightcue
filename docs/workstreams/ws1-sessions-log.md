# ws1-sessions log

Status: plan proposed 2026-12-23, waiting for Ryan's go. No task has been handed out.

## Tasks

| # | Task | Status |
| --- | --- | --- |
| 1 | Spike S1: a Shortcuts automation starts a soft loop behind another app; lock seen or not; result reported to Ryan | proposed; needs Ryan's iPhone |
| 2 | Store, part 1: SwiftData container, folder left out of backups, SubjectStore and StudySessionStore | proposed |
| 3 | Store, part 2: NightLogStore and SelfCheckStore; `deleteAll()` leaves no bytes behind; failed saves and opens | proposed |
| 4 | Session rules as pure functions: 5 minutes, 2 minutes, 2 hours, unobserved end, subject guess | proposed |
| 5 | Session tracker: starts, stops, resumes and ends sessions on lock, with store, player and clock injected | proposed |
| 6 | App Intents: start, stop, confirm subject | proposed |
| 7 | Widget and Control Center control, without subject names | proposed |
| 8 | Shortcuts setup content, as data | proposed |
| 9 | Checks of the real store on Ryan's iPhone, then the pull request to main | proposed; needs ws0's app target |

Specs are written one at a time, when a task is handed out.

## Decisions

None yet.

## Reviews

None yet.

## Needs Ryan

- **Open, blocks running task 1 on the iPhone (2026-12-23):** this worktree has no `Config/Local.xcconfig` (the signing team).
- **Open, blocks running task 1 on the iPhone (2026-12-23):** a time for the test on the phone, with GoodNotes and Spotify installed.

## Contract Change Requests

None. Possible: `StudySession` has no field for "end not observed" or "end confirmed", which the brief's rules on asking for an
end time need. To settle before task 4.

## Open with ws0

- ws0's audit of pull request 4 planned two changes to this brief that are not in main: finding 2 (one public function that settles
  the day's sessions) and finding 3 (the lock rule is only for study in an app, not on paper). Needed before task 4.
- Task 9 checks the real store in the App Group folder. The place for that is `Tests/AppAcceptanceTests/`, which ws0 owns.
