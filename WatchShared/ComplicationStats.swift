// LoopFollow
// ComplicationStats.swift

import Foundation

/// Each time the BG complication builds a new timeline: when, the time of the reading it
/// shows, and where that reading came from. Kept in the App Group for 48 hours, for the
/// watch app's refresh statistics.
enum ComplicationStats {
    enum Origin: String, Codable, CaseIterable {
        /// A state the phone built: pushed to the complication or sent to the watch app.
        case phone
        /// The watch app's own fetch.
        case watchApp
        /// The complication's own fetch.
        case complication
    }

    struct Reload: Codable, Equatable {
        let at: Date
        let readingAt: Date
        let origin: Origin
    }

    struct Summary: Codable, Equatable {
        /// Minutes in the period with a known reading age.
        let minutes: Int
        let averageAgeMinutes: Double
        /// Share of those minutes with a reading under `freshUnder`, 0 to 1.
        let freshShare: Double
        /// Longest run of minutes with a reading at or over `freshUnder`.
        let longestStaleMinutes: Int
        /// Readings newer than any before, by where they came from.
        let newReadings: [Origin: Int]
    }

    /// The same figures for the contact image the phone redraws in LF Hub mode, for the last
    /// 24 hours and their day and night parts, as of its latest redraw.
    struct ContactStats: Codable, Equatable {
        var all: Summary?
        var day: Summary?
        var night: Summary?

        /// From the redraws (when, and the time of the reading drawn), oldest first; nil without any.
        static func from(_ redraws: [(at: Date, readingAt: Date)]) -> ContactStats? {
            guard let end = redraws.last?.at else { return nil }
            let reloads = redraws.map { Reload(at: $0.at, readingAt: $0.readingAt, origin: .phone) }
            let start = end.addingTimeInterval(-24 * 3600)
            // up to a minute past the latest redraw, so it counts too
            let until = end.addingTimeInterval(60)
            return ContactStats(
                all: summary(reloads, from: start, to: until),
                day: summary(reloads, from: start, to: until, include: { !isNight($0) }),
                night: summary(reloads, from: start, to: until, include: { isNight($0) })
            )
        }
    }

    /// The watch app storing a state whose reading is older than the one already stored: what would
    /// take the complication back to an older reading. Should never happen; kept to find out if it does.
    struct StoreBack: Codable, Equatable {
        let at: Date
        let storedReadingAt: Date
        let newReadingAt: Date
        let reason: String
    }

    static let freshUnder: TimeInterval = 10 * 60
    private static let key = "complicationReloads"
    private static let storeBackKey = "complicationStoreBacks"
    private static let keepFor: TimeInterval = 48 * 3600

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: AppGroupID.current())
    }

    static func record(readingAt: Date, origin: Origin, at now: Date = Date()) {
        var reloads = load().filter { now.timeIntervalSince($0.at) < keepFor }
        reloads.append(Reload(at: now, readingAt: readingAt, origin: origin))
        if let data = try? JSONEncoder().encode(reloads) {
            defaults?.set(data, forKey: key)
        }
    }

    static func recordStoreBack(storedReadingAt: Date, newReadingAt: Date, reason: String, at now: Date = Date()) {
        var backs = loadStoreBacks().filter { now.timeIntervalSince($0.at) < keepFor }
        backs.append(StoreBack(at: now, storedReadingAt: storedReadingAt, newReadingAt: newReadingAt, reason: reason))
        if let data = try? JSONEncoder().encode(backs) {
            defaults?.set(data, forKey: storeBackKey)
        }
    }

    /// Oldest first.
    static func loadStoreBacks() -> [StoreBack] {
        guard let data = defaults?.data(forKey: storeBackKey),
              let backs = try? JSONDecoder().decode([StoreBack].self, from: data)
        else { return [] }
        return backs.sorted { $0.at < $1.at }
    }

    /// Oldest first.
    static func load() -> [Reload] {
        guard let data = defaults?.data(forKey: key),
              let reloads = try? JSONDecoder().decode([Reload].self, from: data)
        else { return [] }
        return reloads.sorted { $0.at < $1.at }
    }

    /// Night from 22:00 to 06:00 local time.
    static func isNight(_ date: Date, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 6
    }

    /// Minute by minute from `start` to `end`, the age of the reading the complication showed:
    /// the one of its latest reload. Only the minutes `include` picks count. Nil without any.
    static func summary(
        _ reloads: [Reload],
        from start: Date,
        to end: Date,
        include: (Date) -> Bool = { _ in true }
    ) -> Summary? {
        var index = -1
        var minutes = 0
        var fresh = 0
        var ageSum: TimeInterval = 0
        var staleRun = 0
        var longestStale = 0
        var t = start
        while t < end {
            while index + 1 < reloads.count, reloads[index + 1].at <= t {
                index += 1
            }
            if index >= 0, include(t) {
                let age = max(0, t.timeIntervalSince(reloads[index].readingAt))
                minutes += 1
                ageSum += age
                if age < freshUnder {
                    fresh += 1
                    staleRun = 0
                } else {
                    staleRun += 1
                    longestStale = max(longestStale, staleRun)
                }
            } else {
                staleRun = 0
            }
            t = t.addingTimeInterval(60)
        }
        guard minutes > 0 else { return nil }

        var newReadings: [Origin: Int] = [:]
        var newest = Date.distantPast
        for reload in reloads {
            guard reload.readingAt > newest else { continue }
            newest = reload.readingAt
            if reload.at >= start, reload.at < end, include(reload.at) {
                newReadings[reload.origin, default: 0] += 1
            }
        }

        return Summary(
            minutes: minutes,
            averageAgeMinutes: ageSum / Double(minutes) / 60,
            freshShare: Double(fresh) / Double(minutes),
            longestStaleMinutes: longestStale,
            newReadings: newReadings
        )
    }
}
