# Pong Pop

A neon-arcade Pong game for macOS, built entirely in Objective-C with ARC and AppKit. Pong Pop packs three modes (Classic Pong, Brick Breaker and Blitz), three solo control sources (Keyboard, Mouse and Camera whole-hand tracking) and a fully procedural synthwave soundtrack and sound effects — with no third-party libraries, no bundled audio or image assets and no network access.

![PongPop](preview.png)

- **Platform:** macOS 14.0 or later (developed and verified on macOS 27.2.1 / Xcode 27.3)
- **Language:** 100% Objective-C app and test code plus a small C DSP core; no Swift app/test code, storyboards or XIBs (`Tools/generate_icon.swift` is an optional dev-time icon generator)
- **Bundle ID:** `com.pongpop.game` · Version 1.0 (1)
- **Sandbox:** App Sandbox with camera access only (Release)

---

## Features

- **Three modes**
  - **Classic Pong** — first to 7. Play the AI on Easy / Normal / Hard or a friend in Local 2P on one keyboard. Every paddle hit adds 4% speed (up to 1300 pt/s) and offset-based spin.
  - **Brick Breaker** — solo, three levels, three lives. Six-row × ten-column brick layouts with 1-HP and armored 2-HP bricks, combo multipliers and falling pickups: **Wide Paddle** (1.6× width for 12 s) and **Multi-Ball** (up to three balls). Clearing all three levels is an "All Clear" run; level clears pay a 250 × level bonus.
  - **Blitz** — 60-second score attack. Bounce the ball past the AI defender into the three glowing target zones on the right wall. Target hits score 100 × combo and relocate the zone; letting the ball miss your left side costs 3 seconds and resets the combo. Difficulty scales the AI and its records are tracked per difficulty.
- **Three solo control sources** — Keyboard, Mouse or Camera. Only the selected source drives the paddle; switching is instant from the Play screen or Settings.
- **Camera whole-hand tracking** — AVFoundation capture + Vision hand-pose detection across the whole hand (a confidence-weighted center-of-hand anchor), mirrored preview and input, One Euro smoothing, a guided 5-second 5–95% calibration stored per camera, live tracking marker preview, hand-loss warning and auto-pause, and graceful fallback to keyboard/mouse.
- **Procedural audio** — a real-time pure-C synthesizer hosted by `AVAudioEngine`: four music scenes with distinct BPM, key and progression; three adaptive intensity layers; 18 synthesized SFX. No audio files are shipped.
- **Neon-arcade interface** — 220 pt sidebar, Home/mode cards/launch panel, How to Play + camera tips + Troubleshooting, High Scores, Settings, Camera Setup sheet, in-game HUD, pause and game-over overlays. Minimum window size is 1024 × 680; default is 1280 × 820.
- **Accessibility** — VoiceOver labels, roles, help text, focus rings, live announcements for scores/events, full keyboard focus traversal (Tab / Shift+Tab / Return), Reduce Motion support (Follow System / Always On / Off) and title-cased menu validation.
- **Local-only persistence** — settings, per-camera calibration and high-score records in `NSUserDefaults`; resetting records leaves settings and calibration untouched.

---

## Building and running

The generated Xcode project (`PongPop.xcodeproj`) is ready to build. It is produced from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen); regenerate it whenever source files are added/removed or `project.yml` changes:

```sh
/opt/homebrew/bin/xcodegen generate
```

### Release build

```sh
/usr/bin/xcodebuild -project PongPop.xcodeproj -scheme PongPop \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build build

open build/Build/Products/Release/PongPop.app
```

The Release product is a universal (arm64 + x86_64), hardened-runtime app at `build/Build/Products/Release/PongPop.app`. It is ad-hoc signed and carries exactly two entitlements: `com.apple.security.app-sandbox` and `com.apple.security.device.camera`.

### Debug build

```sh
/usr/bin/xcodebuild -project PongPop.xcodeproj -scheme PongPop \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build build

open build/Build/Products/Debug/PongPop.app
```

Debug builds add `com.apple.security.get-task-allow` so the hosted test bundle can attach. Release explicitly sets `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` so no debug entitlement leaks into the shipping app.

### Tests

```sh
/usr/bin/xcodebuild -project PongPop.xcodeproj -scheme PongPop \
  -destination 'platform=macOS' -derivedDataPath build test
```

