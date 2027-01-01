// LoopFollow
// RefreshStatsPage.swift

import SwiftUI

/// How fresh the BG complication's reading was, from its own record of each redraw
/// (`ComplicationStats`): over the last 24 hours, and its day and night parts.
struct RefreshStatsPage: View {
    @EnvironmentObject private var session: WatchSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let reloads = ComplicationStats.load()
            let end = context.date
            let start = end.addingTimeInterval(-24 * 3600)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    latestRedraws(reloads, now: end)
                    if let all = ComplicationStats.summary(reloads, from: start, to: end) {
                        section("Last 24 h", all, showsSources: true)
                        if let day = ComplicationStats.summary(reloads, from: start, to: end, include: { !ComplicationStats.isNight($0) }) {
                            section("Day (6–22)", day, showsSources: false)
                        }
                        if let night = ComplicationStats.summary(reloads, from: start, to: end, include: { ComplicationStats.isNight($0) }) {
                            section("Night (22–6)", night, showsSources: false)
                        }
                    } else {
                        Text("No data yet. The complication records each redraw from this version on; check again in a few hours.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if let contact = session.state?.contactStats {
                        contactSection(contact)
                    }
                }
                // Keeps the values clear of the page indicator.
                .padding(.trailing, 10)
            }
        }
        .navigationTitle("Complication")
    }

    @ViewBuilder
    private func section(_ title: String, _ summary: ComplicationStats.Summary, showsSources: Bool) -> some View {
        Text(title)
            .font(.headline)
        if summary.minutes < 24 * 60 {
            Text("Recorded for \(Self.duration(summary.minutes))")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        row("Average age", String(format: "%.1f min", summary.averageAgeMinutes))
        row("Under 10 min", "\(Int((summary.freshShare * 100).rounded())) %")
        row("Longest over 10 min", Self.duration(summary.longestStaleMinutes))
        if showsSources {
            Text("New readings from")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            row("iPhone", "\(summary.newReadings[.phone] ?? 0)")
            row("Watch app", "\(summary.newReadings[.watchApp] ?? 0)")
            row("Complication", "\(summary.newReadings[.complication] ?? 0)")
        }
        Divider()
    }

    /// The BG contact the phone redraws in LF Hub mode: its age when saved on the phone. The watch
    /// face shows it once the contact has synced, which no app can see.
    @ViewBuilder
    private func contactSection(_ stats: ComplicationStats.ContactStats) -> some View {
        Text("Contact Image")
            .font(.headline)
            .padding(.top, 4)
        Text("As saved on the iPhone; the watch face shows it once the contact has synced.")
            .font(.caption2)
            .foregroundStyle(.secondary)
        if let all = stats.all {
            section("Last 24 h", all, showsSources: false)
        }
        if let day = stats.day {
            section("Day (6–22)", day, showsSources: false)
        }
        if let night = stats.night {
            section("Night (22–6)", night, showsSources: false)
        }
    }

    /// The complication's last redraws, newest first: when, the reading's time and where it came from.
    /// ↓ marks a redraw with an older reading than one drawn before it, which shouldn't happen. Below, any
    /// time the watch app stored an older reading than the stored one, with why.
    @ViewBuilder
    private func latestRedraws(_ reloads: [ComplicationStats.Reload], now: Date) -> some View {
        let recent = Array(reloads.suffix(10))
        if !recent.isEmpty {
            Text("Latest redraws")
                .font(.headline)
            Text("Time · reading · from")
                .font(.caption2)
                .foregroundStyle(.secondary)
            let newestBefore: [Date] = recent.indices.map { index in
                let earlier = reloads.prefix(reloads.count - recent.count + index)
                return earlier.map(\.readingAt).max() ?? .distantPast
            }
            ForEach(Array(recent.enumerated().reversed()), id: \.offset) { index, reload in
                let back = reload.readingAt < newestBefore[index]
                HStack(spacing: 4) {
                    Text(Self.clock(reload.at, seconds: true))
                    Text(Self.clock(reload.readingAt, seconds: false))
                        .foregroundStyle(back ? Color.orange : Color.primary)
                    Text(Self.short(reload.origin))
                        .foregroundStyle(.secondary)
                    if back {
                        Text("↓")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.footnote.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            let backs = ComplicationStats.loadStoreBacks().filter { now.timeIntervalSince($0.at) < 24 * 3600 }
            if !backs.isEmpty {
                Text("Older reading stored")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                ForEach(Array(backs.suffix(5).reversed().enumerated()), id: \.offset) { _, back in
                    Text("\(Self.clock(back.at, seconds: true)) \(Self.clock(back.newReadingAt, seconds: false)) over \(Self.clock(back.storedReadingAt, seconds: false)) · \(back.reason)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(2)
                }
            }
            Divider()
        }
    }

    private static func clock(_ date: Date, seconds: Bool) -> String {
        date.formatted(date: .omitted, time: seconds ? .standard : .shortened)
    }

    private static func short(_ origin: ComplicationStats.Origin) -> String {
        switch origin {
        case .phone: "iPhone"
        case .watchApp: "app"
        case .complication: "compl."
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private static func duration(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
