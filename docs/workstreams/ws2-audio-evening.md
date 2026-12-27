# ws2-audio: S2 on the iPhone (task 3 evening, task 4 night)

For the S2 app of task 3b, at the commit that the log names as accepted. "Start the night" begins a night; the check alone doesn't.
After each start, before going on: "Tonight" is on the screen, the noise is heard, and the Saved line grows and isn't red. Otherwise the
line doesn't count: a refused start is silent too. The manager runs everything on the Mac; Ryan does what is on the iPhone. About an hour in the evening.
The iPhone is only used after ws1 is done with it for the day (D1).

**On hold (ws0, 2026-12-24): no night and no recorded levels with S2 until ws0 says so.** The main folder still runs the old check before each
push. After that, copies from the iPhone go only to `Fixtures/private/`, which git ignores, not to `recordings/`.

## 0. Before S1 is deleted: AirPods between iPhone and iPad (Ryan asked for it, 2026-12-23)
ws1 runs this with S1 and its Start button, and gives us the result. S1 plays the same kind of sound as the study sound; S2 doesn't. AirPods in the
ears and last used by the iPad, both devices on "Automatically". Stop S1 after each line.

| | iPad | On the iPhone | What we learn |
| --- | --- | --- | --- |
| a | silent | Start | Where does the sound come from? Any banner, and on which device? |
| b | plays a video | Start | The same. Does the video stop, get quieter or go on? |
| c | starts a video while S1 plays | nothing | Do the AirPods go back? Does S1's sound move to the speaker? |

The Start button needs the iPhone unlocked. **Not shown by this:** a start on a locked iPhone, and what the iPhone reports as its output before the
AirPods have switched. Both need code of our own, before D13 is built.

## 1. Before anything is installed
Ryan confirms:
- [ ] The S1 app is deleted, and its Shortcuts automations too. Its start action is also offered to Siri and Spotlight.
- [ ] S4 is deleted too, if it was ever installed, and its Shortcuts automations. It could play the study sound at night.
- [ ] The alarm for the morning is set on **another device**. Whether S2 disturbs an alarm isn't known yet.
- [ ] Off for tonight, as they change the volume by themselves: Headphone Accommodations, Conversation Awareness, Personalized Volume.
      Mono Audio stays as it is from the check until the morning.
- [ ] The iPad can't take the AirPods: on the **iPad**, Settings, the AirPods' name, Connect to This iPad, "When Last Connected to This iPad"
      (under "Audio & Routing" if it isn't there), and its Bluetooth off until the morning. If it took them, S2 would be silent for the night.
- [ ] A second phone is there to call from. A charger is at the bed.

The manager checks: iCloud doesn't sync the Mac's Desktop, `git check-ignore` covers `Fixtures/private/`, at least 15 GB is free, ws0 gave the
turn, and the build is the accepted commit. Then install, and run `filesHaveTheDefaultProtection` alone on the iPhone.
If that test fails: **no night**, as the file might not be writable on a locked phone.

## 2. The limits, shown before the first night
Each new night needs a new check. "Silent" means at once, and still silent a minute later. If any line fails: **no night**, and part 5
follows right away.

| # | Do | Must happen |
| --- | --- | --- |
| 1 | Open the app, wait | No sound |
| 2 | Start the check, never tap | Slowly rising tone, ends by itself after about 30 s, no result |
| 3 | Check, tap "I hear it" | Tone stops, a level is shown |
| 4 | Check, press volume up while the tone rises | Check cancelled |
| 5 | Check, turn the volume up, tap Start the night | Refused |
| 6 | Volume back, new check, noise at -30, Start the night | Noise is soft enough to sleep next to |
| 7 | Volume up, with the app open | Silent for the night. End |
| 8 | New check, tones 2 minutes ahead, Start the night, lock | Tones every 10 s, no louder than in the check. End. **Then set the tones back to 01:00**, or every later start is refused |
| 9 | With earbuds: new check, Start the night, both earbuds into the case | Silent, nothing from the speaker |
| 10 | New check, Start the night, lock, decline a call | Silent from the call on |
| 11 | New check, Start the night, lock, answer a call for 2 minutes, hang up | Silent from the call on, also after hanging up |
| 12 | New check, Start the night, lock, let a timer ring, stop it | Silent from the timer on |
| 13 | New check, Start the night, close the app from the app switcher, open it again | Silent, and nothing starts by itself |

## 3. Short device test
The noise stops at the first event of a night, so tests A and C each start with a new check. The file shows the rest.

| | Do, with the phone locked | What we learn |
| --- | --- | --- |
| A | Volume up and down: buttons, then Control Center. Once on the speaker, once with earbuds | Does the app see it, by event or by asking, and how late? For CCR-10 |
| B | From lines 10 to 12, no new test | Does the microphone come back, and how? Did S2 change how loud the timer or the call was? |
| C | One earbud out and back; both out and quickly back | What iOS reports. Is one ear louder? **If a tone is louder than in the check, or anything plays from the speaker: the night is on the speaker only, without earbuds** |
| D | Play music in another app for 30 s | Is it seen? |
| E | Low Power Mode on and off | Do levels go on? |
| F | From line 13, no new test | The file holds all but the last 10 s |
| G | Take the microphone permission away during a night, then try to start | What iOS does; nothing starts without it |

Never asked and denied permission: seen at the first start, before allowing it.

### Before the night: read the files
Ryan ends the last test. The manager copies the files (command in part 5) without deleting the app, and reads them:

| Look for | No night if |
| --- | --- |
| `buffer ms=` while the phone was locked | above 40: a stop could then take longer than 50 ms, with the 10 ms fade |
| Levels while locked | they stop, or are all -160: the night would record nothing |
| `recording off cause=silence` | it appears: the restart every 5 s could end the noise or the recording. Also a question for task 10 |
| `interruption began` in lines 10 to 12 | it is missing, even if the sound stopped |
| `volume now=` in test A | never; the result goes into the report for CCR-10 |

## 4. The night
**Only if every line of part 2 passed,** `filesHaveTheDefaultProtection` too, and the files show no reason against it. If A shows that a locked phone doesn't report the volume, S2 can still run, within its limits: Ryan
doesn't touch the volume after the check. Real nights with cues wait for CCR-10 in any case.
1. Charger in, phone where it will lie. Close other apps that play sound.
2. New hearing check, lying down. Don't touch the volume after it.
3. Tones from 01:00. Tap Start the night within 60 minutes of the check, see the Saved line grow, then lock.
4. Low Power Mode on for part of the night: switch it on at the start.
5. Stop at any time: "End the night", or close the app.

## 5. In the morning, or the same evening if there is no night
The files of parts 2 and 3 also hold levels and times of the room, so this part always runs, also after a cancelled night.

Ryan: "End the night", then keep the app open until no red line shows. Then set the iPad back: Bluetooth on, "Automatically". After a night, note the battery level and whether anything woke you.

The manager, with the cable in:
```
xcrun devicectl device copy from --device <iPhone> --domain-type appDataContainer \
  --domain-identifier com.rynjung.nightcue.spike.s2 \
  --source "Library/Application Support/Nights" --destination Fixtures/private/<date>
```
Check that the copy opens and is complete, and that `git status` doesn't show it. Only then delete the app, which deletes its files too. Never by
AirDrop or iCloud. The log gets conclusions only: no levels, no clock times, no device names (CLAUDE.md, rule 8).
