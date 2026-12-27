# Nightcue

[![CI](https://github.com/rynjung1/nightcue/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/rynjung1/nightcue/actions/workflows/ci.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![iOS 26.5+](https://img.shields.io/badge/iOS-26.5%2B-000000?logo=apple)
![Status: prototype](https://img.shields.io/badge/status-prototype-orange)

**An iPhone app that helps you remember what you studied today by replaying it, very quietly, while you're in deep sleep.**

Nightcue doesn't teach you new things in your sleep. Research says that doesn't work. It does something narrower that has evidence behind it: it strengthens memories you already formed that day, using a technique called *targeted memory reactivation*.

No headband and no wearable. Just the iPhone you already own.

---

## How it works

1. **While you study, each subject gets its own soft sound.** When you open GoodNotes, Google Docs or Quizlet, a Shortcuts automation starts a study session. Nightcue plays that subject's "signature" sound through your headphones, mixed in with your music. It never records what you study, only *which subject*, *in which app* and *when*.
2. **At night, Nightcue waits for deep sleep.** It runs a short hearing check at bedtime to find the quietest level you can hear, then plays soft pink noise. Later, it estimates when you're likely in deep sleep from the time since you fell asleep and how quiet the room is.
3. **During deep sleep, it replays the signatures, barely audibly.** Nightcue never plays a cue at a higher level than you heard in the hearing check, and stops as soon as the phone hears you stir. Replaying a sound linked to something you learned nudges the brain to rehearse that memory.
4. **In the morning, you check whether it worked.** On most nights with two or more subjects, one is deliberately left uncued. Short self-checks compare cued subjects against uncued ones, so you get evidence, not a guess.

```mermaid
flowchart LR
    A[Open a study app] -->|Shortcuts automation| B[Study session starts<br/>subject's sound plays]
    B --> C[(On-device store)]
    C --> D[Bedtime: hearing check<br/>sets tonight's ceiling]
    D --> E{Likely deep sleep<br/>and room quiet?}
    E -->|yes| F[Soft cue, never above ceiling]
    E -->|stirring or doubt| G[Stay silent]
    F --> E
    G --> E
    E -->|morning| H[Self-check:<br/>cued vs uncued subjects]
```

## The science, briefly

- Playing a sound or smell that was present during learning, again during slow-wave (deep) sleep, improves later recall of that material. The classic demonstration is Rudoy et al., *Science* (2009).
- A meta-analysis of TMR studies found a small but reliable benefit from cueing during non-REM sleep (deep sleep and stage 2), but not during REM sleep or while awake (Hu et al., *Psychological Bulletin*, 2020).
- It has been done at home with consumer hardware: SleepStim used a phone and a smartwatch to time cues, and quiet cues helped where louder ones didn't (Whitmore, Harris, Kovach & Paller, *Journal of Sleep Research*, 2022). Nightcue borrows its thresholds for steady deep sleep, and adds its own limits: one short cue every 10 seconds at most, and no more than 30 minutes of cueing a night.
- Undisturbed sleep matters: the more a cue disturbed sleep, the less it helped (Whitmore, Bassard & Paller, *npj Science of Learning*, 2022). So Nightcue goes quiet whenever it is in doubt.

Nightcue is a personal study tool, not a medical device, and makes no health claims.

## Privacy

Nothing leaves your phone. Code checks this, so it isn't only a promise:

- **No network code at all.** No analytics, no accounts, no cloud sync. A CI check ([`scripts/check-privacy.sh`](scripts/check-privacy.sh)) fails the build if it finds networking, web views, iCloud, logging, speech recognition, or audio written to a file in app code. It can't catch everything, so every merge is also audited. A pre-push hook, once switched on (see [Run it](#run-it)), runs the same check before anything reaches this public repo.
- **The microphone only hands over loudness numbers.** Only the audio module may use it, and it never saves sound. The audio contract exposes levels, so no other module is given any sound.
- **No note content.** Nightcue knows "MATH 239, 45 minutes", not what was on the page.
- **What is kept, on the phone only:** your subjects (name, study apps, and class schedule if you enter one), study sessions, night logs (the night's plan with your hearing-check level, cues, sleep times, and sleep stages if you allow Health), self-check scores, your settings, whether the phone was locked during the last night, when the last sleep was first started, and which study day it belongs to. The data store will be left out of iPhone backups.
- **Health access is read-only**, and optional.
- **Lock-screen widgets won't show subject names** unless you turn them on; iOS can then also show them on your own Mac or Apple Watch. Notifications never show them.
- **"Delete everything" must really erase data**, not just mark it deleted. Tests in the sessions workstream search the database files for deleted text.

## Safety

Sound plays near a sleeping person, so the night audio is designed with four layers:

1. The cue policy never asks for a level above tonight's ceiling, and the ceiling can only go *down* during a night.
2. The audio engine clamps every cue to its own copy of the ceiling, whatever it's asked.
3. If the output changes (earbuds fall out, Bluetooth drops), all sound stops at once and stays off for the rest of the night.
4. The ceiling comes from tonight's hearing check only, never from a saved value, and it's tied to the device it was measured on.

Conformance tests check most of this, and every real implementation must pass them before it's accepted. The rest, such as a new hearing check every night, is tested in NightcueNight, which isn't finished yet. The cue policy is also replayed against made-up nights.

**Not solved yet:** the phone's volume buttons. Turning the volume up after the hearing check makes every sound louder. No real night with cues runs before that is settled.

## Architecture

Modules that meet only through one contract module, so each can be built and tested on its own, against fakes, and then wired together in the app.

```
             App shell (composition root), with NightcueNight
        ┌────────────┬────────────┬────────────┬────────────┐
     Sessions      Audio       Sensing       Policy         UI
        └────────────┴────────────┴─────┬──────┴────────────┘
                         NightcueCore (contracts)
```

| Module | What it does | Built with |
| --- | --- | --- |
| **NightcueCore** | Shared types and protocols, frozen and versioned (`v0-contracts`) | Foundation only |
| **NightcueTestSupport** | A fake for every protocol, plus conformance suites every real implementation must pass | Foundation only |
| **NightcuePolicy** | All decisions about *when* and *how loud* to cue, as pure logic with no clock, randomness or I/O of its own, plus a replay simulator for logged nights | Foundation only |
| **NightcueNight** | The night coordinator: starts, runs and ends a night, and keeps other sounds silent around it | Foundation only |
| **NightcueSessions** | Subjects, study sessions, night logs, self-checks; App Intents for Shortcuts; widgets | SwiftData, App Intents, WidgetKit |
| **NightcueAudio** | The single owner of the audio session: study sound, hearing check, night engine, mic levels | AVFoundation |
| **NightcueSensing** | Sleep estimates from mic levels and phone use; optional Health sleep stages | HealthKit |
| **NightcueUI** | Onboarding, today, start-night flow, morning report | SwiftUI, Swift Charts |

Key decisions:

- **Two Swift packages.** `Shared` has no iOS-only frameworks, so its tests run in seconds with `swift test`. `Features` needs the simulator.
- **No sideways imports.** Feature modules depend only on `NightcueCore` (SwiftUI previews may also use the fakes), which a CI script ([`scripts/check-imports.sh`](scripts/check-imports.sh)) enforces.
- **Contract changes need a written change request** (12 so far, in the [workstream logs](docs/workstreams/)).
- **Swift 6 strict concurrency** throughout.

Full details are in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and [`docs/CONTRACTS.md`](docs/CONTRACTS.md).

## Tech stack

| Area | Tools |
| --- | --- |
| Language | Swift 6 (strict concurrency), Python for acceptance scripts |
| App | SwiftUI, Observation, SwiftData, App Intents, WidgetKit, AVFoundation, HealthKit |
| Testing | Swift Testing (230+ tests), conformance suites, deterministic fake clock, replays of made-up nights |
| Quality | GitHub Actions CI (macOS), `swift-format --strict`, warnings as errors in the shared code, import and privacy checks, pre-push hook |

## How it's built: parallel AI agents

Nightcue is built by several pairs of Claude Code agents working at the same time, coordinated in cmux, with me as product owner and final approver.

- Each **workstream** (foundation, sessions, audio, sensing, policy, UI) has a **manager** agent that writes acceptance tests and reviews, and an **implementer** agent that writes the code, with one git worktree per pair.
- Splitting the roles avoids an echo chamber. The manager owns the acceptance tests, the implementer owns the code and its unit tests, a separate **verifier** re-runs everything, a **reviewer** and an **auditor** start with no context, and disagreements escalate to a human after two rounds.
- Every merge to `main` needs a passing review, an audit with no critical or high findings, and green CI, unless I approve an exception to the CI rule.
- Decisions are logged as they're made (see [`docs/workstreams/`](docs/workstreams/)).

Agent prompts are in [`docs/prompts/`](docs/prompts/), and the setup is in [`docs/AGENT-WORKFLOW.md`](docs/AGENT-WORKFLOW.md).

## Status

An early prototype, for personal use first. The modules are built and tested separately; the app itself still shows only a placeholder screen.

| Workstream | Status |
| --- | --- |
| Foundation: contracts, fakes, project, CI, privacy check | ✅ Done, still being tightened |
| Policy: night planner, cue controller, replay simulator | ✅ Done |
| Sessions: storage, Shortcuts automations, widgets | 🚧 In progress |
| Audio: study sound, hearing check, night engine | 🚧 In progress |
| Sensing: sleep estimates | ⏳ Next |
| UI: screens and morning report | ⏳ Next |
| App shell: wiring the modules together, running a night | ⏳ Next |

Validated on a real iPhone so far, partly with small throwaway test apps:
- ✅ Opening a study app starts a sound from a Shortcuts automation, right away, without leaving that app (tested with Google Docs).
- ✅ Spotify keeps playing while the sound mixes in, and the sound goes on in the background (9+ minutes tested).
- ✅ The app is signed, and a test file gets the protection level that should allow saving while the phone is locked.
- ✅ The study sound's level over music is chosen for now.
- 🔬 Partly tested: AirPods switching between iPhone and iPad.
- ⏳ Not tested yet: an all-night run, saving the real data on a locked phone, phone calls, the volume buttons, and hearing you stir or estimating deep sleep from the microphone.

Ideas for later: an iPad app, an optional encrypted sync (which would first need a change to the privacy rule above), and a Python analysis pipeline for night logs.

## Run it

**Requirements:** a Mac with Xcode 26.6 and the iOS 26.5 simulator.

```bash
git clone https://github.com/rynjung1/nightcue.git
cd nightcue

# Fast tests: contracts, fakes and the cue policy (no simulator needed)
swift test --package-path Packages/Shared

# Make the test simulators, then run the app tests
scripts/make-simulators.sh
xcrun simctl bootstatus NC-ws0 -b
xcodebuild test -scheme Nightcue -destination 'platform=iOS Simulator,name=NC-ws0'
```

**On your own iPhone:** create `Config/Local.xcconfig`, which git ignores, containing:

```
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Then open `Nightcue.xcodeproj` and run. Don't choose a team in Xcode's Signing tab: that writes your team ID into the project file. The bundle IDs and the App Group belong to my team, so with another team you'll probably have to change them first.

**Before contributing:** `git config core.hooksPath "$(pwd)/scripts/hooks"`, run in the main folder of your clone, turns on the pre-push privacy check.

## Repository layout

```
App/                 App shell and entitlements
WidgetExtension/     Host for widgets and Control Center controls
Packages/Shared/     NightcueCore, NightcueTestSupport, NightcuePolicy (pure Swift)
Packages/Features/   Sessions, Audio, Sensing, UI (iOS frameworks)
Tests/               App tests and acceptance scripts
Tools/replay/        Command-line replay of logged nights
Config/              Build settings; your own Local.xcconfig stays out of git
scripts/             CI helpers: privacy check, import check, simulators, workstream launcher
docs/                Architecture, contracts, workstream briefs and logs, agent prompts
.claude/agents/      Reviewer, verifier, auditor and researcher subagents
```

## References

- Rudoy, J. D., Voss, J. L., Westerberg, C. E., & Paller, K. A. (2009). Strengthening individual memories by reactivating them during sleep. *Science*, 326(5956), 1079.
- Hu, X., Cheng, L. Y., Chiu, M. H., & Paller, K. A. (2020). Promoting memory consolidation during sleep: A meta-analysis of targeted memory reactivation. *Psychological Bulletin*, 146(3), 218–244.
- Whitmore, N. W., Harris, J. C., Kovach, T., & Paller, K. A. (2022). Improving memory via automated targeted memory reactivation during sleep. *Journal of Sleep Research*, 31(6), e13731.
- Whitmore, N. W., Bassard, A. M., & Paller, K. A. (2022). Targeted memory reactivation of face-name learning depends on ample and undisturbed slow-wave sleep. *npj Science of Learning*, 7, 1.

---

Built by [Ryan Jung](https://rynjung.com), Computer Science at the University of Waterloo.
