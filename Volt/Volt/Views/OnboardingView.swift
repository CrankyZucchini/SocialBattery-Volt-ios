import SwiftUI

struct OnboardingView: View {
    let onComplete: (EnergyType, Double) -> Void

    @State private var step = 0
    @State private var selectedType: EnergyType? = nil
    @State private var ambivertBlend: Double = 0.5
    @State private var heroGlow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.10).ignoresSafeArea()

            VStack(spacing: 0) {
                progressDots
                    .padding(.top, 24)

                Group {
                    switch step {
                    case 0:  welcomeStep
                    case 1:  energyTypeStep
                    default: featureCardsStep
                    }
                }
                .animation(.easeInOut(duration: 0.35), value: step)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    // MARK: - Progress

    private var progressDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<3) { i in
                Capsule()
                    .fill(i == step ? Color.green : Color.white.opacity(0.15))
                    .frame(width: i == step ? 22 : 7, height: 7)
            }
        }
        .animation(.spring(response: 0.35), value: step)
        .accessibilityLabel("Step \(step + 1) of 3")
    }

    // MARK: - Step 0: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(systemName: "bolt.heart.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)
                .shadow(color: .green.opacity(heroGlow ? 0.7 : 0.25), radius: heroGlow ? 28 : 12)
                .scaleEffect(heroGlow ? 1.06 : 1.0)
                .padding(.bottom, 20)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                        heroGlow = true
                    }
                }

            Text("Welcome to Volt")
                .font(.title.bold())
                .foregroundColor(.white)
                .padding(.bottom, 6)

            Text("Your personal social energy tracker.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.45))

            Spacer()

            primaryButton("Continue") { withAnimation { step = 1 } }
        }
        .transition(.asymmetric(
            insertion: .opacity,
            removal: .move(edge: .leading).combined(with: .opacity)
        ))
    }

    // MARK: - Step 1: Energy Type Selection

    private var energyTypeStep: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(alignment: .center, spacing: 6) {
                Text("How do you recharge?")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Text("This shapes how Volt reads your energy.")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.bottom, 12)

                ForEach(EnergyType.allCases, id: \.self) { type in
                    energyTypeCard(type)
                }

                if selectedType == .ambivert {
                    ambivertSliderView
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 24)
            .animation(.easeInOut(duration: 0.25), value: selectedType)

            Spacer()

            primaryButton("Continue") { withAnimation { step = 2 } }
                .disabled(selectedType == nil)
                .opacity(selectedType == nil ? 0.4 : 1.0)
        }
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        ))
    }

    private func energyTypeCard(_ type: EnergyType) -> some View {
        let isSelected = selectedType == type
        return Button {
            selectedType = type
        } label: {
            HStack(spacing: 14) {
                Image(systemName: type.icon)
                    .font(.system(size: 22))
                    .foregroundColor(typeColor(type))
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.displayName)
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                    Text(type.tagline)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(typeColor(type))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? typeColor(type).opacity(0.15) : Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? typeColor(type).opacity(0.6) : Color.clear, lineWidth: 1.5)
                    )
            )
        }
    }

    private var ambivertSliderView: some View {
        VStack(spacing: 4) {
            Slider(value: $ambivertBlend, in: 0...1)
                .tint(.teal)
            HStack {
                Text("More introverted")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.45))
                Spacer()
                Text("More extroverted")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.45))
            }
        }
    }

    // MARK: - Step 2: Feature Cards

    private var featureCardsStep: some View {
        VStack(spacing: 0) {
            Spacer()

            if let type = selectedType {
                Image(systemName: type.icon)
                    .font(.system(size: 48))
                    .foregroundColor(typeColor(type))
                    .padding(.bottom, 12)
                Text("You're an \(type.displayName)")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                    .padding(.bottom, 4)
                Text("Here's what Volt tracks for you.")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.bottom, 24)
            }

            VStack(spacing: 0) {
                featureRow(icon: "house.fill", color: .blue,
                           title: "Home Detection",
                           body: homeDetectionBody)
                Divider().background(Color.white.opacity(0.08))
                featureRow(icon: "antenna.radiowaves.left.and.right", color: .orange,
                           title: crowdSensingTitle,
                           body: crowdSensingBody)
                Divider().background(Color.white.opacity(0.08))
                featureRow(icon: "heart.text.square.fill", color: .red,
                           title: "Stress Awareness",
                           body: "HRV from Apple Health adjusts your drain rate.")
            }
            .background(Color.white.opacity(0.06))
            .cornerRadius(16)
            .padding(.horizontal, 24)

            Spacer()

            primaryButton("Get Started") {
                onComplete(selectedType ?? .introvert, ambivertBlend)
            }
        }
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .opacity
        ))
    }

    // MARK: - Helpers

    private func featureRow(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold()).foregroundColor(.white)
                Text(body).font(.caption).foregroundColor(.white.opacity(0.5))
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func primaryButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.headline)
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(colors: [.green, .mint],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .cornerRadius(14)
                .shadow(color: .green.opacity(0.25), radius: 12, y: 4)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 40)
    }

    private func typeColor(_ type: EnergyType) -> Color {
        switch type {
        case .introvert: return .indigo
        case .extrovert: return .orange
        case .ambivert:  return .teal
        }
    }

    // Adapt feature card copy to energy type
    private var homeDetectionBody: String {
        switch selectedType {
        case .extrovert: return "Being home alone slowly drains your battery."
        case .ambivert:  return "Your home effect depends on your personal blend."
        default:         return "Arriving home starts recharging your battery."
        }
    }

    private var crowdSensingTitle: String {
        selectedType == .extrovert ? "Social Sensing" : "Crowd Sensing"
    }

    private var crowdSensingBody: String {
        switch selectedType {
        case .extrovert: return "Bluetooth counts nearby devices — crowds recharge you."
        case .ambivert:  return "Bluetooth counts nearby devices — your reaction depends on your blend."
        default:         return "Bluetooth counts nearby devices as a crowd proxy."
        }
    }
}

#Preview {
    OnboardingView { _, _ in }
}
