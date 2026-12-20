// LoopFollow
// TrioStyleHomeView.swift

import HealthKit
import SwiftUI

/// The main screen laid out like Trio's Home screen (Settings > General > Trio-Style Home Screen):
/// pump panel, glucose bubble and loop status and device batteries at the top, IOB, COB and basal under it, the chart,
/// and at the bottom the running override or temp target and the Time in Range band.
/// It shows the same values as the classic layout, from the same sources.
struct TrioStyleHomeView: View {
    let chartModel: BGChartModel
    @ObservedObject var infoManager: InfoManager
    @ObservedObject var statsModel: StatsDisplayModel

    @ObservedObject var showStats = Storage.shared.showStats
    @ObservedObject var christmasLook = Storage.shared.christmasLook

    var onRefresh: (() -> Void)?
    var onStatsTap: (() -> Void)?
    var onHubBannerTap: (() -> Void)?

    var body: some View {
        // the season is checked each minute, so the look comes and goes on its own
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(christmas: christmasLook.value && ChristmasSeason.isNow(context.date))
        }
    }

    private func content(christmas: Bool) -> some View {
        VStack(spacing: 0) {
            HubStatusBanner { onHubBannerTap?() }

            ScrollView {
                header(christmas: christmas)
                    .frame(height: TrioHomeLayout.headerHeight)
            }
            .frame(height: TrioHomeLayout.headerHeight)
            .refreshable { onRefresh?() }

            TrioMealPanel(infoManager: infoManager)
                .frame(height: TrioHomeLayout.mealSlotHeight)

            BGChartView(model: chartModel, config: .main)
                .padding(.horizontal, 4)

            VStack(spacing: TrioHomeLayout.bottomZonePadding) {
                TrioAdjustmentPanel()
                    .frame(height: TrioHomeLayout.bottomPanelHeight)

                if showStats.value {
                    TIRBandView(model: statsModel, onTap: onStatsTap)
                        .padding(.horizontal, 10)
                }
            }
            .padding(.vertical, TrioHomeLayout.bottomZonePadding)
        }
        .background {
            if christmas {
                SnowfallView()
                    .ignoresSafeArea()
            }
        }
    }

    private func header(christmas: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            TrioPumpPanel(infoManager: infoManager)
                .frame(maxWidth: .infinity, alignment: .leading)

            TrioGlucoseBubble(christmas: christmas)
                .frame(width: 130)

            TrioLoopPanel(infoManager: infoManager)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
    }
}

/// Zone heights as Trio's `HomeLayout`.
enum TrioHomeLayout {
    static let headerHeight: CGFloat = 172
    static let mealSlotHeight: CGFloat = 44
    static let bottomPanelHeight: CGFloat = 60
    static let bottomZonePadding: CGFloat = 10
}

/// Trio's colors, from its asset catalog.
enum TrioHomeColors {
    static let loopGreen = Color(red: 0.435, green: 0.812, blue: 0.592)
    static let loopYellow = Color(red: 1.0, green: 0.757, blue: 0.271)
    static let loopRed = Color(red: 0.922, green: 0.341, blue: 0.341)
    static let insulin = Color(red: 0.118, green: 0.588, blue: 0.988)
    static let arrow = Color(red: 0.262745098, green: 0.7333333333, blue: 0.9137254902)
    static let darkBlue = Color(red: 0.039, green: 0.133, blue: 0.216)

    /// The bubble's fill: white in light mode, Trio's dark chart color in dark mode.
    static let bubbleFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)
            : UIColor.white
    })

    static let ringGradient = AngularGradient(colors: [
        Color(red: 0.7215686275, green: 0.3411764706, blue: 1),
        Color(red: 0.6235294118, green: 0.4235294118, blue: 0.9803921569),
        Color(red: 0.4862745098, green: 0.5450980392, blue: 0.9529411765),
        Color(red: 0.3411764706, green: 0.6666666667, blue: 0.9254901961),
        Color(red: 0.262745098, green: 0.7333333333, blue: 0.9137254902),
        Color(red: 0.7215686275, green: 0.3411764706, blue: 1),
    ], center: .center, startAngle: .degrees(270), endAngle: .degrees(-90))
}

// MARK: - Glucose bubble

