import WidgetKit
import SwiftUI

// NOTE: This file belongs to the VoltWidget extension target.
// It also needs SharedBatteryState.swift in its target membership.

@main
struct VoltBatteryWidgetBundle: WidgetBundle {
    var body: some Widget {
        VoltBatteryWidget()
    }
}

// MARK: - Timeline

struct BatteryEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedBattery.Snapshot?

    static let placeholder = BatteryEntry(
        date: .now,
        snapshot: SharedBattery.Snapshot(
            level: 76, status: "Recharging", trendPerHour: 5.0,
            isHome: true, updatedAt: .now
        )
    )
}

struct BatteryProvider: TimelineProvider {
    func placeholder(in context: Context) -> BatteryEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (BatteryEntry) -> Void) {
        completion(context.isPreview ? .placeholder : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BatteryEntry>) -> Void) {
        // Single entry: the app pushes a reload whenever level/status changes.
        // Hourly policy just re-renders so the staleness label stays honest
        // when the app hasn't been opened in a while.
        let timeline = Timeline(
            entries: [currentEntry()],
            policy: .after(Date().addingTimeInterval(3600))
        )
        completion(timeline)
    }

    private func currentEntry() -> BatteryEntry {
        BatteryEntry(date: .now, snapshot: SharedBattery.load())
    }
}

// MARK: - Widget

struct VoltBatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "VoltBatteryWidget", provider: BatteryProvider()) { entry in
            VoltWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Social Battery")
        .description("Your social energy at a glance.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct VoltWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BatteryEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            circularView
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            rectangularView
                .containerBackground(for: .widget) { Color.clear }
        default:
            smallView
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.08, blue: 0.13),
                                 Color(red: 0.05, green: 0.05, blue: 0.09)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
        }
    }

    // MARK: Home screen (systemSmall)

    private var smallView: some View {
        Group {
            if let s = entry.snapshot {
                VStack(spacing: 7) {
                    MiniBattery(level: s.level, color: levelColor(s.level))
                        .frame(width: 34, height: 58)

                    Text("\(Int(s.level.rounded()))%")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)

                    HStack(spacing: 3) {
                        Image(systemName: s.trendPerHour >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(s.trendPerHour >= 0 ? .green : .orange)
                        Text(s.status)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }

                    if isStale(s) {
                        Text(s.updatedAt, style: .relative)
                            .font(.system(size: 9))
                            .foregroundColor(.white.opacity(0.35))
                    }
                }
            } else {
                emptyState
            }
        }
    }

    // MARK: Lock screen

    private var circularView: some View {
        Group {
            if let s = entry.snapshot {
                Gauge(value: s.level, in: 0...100) {
                    Image(systemName: "bolt.fill")
                } currentValueLabel: {
                    Text("\(Int(s.level.rounded()))")
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                Image(systemName: "bolt.slash")
            }
        }
    }

    private var rectangularView: some View {
        Group {
            if let s = entry.snapshot {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11))
                        Text("\(Int(s.level.rounded()))%")
                            .font(.headline)
                    }
                    Text(s.status)
                        .font(.caption2)
                        .opacity(0.8)
                    if isStale(s) {
                        Text(s.updatedAt, style: .relative)
                            .font(.caption2)
                            .opacity(0.5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Open Volt to start tracking")
                    .font(.caption2)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "bolt.heart.fill")
                .font(.system(size: 28))
                .foregroundColor(.green)
            Text("Open Volt to start tracking")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .padding(8)
    }

    // MARK: Helpers

    // Same thresholds as BatteryColorLevel in the app
    private func levelColor(_ level: Double) -> Color {
        if level > 60 { return .green }
        if level > 20 { return .yellow }
        return .red
    }

    private func isStale(_ s: SharedBattery.Snapshot) -> Bool {
        Date().timeIntervalSince(s.updatedAt) > 15 * 60
    }
}

// MARK: - Mini battery graphic (static — widgets can't run animations)

private struct MiniBattery: View {
    let level: Double
    let color: Color

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 7)
                .stroke(Color.gray.opacity(0.55), lineWidth: 2)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.gray.opacity(0.55))
                        .frame(width: 12, height: 3)
                        .offset(y: -2.5)
                }

            StaticWaveFill(percent: level / 100.0)
                .fill(LinearGradient(
                    colors: [color.opacity(0.55), color],
                    startPoint: .top, endPoint: .bottom
                ))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .padding(2)
        }
    }
}

// One frozen sine crest standing in for the app's animated wave
private struct StaticWaveFill: Shape {
    var percent: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let surfaceY = rect.height * (1 - percent)
        let amplitude = rect.height * 0.03

        p.move(to: CGPoint(x: 0, y: surfaceY))
        for x in stride(from: CGFloat(0), through: rect.width, by: 1) {
            let sine = sin(x / rect.width * 2 * .pi)
            p.addLine(to: CGPoint(x: x, y: surfaceY + amplitude * sine))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}

#Preview(as: .systemSmall) {
    VoltBatteryWidget()
} timeline: {
    BatteryEntry.placeholder
}
