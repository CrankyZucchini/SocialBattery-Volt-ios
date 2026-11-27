import Foundation

enum EnergyType: String, Codable, CaseIterable {
    case introvert
    case extrovert
    case ambivert

    var displayName: String {
        switch self {
        case .introvert: return "Introvert"
        case .extrovert: return "Extrovert"
        case .ambivert:  return "Ambivert"
        }
    }

    var tagline: String {
        switch self {
        case .introvert: return "I recharge alone"
        case .extrovert: return "I recharge with people"
        case .ambivert:  return "Depends on the situation"
        }
    }

    var icon: String {
        switch self {
        case .introvert: return "moon.fill"
        case .extrovert: return "person.3.fill"
        case .ambivert:  return "arrow.left.arrow.right"
        }
    }
}
