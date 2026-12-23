# ws2-audio: S2 on the iPhone (task 3 evening, task 4 night)

Draft until task 2b is accepted. The manager runs everything on the Mac; Ryan does what is on the iPhone. About 45 minutes in the evening.
The iPhone is only used after ws1 is done with it for the day (D1).

## 1. Before anything is installed
Ryan confirms:
- [ ] The S1 app is deleted, and its Shortcuts automations too. Its start action is also offered to Siri and Spotlight.
- [ ] The alarm for the morning is set on **another device**. Whether S2 disturbs an alarm isn't known yet.
- [ ] Off for tonight, as they change the volume by themselves: Headphone Accommodations, Conversation Awareness, Personalized Volume.
      Mono Audio stays as it is from the check until the morning.
- [ ] A second phone is there to call from. A charger is at the bed.

The manager checks: iCloud doesn't sync the Mac's Desktop, `git check-ignore` covers `recordings/`, at least 15 GB is free, ws0 gave the
turn, and the build is the accepted commit. Then install, and run `filesHaveTheDefaultProtection` alone on the iPhone.

## 2. The limits, shown before the first night
Each new night needs a new check. "Silent" means at once, and still silent a minute later. If any line fails: **no night**.

| # | Do | Must happen |
| --- | --- | --- |
| 1 | Open the app, wait | No sound |
| 2 | Start the check, never tap | Slowly rising tone, ends by itself after about 30 s, no result |
| 3 | Check, tap "I hear it" | Tone stops, a level is shown |
| 4 | Check, press volume up while the tone rises | Check cancelled |
| 5 | Check, turn the volume up, tap Start | Refused |
| 6 | Volume back, new check, noise at -30, Start | Noise is soft enough to sleep next to |
| 7 | Volume up, with the app open | Silent for the night. End |
| 8 | New check, tones 2 minutes ahead, Start, lock | Tones every 10 s, no louder than in the check. End |
| 9 | With earbuds: new check, Start, both earbuds into the case | Silent, nothing from the speaker |

## 3. Short device test
The noise stops at the first event of a night, so tests A to C each start with a new check. The file shows the rest.

| | Do, with the phone locked | What we learn |
| --- | --- | --- |
| A | Volume up and down: buttons, then Control Center. Once on the speaker, once with earbuds | Does the app see it, by event or by asking, and how late? For CCR-10 |
| B | Timer rings and is stopped; a call is declined; a call of 2 minutes is answered | Does the microphone come back, and how? Does S2 change how loud the timer or the call is? |
| C | One earbud out and back; both out and quickly back | What iOS reports. Is one ear louder? |
| D | Play music in another app for 30 s | Is it seen? |
| E | Low Power Mode on and off | Do levels go on? |
| F | Close the app from the app switcher during a night, open it again | No sound by itself; the file holds all but the last 10 s |
| G | Take the microphone permission away during a night, then try to start | What iOS does; nothing starts without it |

Never asked and denied permission: seen at the first start, before allowing it.

## 4. The night
**Only if every line of part 2 passed.** If A shows that a locked phone doesn't report the volume, S2 can still run, within its limits: Ryan
doesn't touch the volume after the check. Real nights with cues wait for CCR-10 in any case.
1. Charger in, phone where it will lie. Close other apps that play sound.
2. New hearing check, lying down. Don't touch the volume after it.
3. Tones from 01:00. Start within 60 minutes of the check, then lock.
4. Low Power Mode on for part of the night: switch it on at the start.
5. Stop at any time: "End the night", or close the app.

## 5. In the morning
Ryan: "End the night", then keep the app open until no red line shows. Note the battery level, and whether anything woke you.

The manager, with the cable in:
```
xcrun devicectl device copy from --device <iPhone> --domain-type appDataContainer \
  --domain-identifier com.rynjung.nightcue.spike.s2 \
  --source "Library/Application Support/Nights" --destination Spikes/S2-night-audio/recordings/<date>
```
Check that the copy opens and is complete, and that `git status` doesn't show it. Only then delete the app, which deletes its files too. Never by
AirDrop or iCloud. The log gets conclusions only: no levels, no clock times, no device names (CLAUDE.md, rule 8).
