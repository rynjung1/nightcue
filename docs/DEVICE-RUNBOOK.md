# Device runbook

What is done on Ryan's iPhone, step by step. The simulator can't show how iOS treats a locked phone, or an automation
that runs by itself.

**Before anything here:** Ryan has said yes to this installation. Nothing in this file is done without that.

Rules for every chapter
- The Team ID, and the name and identifiers of the iPhone, stay out of the repo, the logs in `docs/` and every message.
- What is read from the phone stays on this Mac, outside the repo, and is deleted the same day. Only conclusions go into
  a log: no clock times, no list of sessions.
- **Not tried** marks what nobody has run yet. Remove the mark once it has worked. The rest was run on the Mac and on the
  simulator (2026-12-25, Xcode 26.6, main at 2b73f77).

## 1. The actions from Shortcuts on the locked iPhone

What we want to know: does opening Google Docs start a session by itself, also after a restart and when Nightcue isn't
running? There is no sound yet, so nothing is heard. The app shows only its name.

Do this only once ws1's changed stops (its task 6f) are on main. Look then whether "What should be there" below still
fits its rules.

You need: the iPhone with its cable, unlocked for parts A and B; Google Docs on it, signed in; 25 GB free on the Mac, or
the build turn (`CLAUDE.md`).

### A. Prepare

Use one Terminal window for everything, as later steps use the names set here. Start in the repo.

```zsh
REPO=$PWD
W=$(mktemp -d)                       # everything goes in here, and it is deleted at the end
git fetch -q origin
COMMIT=<the audited commit on main>
git merge-base --is-ancestor $COMMIT origin/main && echo "on main"
git worktree add --detach "$W/src" $COMMIT
cp Config/Local.xcconfig "$W/src/Config/"
cd "$W/src"
NUMBER=$(git rev-list --count HEAD)  # the number of this build
read -rs PHONE                       # type the iPhone's name or UDID, then Return. It isn't shown
```

It must say "on main". Xcode shows the name and the UDID ("Identifier") under Window, Devices and Simulators.

The logs in `$W` hold the Team ID, and the names and identifiers of the iPhone. Don't paste them anywhere. If a command
fails, read its log there and pass on only the error itself.

### B. The three tests that need an iPhone

Before Ryan uses the app, with the phone unlocked. They install the same app, but use folders of their own. Run only
these: others would change the app's own data. **Not tried on the iPhone.**

```zsh
T=AppAcceptanceTests
xcodebuild test -scheme Nightcue -destination "platform=iOS,id=$PHONE" -derivedDataPath "$W/build" \
  "-only-testing:$T/SessionsStoreOnPhoneTests" "-only-testing:$T/SleepFileOnPhoneTests" \
  "-only-testing:$T/aSharedStoreHasTheDefaultFileProtection()" > "$W/test.log" 2>&1
echo "exit $?"
grep -E "(✔|✘|➜) Test " "$W/test.log"
```

If you typed the name, write `name=` instead of `id=`. It should say `exit 0` and three tests passed, **none skipped**.

### C. Build and install

Release, because a Debug build of our trial app S1 didn't list its actions on the iPhone, and a Release build did.

```zsh
xcodebuild build -scheme Nightcue -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$W/build" CURRENT_PROJECT_VERSION=$NUMBER > "$W/build.log" 2>&1
echo "exit $?"
APP="$W/build/Build/Products/Release-iphoneos/Nightcue.app"
codesign --verify --deep --strict "$APP" && echo "signature is valid"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -extract get-task-allow raw -
```

- The last line should say `true`: a development build. We expect that part E needs it, but have no source for that.
- If the build finds no profile, stop and ask Ryan. `-allowProvisioningUpdates` would change their developer account.

```zsh
xcrun devicectl device install app --device "$PHONE" "$APP" > "$W/install.log" 2>&1; echo "exit $?"
xcrun devicectl device info apps --device "$PHONE" --bundle-id com.rynjung.nightcue 2>/dev/null \
  | grep com.rynjung.nightcue
echo "it should be build $NUMBER"
```

**Not tried.** The number read from the phone must be `$NUMBER`: the screen of the app looks the same in every version. On
the phone, Nightcue opens and shows the word "Nightcue". In Shortcuts, the search in a new shortcut for "Google Docs"
lists Start Google Docs Session and Stop Google Docs Session.

### D. With Ryan

Print the steps for the two automations. They come from the app's own guide, so that there is only one text:

```zsh
{ echo 'public enum StudyApp: String, Hashable, Sendable { case googleDocs, quizlet }'
  grep -v '^import' Packages/Features/Sources/NightcueSessions/SetupGuide.swift
  echo 'for a in SetupGuide.automations where a.app == .googleDocs {'
  echo '    print(""); print(a.id); for step in a.steps { print("-", step) }'
  echo '}'; echo 'print(""); print(SetupGuide.unfinishedAutomation)'; } > "$W/steps.swift"
swift "$W/steps.swift"
```

They are for iOS 26. On iOS 27 automations are made in another way: stop, and tell ws1.

**For Ryan.** About 15 minutes, without the setup. After each trial, note only two things: did a message appear, and
roughly how long was Google Docs open? "Go Home" means: swipe up to the Home Screen. iOS may say that an automation ran;
that is fine, note it. **Wait** means: more than 2 minutes with Docs closed, or Nightcue takes the next opening for the
same session. Use any document. Nightcue never sees what is in it.

First set up only the automation `googleDocs-opened`. Then:

| Trial | Do this | What should happen |
| --- | --- | --- |
| 1. First use, and closing Nightcue by force | Open Nightcue once. Swipe it away in the app switcher. Open Docs for half a minute, go Home. Open Nightcue, swipe it away, open it again. | Docs opens as always. Nightcue shows its name, no message. |

Now set up the second automation, `googleDocs-closed`. Go on when 2 minutes have passed since trial 1.

| Trial | Do this | What should happen |
| --- | --- | --- |
| 2. Second use, with a lock | Open Docs. After 20 seconds lock the phone for 20 seconds. Unlock it, Docs is in front again. After 10 seconds go Home. **Wait.** | No message, also not on the Lock Screen. |
| 3. Another app in between | Open Docs for 20 seconds, then another app for 20 seconds, then Docs for 20 seconds. Go Home. **Wait.** | No message. |
| 4. Nightcue swiped away | During that wait, swipe Nightcue away in the app switcher, if it is there. Then open Docs for 20 seconds, go Home. | Docs opens, no message. Nightcue doesn't come to the front. |
| 5. After a restart | Restart the iPhone. Unlock it and wait until 2 minutes have passed since trial 4. Don't open Nightcue. Open Docs for 20 seconds, go Home. | The same. |

Short times on purpose: without sound, iOS may put Nightcue to sleep, and it then sees no end.

**If something goes wrong**
- *"The study session couldn't be started. Open Nightcue to check."* (or "stopped properly"): our own message. The action
  ran, but failed. Note the trial and go on.
- *Another message:* note its words. If it names a subject or anything from a document, stop: that breaks rule 11.
- *Nothing seems to happen:* that is right, nothing is shown. Only part E can tell.
- *Docs is held up, or Nightcue comes to the front:* note it, stop, and turn the automation off.

### E. Read the result

Connect the iPhone and unlock it. The store is three files that belong together, so the whole folder is copied. **Not
tried on the iPhone.**

```zsh
mkdir "$W/store"
xcrun devicectl device copy from --device "$PHONE" --domain-type appDataContainer \
  --domain-identifier com.rynjung.nightcue --source "Library/Application Support/Nightcue/store" \
  --destination "$W/store" > "$W/copy.log" 2>&1; echo "exit $?"
STORE=$(find "$W/store" -name nightcue.store)
ls "$(dirname "$STORE")"
```

There must be `nightcue.store`, `nightcue.store-shm` and `nightcue.store-wal`. The newest sessions may be only in the last
one: without it they are missing, or nothing can be read at all.

This reads only the study app, the start, the end, and whether the end is confirmed. It doesn't change the data; only the
helper file `-shm` of the copy may change.

```zsh
/usr/bin/sqlite3 -readonly -header -column "$STORE" "
  select json_extract(s, '\$.app') as app,
         datetime(json_extract(s, '\$.start') + 978307200, 'unixepoch', 'localtime') as start,
         datetime(json_extract(s, '\$.end') + 978307200, 'unixepoch', 'localtime') as end,
         json_extract(s, '\$.endConfirmed') as confirmed
  from (select cast(ZCONTENT as text) as s from ZSESSIONRECORD) order by start"
```

If it says that the file is damaged, Nightcue was writing just then: empty `$W/store` and copy again.

**What should be there:** five sessions, all `googleDocs`, one for each trial.

| | Start | End | Confirmed |
| --- | --- | --- | --- |
| Trial 1 | when Docs was opened, and only one session | the same as the start: Nightcue was closed before any stop | 0 |
| Trial 2 | when Docs was opened first, not after the lock | from the start until Docs was left | 0 |
| Trial 3 | when Docs was opened first; one session for both times | from the start until Docs was left the second time | 0 |
| Trials 4 and 5 | when Docs was opened | from the start until Docs was left | 0 |

No end is confirmed: without a sound, Nightcue can't know that somebody studied until then. So none of this counts as
minutes yet. That is right.

| What is there instead | What it means |
| --- | --- |
| A session is missing | The automation didn't run, or its action failed: did a message appear? Look in Shortcuts for "No actions", Run Immediately and the right app |
| Two for trial 1 | A forced close or the opening of Nightcue makes a second session: a fault for ws1 |
| Two for trial 2 or 3 | The end that Nightcue saw was over 2 minutes before the second opening, or a rule is broken. Compare the times, then tell ws1 |
| Four, and one of them is much too long | A wait was too short, or iOS never said that Docs was closed |
| An end that is empty | The last stop didn't arrive. For trial 5 only; an earlier session gets its end from the next start |
| Any 1 under Confirmed | Must not be, without sound. A fault for ws1 |

If a session is missing, look whether iOS ended the app: on the iPhone under Settings, Privacy & Security, Analytics &
Improvements, Analytics Data, for names that begin with "Nightcue". Such a file holds identifiers of the phone. Pass on only
the kind of the error and the function it names. **Not tried.**

**Not shown by this:** the mark that keeps the store's real folder out of backups. The tests in part B check it on folders of
their own; for the real one a build would have to report it.

### F. Clean up

On the Mac, always, also if something failed:

```zsh
cd "$REPO"
git worktree remove --force "$W/src"
rm -rf "$W"
unset PHONE
```

On the iPhone, if Ryan doesn't want to keep it: in Shortcuts under Automation, delete the two for Google Docs. Do that
first: otherwise they stay and fail at each opening of Docs. Then delete Nightcue. That deletes its data too.

If Ryan keeps it: the starts are saved, but no minutes count before there is a sound.

In the log: the commit, the iOS version, for each trial passed or not, and what was learned. No times.
