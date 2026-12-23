# Bonitor — the body monitor and encourager

Apple Watch heart-rate and activity encouragement notifier, designed
for Charlie, VoiceOver-first on both devices. Named Bonitor by
Charlie on 2026-12-23 (formerly placeholder "Wrist Encourager");
internal target names and bundle IDs are unchanged.

- **Heart rate notifier every 30 minutes** (adjustable 5–240).
- **Activity encouragement every 20 minutes** (adjustable 5–240),
  rotating messages Charlie edits on the iPhone companion.
- **Selectable voices** with pitch, rate and volume, Test buttons,
  and a spoken count of voices each device actually offers the app.
- **Haptic pattern pickers** for heart and encouragement, with Test
  haptic buttons on the Watch.
- **Quiet hours to the minute** (for example 22:30 until 07:15),
  pause one hour, diagnostics spoken plainly.
- **Guided first run** on iPhone: notifications, Health, voices and
  haptics, and a test encouragement, one step at a time.
- **Live complication**: latest recorded heart rate with its age,
  next encouragement and heart times, paused/quiet state.
- Read-only HealthKit. Nothing uploaded, nothing written, no account.

See `DESIGN.md` for architecture and honest platform limits, and
`SIDELOAD.md` before installing: Watch companions are the hard part
of free-Apple-ID sideloading.

## Build

GitHub Actions workflow **Build unsigned IPA** (`.github/workflows/build.yml`)
runs host planner tests, generates the Xcode project with XcodeGen,
builds the iPhone app with the embedded Watch app unsigned, verifies
executables/plists/strings, and uploads artefact **Bonitor-ipa**
containing `Bonitor-0.2.0-unsigned.ipa` (version 0.2.0 build 2). The **xcodebuild-log**
artefact is only a log.

First build: Charlie creates the GitHub repo **Bonitor**, ticks it
for Muse access, uploads the ready-made workflow file whole to
`.github/workflows/` (no typing or pasting in the editor), and the
push builds artefact **Bonitor-ipa**.

Locally with Xcode: `brew install xcodegen && xcodegen generate`,
open `WristEncourager.xcodeproj`, select your team, run on iPhone;
the Watch app installs from the Watch app / Xcode devices window.

<!-- build -->
