import CoreBluetooth

final class BluetoothService: NSObject, ObservableObject, CBCentralManagerDelegate {
    // Updated every timer tick (before reset) so the ViewModel reads a stable count
    private(set) var nearbyDeviceCount: Int = 0

    private var centralManager: CBCentralManager!
    private var peripherals: Set<UUID> = []

    func start() {
        // nil queue → delegate callbacks on main thread, no data race on peripherals
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // Called by the ViewModel timer tick: snapshot count then clear for next window
    func snapshotAndReset() {
        nearbyDeviceCount = peripherals.count
        peripherals.removeAll()
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            centralManager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
            )
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        peripherals.insert(peripheral.identifier)
    }
}
