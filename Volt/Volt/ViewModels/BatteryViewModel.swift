import Foundation
import CoreLocation
import Combine
import UIKit

final class BatteryViewModel: ObservableObject {

    // MARK: - Published state consumed by views
    @Published private(set) var batteryLevel: Double = 100.0
    @Published private(set) var status: String = "Initializing"
    @Published private(set) var message: String = "Starting up…"
    @Published private(set) var isHome: Bool = true
    @Published private(set) var batteryColorLevel: BatteryColorLevel = .healthy
    @Published var isSimulationMode: Bool = false

    // Re-published from services so views only need one ObservedObject
    @Published private(set) var homeAddressString: String = "Loading…"
    @Published private(set) var currentAddressString: String = "Locating…"
    @Published private(set) var healthAccessGranted: Bool = false
    @Published private(set) var currentHRVDisplay: Double? = nil
    @Published private(set) var lastHRVTimestamp: Date? = nil
    @Published private(set) var lastCoordinate: CLLocationCoordinate2D? = nil
    @Published private(set) var nearbyDeviceCount: Int = 0

    // Current drain/recharge rate in %/hour (positive = recharging)
    @Published private(set) var trendPerHour: Double = 0.0

    // Rolling in-memory battery samples for the history sparkline (~1h at 5s ticks)
    struct LevelSample: Identifiable {
        let id = UUID()
        let date: Date
        let level: Double
    }
    @Published private(set) var levelHistory: [LevelSample] = []
    private let maxLevelSamples = 720

    // Energy type settings (Feature 1)
    @Published var energyType: EnergyType = .introvert {
        didSet { UserDefaults.standard.set(energyType.rawValue, forKey: kEnergyTypeKey) }
    }
    @Published var ambivertBlend: Double = 0.5 {
        didSet { UserDefaults.standard.set(ambivertBlend, forKey: kAmbivertBlendKey) }
    }

    // Check-in (Feature 2)
    @Published private(set) var lastCheckInDate: Date? = nil
    var shouldPulseCheckIn: Bool {
        guard let last = lastCheckInDate else { return true }
        return Date().timeIntervalSince(last) > 4 * 3600
    }

    // MARK: - Services
    let locationService: LocationService
    let bluetoothService: BluetoothService
    let healthService: HealthService
    private let checkInStore = CheckInStore()

    // MARK: - Private
    private let kBatteryLevelKey  = "volt_battery_level"
    private let kBaselineHRVKey   = "volt_baseline_hrv"
    private let kEnergyTypeKey    = "volt_energy_type"
    private let kAmbivertBlendKey = "volt_ambivert_blend"
    private var baselineHRV: Double = 60.0
    private var timer: Timer?
    private var lastUpdateTimestamp: Date = Date()
    private var cancellables = Set<AnyCancellable>()

    // Widget reload bookkeeping — only reload timelines on visible change
    private var lastPushedWidgetLevel: Int = -1
    private var lastPushedWidgetStatus: String = ""

