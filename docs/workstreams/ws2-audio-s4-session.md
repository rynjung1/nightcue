# S4 on the iPhone, with Ryan (task 7c, planned for 2026-12-23, about 7 pm)

Cases A1 to E3 are explained in ws2-audio-log.md, "The measuring". The manager reads S4's record by cable after each block and doesn't rely on the ear alone.

## Before
1. ws0 gave the build turn, and nothing else is being built. At least 15 GB free.
2. The two-minute S2 try is over, its file was read, and no night is running in S2.
3. S4: signed Release build of the accepted code (005752f), no team in any file, nothing changed in the working tree afterwards.
   Installed by cable. App list checked: no S1. Its automations are gone (Ryan).
4. AirPods in the ears whenever sound is started. iPhone at the volume that Ryan studies with; the volume isn't changed during block 1.

## Blocks
"Start" is the button named in the table. After each step: Stop. The sound must never come from the iPhone's speaker. If it does: Stop, and the session ends.

| Block | Case | Step | Ryan reports |
| --- | --- | --- | --- |
| 1 Level | E1 | Spotify on the iPhone at normal volume. "with the sound" at -14 for 30 s. Only if not clearly audible: -9, -5, 0 | First clear level; distorted? Music unchanged? |
| 1 | C1 | Sound and Spotify on: skip two songs, then Apple Music if there | Does the study sound go on? |
| 1 | C2 | Sound on, iPhone locked for 1 minute, with music and without | Does it go on? |
| 2 iPad | A1 | AirPods last used by the iPad, iPad silent: "with the sound" | Where is it heard, after how long? |
| 2 | A3 | AirPods back to the iPad before each: "activation only", then "activation with silence" | Do the AirPods switch? |
| 2 | A2 | The iPad plays a video: "with the sound" | Heard? Does the video stop? |
| 2 | A4 | Sound on from the iPhone, then start a video on the iPad. Once unlocked, once locked | Anything from the iPhone's speaker? |
| 2 | A1 locked | Automation "Time of Day", 2 minutes ahead, Run Immediately, action "S4: with the sound". Lock the iPhone | Where is it heard? |
| 3 Calls | B3 | Sound on, answer a call, hang up after 30 s | Silent, and stays silent? |
| 3 | B2 | While it rings: "with the sound" | Anything heard? |
| 3 | B1 | During an answered call: "with the sound" | Heard, also by the other side? |
| 4 Only if block 1 finds no level, or Ryan wants to compare | E2 | Spotify, iPhone locked: "lower, way A", 5 passes; "lower, way B", 5 passes. A podcast after that | Lower and back each time? Pause? Pitch? End cut off? Better than the louder sound? |
| 4 | E3 | Close S4 in the app switcher during a pass | Does the music come back? |
| 5 Only with a second pair of headphones | D1 | Sound on, switch to the other pair | Anything from the speaker? |

## After each block
Copy `S4/record.txt` from the app's Application Support by cable into the scratchpad, never into the repository. Only conclusions go into the log.

## At the end
1. Delete the automation, then S4. The manager checks the app list.
2. Results into the log: the level (D14), D13's wait and its list of outputs, whether `isPlaying` can be trusted (CCR-11), the buffer length.
3. Build files deleted, the turn handed back, ws0 and ws1 told that the iPhone is free.
