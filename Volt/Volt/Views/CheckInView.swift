import SwiftUI

struct CheckInView: View {
    @ObservedObject var viewModel: BatteryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedEnergy: Int? = nil
    @State private var selectedContext: CheckInContext? = nil
    @State private var submitted = false

    var body: some View {
        ZStack {
            formContent
                .opacity(submitted ? 0 : 1)

            if submitted {
                successView
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .presentationDetents([.height(400)])
        .presentationBackground(Color(red: 0.09, green: 0.09, blue: 0.14))
        .presentationCornerRadius(28)
        .presentationDragIndicator(.hidden) // using custom handle
        .sensoryFeedback(.selection, trigger: selectedEnergy)
        .sensoryFeedback(.selection, trigger: selectedContext)
        .sensoryFeedback(.success, trigger: submitted)
    }

    // MARK: - Form

    private var formContent: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.2))
                .frame(width: 36, height: 4)
                .padding(.top, 12)
                .padding(.bottom, 18)

            Text("How are you feeling?")
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.bottom, 4)

            Text("A quick check-in tunes your battery.")
                .font(.caption)
                .foregroundColor(.white.opacity(0.45))
                .padding(.bottom, 20)

            energyScale
                .padding(.horizontal, 16)
                .padding(.bottom, 20)

            contextChips
                .padding(.bottom, 24)

            submitButton
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }

    private var energyScale: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { level in
                let isSelected = selectedEnergy == level
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        selectedEnergy = level
                    }
                } label: {
                    VStack(spacing: 6) {
                        Text(CheckIn.emoji(for: level))
                            .font(.system(size: 32))
                            .scaleEffect(isSelected ? 1.18 : 1.0)
                        Text(CheckIn.label(for: level))
                            .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                            .foregroundColor(isSelected ? energyColor(level) : .white.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(isSelected ? energyColor(level).opacity(0.16) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(isSelected ? energyColor(level).opacity(0.5) : Color.clear,
                                            lineWidth: 1.5)
                            )
                    )
                }
                .accessibilityLabel(CheckIn.label(for: level))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var contextChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CheckInContext.allCases, id: \.self) { ctx in
                    let isSelected = selectedContext == ctx
                    Button {
                        withAnimation(.spring(response: 0.25)) {
                            selectedContext = isSelected ? nil : ctx
                        }
                    } label: {
                        Text(ctx.displayName)
                            .font(.subheadline)
                            .foregroundColor(isSelected ? .cyan : .white.opacity(0.6))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.cyan.opacity(0.15) : Color.white.opacity(0.07))
                            )
                            .overlay(
                                Capsule()
                                    .stroke(isSelected ? Color.cyan.opacity(0.5) : Color.clear,
                                            lineWidth: 1)
                            )
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var submitButton: some View {
        Button {
            guard let energy = selectedEnergy else { return }
            viewModel.submitCheckIn(energy: energy, context: selectedContext)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                submitted = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.4 : 0.9)) {
                dismiss()
            }
        } label: {
            Text("Log it")
                .font(.headline)
                .foregroundColor(selectedEnergy != nil ? .black : .white.opacity(0.3))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    Group {
                        if selectedEnergy != nil {
                            LinearGradient(colors: [.green, .mint],
                                           startPoint: .leading, endPoint: .trailing)
                        } else {
                            Color.white.opacity(0.08)
                        }
                    }
                )
                .cornerRadius(14)
        }
        .disabled(selectedEnergy == nil)
        .animation(.easeInOut(duration: 0.2), value: selectedEnergy != nil)
    }

    // MARK: - Success state

    private var successView: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: submitted)
            Text("Logged")
                .font(.headline)
                .foregroundColor(.white)
            Text("Your battery just got smarter.")
                .font(.caption)
                .foregroundColor(.white.opacity(0.5))
        }
    }

    // MARK: - Helpers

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
    Text("Preview")
        .sheet(isPresented: .constant(true)) {
            CheckInView(viewModel: BatteryViewModel())
        }
}
