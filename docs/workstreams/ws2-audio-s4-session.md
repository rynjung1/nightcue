# S4 on the iPhone, with Ryan: the study sound and the hearing check (tasks 7e to 8d)

Replaces the first session (night of 2026-12-23 to 24, with the old S4). What each case is for: ws2-audio-log.md, task 7e, "The check on the iPhone after
it"; for the hearing check: task 8c. About 45 minutes for blocks 1 to 5 and about 20 for blocks 6 to 8, one after the other or on two days.
On two days: S4 is deleted on the first evening too, and installed again for the second day. Nobody relies on the ear alone: the manager reads S4's record by cable after each block.

## Before
1. Task 8c is accepted, and S4 is built from its last commit: also for block 1. ws2 has the build turn, more than 15,728,640 KB are free, and ws1 doesn't need the iPhone.
2. The old S4 is deleted, with its automations. No night is running in S2. If S1 is installed (ws1's lock test, about 10 minutes,
   perhaps in the same sitting), Ryan switches off its automation first, so that its sound doesn't mix with ours.
3. Signed Release build of the accepted commit, installed by cable. No team in any file, working tree unchanged afterwards.
4. Ryan has AirPods, iPad, Spotify and somebody who can call. If at hand: wired headphones, other Bluetooth headphones, a Bluetooth speaker.
5. AirPods in, Start (iOS may put S4 to sleep if nothing plays). Lock for 30 s and unlock. The record says "unlocked", "iPhone locked", "iPhone
   unlocked". If not, the locked cases can't be judged: stop.
   The first rows with "NOTICE route" need a first time: if they say "moment of the notice missing" or 0.0 ms, the measurement doesn't work on the iPhone. Stop.
6. Auto-lock is set to "Never" (Settings, Display & Brightness), so that no lock by itself falls into a check. Afterwards back to what it was.
7. Blocks 1 to 5: AirPods in the ears whenever a sound starts. iPhone at Ryan's normal volume.

**Stop at once** in blocks 1 to 5 if the study sound comes from the iPhone's speaker. Note it, and don't go on to the next block.

## Blocks
Sound sig-01, "over music", unless named. After each step: Stop. **Locked** means: lock, wait 30 s, and only then do the next thing, because the row
"iPhone locked" comes a little later and nobody sees it then. The record shows afterwards whether that was enough; if not, the step is repeated.

| Block | Case | Step | Ryan reports |
| --- | --- | --- | --- |
| 1 Level | E1 | Spotify plays, Start, 30 s, Stop | Clear? Distorted or scratchy? A click at Stop? |
| 1 | C2 | Start, lock, 2.5 minutes with Spotify. Then the same without music | Does it go on all the time? |
| 1 | 15 s | "Start in 15 s", lock at once | Does it start? |
| 1 | Shortcuts | Automation "Time of Day", 2 minutes ahead, Run Immediately, action "S4: start"; another one 2 minutes later, "S4: stop". Lock at once. First with S4 open before, then with S4 closed in the app switcher. **Right after that, delete both automations** and look at the list: otherwise they may start the sound again on another day | Does it start and stop by itself? A message on the locked screen? |
| 1 | Harmless notice | It plays, unlocked: start and pause Spotify, switch the noise control of the AirPods in Control Center, plug the cable out and in. Which of these cause a notice, the record shows | Does it go on? A pause? |
| 2 Out of the ears | Speaker | Three tries, each with a new Start: one AirPod out; both out, into the hand; both straight from the ears into the case. All three first unlocked, then again **locked**. The record needs a row "old device gone" marked `[locked]`; if there is none, once more | Anything from the iPhone's speaker, however short? |
| 3 iPad | A1 | AirPods in use at the iPad, iPad silent: Start. Back to the iPad, then the same by "Start in 15 s", locked at once | Where, and after how long? |
| 3 | A2 | The iPad plays a video: Start | Heard? Does the video stop? |
| 3 | A4 | It plays: start a video on the iPad. Once unlocked, once locked | Anything from the iPhone's speaker? |
| 4 Calls | B3 | It plays: answer a call, hang up after 30 s | Silent, and stays silent? |
| 4 | B2 | While it rings: Start | Anything heard? |
| 4 | B1 | During the call: Start. AirPods, then wired headphones | Heard? By the caller too? |
| 5 Other headphones, if at hand | D1 | It plays: change to the other pair. Once unlocked, once locked | Goes on within about 2 s? Anything from the speaker? |
| 5 | D2 | Bluetooth speaker connected too, AirPods into the case | Does it move to the speaker? |