The `PongPop` scheme runs two bundles:

| Bundle | Tests | Covers |
| --- | --- | --- |
| `PongPopTests` | 102 | Classic, Breakout and Blitz session rules, runtime collision integration, input math (One Euro, calibration, full-hand anchor, hand-loss state machine, non-finite edge cases), viewport mapping, audio core, and `PPAppStore` persistence |
| `PongPopAppTests` | 81 | Hosted app/UI tests: app shell, menus, window, termination, root navigation, Home, How to Play, High Scores, Settings, Camera Setup (calibration, live overlay, preview), and game-controller HUD/overlays/input-repeat/camera lifecycle/audio behavior |

**Automated total: 183 tests, 0 failures.** The scheme's Test action passes `-PPSimulateCamera YES` to the host app, so hosted tests never trigger a camera permission prompt. Camera lifecycle regressions (synchronous start fallback, deferred window-inactive pause, hand-loss prompts, preview cleanup, failed calibration preservation) are covered with deterministic test stubs in addition to the synthetic camera, and the Vision path's full-hand anchor math (confidence-weighted centroid, confidence filtering, minimum landmark count) is unit-tested in the core bundle.

---

## Controls

### Solo gameplay

| Source | Classic Pong & Blitz (vertical) | Brick Breaker (horizontal) |
| --- | --- | --- |
| **Keyboard** | `W` / `S` or `↑` / `↓` | `A` / `D` or `←` / `→` (both pairs also work) |
| **Mouse** | Move pointer up/down over the arena | Move pointer left/right over the arena |
| **Camera** | Whole-hand up/down, mirrored | Whole-hand left/right, mirrored |

- Mouse play hides the cursor **only over the arena**; moving outside restores the arrow cursor and the paddle holds its last target. Click or press `Space` to launch/serve.
- With Mouse selected, the paddle's target follows the vertical (Classic/Blitz) or horizontal (Breakout) arena axis; before the first pointer event or camera sample it rests at center.
- Camera play uses the center of your whole hand's horizontal (Breakout) or vertical (Classic/Blitz) position after mirrored capture, per-camera calibration and One Euro smoothing. `Space` still serves.
- Local 2P Classic uses the keyboard regardless of the solo control-source setting: **Player 1: `W` / `S`**, **Player 2: `↑` / `↓`**.

### Keyboard shortcuts everywhere

| Keys | Action |
| --- | --- |
| `Space` | Serve / launch immediately; resume from pause; restart from Game Over (Classic/Breakout/Blitz) |
| `Esc` or `P` | Pause / resume. `Esc` from Game Over returns to mode selection; from High Scores, How to Play or Settings returns Home |
| `R` | Restart the match (available while paused or on Game Over) |
| `M` | Mute / unmute all audio |
| `Cmd + ,` | Open Settings from anywhere |
| `Tab` / `Shift+Tab` / `Return` | Move focus between controls / activate |
| `Ctrl+Cmd+F` | Enter Full Screen (View menu) |
| `Cmd+W` / `Cmd+Q` | Close window / quit |

The **Game** menu mirrors Play/Pause, Restart Match, Mute, High Scores, Back to Menu and How to Play; item titles and enabled states update with game state (e.g. `Mute` ↔ `Unmute`).

---

## Camera setup and troubleshooting

Open **Settings → Set Up & Calibrate Camera…** (or the camera setup button on the Home screen when Camera is selected). Permission is requested only after an explicit user action (opening Camera Setup or launching a camera-controlled game).

1. **Allow camera access** when macOS asks. Video is processed entirely on this Mac and is never saved, sent or used to identify you; the app has no network entitlement.
2. **Watch the mirrored preview.** A marker follows the center of your whole hand — a confidence-weighted anchor across the confidently detected hand landmarks. Keep your whole hand 40–80 cm from the camera and face a window or lamp so it is evenly lit.
3. **Calibrate (5 s).** Press **Calibrate** and follow the glowing target left↔right, then up↕down. The 5th–95th percentile reach on each axis is saved per camera device ID (`com.pongpop.cameraCalibrations`). Uncalibrated or unusable spans fall back to 15–85%. A failed attempt (not enough valid range or samples) never clears a previously saved calibration and otherwise keeps the 15–85% default. **Reset** returns that camera to defaults.
4. **Play.** In-game camera state is shown in a HUD pill: `Camera · Tracking`, `Camera starting…`, `Camera permission…`, `Show your hand`, `Hand lost`, `Keyboard fallback` / `Mouse fallback`, `No camera`, `Camera disconnected`, etc. The optional **Show tracking preview during play** setting (off by default) draws a small mirrored camera preview in the bottom-right corner of the arena during camera play.

