import SwiftUI
import CoreLocation

struct SettingsView: View {
    @ObservedObject var viewModel: BatteryViewModel
    @Binding var addressInput: String
    @Environment(\.dismiss) private var dismiss
    @StateObject private var addressCompleter = AddressCompleter()
    @State private var confirmationMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                homeSection
                locationSection
                energyTypeSection
                sensorsSection
                Section(footer: Text("Volt v1.1 · Your social energy tracker")) {}
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { viewModel.updateCurrentAddressRaw() }
        }
        .tint(.green)
        .preferredColorScheme(.dark)
    }

    // MARK: - Home

    @ViewBuilder
    private var homeSection: some View {
        Section(header: Text("My Home")) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Saved Home Address")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(viewModel.homeAddressString)
                    .font(.headline)
            }
            .padding(.vertical, 4)

            TextField("Search for an address…", text: $addressCompleter.queryFragment) {
                guard !addressCompleter.queryFragment.isEmpty else { return }
                viewModel.setHomeAddress(addressCompleter.queryFragment)
                confirmationMessage = "Home updated."
                addressCompleter.queryFragment = ""
            }

            // Inline suggestions avoids nested-List double-scroll bug
            if !addressCompleter.queryFragment.isEmpty && !addressCompleter.searchResults.isEmpty {
                ForEach(addressCompleter.searchResults.prefix(5), id: \.self) { completion in
                    Button {
                        let full = [completion.title, completion.subtitle]
                            .filter { !$0.isEmpty }.joined(separator: ", ")
                        viewModel.setHomeAddress(full)
                        confirmationMessage = "Home updated to \(completion.title)."
                        addressCompleter.queryFragment = ""
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(completion.title)
                                .font(.subheadline)
                                .foregroundColor(.primary)
                            if !completion.subtitle.isEmpty {
                                Text(completion.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            if let msg = confirmationMessage {
                Label(msg, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
    }

    // MARK: - Location

    @ViewBuilder
    private var locationSection: some View {
        Section(header: Text("Current Location")) {
            VStack(alignment: .leading, spacing: 4) {
                Text("You are currently at:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(viewModel.currentAddressString)
                    .font(.body)
            }
            .padding(.vertical, 4)

            if let userCoord = viewModel.lastCoordinate {
                let userCL = CLLocation(latitude: userCoord.latitude, longitude: userCoord.longitude)
                let home   = viewModel.getHomeLocation()
                let homeCL = CLLocation(latitude: home.latitude, longitude: home.longitude)
                let distance = userCL.distance(from: homeCL)

                HStack {
                    Text("Distance to Home:")
                    Spacer()
                    Text(formattedDistance(distance))
                        .bold()
                        .foregroundColor(distance > 100 ? .orange : .green)
                }

                HStack {
                    Text("Status:")
                    Spacer()
                    Label(
                        distance > 100 ? "Away (Draining)" : "Home (Recharging)",
                        systemImage: distance > 100 ? "arrow.up.right.circle" : "house.fill"
                    )
                    .font(.subheadline)
                    .foregroundColor(distance > 100 ? .orange : .green)
                }
            }

            Button {
                viewModel.setHomeToCurrentLocation()
                confirmationMessage = "Home set to your current location."
            } label: {
                Label("Set 'Home' to Here", systemImage: "mappin.and.ellipse")
            }
        }
    }

    // MARK: - Energy Type

    @ViewBuilder
    private var energyTypeSection: some View {
        Section(header: Text("Energy Type")) {
            Picker("Energy Type", selection: $viewModel.energyType) {
                ForEach(EnergyType.allCases, id: \.self) { type in
                    Label(type.displayName, systemImage: type.icon).tag(type)
                }
            }
            .pickerStyle(.menu)

            Text(viewModel.energyType.tagline)
                .font(.caption)
                .foregroundColor(.secondary)

            if viewModel.energyType == .ambivert {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Introvert").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text("Extrovert").font(.caption).foregroundColor(.secondary)
                    }
                    Slider(value: $viewModel.ambivertBlend, in: 0...1)
                        .tint(.teal)
                    Text(blendDescription(viewModel.ambivertBlend))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Sensors

    @ViewBuilder
    private var sensorsSection: some View {
        Section(header: Text("Sensors")) {
            Button {
                viewModel.requestHealthAccess()
            } label: {
                HStack {
                    Image(systemName: viewModel.healthAccessGranted ? "heart.fill" : "heart.text.square.fill")
                        .foregroundColor(viewModel.healthAccessGranted ? .green : .blue)
                    Text(viewModel.healthAccessGranted ? "Health Data Connected" : "Connect Health Data")
                        .foregroundColor(.primary)
                    Spacer()
                    if viewModel.healthAccessGranted {
                        Image(systemName: "checkmark").foregroundColor(.green)
                    }
                }
            }

            if viewModel.healthAccessGranted {
                HStack {
                    Text("Latest HRV:")
                    Spacer()
                    if let hrv = viewModel.currentHRVDisplay {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(String(format: "%.1f ms", hrv)).bold()
                            if let ts = viewModel.lastHRVTimestamp {
                                Text(ts, style: .relative)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    } else {
                        Text("No data yet").foregroundColor(.secondary)
                    }
                }
            }

            Toggle(isOn: $viewModel.isSimulationMode) {
                HStack {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .foregroundColor(.orange)
                    VStack(alignment: .leading) {
                        Text("Simulate Crowded Room")
                        Text("Forces 30 devices to test drain")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .onChange(of: viewModel.isSimulationMode) {
                viewModel.updateBatteryState()
            }
        }
    }

    // MARK: - Helpers

    private func blendDescription(_ blend: Double) -> String {
        switch blend {
        case ..<0.25: return "Strongly introverted blend"
        case ..<0.45: return "Mostly introverted blend"
        case 0.45...0.55: return "Truly balanced blend"
        case ..<0.75: return "Mostly extroverted blend"
        default: return "Strongly extroverted blend"
        }
    }

    private func formattedDistance(_ meters: Double) -> String {
        let measurement = Measurement(value: meters, unit: UnitLength.meters)
        let formatter = MeasurementFormatter()
        formatter.unitOptions = .naturalScale
        formatter.numberFormatter.maximumFractionDigits = 1
        return formatter.string(from: measurement)
    }
}
