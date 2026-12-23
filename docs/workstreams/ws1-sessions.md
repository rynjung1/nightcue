# ws1-sessions: Study sessions, data, App Intents, widgets

## Owns
- `Packages/Features/Sources/NightcueSessions/`
- `Packages/Features/Tests/NightcueSessionsTests/` (implementer)
- `Packages/Features/Tests/NightcueSessionsAcceptanceTests/` (manager)
- `Spikes/S1-intent-audio/`
- Logs: `docs/workstreams/ws1-sessions-log.md`

Depends on: NightcueCore protocols only. Uses the `StudySoundPlayer` fake until integration.
Simulator: `NC-ws1`

## Delivers
1. **Spike S1 first (device, ~half a day).** Throwaway app: an `AudioPlaybackIntent` run by a
   Shortcuts "When GoodNotes is opened → Run Immediately" automation starts a soft looping sound
   with `.playback` + `.mixWithOthers` while GoodNotes stays in front and Spotify keeps playing.
   Record: does it start with the phone unlocked, how fast, any prompts, and does Spotify keep
   playing. Result decides the day flow; report it before task 2.
   Signing: the spike's project includes the ignored `Config/Local.xcconfig`, as `Config/Base.xcconfig` does. A new worktree doesn't
   have that file: ask Ryan to copy it. Push the project only with the check before each push switched on (CLAUDE.md rule 10).
2. **SwiftData store in the App Group container** implementing SubjectStore, StudySessionStore,
   NightLogStore, SelfCheckStore. `deleteAll()` on each store removes everything that store
   holds. Saving a self-check score for the same subject and date (start of the local day)
   replaces the old one. Ranges, order, unknown ids and repeat saves follow docs/CONTRACTS.md.
   Survives relaunch; readable from the widget extension.
3. **Session rules** (pure functions with FakeClock, fully unit-tested):
   - Ignore sessions shorter than 5 minutes: they stay in the store, and are left out when sessions are read for a plan or
     a report. The store has no call to delete one session.
   - Reopening the same app within 2 minutes continues the same session: call `finish` on it again with the new end.
     Not after an end by the 2-hour limit: that start is a new session with its own 2 hours, or a loop could come back without a limit.
   - Device locked for 2 minutes ends the running session, if it is study in an app on this phone. Study on paper (`.paper`) goes on
     with a locked phone. **At 2 hours every session ends for the time being and its sound stops, whether or not anyone answers** the
     question about the end time: nobody may sleep beside a forgotten loop. Test it with an unanswered question. The app is still running because the
     study loop is playing, so it can observe the lock (protected-data notifications; researcher
     confirms this works while backgrounded with audio).
   - An end made by the 2-hour limit is unconfirmed until answered, not observed. That includes exactly 2 hours: test the edge.
   - The study loop can stop without notice (earbuds unplugged, a call), and then iOS may suspend the app and the lock is not seen. A
     session whose end was not observed asks for its end time, whatever its length. Test it, and check it in S1.
   - Subject guess: class schedule slot match, else the last confirmed subject for that app, else none
     (then a one-tap prompt).
   - **Two public calls for ws0,** which can't tell from the store alone which sessions are running, unconfirmed or too short:
     - One settles the running session. ws0 calls it only at Start Night.
     - One only reads and changes nothing, so opening a screen never ends a session. It takes `from` and `to` from ws0 (the study day is
       04:00 to 04:00 local time, a report is a week) and returns the usable sessions, those whose end needs confirming, and the running
       one. Usable means ended, with an end that was observed or confirmed, at least 5 minutes. A guessed subject counts too: this isn't
       `subjectConfirmed`. ws5's screens get this through the app shell.
     - A session without an end counts as running only if its loop is playing, or if it is silent or on paper, and then only up to 2 hours.
       Otherwise it is returned as one whose end needs confirming, whatever `from` is. Test it with a session whose loop stopped unseen.
4. **App Intents:** `StartStudySession(app:)` (AudioPlaybackIntent; starts the study loop via
   `StudySoundPlayer`), `StopStudySession`, `ConfirmSubject(session:subject:)`. They run without
   opening the app.