/// Trio's glucose bubble: the value and its age and change inside a ring, the trend arrow
/// turning around it.
struct TrioGlucoseBubble: View {
    @ObservedObject var bgText = Observable.shared.bgText
    @ObservedObject var bgTextColor = Observable.shared.bgTextColor
    @ObservedObject var bgStale = Observable.shared.bgStale
    @ObservedObject var directionText = Observable.shared.directionText
    @ObservedObject var deltaText = Observable.shared.deltaText
    @ObservedObject var minAgoText = Observable.shared.minAgoText
    @ObservedObject var retro = RetroSelection.shared
    @ObservedObject var bg = Observable.shared.bg
    @ObservedObject var lowLine = Storage.shared.lowLine
    @ObservedObject var highLine = Storage.shared.highLine

    /// Christmas look: the bubble is a tree in the glucose's color (the trend arrow stays).
    var christmas: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    /// The tree's color, as Trio's: green in range, red below it, yellow above it, grey without a reading.
    /// From the glucose itself, live or scrubbed: the BG text's color is white or black with "Color BG Text"
    /// off, and so was the tree, with the white value and time on it unreadable (a scrubbed reading's color
    /// is that too).
    private func treeColor(mgdl: Int?) -> Color {
        guard let mgdl else { return .gray }
        if Double(mgdl) <= lowLine.value { return TrioHomeColors.loopRed }
        if Double(mgdl) >= highLine.value { return TrioHomeColors.loopYellow }
        return Color(red: 0.13, green: 0.55, blue: 0.27)
    }

    /// LoopFollow's arrow text, as `MainViewController.bgDirectionGraphic` writes it.
    static func rotation(for arrow: String) -> Double? {
        switch arrow.replacingOccurrences(of: "\u{FE0E}", with: "") {
        case "↑", "↑↑": return -90
        case "↗": return -45
        case "→": return 0
        case "↘": return 45
        case "↓", "↓↓": return 90
        default: return nil
        }
    }

    static func cutouts(for arrow: String) -> Int {
        arrow == "↑↑" || arrow == "↓↓" ? 1 : 0
    }

    var body: some View {
        let snapshot = retro.snapshot
        let arrow = snapshot?.directionText ?? directionText.value
        let rotation = Self.rotation(for: arrow)
        let isStale = snapshot == nil && bgStale.value
        let tree = treeColor(mgdl: snapshot.map { $0.mgdl } ?? (isStale ? nil : bg.value))

        ZStack {
            Circle()
                .fill(christmas ? tree : TrioHomeColors.arrow)
                .frame(width: 124, height: 124)
                .blur(radius: 24)
                .opacity(colorScheme == .dark ? 0.32 : 0.20)

            if christmas {
                ChristmasTreeView(color: tree)
                if let rotation, !isStale {
                    TrioTrendArrow(cutouts: Self.cutouts(for: arrow))
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.75 : 0.33), radius: 3)
                        .rotationEffect(.degrees(rotation))
                        .animation(.default, value: rotation)
                }
            } else {
                ZStack {
                    Group {
                        ring
                        if let rotation, !isStale {
                            TrioTrendArrow(cutouts: Self.cutouts(for: arrow))
                                .rotationEffect(.degrees(rotation))
                        }
                    }
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.75 : 0.33), radius: colorScheme == .dark ? 5 : 3)
                    ring
                }
                .animation(.default, value: rotation)
            }

            VStack(spacing: 2) {
                if isStale {
                    Text("– –")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                } else {
                    Text(snapshot?.bgText ?? bgText.value)
                        .font(.system(size: christmas ? 34 : 40, weight: .bold, design: .rounded))
                        .foregroundStyle(christmas ? Color.white : (snapshot?.bgColor ?? bgTextColor.value))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: 110)
                }
                HStack(spacing: 6) {
                    Text(snapshot?.timeText ?? Self.shortAge(minAgoText.value))
                    Text(snapshot?.deltaText ?? deltaText.value)
                }
                .font(christmas ? .caption : .callout).fontWeight(.bold).fontDesign(.rounded)
                .foregroundStyle(
                    christmas ? Color.white : (colorScheme == .dark ? Color.white.opacity(0.9) : Color.secondary)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: christmas ? 80 : 110)
            }
            // on the tree the value is white, the tree carries the color
            .shadow(color: christmas ? Color.black.opacity(0.6) : .clear, radius: christmas ? 2 : 0)
            .offset(y: christmas ? 8 : 0)
        }
        .scaleEffect(0.9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Glucose \(snapshot?.bgText ?? bgText.value), \(snapshot?.deltaText ?? deltaText.value), \(minAgoText.value)"))
    }

    private var ring: some View {
        Circle()
            .stroke(TrioHomeColors.ringGradient, lineWidth: 6)
            .background(Circle().fill(TrioHomeColors.bubbleFill))
            .frame(width: 130, height: 130)
    }

    /// "3 min ago" as Trio writes it under the value: "3m".
    static func shortAge(_ text: String) -> String {
        let parts = text.split(separator: " ")
        guard let first = parts.first, Int(first) != nil, parts.count > 1, parts[1].hasPrefix("min") else { return text }
        return "\(first)m"
    }
}

