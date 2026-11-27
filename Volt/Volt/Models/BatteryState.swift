import Foundation

struct BatteryState: Codable {
    let currentLevel: Double
    let status: String
    let stressMultiplier: Double
    let isHome: Bool
    let message: String
}

enum BatteryColorLevel {
    case healthy    // > 60%
    case moderate   // 20–60%
    case critical   // < 20%
}
