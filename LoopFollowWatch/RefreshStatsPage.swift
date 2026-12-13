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
