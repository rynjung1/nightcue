# ws5-ui: SwiftUI screens and morning report

## Owns
- `Packages/Features/Sources/NightcueUI/`
- `Packages/Features/Tests/NightcueUITests/` (implementer)
- `Packages/Features/Tests/NightcueUIAcceptanceTests/` (manager)
- Logs: `docs/workstreams/ws5-ui-log.md`

Depends on: NightcueCore protocols only; every screen runs on fakes from NightcueTestSupport.
Simulator: `NC-ws5`

## Architecture inside the module
SwiftUI views + `@Observable` view models that take protocol dependencies in their initializer.
No singletons, no global state. Every screen has previews with fake data.
Previews that use fakes, and the NightcueTestSupport import, sit inside `#if DEBUG`; the import
script enforces it.

## Delivers
1. **Onboarding:** what the app does and doesn't do (it never reads notes); permissions (microphone,
   notifications) with plain explanations; Shortcuts setup walkthrough using ws1's content.
   Health is asked for only when Ryan turns on sleep data in Settings, as they have no tracker now.
2. **Subjects:** create/edit subject, link study apps, preview its signature, optional class schedule.
   Never offer the control sound as a subject's sound: an adaptation night would then cue that subject.
3. **Today:** today's sessions by subject and minutes; one-tap subject confirmation; the question when a session ended, if nobody saw
   it; manual Start/Stop for paper. This screen and the report show the sessions that the app shell gives, not the whole store.
