import SwiftUI

struct BatteryView: View {
    @StateObject private var viewModel = BatteryViewModel()
    @State private var waveOffset = Angle(degrees: 0)
    @State private var displayLevel: Double = 100.0
    @State private var addressInput = ""
    @State private var showSettings = false
    @State private var showCheckIn = false
    @State private var showHistory = false
    @State private var pulseOpacity: Double = 0
    @State private var batteryBounce = false
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            backgroundView

            GeometryReader { proxy in
                VStack(spacing: 0) {
                    headerView
                        .padding(.top, 8)

                    Spacer()

                    batteryContainer(proxy: proxy)

                    Spacer()

                    statusArea
                        .padding(.bottom, 14)

                    sensorChips
                        .padding(.bottom, 18)

                    checkInButton
                        .padding(.bottom, 40)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(viewModel: viewModel, addressInput: $addressInput)
        }
        .sheet(isPresented: $showCheckIn) {
            CheckInView(viewModel: viewModel)
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(viewModel: viewModel)
        }
        .sheet(isPresented: Binding(
            get: { !hasSeenOnboarding },
            set: { if !$0 { hasSeenOnboarding = true } }
        )) {
            OnboardingView { type, blend in
                viewModel.energyType = type
                viewModel.ambivertBlend = blend
                hasSeenOnboarding = true
            }
            .interactiveDismissDisabled()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: batteryBounce) { _, isPressed in isPressed }
    }

    // MARK: - Background