5. **Widget and Control Center control views** with Start/Stop buttons that run the intents
   (ws0 hosts them in the extension).
6. **Shortcuts setup content:** the exact automations to create for GoodNotes, Google Docs, Quizlet
   (opened → Start, closed → Stop, Run Immediately), as data the onboarding screen can show.

## Privacy
- No part of a notification names a subject: title, text or button titles. Widgets, Live Activities and controls show no subject names by default, also not in accessibility labels
  or button titles that can be read while the phone is locked. ws5 has the setting that turns names on, off by default.
- **Never a subject name where CarPlay can show it, also with names turned on:** not in `systemSmall` widgets, nor in a Live Activity's `.small`
  or compact views or its alert text. A Live Activity supplies a `.small` view without the name. Notifications have no `.allowInCarPlay`,
  aren't Time Sensitive, and never name a subject, as Siri can read them aloud. An app can't keep itself out of CarPlay (Apple's text).
- The store keeps the default file protection: writable while the phone is locked, after the first unlock. No iCloud: pass
  `cloudKitDatabase: .none`.
- The store is left out of iPhone backups: it lies in a folder of its own in the App Group folder, with `isExcludedFromBackup` set
  on that folder at every launch, as some file operations reset it.
- `ConfirmSubject` needs an unlocked phone, and names no subject in its dialog, result or suggestions.
- **Subject names stay out of Shortcuts, Siri and Spotlight.** A shortcut saves the value chosen for it, and shortcuts sync through iCloud
  (Apple). So `ConfirmSubject` has `isDiscoverable = false`; a subject is known to the system only by its UUID; no App Shortcut or
  automation takes a subject; no `IndexedEntity`, no donations. Test on the iPhone that a hidden intent still runs from the widget, the
  control and a notification: Apple's text names only the app and widgets.
- A notification button that confirms a subject requires an unlocked phone by its own option (`authenticationRequired`).
- From the start of the hearing check until the night ends, or the user leaves Start Night without a night, `StartStudySession` makes no sound: ws0's action refuses. The
  session is still recorded.
- Deleting everything leaves nothing behind: after `deleteAll()` no file of the store holds an earlier subject name, also not
  the side files.

## Acceptance criteria
- Each night edge case in `.claude/agents/auditor.md` that this module can meet has a test, or a line in the log saying
  who handles it.
- A test of your own searches the bytes of the store's folder for an unusual subject name after `deleteAll()`.
- On Ryan's iPhone: the store's folder is still marked as left out of backups after a relaunch and after files were made again.
- On Ryan's iPhone, every file of the real store in the App Group folder, side files too, has the class
  `completeUntilFirstUserAuthentication`, and a save works while the phone is locked. The simulator can't show this: see the
  probe in `Tests/AppAcceptanceTests/`. Opening the store before the first unlock fails without a crash or lost data.
- A test of your own: a widget entry made for an unusual subject name doesn't contain that name while the setting is off, also
  when it was on before. With the setting on, no `systemSmall` entry, `.small` or compact view of a Live Activity, alert or part of a
  notification contains it.
- Conformance suites for the four stores pass against the SwiftData implementation.
- Every session rule above has a test with FakeClock, including the edge at exactly 2 and 5 minutes.
- Intents can be invoked in tests with injected fakes and produce the expected store changes and
  `StudySoundPlayer` calls.
- No note content is read or stored anywhere; only app, subject, mode, start, end.
  Self-check scores hold only subject, date and a 0 to 1 score.

## Known platform facts (verify with researcher before relying)
- "App Is Closed" automations misfire on some iOS versions (fires on opening Control Center on 26.6;
  doesn't fire on lock on 27.2.1). That's why the lock rule exists.
- Starting a Live Activity from the background can fail with "Target is not foreground"; prefer
  widgets and controls for Start/Stop.

## Out of scope
Audio implementation, UI screens beyond widget/control views, reading notes from GoodNotes or Docs.
