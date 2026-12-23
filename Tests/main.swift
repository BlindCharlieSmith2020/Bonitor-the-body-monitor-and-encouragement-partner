import Foundation

// Host tests for the pure scheduling logic. Run in CI:
//   swiftc Shared/NotifierSettings.swift Shared/SchedulePlanner.swift Tests/main.swift -o /tmp/planner-tests && /tmp/planner-tests

var failures = 0
func check(_ condition: Bool, _ name: String) {
    if condition { print("ok - \(name)") } else { print("FAIL - \(name)"); failures += 1 }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
let anchor = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9, minute: 0))!
let now = anchor.addingTimeInterval(7 * 60) // 09:07

let defaults = NotifierSettings()
check(defaults.heartIntervalMinutes == 30, "heart default is 30 minutes")
check(defaults.activityIntervalMinutes == 20, "activity default is 20 minutes")

let plan = SchedulePlanner.plan(now: now, anchor: anchor, settings: defaults, calendar: calendar)
let activity = plan.filter { $0.kind == .activity }
let heart = plan.filter { $0.kind == .heartFallback }
check(activity.count == SchedulePlanner.activitySlots, "activity slots scheduled")
check(heart.count == SchedulePlanner.heartSlots, "heart slots scheduled")
check(plan.count <= SchedulePlanner.maxPending, "within pending budget")
check(plan.count < 64, "under system 64 limit")
check(activity.first?.fireDate == anchor.addingTimeInterval(20 * 60), "first activity at 09:20")
check(heart.first?.fireDate == anchor.addingTimeInterval(30 * 60), "first heart at 09:30")
check(Set(plan.map { $0.identifier }).count == plan.count, "identifiers unique")
check(plan == plan.sorted { $0.fireDate < $1.fireDate }, "plan sorted by fire date")

// Message rotation wraps.
let indices = activity.map { $0.messageIndex }
check(indices.max()! < defaults.encouragementMessages.count, "message index in range")

// Quiet hours skip the night.
var quiet = NotifierSettings()
quiet.quietHoursEnabled = true
quiet.quietStartHour = 22
quiet.quietEndHour = 7
let nightPlan = SchedulePlanner.plan(now: anchor.addingTimeInterval(12 * 3600),
                                     anchor: anchor, settings: quiet, calendar: calendar)
check(nightPlan.allSatisfy { !quiet.isQuiet(at: $0.fireDate, calendar: calendar) },
      "no notifications in quiet hours")

// Pause suppresses, then resumes.
var paused = NotifierSettings()
paused.pausedUntil = now.addingTimeInterval(3600)
let pausedPlan = SchedulePlanner.plan(now: now, anchor: anchor, settings: paused, calendar: calendar)
check(pausedPlan.allSatisfy { $0.fireDate >= now.addingTimeInterval(3600) },
      "nothing fires while paused")

// Toggles off means empty plan.
var off = NotifierSettings()
off.heartEnabled = false
off.activityEnabled = false
check(SchedulePlanner.plan(now: now, anchor: anchor, settings: off, calendar: calendar).isEmpty,
      "both off means no plan")

// Sanitising clamps nonsense.
var wild = NotifierSettings()
wild.heartIntervalMinutes = 1
wild.activityIntervalMinutes = 9999
wild.encouragementMessages = ["  ", ""]
let clean = wild.sanitised()
check(clean.heartIntervalMinutes == 5, "heart interval clamped low")
check(clean.activityIntervalMinutes == 240, "activity interval clamped high")
check(!clean.encouragementMessages.isEmpty, "empty messages replaced with defaults")

// Placeholders fill gently.
let snapshot = HealthSnapshot(heartRateBPM: 72, stepsToday: 1234,
                              exerciseMinutes: 18, standHours: 6)
check(snapshot.filling("{steps} steps, {heartRate} bpm") == "1234 steps, 72 bpm",
      "placeholders filled")
check(!HealthSnapshot().filling("{steps} {activeMinutes}").contains("{"),
      "unknown placeholders never read aloud")

// Background refresh lands just before the next heart slot.
let refresh = SchedulePlanner.nextBackgroundRefresh(now: now, anchor: anchor,
                                                    settings: defaults, calendar: calendar)
check(refresh == anchor.addingTimeInterval(28 * 60), "refresh two minutes before heart slot")

// Quiet hours to the minute (22:30 until 07:15).
var quietMinutes = NotifierSettings()
quietMinutes.quietHoursEnabled = true
quietMinutes.quietStartHour = 22; quietMinutes.quietStartMinute = 30
quietMinutes.quietEndHour = 7; quietMinutes.quietEndMinute = 15
func at(_ hour: Int, _ minute: Int) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: 20,
                                       hour: hour, minute: minute))!
}
check(!quietMinutes.isQuiet(at: at(22, 29), calendar: calendar), "22:29 not quiet yet")
check(quietMinutes.isQuiet(at: at(22, 30), calendar: calendar), "22:30 quiet starts")
check(quietMinutes.isQuiet(at: at(7, 14), calendar: calendar), "07:14 still quiet")
check(!quietMinutes.isQuiet(at: at(7, 15), calendar: calendar), "07:15 quiet ends")
check(quietMinutes.quietDescription == "Quiet from 22:30 until 7:15",
      "quiet description spoken plainly")

// Haptic defaults and guided first run flag.
check(defaults.heartHaptic == .notification, "heart haptic default")
check(defaults.activityHaptic == .success, "encouragement haptic default")
check(!defaults.guidedFirstRunDone, "guided setup shows first run")

// Settings saved by 0.1.0 (no new fields) still decode, keeping
// Charlie's messages instead of resetting everything.
let oldJSON = """
{"heartEnabled":true,"heartIntervalMinutes":30,"activityEnabled":true,
"activityIntervalMinutes":20,"encouragementMessages":["Keep me"],
"quietHoursEnabled":true,"quietStartHour":22,"quietEndHour":7,
"delivery":"watchApp","speakMode":"watchVoice","voicePitch":1,
"voiceRate":0.5,"voiceVolume":1,"updatedAt":0}
"""
let decodedOld = try! JSONDecoder().decode(NotifierSettings.self,
                                           from: Data(oldJSON.utf8))
check(decodedOld.encouragementMessages == ["Keep me"], "old settings keep messages")
check(decodedOld.quietStartMinute == 0 && decodedOld.quietEndMinute == 0,
      "old quiet hours gain zero minutes")
check(decodedOld.heartHaptic == .notification, "old settings gain haptic defaults")

if failures > 0 { print("\(failures) failure(s)"); exit(1) }
print("All planner tests passed")
