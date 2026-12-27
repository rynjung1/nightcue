# S4 on the iPhone, with Ryan: the finished study sound (tasks 7e to 7g)

Replaces the first session (night of 2026-12-23 to 24, with the old S4). What each case is for: ws2-audio-log.md, task 7e, "The check on the iPhone after
it". About 35 to 40 minutes. Nobody relies on the ear alone: the manager reads S4's record by cable after each block.

## Before
1. Task 7g is accepted, and S4 is built from it: also for block 1. ws2 has the build turn, more than 15,728,640 KB are free, and ws1 doesn't need the iPhone.
2. The old S4 is deleted, with its automations. No night is running in S2. If S1 is installed (ws1's lock test, about 10 minutes,
   perhaps in the same sitting), Ryan switches off its automation first, so that its sound doesn't mix with ours.
3. Signed Release build of the accepted commit, installed by cable. No team in any file, working tree unchanged afterwards.
4. Ryan has AirPods, iPad, Spotify and somebody who can call. If at hand: wired headphones, other Bluetooth headphones, a Bluetooth speaker.
5. AirPods in, Start (iOS may put S4 to sleep if nothing plays). Lock for 30 s and unlock. The record says "unlocked", "iPhone locked", "iPhone
   unlocked". If not, the locked cases can't be judged: stop.
6. AirPods in the ears whenever a sound starts. iPhone at Ryan's normal volume.

**Stop at once** if the study sound comes from the iPhone's speaker. Note it, and don't go on to the next block.

## Blocks
Sound sig-01, "over music", unless named. After each step: Stop. **Locked** means: lock, wait 30 s, and only then do the next thing, because the row
"iPhone locked" comes a little later and nobody sees it then. The record shows afterwards whether that was enough; if not, the step is repeated.

| Block | Case | Step | Ryan reports |
| --- | --- | --- | --- |
| 1 Level | E1 | Spotify plays, Start, 30 s, Stop | Clear? Distorted or scratchy? A click at Stop? |
| 1 | C2 | Start, lock, 2.5 minutes with Spotify. Then the same without music | Does it go on all the time? |
| 1 | 15 s | "Start in 15 s", lock at once | Does it start? |
| 1 | Shortcuts | Automation "Time of Day", 2 minutes ahead, Run Immediately, action "S4: start"; another one 2 minutes later, "S4: stop". Lock at once. First with S4 open before, then with S4 closed in the app switcher | Does it start and stop by itself? A message on the locked screen? |
| 1 | Harmless notice | It plays, unlocked: start and pause Spotify, switch the noise control of the AirPods in Control Center, plug the cable out and in. Which of these cause a notice, the record shows | Does it go on? A pause? |
| 2 Out of the ears | Speaker | Three tries, each with a new Start: one AirPod out; both out, into the hand; both straight from the ears into the case | Anything from the iPhone's speaker, however short? |
| 3 iPad | A1 | AirPods in use at the iPad, iPad silent: Start. Back to the iPad, then the same by "Start in 15 s", locked at once | Where, and after how long? |
| 3 | A2 | The iPad plays a video: Start | Heard? Does the video stop? |
| 3 | A4 | It plays: start a video on the iPad. Once unlocked, once locked | Anything from the iPhone's speaker? |
| 4 Calls | B3 | It plays: answer a call, hang up after 30 s | Silent, and stays silent? |
| 4 | B2 | While it rings: Start | Anything heard? |
| 4 | B1 | During the call: Start. AirPods, then wired headphones | Heard? By the caller too? |
| 5 Other headphones, if at hand | D1 | It plays: change to the other pair. Once unlocked, once locked | Goes on within about 2 s? Anything from the speaker? |
| 5 | D2 | Bluetooth speaker connected too, AirPods into the case | Does it move to the speaker? |

**For ws0, from the record:** the longest time iOS took to tell the outputs, for each reason, and the longest buffer. Both unlocked and locked. They decide about the 50 ms (task 7f, round 3).

**Times at a notice:** the first is the share of the player, the second S4's own reading. A loop that stopped, with a first time of about 40 or 250 ms or more: iOS was too slow. A second time of
about 1 s at every notice: a lock in iOS, see task 7f, round 3. If S4 stands still, close it in the app switcher.

**Reading the record:** `noHeadphones` with headphones in the same row means that iOS refused the sound. In a call AirPods may appear as `BluetoothHFP`,
which the module refuses. "10 s after the lock" is only valid without a row "no look for ..." before it. A new number doesn't prove other headphones,
because an id may change with the type.

By hand, as the record can't know it: the volume, whether music played, "ringing" or "in a call".

## After each block
Copy `S4/record.txt` from the app's Application Support by cable into the scratchpad, never into the repository. First look that S4 shows no red line
about missing rows. Only conclusions go into the log.

## At the end, the same evening
1. Stop. Delete the automations, if there are any, and then S4. The manager checks the app list.
2. Results into the log. What they decide: whether the study sound may be connected to the app shell and Shortcuts, whether a start during a call has to be
   refused, whether 3 s are enough, and whether `isPlaying` can be trusted.
3. Build files deleted, the turn handed back, ws0 and ws1 told that the iPhone is free.