/// The arrow on the ring, pointing right before it's turned: Trio's `TriangleShape`.
struct TrioTrendArrow: View {
    var cutouts: Int = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TrioTriangle()
            .fill(TrioHomeColors.arrow)
            .overlay {
                if cutouts > 0 {
                    TrioTriangle()
                        .fill(colorScheme == .dark ? TrioHomeColors.darkBlue : Color(.systemGray6))
                        .scaleEffect(0.45)
                        .offset(y: 4)
                }
            }
            // two thirds of Trio's 35 points, its base still on the ring
            .frame(width: 23, height: 23)
            .rotationEffect(.degrees(90))
            .offset(x: 79)
    }
}

/// A triangle pointing up, its base at the bottom of the frame.
struct TrioTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Pump panel (left)

/// Trio's pump panel: reservoir in a capsule, the pod's or cannula's age and the sensor's age, each when
/// switched on in Settings > Information Display.
struct TrioPumpPanel: View {
    @ObservedObject var infoManager: InfoManager
    @ObservedObject var infoDisplayItems = Storage.shared.infoDisplayItems

    /// The row's value, when it is switched on in Settings > Information Display and has one.
    private func value(_ type: InfoType) -> String? {
        guard infoDisplayItems.value.isVisible(type) else { return nil }
        let index = type.rawValue
        guard index < infoManager.tableData.count else { return nil }
        let text = infoManager.tableData[index].value
        return text.isEmpty ? nil : text
    }

    private func number(_ type: InfoType) -> Double? {
        let index = type.rawValue
        guard index < infoManager.tableData.count else { return nil }
        return infoManager.tableData[index].numericValue
    }

    private var reservoirColor: Color {
        guard let units = number(.pump) else { return .primary }
        if units <= 10 { return TrioHomeColors.loopRed }
        if units <= 20 { return TrioHomeColors.loopYellow }
        return TrioHomeColors.insulin
    }

