# Installing Bonitor — honest sideloading notes

Bonitor, the body monitor and encourager (named by Charlie 2026-12-23;
formerly placeholder "Wrist Encourager").

The unsigned IPA from CI is not installable by tapping it. It must be
re-signed with Charlie's Apple ID. The iPhone app is the easy half;
**the embedded Watch app is the hard half**, and this has not yet
been verified on Charlie's devices.

Known constraints:

- Free Apple ID: 7-day provisioning, 3 active sideloaded apps per
  device (AltStore itself counts as one), 10 App IDs per 7 days
  across devices. This project uses **three App IDs** (iPhone app,
  Watch app, complication), so it is expensive against that budget.
  If App IDs run out, the complication target can be dropped first.
- HealthKit and background-delivery entitlements must survive
  re-signing. If the sideload tool strips them, the app installs but
  health values stay blank — Diagnostics says so plainly. The
  complication App Group must also survive; if it is stripped the
  complication falls back to static text and nothing else breaks.
- Watch companions need the Watch registered in the provisioning
  profile. Tools differ: some strip the Watch app, some fail the
  whole install, some handle it. AltStore Classic is Charlie's
  chosen route (it remembers App Groups; SideStore is inaccessible
  for him and is not offered as an equivalent), but whether his
  AltStore/AltServer version installs this Watch companion is
  **unverified**. Developer Mode may be needed on the Watch
  (Settings > Privacy & Security > Developer Mode).
- Refreshing needs the same Apple ID that signed the app; Charlie
  has two IDs, so record which one signed this.

Most reliable routes, in order:

1. **Xcode direct install** with a free personal team (needs a Mac).
2. **Paid Apple Developer account + TestFlight** (year-long signing,
   Watch app included properly).
3. **AltStore re-sign of the unsigned IPA** — try it, watch whether
   the Watch app appears in the Watch app on iPhone under
   "Available Apps" / installs to the wrist, and report the exact
   error wording if it fails. Do not revoke another tool's
   certificate to force it.
4. **Fallback that always works:** install only the iPhone app and
   set Delivery to "iPhone, mirrored to Watch". Encouragement and
   heart prompts still tap the wrist; iPhone voices speak; only the
   Watch-native background BPM replacement is lost.

First-run checklist on device:

1. Open the iPhone app; follow guided setup and allow Notifications and Health (heart rate,
   steps, active energy, exercise, activity).
2. Open the Watch app; allow Notifications and Health there too.
3. Add the complication to the active watch face; check it shows
   heart rate with age and next times (if it stays static, the App
   Group did not survive re-signing — report that wording).
4. Tap Test encouragement and Test heart rate on the Watch; confirm
   haptic, VoiceOver label and chosen voice.
5. Edit a message on iPhone; confirm Diagnostics on Watch shows the
   sync and the next times.
6. Wait for one 20-minute encouragement and one 30-minute heart
   slot; note whether the heart notification carried a BPM or the
   tap-to-hear prompt.
7. Try Speak mode iPhone voice with the iPhone locked nearby, then
   out of range, and confirm the plain-language status either way.