### Hand-loss behavior

- A sample counts as tracked when it is fresh (≤ 0.25 s old) and Vision confidently detects at least four hand landmarks (forming a valid whole-hand anchor).
- **0.25 s** without a tracked hand → amber warning (`Show your hand`).
- **2.0 s** without a tracked hand → `Hand lost`; the match auto-pauses with instructions. Show your hand and press **Resume** or `Space` once tracking returns.
- Capture keeps running while paused (and behind the Game Over overlay) so the hand-loss state machine can detect reacquisition before you resume. Leaving the match for the menu/settings stops capture and removes the preview layer.
- If the macOS camera permission prompt or initial capture warm-up takes focus from the game window, the window-inactive auto-pause is deferred. It is cancelled if the game window regains focus, or applied once capture starts running if the window is still inactive. A permission-denied or startup failure also applies any deferred pause after switching to keyboard/mouse fallback.
- Pause/Resume and restart controls stay in sync across auto-pauses: the HUD button flips between Pause and Resume, and a match restart returns it to Pause immediately. Held movement keys are cleared on pause, while still-held keys re-arm through key repeat once play resumes.

### Fallbacks and troubleshooting

| Symptom | What Pong Pop does | What to try |
| --- | --- | --- |
| Permission denied / restricted | Shows a notice and **Open Privacy Settings** button, falls back to the last non-camera source (Keyboard unless Mouse was used), pill reads `Keyboard fallback` / `Mouse fallback` | Enable Pong Pop in **System Settings → Privacy & Security → Camera**, then reopen Camera Setup / relaunch |
| No camera found | Notice + keyboard/mouse fallback; Camera Setup explains no camera is available | Connect a camera or choose Keyboard/Mouse |
| Camera disconnected or capture fails mid-game | Amber `Camera disconnected` / `Camera error` state, notice and automatic fallback to keyboard/mouse | Reconnect, or pick another camera in Settings → Camera |
| Tracking marker won't appear | Pill switches from `Show your hand` to `Hand lost` and auto-pauses after 2 s | Bright, even front lighting; whole hand fully inside the frame; move naturally with the hand open |
| Paddle doesn't reach edges or feels jittery | — | Re-run the 5-second calibration; keep motions relaxed and within the calibrated box; use Reset to retest defaults |

Camera device selection, opening Camera Setup and the in-game preview toggle live in **Settings**; calibration reset lives inside Camera Setup, and **Settings → Gameplay** resets records while preserving settings and calibration. The **Troubleshooting** section of How to Play repeats these camera, audio and tracking steps.

---

## Audio

Audio is synthesized in real time by `PongPopCore/Audio/PPAudioCore` (pure C, fixed voice pools, lock-free SPSC SFX queue, no allocation or locking on the render thread) and hosted by `PongPop/Audio/PPAudioEngine` using two `AVAudioSourceNode`s (music + SFX) feeding mixers and the output node.

| Scene | Tempo | Progression | Character |
| --- | --- | --- | --- |
| Menu "Aurora" | 96 BPM | Am – F – C – G | Spacious pad, bass and sparse arp |
| Classic | 108 BPM | Am – F – G – Em | Focused mid-tempo groove |
| Brick Breaker | 116 BPM | C – G – Am – F | Bright major-key drive |
| Blitz | 124 BPM | Am – F – C – G | Driving sixteenth bass and four-on-the-floor kick |

Each scene adapts across three intensity layers: **Low** = pad, bass and subtle arp; **Medium** = adds arp, hats, light kick; **High** = adds lead, clap, open hats and brighter filters. Menu, countdowns and pauses use Low. During play intensity responds to the action:

- **Classic:** Medium at serve; High when the rally reaches 8 paddle hits or ball speed reaches 55% of its heat range (or while paused).
- **Brick Breaker:** Medium by default; High with 2+ active balls, combo ≥ 5 or level 3.
- **Blitz:** Medium by default; High when 10 seconds or fewer remain or combo ≥ 5.

