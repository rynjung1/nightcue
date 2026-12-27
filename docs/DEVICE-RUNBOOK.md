# Device runbook

What is done on Ryan's iPhone, step by step. The simulator can't show how iOS treats a locked phone, or an automation
that runs by itself.

**Before anything here, Ryan says yes to each of these.** Without that nothing in this file is done:
1. Installing Nightcue on their iPhone.
2. The three tests of part B on their iPhone. They install a test build of Nightcue first.
3. Copying Nightcue's store of study sessions from the iPhone to this Mac, until part F deletes it.

Rules for every chapter
- **Ryan runs all blocks, in a Terminal window of their own.** Not in Claude's window, also not with `!`: what an agent
  reads leaves the Mac (rule 10). The agent helps with words. It gets "READY" or "STOP", which trials passed, and which row
  of the tables fits, and nothing else from the window.
- The Team ID, and the name and identifiers of the iPhone, stay out of the repo, the logs in `docs/` and every message.
- What is read from the phone stays on this Mac, outside the repo, and is deleted the same day. Only conclusions go into
  a log: no clock times, no list of sessions.
- **After "STOP" nothing goes on.** Each block ends with a line in capitals. If the line is missing, that is a STOP too.
- **Never install an older build over a newer one.** It takes for damaged what it doesn't know yet, and then offers it for
  deletion. To go back, delete Nightcue with its data first.
- **Not tried** marks what nobody has run yet. Remove the mark once it has worked. The rest was run on the Mac and on the
  simulator (2026-12-25, Xcode 26.6, main at 2b73f77).

## 1. The actions from Shortcuts on the locked iPhone

What we want to know: does opening Google Docs start a session by itself, also after a restart and when Nightcue isn't
running? There is no sound yet, so nothing is heard. The app shows only its name.

Do this only after ws1's sitting with its trial app (its task 7a) has shown two things on the iPhone: a stop of the audio
kind runs, and it doesn't pause music that is playing. If one of them fails, the stops change again, and Ryan would have to
set up the automations twice. "What should be there" below fits the rules of ws1's task 6f. Look again if they have
changed since.

You need: the iPhone with its cable, unlocked for parts B, C and E; Google Docs on it, signed in; 25 GB free on the Mac, or
the build turn (`CLAUDE.md`).

### A. Prepare

Open a new Terminal window and use it for everything, as later steps use the names set here. Go to the repo's folder, on
an up-to-date main. First the commit, which the ws0 manager names: a commit on main that was audited.

```zsh
COMMIT=put-the-commit-here
```

```zsh
REPO=$PWD
here() {
  [[ -n $W && $PWD == "$W/src" && -z $(git status --porcelain) ]] &&
    [[ $(git rev-parse HEAD) == $(git rev-parse --verify --quiet "$COMMIT^{commit}") ]]
}
W=$(mktemp -d) && git fetch -q origin &&
  git merge-base --is-ancestor "$COMMIT" origin/main &&
  git worktree add --quiet --detach "$W/src" "$COMMIT" &&
  cp Config/Local.xcconfig "$W/src/Config/" && cd "$W/src" &&
  NUMBER=$(git rev-list --count HEAD) && here &&
  echo "READY: build $NUMBER" || echo "STOP: not prepared"
echo "Write down this folder: $W"
```

Everything lies in that folder, and part F deletes it. `here` checks that a step runs in this copy of the sources and at
this commit, and not in the repo itself.

Then type the UDID of the iPhone and press Return. It isn't shown. Xcode has it under Window, Devices and Simulators, as
"Identifier".

```zsh
read -rs PHONE
```

The logs in the folder hold the Team ID, and the names and identifiers of the iPhone. Don't paste them anywhere. If a step
stops, read its log there and pass on only the error itself.

**If the window was closed before part D:** do part F, and begin again. After part D: see part E.

### B. The three tests that need an iPhone

Before Ryan uses the app, with the phone unlocked. They install the same app, but use folders of their own. Run only
these: others would change the app's own data. **Not tried on the iPhone.**

