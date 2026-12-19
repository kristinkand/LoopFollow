// LoopFollow
// TrioChristmas.swift

import SwiftUI

// The Christmas look of the Trio-style Home screen, as Trio has it (c339): from 1 December to 6 January
// the glucose bubble is a Christmas tree in the glucose's color, and snow falls behind the screen.
// Settings > General > Christmas Look.

/// Whether the Christmas look is in season: 1 December to 6 January.
enum ChristmasSeason {
    static func isNow(_ date: Date = Date()) -> Bool {
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        return parts.month == 12 || (parts.month == 1 && (parts.day ?? 99) <= 6)
    }
}

/// Three tiers, a trunk, a star and twinkling lights, in the glucose's color. Decorative only.
struct ChristmasTreeView: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private static let lights: [(x: CGFloat, y: CGFloat, color: Color)] = [
        (0.50, 0.28, .red), (0.40, 0.40, .yellow), (0.62, 0.43, .blue),
        (0.30, 0.60, .yellow), (0.52, 0.63, .red), (0.72, 0.66, .yellow),
        (0.22, 0.84, .blue), (0.42, 0.86, .yellow), (0.62, 0.85, .red), (0.80, 0.83, .blue),
    ]

    var body: some View {
        ZStack {
            // trunk
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(red: 0.45, green: 0.28, blue: 0.15))
                .frame(width: 18, height: 16)
                .offset(y: 62)
            ChristmasTreeShape()
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.85), color],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(ChristmasTreeShape().stroke(Color.black.opacity(colorScheme == .dark ? 0.4 : 0.2), lineWidth: 1))
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.6 : 0.25), radius: 4)
                .frame(width: 124, height: 118)
                .offset(y: 2)
                .overlay {
                    if reduceMotion {
                        lightsLayer(phase: 0)
                    } else {
                        TimelineView(.periodic(from: .now, by: 0.7)) { context in
                            lightsLayer(phase: Int(context.date.timeIntervalSinceReferenceDate / 0.7))
                        }
                    }
                }
            Image(systemName: "star.fill")
                .font(.system(size: 18))
                .foregroundStyle(Color.yellow)
                .shadow(color: Color.yellow.opacity(0.8), radius: 4)
                .offset(y: -62)
        }
        .frame(width: 130, height: 140)
        .accessibilityHidden(true)
    }

    private func lightsLayer(phase: Int) -> some View {
        GeometryReader { geo in
            ForEach(Self.lights.indices, id: \.self) { i in
                let light = Self.lights[i]
                let on = reduceMotion || (i + phase) % 3 != 0
                Circle()
                    .fill(light.color)
                    .frame(width: 6, height: 6)
                    .opacity(on ? 1 : 0.25)
                    .shadow(color: light.color.opacity(on ? 0.9 : 0), radius: 3)
                    .position(x: geo.size.width * light.x, y: geo.size.height * light.y)
            }
        }
    }
}

/// Three stacked triangles, widest at the bottom.
struct ChristmasTreeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height, x = rect.midX
        // (top, bottom, half width at the bottom) of each tier, as fractions
        let tiers: [(CGFloat, CGFloat, CGFloat)] = [(0.0, 0.42, 0.26), (0.20, 0.70, 0.38), (0.42, 1.0, 0.5)]
        for (top, bottom, half) in tiers {
            path.move(to: CGPoint(x: x, y: rect.minY + h * top))
            path.addLine(to: CGPoint(x: x + w * half, y: rect.minY + h * bottom))
            path.addLine(to: CGPoint(x: x - w * half, y: rect.minY + h * bottom))
            path.closeSubpath()
        }
        return path
    }
}

/// Snow falling behind the Home screen: about 60 flakes drawn in one Canvas, 30 frames a second while it shows.
/// None with Reduce Motion on. Decorative only, never takes a touch.
struct SnowfallView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private struct Flake {
        let x: Double // 0...1 of the width
        let speed: Double // screen heights per second
        let size: Double
        let sway: Double // points
        let phase: Double
        let start: Double // 0...1 of the fall
        let star: Bool
    }

    private static let flakes: [Flake] = {
        var generator = SystemRandomNumberGenerator()
        return (0 ..< 60).map { _ in
            let size = Double.random(in: 2 ... 6, using: &generator)
            return Flake(
                x: Double.random(in: 0 ... 1, using: &generator),
                speed: 0.03 + size * 0.012,
                size: size,
                sway: Double.random(in: 6 ... 22, using: &generator),
                phase: Double.random(in: 0 ... (2 * .pi), using: &generator),
                start: Double.random(in: 0 ... 1, using: &generator),
                star: size > 4.8
            )
        }
    }()

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { context, canvasSize in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let flakeColor = colorScheme == .dark ? Color.white.opacity(0.75) : Color(red: 0.55, green: 0.68, blue: 0.85)
                        .opacity(0.7)
                    let star = context.resolve(Text("❄").font(.system(size: 13)).foregroundColor(flakeColor))
                    for flake in Self.flakes {
                        let fall = (flake.start + t * flake.speed).truncatingRemainder(dividingBy: 1.1) - 0.05
                        let y = fall * canvasSize.height
                        let x = flake.x * canvasSize.width + sin(t * 0.8 + flake.phase) * flake.sway
                        if flake.star {
                            context.draw(star, at: CGPoint(x: x, y: y))
                        } else {
                            let rect = CGRect(x: x, y: y, width: flake.size, height: flake.size)
                            context.fill(Path(ellipseIn: rect), with: .color(flakeColor))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
