import SwiftUI
import Charts

struct HistoryView: View {
    @ObservedObject var viewModel: BatteryViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var checkIns: [CheckIn] = []

    private let background = Color(red: 0.06, green: 0.06, blue: 0.10)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    batterySection
                    checkInChartSection
                    recentListSection
                }
                .padding(20)
            }
            .background(background)
            .navigationTitle("Energy History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { checkIns = viewModel.recentCheckIns() }
    }

    // MARK: - Battery sparkline (this session)

    private var batterySection: some View {
        card {
            sectionHeader("Battery — this session", icon: "battery.75percent")

            if viewModel.levelHistory.count > 1 {
                Chart(viewModel.levelHistory) { sample in
                    AreaMark(
                        x: .value("Time", sample.date),
                        y: .value("Level", sample.level)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(colors: [.green.opacity(0.35), .green.opacity(0.02)],
                                       startPoint: .top, endPoint: .bottom)
                    )

                    LineMark(
                        x: .value("Time", sample.date),
                        y: .value("Level", sample.level)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(.green)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { _ in
                        AxisGridLine().foregroundStyle(.white.opacity(0.08))
                        AxisValueLabel().foregroundStyle(.white.opacity(0.4))
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel(format: .dateTime.hour().minute())
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
                .frame(height: 130)
            } else {
                emptyHint("The battery curve builds while Volt is open.")
            }
        }
    }

    // MARK: - Check-in chart (7 days)

    private var weekCheckIns: [CheckIn] {
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        return checkIns.filter { $0.timestamp > weekAgo }.sorted { $0.timestamp < $1.timestamp }
    }

    private var checkInChartSection: some View {
        card {
            sectionHeader("Check-ins — last 7 days", icon: "face.smiling")

            if weekCheckIns.count > 0 {
                Chart(weekCheckIns) { entry in
                    LineMark(
                        x: .value("Time", entry.timestamp),
                        y: .value("Energy", entry.energy)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(.cyan.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))

                    PointMark(
                        x: .value("Time", entry.timestamp),
                        y: .value("Energy", entry.energy)
                    )
                    .foregroundStyle(energyColor(entry.energy))
                    .symbolSize(90)
                }
                .chartYScale(domain: 0.5...5.5)
                .chartYAxis {
                    AxisMarks(values: [1, 2, 3, 4, 5]) { value in
                        AxisValueLabel {
                            if let energy = value.as(Int.self) {
                                Text(CheckIn.emoji(for: energy)).font(.system(size: 12))
                            }
                        }
                        AxisGridLine().foregroundStyle(.white.opacity(0.06))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
                .frame(height: 150)
            } else {
                emptyHint("No check-ins yet this week. Log how you feel from the main screen.")
            }
        }
    }

    // MARK: - Recent list

    private var recentListSection: some View {
        card {
            sectionHeader("Recent check-ins", icon: "clock.arrow.circlepath")

            if checkIns.isEmpty {
                emptyHint("Your check-ins will appear here.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(checkIns.prefix(15).enumerated()), id: \.element.id) { index, entry in
                        if index > 0 {
                            Divider().background(Color.white.opacity(0.06))
                        }
                        checkInRow(entry)
                    }
                }
            }
        }
    }

    private func checkInRow(_ entry: CheckIn) -> some View {
        HStack(spacing: 12) {
            Text(CheckIn.emoji(for: entry.energy))
                .font(.system(size: 26))

            VStack(alignment: .leading, spacing: 2) {
                Text(CheckIn.label(for: entry.energy))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                if let raw = entry.context,
                   let ctx = CheckInContext(rawValue: raw) {
                    Text(ctx.displayName)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.5))
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.timestamp, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.5))
                HStack(spacing: 6) {
                    Image(systemName: entry.isHome ? "house.fill" : "location.fill")
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.35))
                    if entry.deviceCount > 0 {
                        Label("\(entry.deviceCount)", systemImage: "dot.radiowaves.left.and.right")
                            .font(.system(size: 9))
                            .foregroundColor(.white.opacity(0.35))
                    }
                }
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: - Building blocks

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1)
                )
        )
    }

    private func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundColor(.white.opacity(0.55))
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundColor(.white.opacity(0.4))
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 20)
    }

    private func energyColor(_ energy: Int) -> Color {
        switch energy {
        case 1:  return .red
        case 2:  return .orange
        case 3:  return .yellow
        case 4:  return .green
        default: return .mint
        }
    }
}

#Preview {
    HistoryView(viewModel: BatteryViewModel())
}
