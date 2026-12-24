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
2. **SwiftData store in a folder of its own in the app's Application Support** (ws0 D54, ws1 D12; the app shell passes the folder) implementing SubjectStore, StudySessionStore,
   NightLogStore, SelfCheckStore. `deleteAll()` on each store removes everything that store
   holds. Saving a self-check score for the same subject and date (start of the local day)
   replaces the old one. Ranges, order, unknown ids and repeat saves follow docs/CONTRACTS.md.
   Survives relaunch. Only the app opens it. The widget reads a small file of its own in the App Group, which holds a subject name only
   while the setting allows it, is written again when the setting is turned off, and goes with "delete everything".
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
   - The study sound plays only through headphones (Ryan, 2026-12-23). Without them `StudySoundPlayer.start` throws: the session is still recorded, without sound,
     and starting it doesn't fail. Nothing keeps the app running then, so the lock may not be seen, and an end that was not observed is asked for.
   - Subject guess: class schedule slot match, else the last confirmed subject for that app, else none
     (then a one-tap prompt).
   - **Two public calls for ws0,** which can't tell from the store alone which sessions are running, unconfirmed or too short:
     - One settles the running session. ws0 calls it only at Start Night.
     - One only reads and changes nothing, so opening a screen never ends a session. It takes `from` and `to` from ws0 (the study day is
       04:00 to 04:00 local time, a report is a week) and returns the usable sessions, those whose end needs confirming, and the running
       one. Usable means ended, with an end that was observed or confirmed, at least 5 minutes. A guessed subject counts too: this isn't
       `subjectConfirmed`. ws5's screens get this through the app shell.
     - A session without an end counts as running only if its loop is playing, or if it is silent, on paper or in GoodNotes on the iPad, and then only up to 2 hours.
       Otherwise it is returned as one whose end needs confirming, whatever `from` is, if it starts within 12 weeks before it. Test it with a session whose loop stopped unseen.
4. **App Intents** (since 2026-12-24 one start and one stop action for each study app, such as `StartGoogleDocsSession`, as an action with a chosen app still asked for it; the names below mean these)**:** `StartStudySession(app:)` (AudioPlaybackIntent; starts the study loop via
   `StudySoundPlayer`), `StopStudySession`, `ConfirmSubject(session:subject:)`. They run without
   opening the app.
5. **Widget and Control Center control views** with Start/Stop buttons that run the intents
   (ws0 hosts them in the extension).
6. **Shortcuts setup content:** the exact automations to create, as data the onboarding screen can show. On the iPhone, for Google Docs and
   Quizlet: opened → Start, closed → Stop, Run Immediately. For GoodNotes, which Ryan uses on the iPad: see "GoodNotes on the iPad".

## Privacy
- No part of a notification names a subject: title, text or button titles. Widgets, Live Activities and controls show no subject names by default, also not in accessibility labels
  or button titles that can be read while the phone is locked. ws5 has the setting that turns names on, off by default.
- **Never a subject name where CarPlay can show it, also with names turned on:** not in `systemSmall` widgets, nor in a Live Activity's `.small`
  or compact views or its alert text. A Live Activity supplies a `.small` view without the name. Notifications have no `.allowInCarPlay`,
  aren't Time Sensitive, and never name a subject, as Siri can read them aloud. An app can't keep itself out of CarPlay (Apple's text).
- The store keeps the default file protection: writable while the phone is locked, after the first unlock. No iCloud: pass
  `cloudKitDatabase: .none`.
- The store is left out of iPhone backups: it lies in a folder of its own in Application Support, with `isExcludedFromBackup` set
  on that folder at every launch, as some file operations reset it. The widget's file in the App Group is left out of backups too.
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
- On Ryan's iPhone, every file of the real store in its folder in Application Support, side files too, has the class
  `completeUntilFirstUserAuthentication`, and a save works while the phone is locked. The simulator can't show this: see the
  probe in `Tests/AppAcceptanceTests/`. Opening the store before the first unlock fails without a crash or lost data.
  iOS doesn't end the app (0xdead10cc) when it goes to the background during a save or a `deleteAll()`.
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

## GoodNotes on the iPad (Ryan, 2026-12-23)
Ryan studies in GoodNotes on the iPad; the iPhone doesn't have it. The iPhone makes the sound and keeps the session.
- **Bridge for the prototype:** a shared Focus named "Study". The iPad turns it on when GoodNotes opens, or Ryan does so by hand. Focus sharing turns it on on
  the iPhone, where "Study turns on" runs `StartStudySession(app: goodNotes)` and "Study turns off" runs `StopStudySession`. **Spike S1, trial 10, decides
  whether it is used.**
- **Fallback:** the widget or the Control Center button on the iPhone, which needs a way to start a GoodNotes session. **Later, not now:** an iPad app with iCloud sync.
- One Focus for all subjects. Never one per subject: its name can be seen on a locked phone and is shared between devices (CLAUDE.md rule 11).
- The lock rule doesn't apply: the iPhone is normally locked while Ryan writes on the iPad. A session ends by the Focus turning off, a manual stop, the
  2-hour limit or Start Night. Test a GoodNotes session with the phone locked for more than 2 minutes.
- Turning off and on within 2 minutes continues the session, as with an app that is opened again.
- The end can be missed if the Focus stays on or the change doesn't arrive. Then the 2-hour limit ends the sound, and the end time is asked for.
- **Setup step for AirPods, on the iPad** (Ryan, 2026-12-23): with the AirPods in the ears and connected to the iPad, Settings > the AirPods > Audio & Routing (if shown) > Connect to
  This iPad > "When Last Connected to This iPad". Apple says this turns off automatic switching (support.apple.com HT212204, 2026-10-07). Then connect them to the iPhone before studying.
  Without it, a video on the iPad takes the AirPods and the study sound is lost (seen in S1). Not tested yet with the setting: do that in trial 10. Rejected as the
  main advice: playing audio from the iPhone all the time, as a video on the iPad still took the AirPods from a sound that was playing. It also needs doing every time.
- The Focus says only "Study", not which app. So it always counts as GoodNotes, also when Ryan turns it on by hand for something else.
- Subject guess: the same rule, with `goodNotes` as the app: class schedule, else the last confirmed subject for GoodNotes, else none and a prompt. It must
  work without notifications, which a Focus can silence: the open question also waits in the app and, without a subject name, in the widget.

## Out of scope
Audio implementation, UI screens beyond widget/control views, reading notes from GoodNotes or Docs.