4. **Start Night flow:** sound source picker (earbuds, nightstand ~0.5 m, dresser ~1 m, across the
   room ~2 m+) → hearing check (fade-in, big "I hear it" button; if `heard()` or starting the night
   throws because the sound output changed, explain and run the check again,
   never fall back to a default level; if nobody taps, the check ends by itself and `heard()` throws
   `.notRunning`: offer to try again, perhaps with the volume up) → lights-out screen (dark,
   minimal, shows tonight's plan in one line, End Night button).
5. **Morning report** with Swift Charts: minutes per subject this week; which nights each subject
   was cued, taken from the cues that played, not from the plan (a studied subject that is in neither `cued` nor `uncuedControl` shows as
   not cued, without a reason, and never as not studied). A cue has only a sound: match it with that night's `plan.cued` first, then with
   today's subjects, as a sound may since belong to another subject;
   cues delivered and stops; share of cues in Health-deep sleep, or "unverified" if no
   tracker data; a quick self-check entry (practice-problem score per subject) for cued vs uncued,
   saved through `SelfCheckStore` as a 0 to 1 share correct, dated to the start of the local day.
   A second entry for the same subject that day replaces the first.
6. **Settings:** default sound source, max cue time (≤ 30 min; cues × `cueInterval`), delete all data
   (one action from the app shell, after a confirmation; it says so if something could not be deleted). This is the only place that offers
   erasing. If the data can't be opened, say so and offer to try again, never to erase: before the first unlock a healthy store fails too.
   **One entry that can't be read (Ryan, 2026-12-25):** if Start Night is refused with `.studyDataUnreadable`, ask the app shell which entries can't be read. For each, name its kind and date ("the study session of 3 June, 14:10", "the night of 3 June", or "of an unknown day"), never a subject.
   Offer to delete that one, say what is lost (a session doesn't count for tonight; a deleted night record of tonight, of an unknown day or with a date in the future means no more cues tonight; that can also hold if the deletion failed), and delete only after a confirmation, one at a time. If the shell names none, offer only to try again.
   Beside the cue time: if the first night of a study day was started with 0, a higher value counts only from the next study day. A sleep that goes on past 04:00 still belongs to the day before. Say it shorter on the screen.
7. **Failures in plain words:** microphone not allowed (Start Night is refused, with the way to Settings); storage full (with it, reading can fail too, on
   every screen: say so and offer to try again; Start Night is refused before the hearing check if the data can't be read; a report that isn't saved yet says so); a night
   that ended unexpectedly ("Nightcue stopped during the night", without a time: the summary has none; the sign is that the last stop isn't `.userEnded` and the app shell says no night is running); more than 8 subjects, so that two share a sound. The Start Night
   screen asks not to change the volume after the hearing check, and to plug in the phone.
   The lights-out screen asks to lock the phone, as there are no cues while it is unlocked, says that this needs a passcode, and never keeps the display on. If a night had
   no cues because the phone was never seen to lock, the report says so, but only if the app shell says "no", not "unknown".
   Before the check it asks to stop other sound, such as music on a sleep timer.
   If `heard()` throws, name all the causes: nobody tapped, a call, a change of output, or other sound. Don't only suggest more volume.
   The app shell says whether the microphone is allowed, before the hearing check: the audio contract has no error for it.

## From the app shell, through initializers
- Actions to open Start Night, start a night (noise level only), leave Start Night and end a night, and to start and stop a study session. The app shell keeps the source and
  the level of the hearing check itself, so an old level can't be used. The hearing check comes from it too: a check is refused unless Start Night is open.
- Going back while a night is starting ends that start: it throws `CancellationError`, and no night runs. Wait for `leave` to return before opening Start Night again.
  If the night began just before, `leave` does nothing: after it returns, ask whether a night is running, and show the lights-out screen if one is. Never close Start Night over a running night.
- A level counts for one start, and for 30 minutes. After a failed start, run the check again, with two exceptions. `.alreadyRunning` means that a night
  runs: show the lights-out screen, and never open Start Night again, as that would end the night. `.studyDataUnreadable` means that the data can't be read: the level still counts, so offer
  Start again. Name a changed sound output only as one possible reason.
- The usable sessions of a range, those whose end needs confirming, the running one, and actions to confirm an end and a subject. Use only these actions, never the store: ws1's
  tracker could overwrite an answer saved past it. The screen for an end offers no time in the future, and none later than the start of the next session: the minutes would count for both.
- A session whose subject isn't in the subject store counts as one without a subject: ask for the subject. The contract can't clear the id.
- A session that begins while Start Night is open, and is continued within 2 minutes, counts as running when the night starts, so its minutes miss that plan. If a session runs, Start Night says so.
- Whether the phone was seen to lock during the last night: yes, no or unknown.
- The list of signature IDs, and ws1's Shortcuts setup content.
- The pink noise level is chosen here. No contract can play a preview yet, so ws0 brings that to Ryan. The level starts at -50 dBFS and goes up to -30 at most. Ryan can change both.

## Privacy on the lock screen
Notifications never show a subject name. Widgets, Live Activities and Control Center controls show none by default, only
neutral words such as "Study session running". Showing names is a setting, off until Ryan turns it on.
ws0 owns where it is stored, in the App Group, so that ws1's widgets read the same one. Missing or unreadable means off.
Next to the setting, say that names can then also show on a Mac or Apple Watch with the same Apple Account. An app can't
prevent that for Live Activities (Apple engineer, forum 765634). Names never show in CarPlay or in
notifications, also with the setting on: ws1's brief says how. Don't hide widgets with a stricter file
protection: it would also change files that the extension makes (Apple's text on the entitlement; not tested).

## Acceptance criteria
- Each night edge case in `.claude/agents/auditor.md` that this module can meet has a test, or a line in the log saying
  who handles it.
- A test with an unusual subject name proves that no part of a notification contains it (title, text, button titles), with the setting off and on.
- Previews for every screen in light and dark mode with fake data.
- UI test: complete the Start Night flow with fakes; the start-night action is called once,
  after `heard()` returned a level, and never without one. The UI never calls `beginNight` itself: ws0's coordinator does.
- **Don't keep what the app's data gives you.** The coordinator, the tracker and the stores all hold the open store, and while a screen keeps one, "Delete everything" fails. Ask for them anew each time, and let go of them when the screen closes.
  "Delete everything" comes with ws0's task 15: say while it works that the app should stay open, say "Deleted" only once it is done, and after any error "Not everything could be deleted. Please try again."
- **Start Night shows `studySoundNotStopped`** (`prepare()` and `startNight` can throw it after up to 10 seconds, so show that something is going on): the study sound couldn't be stopped, so no night was started. Offer to try again, and if that fails too, say to close Nightcue and open it again.
- **Starting and stopping a session goes through the action that the app shell hands you,** never straight to `SessionTracker.start`. Otherwise a late stop from Shortcuts could end the session that was just started here, or be dropped while the loop plays on.
  The app shell uses `AppRoot.access` for it, with `TrackerAccess.start(app:mode:)` and `stop(app:)`, and hands your screens an action. The start gives back the session.
  Its errors may name a file, so show words of your own. `TrackerAccessError.tooLate` needs its own: after a start, no session began; a stop is done once the store opens, so don't say that the session is stopped.
- Dynamic Type up to the largest accessibility size without clipping on the night screens;
  VoiceOver labels on every control.
- The report never claims a cue was in deep sleep without Health stages.

## Out of scope
Business rules (they live in Sessions and Policy). Audio and sensing implementations.