    init() {
        let lat = UserDefaults.standard.object(forKey: "homeLat") != nil
            ? UserDefaults.standard.double(forKey: "homeLat") : 37.7749
        let lon = UserDefaults.standard.object(forKey: "homeLon") != nil
            ? UserDefaults.standard.double(forKey: "homeLon") : -122.4194

        locationService  = LocationService(homeCoordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
        bluetoothService = BluetoothService()
        healthService    = HealthService()

        loadState()
        wireServices()

        locationService.requestAuthorization()
        locationService.refreshCurrentAddress()
        bluetoothService.start()
        startLogicLoop()
    }

    deinit { timer?.invalidate() }

    // MARK: - Public actions (called by views)

    func requestHealthAccess() {
        healthService.requestAccess()
    }

    func setHomeToCurrentLocation() {
        locationService.setHomeToCurrentLocation()
    }

    func setHomeAddress(_ address: String) {
        locationService.geocodeAndSetHome(address) { [weak self] success in
            if !success { self?.message = "Address not found." }
        }
    }

    func updateCurrentAddressRaw() {
        locationService.refreshCurrentAddress()
    }

    func getHomeLocation() -> CLLocationCoordinate2D {
        locationService.homeCoordinate
    }

    func recentCheckIns(limit: Int = 50) -> [CheckIn] {
        checkInStore.fetchRecent(limit: limit)
    }

    func submitCheckIn(energy: Int, context: CheckInContext?) {
        let checkIn = CheckIn(
            timestamp: Date(),
            energy: energy,
            context: context?.rawValue,
            deviceCount: bluetoothService.nearbyDeviceCount,
            hrv: healthService.latestHRV,
            isHome: locationService.isHome
        )
        checkInStore.save(checkIn)
        lastCheckInDate = checkIn.timestamp

        // Nudge battery ±10% if check-in deviates more than 15 points from current level.
        // Scale: 1→10%, 2→30%, 3→50%, 4→70%, 5→90%
        let target = Double(energy - 1) / 4.0 * 80.0 + 10.0
        let deviation = target - batteryLevel
        if abs(deviation) > 15 {
            batteryLevel = min(100.0, max(0.0, batteryLevel + (deviation > 0 ? 10.0 : -10.0)))
            updateColorLevel()
            saveState()
        }
    }

    // MARK: - Internal (called by timer and location service)

    func updateBatteryState() {
        let now = Date()
        let timeDelta = now.timeIntervalSince(lastUpdateTimestamp)
        lastUpdateTimestamp = now

        var stressMultiplier: Double = 1.0
        if let hrv = healthService.latestHRV, hrv > 0 {
            stressMultiplier = max(0.5, min(baselineHRV / hrv, 3.0))
        }

        let deviceCount = isSimulationMode ? 30 : bluetoothService.nearbyDeviceCount
        let home = locationService.isHome

        // %/minute, positive = recharging
        let ratePerMinute: Double
        switch energyType {
        case .introvert:
            ratePerMinute = home
                ? 5.0
                : -(1.0 + Double(deviceCount) * 0.2) * stressMultiplier

        case .extrovert:
            ratePerMinute = home
                ? -1.0 * stressMultiplier
                : 1.0 + Double(deviceCount) * 0.2

        case .ambivert:
            // blend=0 → full introvert, blend=1 → full extrovert
            let blend = ambivertBlend
            if home {
                ratePerMinute = 5.0 * (1 - blend) + (-1.0 * stressMultiplier) * blend
            } else {
                let crowdFactor = 1.0 + Double(deviceCount) * 0.2
                ratePerMinute = crowdFactor * (-1.0 * stressMultiplier * (1 - blend) + blend)
            }
        }

        batteryLevel = max(0.0, min(batteryLevel + (ratePerMinute / 60.0) * timeDelta, 100.0))
        nearbyDeviceCount = deviceCount
        trendPerHour = ratePerMinute * 60.0

        levelHistory.append(LevelSample(date: now, level: batteryLevel))
        if levelHistory.count > maxLevelSamples {
            levelHistory.removeFirst(levelHistory.count - maxLevelSamples)
        }

        updateStatusAndMessage(deviceCount: deviceCount, stressMultiplier: stressMultiplier, isHome: home)
        updateColorLevel()
        saveState()
    }

    // MARK: - Private

    private func wireServices() {
        locationService.$isHome
            .sink { [weak self] in self?.isHome = $0 }
            .store(in: &cancellables)

        locationService.$homeAddressString
            .sink { [weak self] in self?.homeAddressString = $0 }
            .store(in: &cancellables)

        locationService.$currentAddressString
            .sink { [weak self] in self?.currentAddressString = $0 }
            .store(in: &cancellables)

        locationService.$lastCoordinate
            .sink { [weak self] in self?.lastCoordinate = $0 }
            .store(in: &cancellables)

        healthService.$isGranted
            .sink { [weak self] in self?.healthAccessGranted = $0 }
            .store(in: &cancellables)

        healthService.$latestHRV
            .sink { [weak self] in self?.currentHRVDisplay = $0 }
            .store(in: &cancellables)

        healthService.$latestHRVDate
            .sink { [weak self] in self?.lastHRVTimestamp = $0 }
            .store(in: &cancellables)

        locationService.onIsHomeChanged = { [weak self] in
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            self?.updateBatteryState()
        }
    }

    private func startLogicLoop() {
        lastUpdateTimestamp = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            bluetoothService.snapshotAndReset()
            updateBatteryState()
            if healthService.isGranted { healthService.fetchLatestHRV() }
        }
    }

    private func updateStatusAndMessage(deviceCount: Int, stressMultiplier: Double, isHome: Bool) {
        switch energyType {
        case .introvert:
            introvertStatus(deviceCount: deviceCount, stressMultiplier: stressMultiplier, isHome: isHome)
        case .extrovert:
            extrovertStatus(deviceCount: deviceCount, isHome: isHome)
        case .ambivert:
            ambivertStatus(deviceCount: deviceCount, stressMultiplier: stressMultiplier, isHome: isHome)
        }
    }

    private func introvertStatus(deviceCount: Int, stressMultiplier: Double, isHome: Bool) {
        if isHome {
            if batteryLevel >= 99.5 {
                status = "Fully Charged"
                message = "Fully recharged — ready to take on the world."
            } else {
                status = "Recharging"
                message = batteryLevel > 60
                    ? "You're home and recovering well."
                    : "Rest up — you need some time to recharge."
            }
        } else {
            let effectiveDrain = (1.0 + Double(deviceCount) * 0.2) * stressMultiplier
            if effectiveDrain > 5.0 {
                status = "Draining Fast"
            } else if effectiveDrain > 2.0 {
                status = "Draining"
            } else {
                status = "Draining Slowly"
            }
            if deviceCount == 0 {
                message = "Quiet around you — draining steadily."
            } else if deviceCount >= 20 {
                message = "Big crowd — \(deviceCount) devices nearby. Taking a toll."
            } else if deviceCount > 5 {
                message = "\(deviceCount) devices nearby — it's getting busy."
            } else {
                message = "\(deviceCount) device\(deviceCount == 1 ? "" : "s") nearby."
            }
        }
    }

