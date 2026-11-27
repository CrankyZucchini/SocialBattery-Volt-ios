import Foundation

struct CheckIn: Identifiable {
    var id: Date { timestamp }

    let timestamp: Date
    let energy: Int        // 1–5
    let context: String?   // CheckInContext rawValue or nil
    let deviceCount: Int
    let hrv: Double?
    let isHome: Bool

    static func emoji(for energy: Int) -> String {
        switch energy {
        case 1:  "😴"
        case 2:  "😕"
        case 3:  "😐"
        case 4:  "🙂"
        default: "⚡"
        }
    }

    static func label(for energy: Int) -> String {
        switch energy {
        case 1:  "Drained"
        case 2:  "Low"
        case 3:  "Okay"
        case 4:  "Good"
        default: "Charged"
        }
    }
}

enum CheckInContext: String, CaseIterable {
    case afterWork   = "after_work"
    case afterSocial = "after_social"
    case wokeUp      = "woke_up"
    case other       = "other"

    var displayName: String {
        switch self {
        case .afterWork:   return "After work"
        case .afterSocial: return "After social event"
        case .wokeUp:      return "Just woke up"
        case .other:       return "Other"
        }
    }
}
