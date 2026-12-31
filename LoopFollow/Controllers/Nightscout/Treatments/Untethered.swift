// LoopFollow
// Untethered.swift

import Foundation

/// Trio's watch mode (called untethered mode in its code and in the Nightscout event type): while its Apple Watch app has the pump, Trio uploads an "Untethered Watch" treatment
/// at the start, without a duration, and the same one with its duration at the end (Nightscout keeps one treatment
/// per time and type, so the end replaces the start). Shown as a band in the chart and as a row in the info table.
extension MainViewController {
    /// A start without an end older than this is a session whose end never reached Nightscout, not a running one. A
    /// session can't outlast its pod: 80 hours with the grace period. 24 hours ended the row and the band of a
    /// session still running (27 December: 42 hours on the watch).
    static let untetheredOngoingLimit: TimeInterval = 80 * 3600

    /// The newest "Untethered Watch" entries of the last `untetheredOngoingLimit`, fetched on their own: the treatments
    /// download covers only Download Days (1 by default), so a session's start dropped out of it after 24 hours and the
    /// row and band ended while the watch still had the pump (27 December: a 42-hour session).
    static var recentUntethered: [[String: AnyObject]] = []
    /// What the last treatments download had, to merge the separate fetch into.
    static var untetheredFromTreatments: [[String: AnyObject]] = []

    /// Both lists, each entry once (by its time and duration).
    static func mergedUntethered(_ first: [[String: AnyObject]], _ second: [[String: AnyObject]]) -> [[String: AnyObject]] {
        var seen = Set<String>()
        return (first + second).filter { entry in
            let time = entry["timestamp"] as? String ?? entry["created_at"] as? String ?? ""
            let duration = (entry["duration"] as? NSNumber)?.stringValue ?? "-"
            return seen.insert(time + "|" + duration).inserted
        }
    }

    func loadRecentUntethered() {
        guard Storage.shared.downloadTreatments.value,
              Double(Storage.shared.downloadDays.value) * 24 * 3600 < Self.untetheredOngoingLimit
        else {
            Self.recentUntethered = []
            return
        }
        let parameters: [String: String] = [
            "find[eventType]": "Untethered Watch",
            "find[created_at][$gte]": dateTimeUtils.getDateTimeString(addingHours: -Int(Self.untetheredOngoingLimit / 3600)),
            "count": "10",
        ]
        NightscoutUtils.executeDynamicRequest(eventType: .treatments, parameters: parameters, hubPart: .treatments) { (result: Result<Any, Error>) in
            guard case let .success(data) = result, let entries = data as? [[String: AnyObject]] else { return }
            DispatchQueue.main.async {
                Self.recentUntethered = entries
                let all = Self.mergedUntethered(Self.untetheredFromTreatments, entries)
                if !all.isEmpty { self.processNSUntethered(entries: all) }
            }
        }
    }

    func processNSUntethered(entries: [[String: AnyObject]]) {
        let now = Date().timeIntervalSince1970
        var spans: [DataStructs.untetheredStruct] = []
        for entry in entries {
            guard let dateString = entry["timestamp"] as? String ?? entry["created_at"] as? String,
                  let start = NightscoutUtils.parseDate(dateString)?.timeIntervalSince1970
            else { continue }
            if let minutes = entry["duration"] as? Double, minutes > 0 {
                spans.append(.init(date: start, endDate: start + minutes * 60, ongoing: false))
            } else if now - start < Self.untetheredOngoingLimit {
                spans.append(.init(date: start, endDate: now, ongoing: true))
            }
        }
        spans.sort { $0.date < $1.date }
        // a start whose end was lost ends where the next one begins
        for index in spans.indices.dropLast() where spans[index].ongoing {
            spans[index].endDate = spans[index + 1].date
            spans[index].ongoing = false
        }
        untetheredGraphData = spans

        noteWatchModeForLiveActivity(since: spans.last.flatMap { $0.ongoing ? $0.date : nil })
        if let running = spans.last, running.ongoing {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            infoManager.updateInfoData(type: .untethered, value: "since " + formatter.string(from: Date(timeIntervalSince1970: running.date)))
        } else {
            infoManager.clearInfoData(type: .untethered)
        }
        if Storage.shared.graphOtherTreatments.value {
            updateUntetheredGraph()
        }
    }

    /// The Live Activity shows a watch mode badge while a session runs: updated as soon as one starts or ends.
    private func noteWatchModeForLiveActivity(since: TimeInterval?) {
        let value = since ?? 0
        guard Storage.shared.watchModeSince.value != value else { return }
        Storage.shared.watchModeSince.value = value
        #if !targetEnvironment(macCatalyst)
            LiveActivityManager.shared.refreshFromCurrentState(reason: "watchMode")
        #endif
    }

    func clearOldUntethered() {
        noteWatchModeForLiveActivity(since: nil)
        untetheredGraphData.removeAll()
        infoManager.clearInfoData(type: .untethered)
        updateUntetheredGraph()
    }
}

extension MainViewController {
    /// Trio (exposed branches) uploads each G7 reading the sensor marks unreliable as an "Unreliable Glucose"
    /// treatment: drawn as hollow orange dots, and the newest shown greyed with a warning under the BG while it is
    /// newer than the last reliable reading. Never alarmed on, counted in the statistics or used as BG.
    func processNSUnreliableGlucose(entries: [[String: AnyObject]]) {
        let readings = Self.sensorReadings(from: entries)
        guard readings.map(\.date) != unreliableGraphData.map(\.date) else { return }
        unreliableGraphData = readings
        Observable.shared.unreliableBG.value = readings.last?.sgv
        Observable.shared.unreliableBGDate.value = readings.last?.date
        chartModel.rebuild()
    }

    /// Trio uploads the readings of a G7 waiting to take over as "Next Sensor Glucose" treatments (bjorkert's
    /// g7_next_sensor patch). Drawn as a teal curve in the main chart only; never alarmed on, counted in the
    /// statistics or used as BG.
    func processNSNextSensorGlucose(entries: [[String: AnyObject]]) {
        let readings = Self.sensorReadings(from: entries)
        guard readings.map(\.date) != nextSensorGraphData.map(\.date) else { return }
        nextSensorGraphData = readings
        chartModel.rebuild()
    }

    /// The glucose of sensor treatments in mg/dL, oldest first.
    static func sensorReadings(from entries: [[String: AnyObject]]) -> [ShareGlucoseData] {
        var readings: [ShareGlucoseData] = []
        for entry in entries {
            guard let dateString = entry["timestamp"] as? String ?? entry["created_at"] as? String,
                  let date = NightscoutUtils.parseDate(dateString)?.timeIntervalSince1970
            else { continue }
            let value = (entry["glucose"] as? NSNumber)?.doubleValue ?? Double(entry["glucose"] as? String ?? "")
            guard var mgdl = value, mgdl > 0 else { continue }
            if let units = entry["units"] as? String, units.lowercased().hasPrefix("mmol") { mgdl *= 18.0182 }
            readings.append(ShareGlucoseData(sgv: Int(mgdl.rounded()), date: date, direction: nil))
        }
        return readings.sorted { $0.date < $1.date }
    }
}
