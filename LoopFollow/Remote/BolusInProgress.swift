// LoopFollow
// BolusInProgress.swift

import Foundation

/// A bolus the pump is probably still delivering. Trio uploads a bolus to
/// Nightscout when it starts, with its programmed amount and no duration, and
/// does not upload the pump type. The end is estimated at 40 s per unit
/// (1.5 U/min), the rate the Omnipod, Medtrum and Minimed drivers use. Dana
/// delivers at a user-set rate of 12, 30 or 60 s per unit.
enum BolusInProgress {
    struct Estimate: Equatable {
        let start: Date
        let units: Double
        let estimatedEnd: Date

        func remaining(now: Date) -> TimeInterval {
            max(0, estimatedEnd.timeIntervalSince(now))
        }
    }

    static let secondsPerUnit: TimeInterval = 40

    /// Boluses dated further ahead than this are not treated as started.
    static let futureTolerance: TimeInterval = 60

    /// The latest pump bolus whose estimated end is still ahead of `now`.
    static func estimate(boluses: [(date: Date, units: Double)], now: Date) -> Estimate? {
        boluses
            .filter { $0.units > 0 && $0.date <= now.addingTimeInterval(futureTolerance) }
            .map { Estimate(start: $0.date, units: $0.units, estimatedEnd: $0.date.addingTimeInterval($0.units * secondsPerUnit)) }
            .filter { $0.estimatedEnd > now }
            .max { $0.start < $1.start }
    }

    /// Pump boluses and SMBs from Nightscout. External insulin is not
    /// delivered by the pump and is left out.
    static func current(now: Date = Date()) -> Estimate? {
        guard let vc = MainViewController.shared else { return nil }
        let boluses = (vc.bolusData + vc.smbData)
            .filter { !$0.isExternal }
            .map { (date: Date(timeIntervalSince1970: $0.date), units: $0.value) }
        return estimate(boluses: boluses, now: now)
    }

    /// "1:05" for 65 seconds.
    static func formatRemaining(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded(.up))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// A bolus in Nightscout from the last 15 minutes, asked about before another
/// one goes out: "3.45 U was given at 6:52 (3 min ago). Send another bolus?".
/// Trio's watch mode, 22 December: a breakfast bolus from the parent's phone
/// reached Nightscout minutes late and LoopFollow warned of a missed bolus, so
/// a follower could easily have sent a second one. Only manual boluses, not
/// SMBs or external insulin.
enum RecentBolus {
    struct Recent: Equatable {
        /// The newest one.
        let date: Date
        let units: Double
        /// All of them in the window.
        let count: Int
        let total: Double
    }

    static let window: TimeInterval = 15 * 60

    static func recent(boluses: [(date: Date, units: Double)], now: Date) -> Recent? {
        let inWindow = boluses.filter {
            $0.units > 0 && $0.date <= now.addingTimeInterval(BolusInProgress.futureTolerance)
                && now.timeIntervalSince($0.date) <= window
        }
        guard let newest = inWindow.max(by: { $0.date < $1.date }) else { return nil }
        return Recent(
            date: newest.date,
            units: newest.units,
            count: inWindow.count,
            total: inWindow.reduce(0) { $0 + $1.units }
        )
    }

    /// - Parameter excluding: the start of a bolus already asked about as still running.
    static func current(excluding: Date? = nil, now: Date = Date()) -> Recent? {
        guard let vc = MainViewController.shared else { return nil }
        let boluses = vc.bolusData
            .filter { !$0.isExternal }
            .map { (date: Date(timeIntervalSince1970: $0.date), units: $0.value) }
            .filter { bolus in excluding.map { abs(bolus.date.timeIntervalSince($0)) > 1 } ?? true }
        return recent(boluses: boluses, now: now)
    }

    static func alertMessage(_ recent: Recent, now: Date = Date()) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(recent.date) / 60))
        let time = recent.date.formatted(date: .omitted, time: .shortened)
        let given = "\(InsulinFormatter.shared.string(recent.units)) U was given at \(time) (\(minutes) min ago)."
        let all = recent.count > 1
            ? " \(recent.count) boluses in the last 15 minutes, \(InsulinFormatter.shared.string(recent.total)) U in all."
            : ""
        return given + all + " Send another bolus?"
    }
}
