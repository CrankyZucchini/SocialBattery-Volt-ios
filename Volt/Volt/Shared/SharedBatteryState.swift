import Foundation
import WidgetKit

// Bridge between the app and the widget extension.
// Target membership must include BOTH Volt and the widget extension.
enum SharedBattery {
    // Must match the App Group enabled on both targets in Signing & Capabilities
    static let appGroupID = "group.com.tesseractz77.Volt"
    private static let snapshotKey = "volt_widget_snapshot"

    struct Snapshot: Codable {
        let level: Double
        let status: String
        let trendPerHour: Double
        let isHome: Bool
        let updatedAt: Date
    }

    static func save(_ snapshot: Snapshot) {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
    }

    static func load() -> Snapshot? {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    static func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