    var body: some View {
        // up to four rows (reservoir, watch mode, cannula and sensor age) within the header's 172 points
        VStack(alignment: .leading, spacing: 14) {
            if let reservoir = value(.pump) {
                HStack {
                    Image(systemName: "cross.vial.fill")
                    Text(reservoir)
                }
                .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .foregroundStyle(reservoirColor)
                .overlay(Capsule().stroke(reservoirColor.opacity(0.4), lineWidth: 2))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Reservoir \(reservoir)"))
            }

            // as Trio's pump panel while the watch has the pump: "since" the watch took it
            if let since = value(.untethered) {
                HStack {
                    Image(systemName: "applewatch")
                    Text(since)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Watch mode \(since)"))
            }

            if let age = value(.cage) {
                HStack {
                    Image(systemName: "hourglass")
                    Text(age)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                .padding(.leading, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Cannula age \(age)"))
            }

            if let sensorAge = value(.sage) {
                HStack {
                    Image(systemName: "sensor.tag.radiowaves.forward.fill")
                    Text(sensorAge)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                .padding(.leading, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Sensor age \(sensorAge)"))
            }
        }
    }
}

// MARK: - Loop panel (right)

/// Trio's loop status: a ring and the time since the last loop, green, yellow or red by its age,
/// and the iPhone's and watch's batteries under it.
struct TrioLoopPanel: View {
    @ObservedObject var infoManager: InfoManager
    @ObservedObject var lastLoopTime = Observable.shared.alertLastLoopTime
    @ObservedObject var isNotLooping = Observable.shared.isNotLooping

    /// Trio's `LoopView`: green up to 5 minutes after the loop (plus 30 s lag), yellow to 10, red after.
    static func color(secondsSinceLoop: TimeInterval?, notLooping: Bool) -> Color {
        guard let seconds = secondsSinceLoop else { return .secondary }
        if notLooping { return TrioHomeColors.loopRed }
        let delta = seconds - 30
        if delta <= 5 * 60 { return TrioHomeColors.loopGreen }
        if delta <= 10 * 60 { return TrioHomeColors.loopYellow }
        return TrioHomeColors.loopRed
    }

    /// Trio's watch mode is running (the Watch Mode row has a value), whether or not that row is shown.
    private var inWatchMode: Bool {
        let index = InfoType.untethered.rawValue
        return index < infoManager.tableData.count && !infoManager.tableData[index].value.isEmpty
    }

    static func ageText(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds < 24 * 3600 else { return "--" }
        let minutes = Int(max(seconds, 0) / 60)
        if minutes < 1 { return "< 1m" }
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    var body: some View {
        VStack(alignment: .center, spacing: 20) {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let seconds = lastLoopTime.value.map { context.date.timeIntervalSince1970 - $0 }
                let color = Self.color(secondsSinceLoop: seconds, notLooping: isNotLooping.value)
                HStack(alignment: .center) {
                    // as Trio's loop status in watch mode: the watch in place of the ring
                    Image(systemName: inWatchMode ? "applewatch" : "circle")
                    Text(isNotLooping.value ? "Not looping" : Self.ageText(seconds))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                .foregroundColor(color)
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .overlay(Capsule().stroke(color.opacity(0.4), lineWidth: 2))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(
                    (inWatchMode ? "Watch mode, " : "")
                        + (isNotLooping.value ? "Not looping" : "Last loop \(Self.ageText(seconds)) ago")
                ))
            }

            TrioDeviceBatteries(infoManager: infoManager)
        }
    }
}

/// The looping iPhone's and the Apple Watch's batteries, as Nightscout has them: green, yellow from
/// 30 % and red from 15 %, with a bolt while charging. Only those Nightscout reports and Settings >
/// Information Display has switched on.
struct TrioDeviceBatteries: View {
    @ObservedObject var infoManager: InfoManager
    @ObservedObject var infoDisplayItems = Storage.shared.infoDisplayItems

    private struct Battery: Identifiable {
        let id: String
        let symbol: String
        let label: String
        let percent: Double?
        let text: String
        let charging: Bool
    }

    private var batteries: [Battery] {
        [(InfoType.battery, "iphone", "iPhone"), (InfoType.watchBattery, "applewatch", "Apple Watch")]
            .compactMap { type, symbol, label in
                guard infoDisplayItems.value.isVisible(type) else { return nil }
                let index = type.rawValue
                guard index < infoManager.tableData.count else { return nil }
                let row = infoManager.tableData[index]
                guard !row.value.isEmpty else { return nil }
                let charging = row.value.contains("⚡")
                let text = row.value.replacingOccurrences(of: "⚡️", with: "").replacingOccurrences(of: "⚡", with: "")
                    .trimmingCharacters(in: .whitespaces)
                return Battery(id: label, symbol: symbol, label: label, percent: row.numericValue, text: text, charging: charging)
            }
    }

    private static func color(_ percent: Double?) -> Color {
        guard let percent else { return .secondary }
        if percent <= 15 { return TrioHomeColors.loopRed }
        if percent <= 30 { return TrioHomeColors.loopYellow }
        return TrioHomeColors.loopGreen
    }

    var body: some View {
        if !batteries.isEmpty {
            HStack(spacing: 10) {
                ForEach(batteries) { battery in
                    HStack(spacing: 3) {
                        Image(systemName: battery.symbol)
                            .foregroundStyle(Self.color(battery.percent))
                        if battery.charging {
                            Image(systemName: "bolt.fill")
                                .font(.caption2)
                                .foregroundStyle(TrioHomeColors.loopYellow)
                        }
                        Text(battery.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(battery.label) battery \(battery.text)\(battery.charging ? ", charging" : "")"))
                }
            }
            .font(.footnote).fontWeight(.bold).fontDesign(.rounded)
        }
    }
}

// MARK: - Meal panel

/// Trio's row under the header: IOB on the left, COB in the middle, here the basal rate on the right, each
/// when switched on in Settings > Information Display.
struct TrioMealPanel: View {
    @ObservedObject var infoManager: InfoManager
    @ObservedObject var infoDisplayItems = Storage.shared.infoDisplayItems

    /// The row's value, when it is switched on in Settings > Information Display and has one.
    private func value(_ type: InfoType) -> String? {
        guard infoDisplayItems.value.isVisible(type) else { return nil }
        let index = type.rawValue
        guard index < infoManager.tableData.count else { return nil }
        let text = infoManager.tableData[index].value
        return text.isEmpty ? nil : text
    }

    var body: some View {
        ZStack {
            // as Trio: the carb value on the row's midline, the icon hanging off it
            if let cob = value(.cob) {
                Text(cob + " g")
                    .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                    .overlay(alignment: .leading) {
                        Image(systemName: "fork.knife")
                            .font(.callout)
                            .foregroundColor(TrioHomeColors.loopYellow)
                            .alignmentGuide(.leading) { $0.width + 5 }
                            .accessibilityHidden(true)
                    }
                    .accessibilityLabel(Text("Carbs on board \(cob) g"))
            }

            row
        }
    }

    private var row: some View {
        HStack {
            if let iob = value(.iob) {
                HStack {
                    Image(systemName: "syringe.fill")
                        .foregroundColor(TrioHomeColors.insulin)
                    Text(iob + " U")
                        .fontWeight(.bold).fontDesign(.rounded)
                }
                .font(.callout)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Insulin on board \(iob) U"))
            }

            Spacer()

            if let basal = value(.basal) {
                HStack {
                    Image(systemName: "chart.bar.xaxis")
                        .foregroundColor(TrioHomeColors.insulin)
                    Text(basal + " U/h")
                        .fontWeight(.bold).fontDesign(.rounded)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.callout)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Basal \(basal) units per hour"))
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - Adjustment panel

/// Trio's adjustment panel: the running override (purple) and temp target (green), or
/// "No Active Adjustment".
struct TrioAdjustmentPanel: View {
    @ObservedObject var override = Observable.shared.override
    @ObservedObject var overrideEndAt = Observable.shared.overrideEndAt
    @ObservedObject var tempTarget = Observable.shared.tempTarget
    @ObservedObject var tempTargetEndAt = Observable.shared.tempTargetEndAt

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private func until(_ end: TimeInterval?) -> String {
        guard let end else { return String(localized: "Until stopped") }
        return String(localized: "Until \(Self.timeFormatter.string(from: Date(timeIntervalSince1970: end)))")
    }

    private var tint: Color? {
        if override.value != nil { return .purple }
        if tempTarget.value != nil { return TrioHomeColors.loopGreen }
        return nil
    }

    var body: some View {
        HStack(spacing: 10) {
            if let name = override.value {
                icon("clock.arrow.2.circlepath", tint: .purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.subheadline).fontWeight(.semibold).lineLimit(1)
                    Text(until(overrideEndAt.value)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let target = tempTarget.value {
                icon("target", tint: TrioHomeColors.loopGreen)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Temp Target \(Localizer.formatQuantity(target))")
                        .font(.subheadline).fontWeight(.semibold).lineLimit(1)
                    Text(until(tempTargetEndAt.value)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if override.value == nil, tempTarget.value == nil {
                icon("slider.horizontal.2.gobackward", tint: .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("No Active Adjustment")
                        .font(.subheadline).fontWeight(.medium)
                        .foregroundStyle(.secondary)
                    Text("Profile at 100 %")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .trioGlassPanel(tint: tint)
        .padding(.horizontal, 10)
    }

    private func icon(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(Circle().fill(tint.opacity(0.18)))
            .accessibilityHidden(true)
    }
}

// MARK: - Glass panel

/// Trio's `glassPanel`: Liquid Glass on iOS 26, a material panel before; opaque with Reduce
/// Transparency or Increase Contrast.
private struct TrioGlassPanel: ViewModifier {
    var tint: Color?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    func body(content: Content) -> some View {
        let strokeOpacity = tint == nil ? 0.08 : 0.30
        if reduceTransparency || contrast == .increased {
            content.background(
                shape.fill(Color(.secondarySystemBackground))
                    .overlay(shape.fill((tint ?? .clear).opacity(0.18)))
                    .overlay(shape.strokeBorder((tint ?? .primary).opacity(0.6), lineWidth: 1.5))
            )
        } else if #available(iOS 26.0, *) {
            content
                .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.12)) } ?? .regular,
                             in: .rect(cornerRadius: 26, style: .continuous))
                .overlay(shape.strokeBorder((tint ?? .primary).opacity(strokeOpacity * 0.6), lineWidth: 1))
        } else {
            content.background(
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill((tint ?? .clear).opacity(0.12)))
                    .overlay(shape.strokeBorder((tint ?? .primary).opacity(strokeOpacity), lineWidth: 1))
            )
        }
    }
}

extension View {
    func trioGlassPanel(tint: Color? = nil) -> some View {
        modifier(TrioGlassPanel(tint: tint))
    }
}