## Blocks of the hearing check
A quiet room, no Spotify, no video, nothing else plays. Part "Hearing check", sound sig-01. Ryan says nothing about the level he sees, and nobody writes it down.
After "Begin a check" he waits for "The sound rises" before he taps anything.

| Block | Case | Step | Ryan reports |
| --- | --- | --- | --- |
| 6 The check | Permission | Before anything else: "Ask for the microphone", allow | - |
| 6 | Outputs | AirPods in: begin a check, count slowly to 10, Cancel. Again with "speaker, 1 m" and the AirPods in the case. Once more with "speaker, 1 m" and the AirPods in the ears | From where did it come? |
| 6 | The rise | AirPods in: begin, tap "I hear it" at the first sound. Three times. Then the same with the source "speaker, 1 m", the iPhone 1 m away and the AirPods in the case | Did it come gently, or was it suddenly there? Was there time to tap? |
| 7 Same loudness | Input | AirPods in: "input open or closed", Compare, put the iPhone face down. Answer at the end, then Save. Twice. The same twice through the speaker, always from the same place | From each part to the next: quieter, same, louder, unsure. Also clicks |
| 7 | Session | The same with "night or study session", once with AirPods, once through the speaker | The same |
| 8 Calls | It rings | "it rings": AirPods in, begin a check while it rings, don't answer. Count slowly to 10, then Cancel, before the ringing ends | Anything heard? |
| 8 | Call on | "call on": AirPods in, answer, begin a check during the call. **Count slowly to 10, then Cancel, and only then hang up:** a sound that iOS mutes would go on rising and could suddenly be there after the call. Then Compare during the call, and Stop before hanging up | Heard? By the caller too? |
| 8 | A call comes | Compare, and the call comes during it | Silent at once, and does it stay silent? |

**Reading it.** After the first comparison, look for "iPhone locked" in the record: if lying face down locks it, the iPhone lies face up from then on and Ryan covers the top edge. "frozen" next to a notice with a time near 1 s
means that iOS answered slowly: do it again. An iPhone that doesn't lie face down shows the orange dot, and the order with it: such a comparison doesn't count. Where the record says "nothing changed" and Ryan heard a change, that shows how far his
answers can be trusted. "Other audio plays" in every part means that iOS counts S4's own engines. The two settings must have the same outputs, channels and rate.
If Ryan hears a difference between the input open and closed, the loudness isn't settled: ask him whether the Mac's microphone may compare it, before any night with cues.

**For ws0 and ws4, from blocks 6 to 8:** how long the first and the later questions for the permission took; whether a check begins during a call; whether both settings are equally loud; how much repeated checks differ.

**For ws0, from the record:** for each reason, unlocked and locked, the longest time iOS took to tell the outputs, and the longest buffer that the session *reports*. The engine may ask for longer
pieces: if the sum comes near 50 ms, measure the real ones before deciding (task 7f, round 3).

**Times at a notice:** the first is the player's share, the second S4's own reading.
- First time below the limit (40 ms for "old device gone", 250 ms otherwise): that is how long iOS took. At the limit or above: iOS took longer, about both times together. "not read elsewhere
  within 1000 ms": more than 1 s, or no thread was free.
- About 1 s at every notice: a lock in iOS, see task 7f, round 3.
- S4 itself may hold up the next notice by up to 1 s. A row within about 1 s after a long second time says nothing about the player. The same for sound from the speaker: look there first.
- If S4 stands still, close it in the app switcher.

**Reading the record:** `noHeadphones` with headphones in the same row means that iOS refused the sound. In a call AirPods may appear as `BluetoothHFP`,
which the module refuses. "10 s after the lock" is only valid without a row "no look for ..." before it. A new number doesn't prove other headphones,
because an id may change with the type.

By hand, as the record can't know it: the volume, whether music played, "ringing" or "in a call".

## After each block
Copy `S4/record.txt` from the app's Application Support by cable into the scratchpad, never into the repository. First look that S4 shows no red line
about missing rows. Only conclusions go into the log.

## At the end, the same evening
1. Stop. Delete the automations, if there are any, and then S4. The manager checks the app list.
2. Set auto-lock back to what it was (Settings, Display & Brightness). If the sitting is split over two days, on both evenings.
3. Results into the log. What they decide: whether the study sound may be connected to the app shell and Shortcuts, whether a start during a call has to be
   refused, whether 3 s are enough, and whether `isPlaying` can be trusted. For the hearing check: whether it may be connected, and whether its level holds for the night.
4. Build files deleted, the turn handed back, ws0 and ws1 told that the iPhone is free.