```zsh
T=AppAcceptanceTests
here && xcodebuild test -scheme Nightcue -destination "platform=iOS,id=$PHONE" -derivedDataPath "$W/build" \
  "-only-testing:$T/SessionsStoreOnPhoneTests" "-only-testing:$T/SleepFileOnPhoneTests" \
  "-only-testing:$T/aSharedStoreHasTheDefaultFileProtection()" > "$W/test.log" 2>&1 &&
  [[ $(grep -cE "Test [A-Za-z]+\(\) passed" "$W/test.log") == 3 ]] &&
  echo "READY: three tests passed" || echo "STOP: see test.log"
```

A test that was skipped isn't counted, so it stops here too.

### C. Build and install

Release, because a Debug build of our trial app S1 didn't list its actions on the iPhone, and a Release build did.

```zsh
APP="$W/build/Build/Products/Release-iphoneos/Nightcue.app"
here && xcodebuild build -scheme Nightcue -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$W/build" CURRENT_PROJECT_VERSION=$NUMBER > "$W/build.log" 2>&1 &&
  codesign --verify --deep --strict "$APP" &&
  [[ $(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -extract get-task-allow raw -) == true ]] &&
  [[ $(plutil -extract CFBundleVersion raw "$APP/Info.plist") == $NUMBER ]] &&
  BUILT=$COMMIT && echo "READY: built and signed, build $NUMBER" || echo "STOP: see build.log"
```

- `get-task-allow` means a development build. We expect that part E needs it, but have no source for that.
- If the build finds no profile, ask Ryan. `-allowProvisioningUpdates` would change their developer account.

```zsh
here && [[ -n $BUILT && $BUILT == $COMMIT ]] &&
  xcrun devicectl device install app --device "$PHONE" "$APP" > "$W/install.log" 2>&1 &&
  xcrun devicectl device info apps --device "$PHONE" --bundle-id com.rynjung.nightcue > "$W/apps.log" 2>&1 &&
  grep com.rynjung.nightcue "$W/apps.log" &&
  echo "READY: installed, if the line above says $NUMBER" || echo "STOP: see install.log and apps.log"
```

**Not tried.** The number read from the phone must be the same: the screen of the app looks alike in every version. On
the phone, Nightcue opens and shows the word "Nightcue". In Shortcuts, the search in a new shortcut for "Google Docs"
lists Start Google Docs Session and Stop Google Docs Session.

### D. The trials, by Ryan alone

Print the steps for the two automations. They come from the app's own guide, so that there is only one text:

```zsh
here && { echo 'public enum StudyApp: String, Hashable, Sendable { case googleDocs, quizlet }' &&
  grep -v '^import' Packages/Features/Sources/NightcueSessions/SetupGuide.swift &&
  echo 'for a in SetupGuide.automations where a.app == .googleDocs {' &&
  echo '    print(""); print(a.id); for step in a.steps { print("-", step) }' &&
  echo '}' && echo 'print(""); print(SetupGuide.unfinishedAutomation)'; } > "$W/steps.swift" &&
  swift "$W/steps.swift" && echo "READY: these are the steps" || echo "STOP: no steps"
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

### E. Read the result, by Ryan alone

If the window was closed since part D, open a new one and set the folder first, with the name written down in part A. Then
type the UDID again as in part A.

```zsh
W=put-the-folder-here
```

Connect the iPhone and unlock it. The store is three files that belong together, so the whole folder is copied. **Not
tried on the iPhone.**

```zsh
[[ $W == /*/tmp.* && -d $W && -n $PHONE ]] && rm -rf "$W/store" && mkdir "$W/store" &&
  xcrun devicectl device copy from --device "$PHONE" --domain-type appDataContainer \
  --domain-identifier com.rynjung.nightcue --source "Library/Application Support/Nightcue/store" \
  --destination "$W/store" > "$W/copy.log" 2>&1 &&
  STORE=$(find "$W/store" -name nightcue.store) && [[ -f $STORE && -f $STORE-shm && -f $STORE-wal ]] &&
  echo "READY: copied, all three files" || echo "STOP: see copy.log"
```

The newest sessions may be only in the file `-wal`: without it they are missing, or nothing can be read at all.

This shows for each session only the study app, how long it was, how long after the end of the one before it began, and
whether its end is confirmed. No clock times. It doesn't change the data; only the helper file `-shm` of the copy may
change.

```zsh
[[ -f $STORE ]] && /usr/bin/sqlite3 -readonly -header -column "$STORE" "
  with s as (select cast(ZCONTENT as text) as j from ZSESSIONRECORD),
       t as (select json_extract(j, '\$.app') as app, json_extract(j, '\$.start') as a,
                    json_extract(j, '\$.end') as b, json_extract(j, '\$.endConfirmed') as c from s)
  select row_number() over (order by a) as session, app,
         ifnull(cast(round(b - a) as integer), 'no end') as seconds,
         ifnull(cast(ceil(a - lag(b) over (order by a)) as integer), '-') as seconds_since_last,
         iif(c, 'yes', 'no') as confirmed
  from t order by a" && echo "READY: that is all" || echo "STOP: can't be read"
```

If it says that the file is malformed, copy again: a copy made while Nightcue writes [can be damaged](https://www.sqlite.org/howtocorrupt.html).

**What should be there:** five sessions, all `googleDocs`, one for each trial, and none confirmed.

| Session | Seconds | Seconds since the last |
| --- | --- | --- |
| 1 | 0: Nightcue was closed before any stop | - |
| 2 | up to about 50, or a little more. About 10 would mean that it began only after the lock | more than 120 |
| 3 | up to about 60: one session for both times | more than 120 |
| 4 and 5 | up to about 20 | more than 120 |

No end is confirmed: without a sound, Nightcue can't know that somebody studied until then. So none of this counts as
minutes yet. That is right.

| What is there instead | What it means |
| --- | --- |
| Fewer than five | The automation didn't run, or its action failed: did a message appear? Look in Shortcuts for "No actions", Run Immediately and the right app. Or one session holds two trials, and is much too long: a wait was too short, or iOS never said that Docs was closed |
| One too many after trial 1 | A forced close or the opening of Nightcue makes a second session: a fault for ws1 |
| One too many in trial 2 or 3, more than 120 seconds after the last | The end that Nightcue saw was long before the second opening. That fits the rules, tell ws1 |
| One too many, 120 seconds or less after the last | A rule is broken: a fault for ws1 |
| 0 seconds, or far too few, in trials 2 to 5 | iOS ended Nightcue between the opening and the closing of Docs, or paused it for more than a minute. That fits the rules, but note it: with sound it must not happen |
| Far too many seconds | iOS never said that Docs was closed |
| "no end" | The last stop didn't arrive. For trial 5 only; an earlier session gets its end from the next start |
| "yes" under confirmed | Must not be, without sound. A fault for ws1 |

Tell the agent which rows fit, not the table itself.

If a session is missing, look whether iOS ended the app: on the iPhone under Settings, Privacy & Security, Analytics &
Improvements, Analytics Data, for names that begin with "Nightcue". Such a file holds identifiers of the phone. Pass on only
the kind of the error and the function it names. **Not tried.**

**Not shown by this:** the mark that keeps the store's real folder out of backups. The tests in part B check it on folders of
their own; for the real one a build would have to report it.

### F. Clean up

On the Mac, always, also if something failed. If the window was closed, set `W` first, as in part E.

```zsh
if [[ $W == /*/tmp.* && -d $W ]]; then
  GIT=$(git -C "$W/src" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  cd ~
  [[ -n $GIT ]] && git --git-dir="$GIT" worktree remove --force "$W/src"
  rm -rf "$W"
  unset PHONE BUILT
  [[ -e $W ]] && echo "STOP: the folder is still there" || echo "GONE: the folder is deleted"
else
  echo "STOP: nothing deleted. Set W to the folder that you wrote down"
fi
```

After "GONE" close the window: it still shows what was read.

On the iPhone, if Ryan doesn't want to keep it: in Shortcuts under Automation, delete the two for Google Docs. Do that
first: otherwise they stay and fail at each opening of Docs. Then delete Nightcue with Delete App, not Offload App: only
that [deletes its data too](https://support.apple.com/guide/iphone/remove-or-delete-apps-iph248b543ca/27/ios/27).

If Ryan keeps it: the starts are saved, but no minutes count before there is a sound.

In the log: the commit, the iOS version, for each trial passed or not, and what was learned. No times.