Countdowns, Pause and Game Over set the music to the Low layer with an SFX cue; resuming or restarting restores gameplay layers, and returning Home switches to the Menu scene. Scene changes use a short click-free fade at a bar boundary. Master, Music and SFX volumes (defaults 0.80 / 0.80 / 0.85) and Mute apply live from Settings or `M`. Synthesized SFX cover UI hover/click, paddle hit, wall hit, brick crack, brick break, pickup spawn/collect, target hit, score, life lost, countdown ticks, time warning, match win/lose, time up, pause and resume.

---

## Interface and accessibility

- Fixed 220 pt sidebar with Home, High Scores, How to Play, Settings, mute and version. Home shows three mode cards, difficulty/opponent/source controls, record summary, hint text and the Play button; Local 2P forces keyboard-only hints.
- **High Scores** shows personal bests for all three modes with an empty state and Play buttons: Classic wins/losses/best rally per difficulty, Breakout best score and level, Blitz best score and combo per difficulty. **Reset Records…** in Settings → Gameplay clears only records (settings and camera calibration are kept).
- **How to Play** includes animated vector mode cards, control cards, shortcut table, camera tips, troubleshooting and privacy note.
- **Game screen** has a HUD bar (Menu, mode title, score/lives/level/timer/combo, camera pill, mute, pause) plus pause and game-over overlays with Play Again / Change Mode / Settings / Quit actions. Game Over announces result badges such as `NEW BEST SCORE!`, `FIRST WIN!`, `FULL RUN!` or `All Clear`.
- The renderer draws a 1280 × 720 logical arena with aspect-fit letterboxing using Core Graphics, with cached neon backdrop, particles, screen shake (suppressed by Reduce Motion) and a small DEBUG FPS overlay.
- VoiceOver announcements are posted for Paused, Resumed, Match restarted, scores, life lost, level cleared, time warnings, misses, pickups, targets, hand reacquisition and game-over results. All custom controls expose accessibility roles, labels and activation actions.

---

## Project layout

```
project.yml                     XcodeGen spec (targets, scheme, signing, entitlements)
PongPopCore/                    Pure logic + C DSP (Foundation/CoreGraphics only, no AppKit)
  Game/                         PPGameSession (120 Hz fixed-step Classic/Breakout/Blitz), tuning, types
  Input/                        PPInputMath (One Euro, 5–95% calibration, hand-loss FSM), PPViewport
  Audio/                        PPAudioCore (procedural synth + SFX, lock-free render path)
  Services/                     PPAppStore (versioned local settings, calibration, records)
PongPop/                        macOS app target (AppKit, QuartzCore, AVFoundation, Vision, CoreMedia/CoreVideo)
  App/                          main, PPAppDelegate, PPMainMenu, PPMainWindowController, PPDebugSnapshotter (DEBUG)
  UI/                           PPRootViewController, Home/HowTo/HighScores/Settings/CameraSetup controllers,
                                PPControls + PPGameChrome custom views, PPTheme, PPScrollPage
  Game/                         PPGameViewController (HUD, overlays, input, records, SFX), PPGameView + PPGameRenderer
  Input/                        PPInputManager (keyboard/mouse/camera/2P + fallback), PPCameraHandTracker (Vision whole-hand anchor)
  Audio/                        PPAudioEngine (AVAudioEngine host)
  Resources/                    Info.plist, PongPop.entitlements, Assets.xcassets (app icon + accent color)
PongPopTests/                   102 core unit/integration tests
PongPopAppTests/                81 hosted app/UI tests
build/snapshots/                23 PNGs captured by the DEBUG snapshot tour
```

Notable seams for testing: `PPGameSession` accepts deterministic seeds and fixed-step inputs; `PPAppStore` accepts an injectable `NSUserDefaults` suite; `PPCameraHandTracker` swaps to a deterministic synthetic camera in DEBUG; hosted tests inject a recording audio engine; viewport math is isolated from AppKit.

### Persistence

All data stays in the app's sandboxed `NSUserDefaults` (`com.pongpop.game`):

