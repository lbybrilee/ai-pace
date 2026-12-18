import Foundation

enum StatusItemFormatter {
    static func countdown(until reset: Date?, now: Date = .now) -> String {
        guard let reset else { return "--" }
        let seconds = min(reset.timeIntervalSince(now), 365 * 86400)
        guard seconds.isFinite else { return "--" }
        guard seconds > 0 else { return "0m" }
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        switch minutes {
        case 0: return "<1m"
        case 1..<60: return "\(minutes)m"
        case 60..<1440: return "\(hours)h\(minutes % 60)m"
        default: return "\(hours / 24)d\(hours % 24)h"
        }
    }

    static func compactValue(for window: UsageWindow) -> String {
        guard let used = window.usedPercentage else {
            return "--"
        }
        return String(Int(used.rounded()))
    }

    static func compactRemainingValue(for window: UsageWindow) -> String {
        guard let used = window.usedPercentage else {
            return "--"
        }
        let remaining = max(0, 100 - used)
        return String(Int(remaining.rounded()))
    }

    static func text(prefix: String, snapshot: ProviderSnapshot, mode: MenuBarDisplayMode) -> String {
        switch mode {
        case .usage:
            return "\(prefix) \(compactValue(for: snapshot.fiveHour))/\(compactValue(for: snapshot.weekly))"
        case .remaining:
            return "\(prefix) \(compactRemainingValue(for: snapshot.fiveHour))/\(compactRemainingValue(for: snapshot.weekly))"
        case .insight:
            let insight = WeeklyPacing.formattedDelta(for: snapshot.weekly) ?? "--"
            return "\(prefix) \(insight)"
        case .usageAndInsight, .bars:
            let usage = "\(compactValue(for: snapshot.fiveHour))/\(compactValue(for: snapshot.weekly))"
            let insight = WeeklyPacing.formattedDelta(for: snapshot.weekly) ?? "--"
            return "\(prefix) \(usage) \(insight)"
        case .remainingAndInsight:
            let remaining = "\(compactRemainingValue(for: snapshot.fiveHour))/\(compactRemainingValue(for: snapshot.weekly))"
            let insight = WeeklyPacing.formattedDelta(for: snapshot.weekly) ?? "--"
            return "\(prefix) \(remaining) \(insight)"
        }
    }
}
