import Foundation
import HealthKit

/// Read-only HealthKit access. Nothing is written, nothing leaves the
/// device, and every value is shown with when it was recorded.
/// This is a notifier, not a medical device: no diagnosis, no alarms,
/// no advice. Apple's own high/low heart-rate notifications remain
/// the safety feature; this app simply reports the latest recording.
public final class HealthManager: ObservableObject {
    private let store = HKHealthStore()
    @Published public private(set) var snapshot = HealthSnapshot()
    @Published public private(set) var status: String = "Health access not requested yet"

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        for identifier in [HKQuantityTypeIdentifier.heartRate,
                           .stepCount,
                           .activeEnergyBurned,
                           .appleExerciseTime] {
            if let type = HKObjectType.quantityType(forIdentifier: identifier) {
                types.insert(type)
            }
        }
        types.insert(HKObjectType.activitySummaryType())
        return types
    }

    public func requestAuthorisation() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Health data is not available on this device"
            return
        }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            status = "Health access requested. If a value stays blank, check Settings, Privacy, Health."
            await refresh()
        } catch {
            status = "Health authorisation failed: \(error.localizedDescription)"
        }
    }

    public func refresh() async {
        var next = HealthSnapshot()
        if let heart = await latestHeartRate() {
            next.heartRateBPM = heart.bpm
            next.heartRateRecordedAt = heart.date
        }
        next.stepsToday = await todaySum(.stepCount, unit: .count())
        next.activeEnergyKcal = await todaySum(.activeEnergyBurned, unit: .kilocalorie())
        next.exerciseMinutes = await todaySum(.appleExerciseTime, unit: .minute())
        next.standHours = await todayStandHours()
        next.capturedAt = Date()
        snapshot = next
    }

    private func latestHeartRate() async -> (bpm: Double, date: Date)? {
        guard let type = HKObjectType.quantityType(forIdentifier: .heartRate) else { return nil }
        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1,
                                      sortDescriptors: [sort]) { _, samples, _ in
                guard let sample = samples?.first as? HKQuantitySample else {
                    continuation.resume(returning: nil)
                    return
                }
                let bpm = sample.quantity.doubleValue(
                    for: HKUnit.count().unitDivided(by: .minute()))
                continuation.resume(returning: (bpm, sample.endDate))
            }
            store.execute(query)
        }
    }

    private func todaySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                          options: .cumulativeSum) { _, statistics, _ in
                continuation.resume(returning: statistics?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }

    private func todayStandHours() async -> Double? {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.calendar = Calendar.current
        let predicate = HKQuery.predicateForActivitySummary(with: components)
        return await withCheckedContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, _ in
                continuation.resume(returning: summaries?.first?
                    .appleStandHours.doubleValue(for: .count()))
            }
            store.execute(query)
        }
    }

    /// Background delivery for heart-rate changes. On watchOS most
    /// types are capped at hourly delivery and share a budget of four
    /// background updates an hour with an active complication, so this
    /// is an opportunistic extra wake, never a promise.
    public func enableBackgroundDelivery(onUpdate: @escaping () -> Void) {
        guard let type = HKObjectType.quantityType(forIdentifier: .heartRate) else { return }
        let observer = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, _ in
            onUpdate()
            completion()
        }
        store.execute(observer)
        store.enableBackgroundDelivery(for: type, frequency: .hourly) { [weak self] success, error in
            DispatchQueue.main.async {
                self?.status = success
                    ? "Background heart-rate updates enabled (system-budgeted)"
                    : "Background updates unavailable: \(error?.localizedDescription ?? "unknown")"
            }
        }
    }
}