- Settings: control source, difficulty, master/music/SFX volume, mute, live tracking preview, Reduce Motion mode, camera device.
- `com.pongpop.cameraCalibrations`: per-device low/high bounds for X and Y plus a calibrated flag.
- Records: Classic wins/losses/best rally per difficulty, Breakout best score/level, Blitz best score/best combo per difficulty.

---

## DEBUG tools and snapshot tour

DEBUG builds add test hooks and two launch options (Release ignores them):

```sh
# Deterministic synthetic hand-pose generator (~30 Hz) — exercises the camera
# pipeline without TCC permission or real hardware. Also passed by the test scheme.
-PPSimulateCamera YES

# Run the 23-step visual snapshot tour, then quit.
./build/Build/Products/Debug/PongPop.app/Contents/MacOS/PongPop \
  -PPSimulateCamera YES -PPDebugSnapshotDir "$PWD/build/snapshots"
```

- The tour visits Home (1280 × 820 and 1024 × 680 minimum), High Scores (empty), How to Play (top/bottom/min), Settings (default/bottom/min), Camera Setup (setup → calibrating → calibrated), Home after camera setup, Classic (ready/playing/paused), Brick Breaker (ready/playing/paused), Blitz (ready/playing/paused), and High Scores populated.
- Because the Release/Debug app is sandboxed, an unwritable target such as `build/snapshots` inside the project is detected and the tour automatically falls back to `$TMPDIR/PongPopSnapshots-<last path component>` (e.g. `~/Library/Containers/com.pongpop.game/Data/tmp/PongPopSnapshots-snapshots`). Log lines report every PNG path. Copy the PNGs from there into `build/snapshots/` if you want them in the repository.
- `-PPDebugSnapshotQuit NO` keeps the app open after the tour instead of terminating.
- Latest captures are in `build/snapshots/` (23 images, e.g. `01-home-default.png`, `12-camera-calibrated.png`, `15-classic-playing.png`, `21-blitz-playing.png`, `23-highscores-final.png`).

---

## Manual verification checklist

Automated tests use the synthetic camera, a recording audio engine and no assertion on physical audio output. These checks need a person with real hardware:

1. **Real camera permission (TCC):** On a fresh permission state (e.g. `tccutil reset Camera com.pongpop.game`), confirm the first prompt appears only after an explicit action, Allow starts capture, Deny shows the fallback notice/pill and Open Privacy Settings opens the Camera pane, and enabling access there works after reopening Camera Setup or relaunching. There is no camera-permission prompt during normal keyboard/mouse play.
2. **Real whole-hand tracking and calibration:** With a built-in or USB camera, confirm the mirrored preview, marker following the center of the whole hand, 5-second calibration reaching both ends with the stored percentages, reach across the full paddle travel, responsive and smooth control in Classic/Blitz (vertical) and Brick Breaker (horizontal) across Keyboard-free camera sessions, and persistence of calibration across relaunch for the same camera. Verify the optional live in-game preview toggle.
3. **Hand loss and physical camera failures:** Cover/remove your hand and confirm the `Show your hand` warning at ~0.25 s, `Hand lost` auto-pause at ~2 s, and reacquisition banner/resume. On a Mac without a camera, confirm the `No camera` fallback notice. Disconnect a USB camera during capture and reconnect it; confirm the fallback notice, keyboard control and no crash/hang.
4. **Audio listening:** Listen to Menu, Classic, Brick Breaker and Blitz for the expected BPM/progression character and layer build (Low → Medium → High during rallies, combos, multi-ball and the final 10 seconds of Blitz); pause/resume/restart/game-over transitions without clicks or dropouts; all SFX kinds balanced and audible; master/music/SFX sliders and `M` mute working live; behavior after changing the macOS output device.

---

## Verification summary

- `xcodebuild ... -configuration Release ... build`: **BUILD SUCCEEDED**, 0 compiler warnings; `PongPop.app` is a universal Mach-O (x86_64 + arm64) with only App Sandbox and Camera entitlements.
- `xcodebuild ... test`: **TEST SUCCEEDED** — `PongPopTests` 102/102 and `PongPopAppTests` 81/81, 0 failures (183 total).
- DEBUG snapshot tour executed and inspected at 1280 × 820 and 1024 × 680 with no clipping or overlap; camera calibration flow reached its calibrated state and the empty High Scores state rendered correctly.
- Manual-only items are listed above; they are not covered by the automated suite.
