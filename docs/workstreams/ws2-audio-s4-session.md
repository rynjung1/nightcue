# S4 on the iPhone, with Ryan: the finished study sound (task 7e)

Replaces the first session (night of 2026-12-23 to 24, with the old S4). What each case is for: ws2-audio-log.md, task 7e, "The check on the iPhone after
it". About 30 minutes. Nobody relies on the ear alone: the manager reads S4's record by cable after each block.

## Before
1. Task 7e is accepted. ws2 has the build turn, more than 15,728,640 KB are free, and ws1 doesn't need the iPhone.
2. The old S4 is deleted, with its automations. No night is running in S2.
3. Signed Release build of the accepted commit, installed by cable. No team in any file, working tree unchanged afterwards.
4. Ryan has AirPods, iPad, Spotify and somebody who can call. If at hand: wired headphones, other Bluetooth headphones, a Bluetooth speaker.
5. Open S4: the record says "unlocked". Lock for 20 s and unlock: it says "iPhone locked" and "iPhone unlocked". If not, the locked cases can't be judged: stop.
6. AirPods in the ears whenever a sound starts. iPhone at Ryan's normal volume.

**Stop at once** if the study sound comes from the iPhone's speaker. Note it, and don't go on to the next block.

## Blocks
Sound sig-01, "over music", unless named. After each step: Stop. "Locked" counts from the row "iPhone locked".

| Block | Case | Step | Ryan reports |
| --- | --- | --- | --- |
| 1 Level | E1 | Spotify plays, Start, 30 s, Stop | Clear? Distorted or scratchy? A click at Stop? |
| 1 | C2 | Start, lock, two full minutes with Spotify, then two without | Does it go on all the time? |
| 1 | 15 s | "Start in 15 s", lock at once | Does it start? |
| 2 Out of the ears | Speaker | While it plays: one AirPod out, both out, both in the case | Anything from the iPhone's speaker, however short? |
| 3 iPad | A1 | AirPods in use at the iPad, iPad silent: Start. Then the same locked, by "Start in 15 s" | Where, and after how long? |
| 3 | A2 | The iPad plays a video: Start | Heard? Does the video stop? |
| 3 | A4 | It plays: start a video on the iPad. Once unlocked, once locked | Anything from the iPhone's speaker? |
| 4 Calls | B3 | It plays: answer a call, hang up after 30 s | Silent, and stays silent? |
| 4 | B2 | While it rings: Start | Anything heard? |
| 4 | B1 | During the call: Start. AirPods, then wired headphones | Heard? By the caller too? |
| 5 Other headphones, if at hand | D1 | It plays: change to the other pair. Once unlocked, once locked | Goes on within about 2 s? Anything from the speaker? |
| 5 | D2 | Bluetooth speaker connected too, AirPods into the case | Does it move to the speaker? |

By hand, as the record can't know it: the volume, whether music played, "ringing" or "in a call".

## After each block
Copy `S4/record.txt` from the app's Application Support by cable into the scratchpad, never into the repository. First look that S4 shows no red line
about missing rows. Only conclusions go into the log.

## At the end, the same evening
1. Stop. Delete the automations, if there are any, and then S4. The manager checks the app list.
2. Results into the log. What they decide: whether the study sound may be connected to the app shell and Shortcuts, whether a start during a call has to be
   refused, whether 3 s are enough, and whether `isPlaying` can be trusted.
3. Build files deleted, the turn handed back, ws0 and ws1 told that the iPhone is free.