    private func extrovertStatus(deviceCount: Int, isHome: Bool) {
        if isHome {
            if batteryLevel >= 99.5 {
                status = "Fully Charged"
                message = "Fully energized — time to get out there."
            } else {
                status = "Isolating"
                message = batteryLevel > 60
                    ? "Home alone — draining slowly."
                    : "You've been isolated too long. Time to connect."
            }
        } else {
            let effectiveRecharge = 1.0 + Double(deviceCount) * 0.2
            if effectiveRecharge > 5.0 {
                status = "Recharging Fast"
            } else if effectiveRecharge > 2.0 {
                status = "Recharging"
            } else {
                status = "Recharging Slowly"
            }
            if deviceCount == 0 {
                message = "Not much going on — recharging slowly."
            } else if deviceCount >= 20 {
                message = "Big crowd — \(deviceCount) devices nearby. You're thriving."
            } else if deviceCount > 5 {
                message = "\(deviceCount) devices nearby — energy is building."
            } else {
                message = "\(deviceCount) device\(deviceCount == 1 ? "" : "s") nearby."
            }
        }
    }

    private func ambivertStatus(deviceCount: Int, stressMultiplier: Double, isHome: Bool) {
        let blend = ambivertBlend
        if isHome {
            if batteryLevel >= 99.5 {
                status = "Balanced"
                message = "Feeling centered — ready for whatever comes."
            } else if blend < 0.4 {
                status = "Recharging"
                message = batteryLevel > 60
                    ? "Some quiet time to recalibrate."
                    : "You need more time to recharge."
            } else if blend > 0.6 {
                status = "Resting"
                message = "A brief pause — but your energy builds with people."
            } else {
                status = "Neutral"
                message = "Taking a break — balanced either way."
            }
        } else {
            let effectiveDrain = (1.0 + Double(deviceCount) * 0.2) * stressMultiplier
            if blend < 0.4 {
                if effectiveDrain > 5.0 { status = "Draining Fast" }
                else if effectiveDrain > 2.0 { status = "Draining" }
                else { status = "Draining Slowly" }
                message = deviceCount == 0
                    ? "Quiet around you."
                    : "\(deviceCount) device\(deviceCount == 1 ? "" : "s") nearby."
            } else if blend > 0.6 {
                status = "Energizing"
                message = deviceCount == 0
                    ? "Not much going on out here."
                    : "\(deviceCount) device\(deviceCount == 1 ? "" : "s") nearby — feeding your energy."
            } else {
                status = "Neutral"
                message = deviceCount == 0
                    ? "Quiet around you — staying balanced."
                    : "\(deviceCount) device\(deviceCount == 1 ? "" : "s") nearby."
            }
        }
    }

    private func updateColorLevel() {
        if batteryLevel > 60 {
            batteryColorLevel = .healthy
        } else if batteryLevel > 20 {
            batteryColorLevel = .moderate
        } else {
            batteryColorLevel = .critical
        }
    }

    private func loadState() {
        if UserDefaults.standard.object(forKey: kBatteryLevelKey) != nil {
            batteryLevel = UserDefaults.standard.double(forKey: kBatteryLevelKey)
        }
        if UserDefaults.standard.object(forKey: kBaselineHRVKey) != nil {
            baselineHRV = UserDefaults.standard.double(forKey: kBaselineHRVKey)
        }
        if let rawType = UserDefaults.standard.string(forKey: kEnergyTypeKey),
           let type = EnergyType(rawValue: rawType) {
            energyType = type
        }
        if UserDefaults.standard.object(forKey: kAmbivertBlendKey) != nil {
            ambivertBlend = UserDefaults.standard.double(forKey: kAmbivertBlendKey)
        }
        lastCheckInDate = checkInStore.latestTimestamp()
    }

    private func saveState() {
        UserDefaults.standard.set(batteryLevel, forKey: kBatteryLevelKey)
        UserDefaults.standard.set(baselineHRV, forKey: kBaselineHRVKey)
        pushWidgetSnapshot()
    }

    private func pushWidgetSnapshot() {
        SharedBattery.save(SharedBattery.Snapshot(
            level: batteryLevel,
            status: status,
            trendPerHour: trendPerHour,
            isHome: isHome,
            updatedAt: Date()
        ))

        // Foreground reloads don't count against the widget refresh budget,
        // but skip no-op reloads where nothing visible changed
        let intLevel = Int(batteryLevel.rounded())
        if intLevel != lastPushedWidgetLevel || status != lastPushedWidgetStatus {
            lastPushedWidgetLevel = intLevel
            lastPushedWidgetStatus = status
            SharedBattery.reloadWidgets()
        }
    }
}