    // Ambient glow tracks battery health so the whole screen "feels" the level
    private var backgroundView: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.09)

            RadialGradient(
                colors: [batteryColor.opacity(0.14), .clear],
                center: .center,
                startRadius: 20,
                endRadius: 440
            )
            .animation(.easeInOut(duration: 1.5), value: viewModel.batteryColorLevel)
        }
        .ignoresSafeArea()
    }

    // MARK: - Header

    private var headerView: some View {
        ZStack {
            Text("VOLT")
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .tracking(5)
                .foregroundStyle(
                    LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.55)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .frame(maxWidth: .infinity)

            HStack {
                Button { showHistory = true } label: {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Energy history")
                .padding(.leading, 4)

                Spacer()

                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Settings")
                .padding(.trailing, 4)
            }
        }
    }

    // MARK: - Battery graphic

    private struct BatteryMetrics {
        let batteryH: CGFloat
        let batteryW: CGFloat
        let innerH: CGFloat
        let innerW: CGFloat
        let outerR: CGFloat
        let innerR: CGFloat
        let nubH: CGFloat
        let nubW: CGFloat

        init(containerHeight: CGFloat) {
            batteryH = containerHeight * 0.42
            batteryW = batteryH * (150.0 / 280.0)
            innerH   = batteryH - 6
            innerW   = batteryW - 6
            let scale = batteryH / 280.0
            outerR   = 26.0 * scale
            innerR   = 22.0 * scale
            nubH     = max(8.0, 10.0 * scale)
            nubW     = max(24.0, 60.0 * scale)
        }
    }

    private func batteryContainer(proxy: GeometryProxy) -> some View {
        let m = BatteryMetrics(containerHeight: proxy.size.height)

        return ZStack(alignment: .bottom) {
            batteryShell(m)
            backWave(m)
            frontWave(m)

            // Bubbles rise through the liquid while recharging
            if viewModel.trendPerHour > 0 && !reduceMotion {
                RisingBubbles(color: .white, fillPercent: displayLevel / 100.0)
                    .frame(width: m.innerW, height: m.innerH)
                    .mask(RoundedRectangle(cornerRadius: m.innerR))
                    .offset(y: -3)
            }
        }
        .scaleEffect(batteryBounce ? 1.04 : 1.0)
        .onTapGesture { bounceBattery() }
        .onAppear {
            displayLevel = viewModel.batteryLevel
            startWave()
        }
        .onDisappear { waveOffset = Angle(degrees: 0) }
        .onChange(of: viewModel.status) { restartWave() }
        .onChange(of: viewModel.batteryLevel) { _, newValue in
            withAnimation(.easeInOut(duration: 1.5)) { displayLevel = newValue }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Social battery")
        .accessibilityValue("\(Int(viewModel.batteryLevel.rounded())) percent, \(viewModel.status)")
        .accessibilityAddTraits(.isButton)
    }

    private func batteryShell(_ m: BatteryMetrics) -> some View {
        RoundedRectangle(cornerRadius: m.outerR)
            .stroke(Color.gray.opacity(0.5), lineWidth: 3)
            .frame(width: m.batteryW, height: m.batteryH)
            .background(
                RoundedRectangle(cornerRadius: m.outerR)
                    .fill(Material.ultraThinMaterial)
            )
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.gray.opacity(0.5))
                    .frame(width: m.nubW, height: m.nubH)
                    .offset(y: -(m.nubH / 2 + 1.5))
            }
    }

    // Back wave — phase-shifted and taller for liquid depth
    private func backWave(_ m: BatteryMetrics) -> some View {
        Wave(offset: Angle(degrees: waveOffset.degrees + 180),
             percent: displayLevel / 100.0,
             amplitudeFraction: 0.07)
            .fill(batteryColor.opacity(0.3))
            .frame(width: m.innerW, height: m.innerH)
            .mask(RoundedRectangle(cornerRadius: m.innerR))
            .offset(y: -3)
    }

    private func frontWave(_ m: BatteryMetrics) -> some View {
        Wave(offset: waveOffset, percent: displayLevel / 100.0)
            .fill(LinearGradient(
                gradient: Gradient(colors: [
                    batteryColor.opacity(0.55),
                    batteryColor
                ]),
                startPoint: .top,
                endPoint: .bottom
            ))
            .frame(width: m.innerW, height: m.innerH)
            .mask(RoundedRectangle(cornerRadius: m.innerR))
            .offset(y: -3)
            .shadow(color: batteryColor.opacity(0.5), radius: 10)
    }

    private func bounceBattery() {
        guard !batteryBounce else { return }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) { batteryBounce = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { batteryBounce = false }
        }
    }

    // MARK: - Status area

    private var statusArea: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: statusIcon)
                    .foregroundColor(batteryColor)
                    .font(.system(size: 14, weight: .semibold))
                Text(viewModel.status)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(batteryColor)
            }

            Text("\(Int(viewModel.batteryLevel.rounded()))%")
                .font(.system(size: 60, weight: .thin))
                .foregroundStyle(
                    LinearGradient(colors: [.white, .white.opacity(0.7)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .contentTransition(.numericText())
                .animation(.easeInOut(duration: 0.4), value: viewModel.batteryLevel)
                .accessibilityHidden(true)

            trendLabel

            Text(viewModel.message)
                .font(.callout)
                .foregroundColor(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var trendLabel: some View {
        let rising = viewModel.trendPerHour >= 0
        return HStack(spacing: 4) {
            Image(systemName: rising ? "arrow.up.right" : "arrow.down.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(rising ? .green : .orange)
            Text(String(format: "%.0f%% / hr", abs(viewModel.trendPerHour)))
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.55))
                .contentTransition(.numericText())
        }
        .animation(.default, value: viewModel.trendPerHour)
        .accessibilityLabel(
            rising
            ? "Recharging \(Int(abs(viewModel.trendPerHour))) percent per hour"
            : "Draining \(Int(abs(viewModel.trendPerHour))) percent per hour"
        )
    }

    // MARK: - Sensor chips

    // Live signal readout — previously buried in Settings
    private var sensorChips: some View {
        HStack(spacing: 10) {
            chip(icon: viewModel.isHome ? "house.fill" : "location.fill",
                 label: viewModel.isHome ? "Home" : "Out",
                 tint: viewModel.isHome ? .green : .orange)

            chip(icon: "dot.radiowaves.left.and.right",
                 label: "\(viewModel.nearbyDeviceCount) nearby",
                 tint: .cyan)

            if let hrv = viewModel.currentHRVDisplay {
                chip(icon: "heart.fill",
                     label: String(format: "%.0f ms", hrv),
                     tint: .pink)
            }
        }
        .animation(.spring(response: 0.4), value: viewModel.nearbyDeviceCount)
        .animation(.spring(response: 0.4), value: viewModel.isHome)
    }

    private func chip(icon: String, label: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(tint)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundColor(.white.opacity(0.7))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.white.opacity(0.07)))
        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    // MARK: - Check-In Button

    private var checkInButton: some View {
        Button { showCheckIn = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text("How are you feeling?")
                    .font(.subheadline.weight(.medium))
            }
            .foregroundColor(.white.opacity(0.75))
            .padding(.vertical, 10)
            .padding(.horizontal, 18)
            .background(Color.white.opacity(0.09))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.green.opacity(pulseOpacity), lineWidth: 1.5)
            )
        }
        .onAppear { startPulseIfNeeded() }
        .onChange(of: viewModel.lastCheckInDate) { stopPulse() }
    }

    private func startPulseIfNeeded() {
        guard viewModel.shouldPulseCheckIn && !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
            pulseOpacity = 0.75
        }
    }

    private func stopPulse() {
        withAnimation(.easeOut(duration: 0.4)) { pulseOpacity = 0 }
    }

    // MARK: - Helpers

    // Maps BatteryColorLevel (a framework-free enum) to SwiftUI Color at the view layer
    private var batteryColor: Color {
        switch viewModel.batteryColorLevel {
        case .healthy:  return .green
        case .moderate: return .yellow
        case .critical: return .red
        }
    }

    // Wave speed reflects urgency — faster when draining hard, slower when resting
    private var waveDuration: Double {
        switch viewModel.status {
        case "Fully Charged", "Balanced":                       return 4.0
        case "Recharging", "Recharging Slowly", "Resting":     return 3.0
        case "Draining Slowly", "Isolating", "Neutral":        return 2.0
        case "Draining":                                        return 1.5
        case "Draining Fast", "Recharging Fast", "Energizing": return 0.8
        default:                                                return 1.5
        }
    }

    private var statusIcon: String {
        switch viewModel.status {
        case "Fully Charged", "Balanced":  return "battery.100"
        case "Recharging", "Recharging Slowly", "Recharging Fast": return "bolt.fill"
        case "Draining Slowly":            return "figure.walk"
        case "Draining":                   return "person.2.fill"
        case "Draining Fast":              return "person.3.fill"
        case "Isolating":                  return "house"
        case "Energizing":                 return "bolt.circle.fill"
        case "Resting":                    return "moon.fill"
        case "Neutral":                    return "equal.circle"
        default:                           return "ellipsis.circle"
        }
    }

    private func startWave() {
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: waveDuration).repeatForever(autoreverses: false)) {
            waveOffset = Angle(degrees: 360)
        }
    }

    private func restartWave() {
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: waveDuration).repeatForever(autoreverses: false)) {
            waveOffset = Angle(degrees: waveOffset.degrees + 360)
        }
    }
}

// MARK: - Rising bubbles

// Stateless particle layer: each bubble's path is a pure function of time,
// so TimelineView + Canvas needs no per-bubble @State
private struct RisingBubbles: View {
    var color: Color
    var fillPercent: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let surfaceY = size.height * (1 - fillPercent)
                let travel = size.height - surfaceY - 8
                guard travel > 20 else { return }

                for i in 0..<7 {
                    let seed = Double(i) * 1.7
                    let speed = 0.06 + 0.05 * fract(sin(seed * 12.9898) * 43758.5453)
                    let progress = fract(t * speed + seed * 0.37)
                    let y = size.height - progress * travel
                    guard y > surfaceY + 6 else { continue }

                    let baseX = size.width * (0.15 + 0.7 * fract(sin(seed * 78.233) * 12543.123))
                    let x = baseX + sin(t * 1.3 + seed) * 4
                    let r = 1.5 + 2.2 * fract(seed * 0.913)

                    context.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                        with: .color(color.opacity(0.35 * (1 - progress)))
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func fract(_ x: Double) -> Double { x - floor(x) }
}

#Preview {
    BatteryView()
}
