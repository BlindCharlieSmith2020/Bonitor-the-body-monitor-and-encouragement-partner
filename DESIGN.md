# Bonitor — design and honest limits

Bonitor, the body monitor and encourager (named by Charlie 2026-12-23;
formerly placeholder "Wrist Encourager").

Charlie's ask (2026-12-20): a heart-rate notifier every 30 minutes,
an activity notifier every 20 minutes with encouragement messages he
can edit, and selectable voices — wishing his system voices could run
on the Watch.

## What is built

- **Watch app** (watchOS 10+, SwiftUI, VoiceOver-labelled): latest
  recorded heart rate with recording age, today's steps / active
  minutes / stand hours / active kilocalories, next notification
  times, Test encouragement, Test heart rate, Pause one hour,
  toggles and interval steppers, Watch voice picker with pitch/rate,
  diagnostics (sync, connectivity, health, pending count).
- **iPhone companion** (iOS 17+): the editor. Message list with
  add/edit/delete/reorder/restore, placeholders `{steps}`,
  `{activeMinutes}`, `{standHours}`, `{heartRate}`, intervals,
  toggles, quiet hours, pause, delivery choice, iPhone voice picker,
  pitch/rate/volume, diagnostics and privacy statement.
- **Complication** (circular/rectangular/corner) with live state:
  the Watch app publishes latest recorded heart rate with its age,
  steps, next encouragement/heart times and paused/quiet state to
  an App Group (`group.nz.charlie.wristencourager`) and reloads
  timelines; the complication also redraws every 15 minutes so ages
  stay honest. If the App Group does not survive sideload
  re-signing, publishing quietly does nothing and the complication
  falls back to static text. Besides being a launcher, an active
  complication is what Apple documents for the
  four-background-updates-an-hour budget.
- **Haptic patterns** (0.2.0): separate pickers for heart and
  encouragement (notification, success, failure, retry, start, stop,
  click, direction up/down) with Test buttons on the Watch. They
  play for tests and background-wake readings; a scheduled
  notification's wrist tap is chosen by watchOS and cannot be
  customised by any app.
- **Quiet hours to the minute** (0.2.0), set on iPhone in 5-minute
  steps, shown and toggled on Watch, host-tested at boundaries.
- **Guided first run** (0.2.0): iPhone sheet, one step at a time —
  welcome, notifications, Health, voices/haptics, test, finish —
  shown until finished or skipped, re-runnable from Diagnostics.
  Settings saved by 0.1.0 decode with defaults for the new fields,
  so messages and voices are never reset by upgrading.
- **Sync** by WatchConnectivity (application context + queued user
  info + live messages). No App Group: sideload re-signing can rename
  groups, and every App ID counts on a free Apple ID.

## Scheduling: rolling window + honest heart fallback

The system keeps at most **64 pending local notifications** per app
and silently discards the rest. So the app schedules a rolling
window — 32 encouragement slots (10 h 40 m at 20 minutes) and 20
heart slots (10 h at 30 minutes), 52 total — aligned to a stable
daily anchor so the rhythm does not drift, skipping quiet hours and
pauses, and replenishes on launch, foreground, settings sync,
notification tap and background wake. Host tests cover this logic.

A scheduled notification's text is fixed when scheduled, so it cannot
contain a future BPM. The design therefore has two layers:

1. **Fallback prompt** fires exactly on schedule: wrist tap,
   "Heart rate check — tap to hear your latest recorded heart rate."
2. **Background refresh** is requested two minutes before each heart
   slot, plus HealthKit observer/background delivery for heart-rate
   changes. If watchOS grants the wake, the app reads the latest
   recorded BPM, cancels the fallback and posts the real number with
   its recording age, speaking it if Charlie chose speech.

watchOS budgets background wakes (four an hour with an active
complication; HealthKit delivery for most types is hourly-capped),
so layer 2 is opportunistic, never guaranteed. The app says so.
Encouragement notifications always fire on schedule because their
text is known in advance; placeholders are filled from the latest
snapshot at scheduling time and refreshed at every replenish.

A scheduled notification cannot run code, so it cannot auto-speak.
Speech happens on tap/open, on Test buttons, and on granted
background wakes. VoiceOver can also read the notification itself
depending on Charlie's Watch settings — the Speak mode can be Off
to avoid double speech.

## Voices: what can and cannot run on the Watch

Researched 2026-12-20:

- `AVSpeechSynthesizer` is available on watchOS, and
  `AVSpeechSynthesisVoice.speechVoices()` lists Apple voices actually
  installed on that device. The Watch picker shows exactly that list
  (en-NZ first, then en-AU, en-GB), with name, language, quality,
  a spoken count, pitch/rate sliders and tap-to-test.
- More Apple voices can be downloaded on the Watch itself:
  Settings > Accessibility > VoiceOver > Speech > Voice (best on
  the charger). Enhanced/Premium voices downloaded for VoiceOver
  may not all be exposed to third-party apps since watchOS 11
  (reported, unconfirmed by Apple), so the picker never promises a
  voice the API did not return.
- **Third-party speech-provider voices cannot run on the Watch.**
  `AVSpeechSynthesisProviderAudioUnit` is iOS 16 / macOS 13 with no
  watchOS equivalent, so Milktoast, Choirboy, ToBe Said, Classic TTS
  and Charlie's other iPhone voices cannot appear in the Watch
  VoiceOver rotor or speak from the Watch app. This is an Apple
  platform limit, not a missing feature in this app.
- **iPhone-speak mode** is the workaround: the Watch asks the iPhone
  companion over WatchConnectivity to speak the encouragement, and
  the iPhone picker lists every voice on the iPhone — all 53-plus,
  provider voices included. It needs the iPhone nearby/reachable;
  the app reports plainly when it is not. The companion declares the
  audio background mode and ducks other audio briefly.
- Speak modes: Off, Watch voice, iPhone voice, Both. Separate
  chosen identifiers per device because the lists differ.

## Health and privacy

Read-only HealthKit: heart rate, step count, active energy, exercise
time, activity summary (stand hours). No writes, no upload, no
account, no tracking; privacy manifests declare no collected data.
Every value is labelled "latest recorded" with its age. This is a
notifier, not a medical device: no diagnosis, thresholds, alarms or
advice. Apple's own high/low heart-rate notifications remain the
safety feature.

## Delivery fallback

Settings > Delivery can switch scheduling to the iPhone, whose
notifications mirror to the Watch. That covers the case where the
Watch companion cannot be sideloaded (see SIDELOAD.md), at the cost
of generic heart prompts and no Watch background BPM replacement.


## 0.2.0 build-next (2026-12-23)

Version 0.2.0 build 2 adds the four gaps above. Guarded workflow
`bonitor-build-ipa.yml` (macos-latest, XcodeGen, pipefail, host
tests first) verifies the iPhone app, embedded Watch app and
complication executable, versions, plists and feature strings, and
fails loud rather than uploading an empty shell. Artefact
**Bonitor-ipa** contains `Bonitor-0.2.0-unsigned.ipa`. Still never
CI-built or device-tested; free-ID Watch sideloading, App Group
survival and HealthKit entitlement survival are Charlie's
ears-on checks.
