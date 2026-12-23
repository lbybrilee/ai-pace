import AppKit
import Foundation
import SwiftUI
import Testing
@testable import AIPace

struct StatusItemControllerTests {
    @Test
    @MainActor
    func indicatorsMatchTheWidestVisibleLabel() throws {
        for showsBars in [false, true] {
            func width(_ claude: String?, _ codex: String?) throws -> CGFloat {
                let label = StatusItemLabelView(
                    claudeText: claude, codexText: codex,
                    claude: .loading(.claude), codex: .loading(.codex),
                    showsBars: showsBars, theme: .sunset
                )
                return try #require(ImageRenderer(content: label).nsImage?.size.width)
            }
            let wide = "Cl 100/100 +47%"
            let short = "Cx 3/6 -4%"
            let widest = try width(wide, nil)
            #expect(try width(nil, short) < widest)
            #expect(try width(wide, short) == widest * 2 + 6)
            #expect(try width(short, wide) == widest * 2 + 6)
        }
    }

    @Test
    @MainActor
    func paceWarningsKeepTextIndicatorSizeStable() throws {
        for showsBars in [false] {
            let sizes = try [-100, -21, -20, -6, -5, 0, 5, 6, 100].map { delta in
                var snapshot = ProviderSnapshot.loading(.claude)
                snapshot.fiveHour.usedPercentage = Double(abs(delta))
                snapshot.fiveHour.resetsAt = Date.now.addingTimeInterval(Double(abs(delta)) * 170)
                snapshot.weekly.usedPercentage = Double(max(0, -delta))
                snapshot.weekly.resetsAt = Date.now.addingTimeInterval(604800 * (1 - Double(max(delta, 0)) / 100))
                let text = showsBars ? "Cl" : "Cl 6/29 \(delta)%"
                let label = StatusItemLabelView(
                    claudeText: text, codexText: nil,
                    claude: snapshot, codex: .loading(.codex),
                    showsBars: showsBars, theme: .sunset
                )
                return try #require(ImageRenderer(content: label).nsImage?.size)
            }
            #expect(sizes.allSatisfy { $0 == sizes.first })
        }
    }

    @Test
    @MainActor
    func barsPillHugsPaceAndCountdown() throws {
        func width(delta: Int, fiveHourReset: Double) throws -> CGFloat {
            var snapshot = ProviderSnapshot.loading(.claude)
            snapshot.fiveHour.usedPercentage = 40
            snapshot.fiveHour.resetsAt = Date.now.addingTimeInterval(fiveHourReset)
            snapshot.weekly.usedPercentage = Double(max(0, -delta))
            snapshot.weekly.resetsAt = Date.now.addingTimeInterval(604800 * (1 - Double(max(delta, 0)) / 100))
            let label = StatusItemLabelView(
                claudeText: "Cl", codexText: nil,
                claude: snapshot, codex: .loading(.codex),
                showsBars: true, showsNames: false, theme: .sunset
            )
            return try #require(ImageRenderer(content: label).nsImage?.size.width)
        }
        // No warning triangle, so no room is kept for one.
        #expect(try width(delta: 0, fiveHourReset: 9000) < width(delta: -21, fiveHourReset: 9000))
        // A short five-hour countdown doesn't hold space for a longer one.
        #expect(try width(delta: 0, fiveHourReset: 1800) <= width(delta: 0, fiveHourReset: 9000))
    }

    @Test
    @MainActor
    func paceWithoutNameKeepsWarningAndStableWidth() throws {
        let sizes = try [-100, -21, -6, 0, 6].map { delta in
            let label = StatusItemLabelView(
                claudeText: "\(delta)%", codexText: nil,
                claude: .loading(.claude), codex: .loading(.codex),
                showsBars: false, theme: .sunset
            )
            return try #require(ImageRenderer(content: label).nsImage?.size)
        }
        #expect(sizes.allSatisfy { $0 == sizes.first })
    }

    @Test
    @MainActor
    func paceWarningColorsFollowDisplayedThresholds() {
        let amber = Color(red: 1, green: 0.78, blue: 0.2)
        let red = Color(red: 1, green: 0.39, blue: 0.42)
        #expect(StatusItemLabelView.paceColor(for: -21) == red)
        #expect(StatusItemLabelView.paceColor(for: -20) == amber)
        #expect(StatusItemLabelView.paceColor(for: -6) == amber)
        #expect(StatusItemLabelView.paceColor(for: -5) == .white)
        #expect(StatusItemLabelView.paceColor(for: 5) == .white)
        #expect(StatusItemLabelView.paceColor(for: 6) == Color(red: 0.54, green: 0.83, blue: 0.65))
    }

    @Test
    func compactResetCountdown() {
        let now = Date.now
        for (seconds, expected) in [(0, "0m"), (59, "<1m"), (60, "1m"), (2040, "34m"),
                                    (3600, "1h0m"), (16440, "4h34m"), (136800, "1d14h")] {
            #expect(StatusItemFormatter.countdown(until: now.addingTimeInterval(Double(seconds)), now: now) == expected)
        }
        #expect(StatusItemFormatter.countdown(until: nil) == "--")
        #expect(StatusItemFormatter.countdown(until: Date(timeIntervalSince1970: .infinity), now: now) == "365d0h")
        #expect(StatusItemFormatter.countdown(until: Date(timeIntervalSince1970: .nan), now: now) == "--")
    }

    @Test
    func cornerStyleUsesSavedChoiceAndDefaultsToRounded() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(MenuBarCornerStyle.current(in: defaults) == .rounded)
        for style in MenuBarCornerStyle.allCases {
            defaults.set(style.rawValue, forKey: MenuBarCornerStyle.defaultsKey)
            #expect(MenuBarCornerStyle.current(in: defaults) == style)
        }
    }

    @Test
    func displayModeUsesSavedChoiceAndDefaultsToBars() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(MenuBarDisplayMode.current(in: defaults) == .bars)
        for mode in MenuBarDisplayMode.allCases {
            defaults.set(mode.rawValue, forKey: MenuBarDisplayMode.defaultsKey)
            #expect(MenuBarDisplayMode.current(in: defaults) == mode)
        }
    }

    @Test
    @MainActor
    func hidingProviderNamesNarrowsIntegratedPills() throws {
        #expect(!MenuBarProviderNames.isShown(in: try #require(UserDefaults(suiteName: UUID().uuidString))))
        func width(showsNames: Bool) throws -> CGFloat {
            let label = StatusItemLabelView(
                claudeText: "Cl", codexText: "Cx",
                claude: .loading(.claude), codex: .loading(.codex),
                showsBars: true, showsNames: showsNames, theme: .sunset
            )
            return try #require(ImageRenderer(content: label).nsImage?.size.width)
        }
        #expect(try width(showsNames: false) < width(showsNames: true))
    }

    @Test
    @MainActor
    func compactBarsLeaveRoomBesideTheNotch() throws {
        func width(isCompact: Bool) throws -> CGFloat {
            func snapshot(_ provider: ProviderKind) -> ProviderSnapshot {
                makeSnapshot(
                    provider, fiveHourUsed: 40, weeklyUsed: 60,
                    fiveHourReset: Date.now.addingTimeInterval(17_000),
                    weeklyReset: Date.now.addingTimeInterval(300_000)
                )
            }
            let label = StatusItemLabelView(
                claudeText: "Cl", codexText: "Cx", antigravityText: "Ag",
                claude: snapshot(.claude), codex: snapshot(.codex), antigravity: snapshot(.antigravity),
                showsBars: true, showsNames: false, isCompact: isCompact, theme: .sunset
            )
            return try #require(ImageRenderer(content: label).nsImage?.size.width)
        }
        // Widest case: three pills, each with a pace warning. A 16-inch MacBook Pro has about 340 points free.
        let compact = try width(isCompact: true)
        #expect(compact <= 340)
        #expect(try compact <= width(isCompact: false) - 60)
    }

    @Test
    @MainActor
    func popoverHeightBucketsMatchVisibleAgentCounts() {
        #expect(StatusItemController.popoverHeight(forVisibleSnapshotCount: 0) == 220)
        #expect(StatusItemController.popoverHeight(forVisibleSnapshotCount: 1) == 250)
        #expect(StatusItemController.popoverHeight(forVisibleSnapshotCount: 2) == 380)
        #expect(StatusItemController.popoverHeight(forVisibleSnapshotCount: 3) == 510)
    }

    @Test
    func statusItemLabelFallsBackWhenProviderTextsAreMissingOrBlank() {
        #expect(StatusItemLabelView.resolvedFallbackText(claudeText: nil, codexText: nil) == "AIPace")
        #expect(StatusItemLabelView.resolvedFallbackText(claudeText: " ", codexText: "\n") == "AIPace")
        #expect(StatusItemLabelView.resolvedFallbackText(claudeText: "Cl 12/34", codexText: nil) == nil)
        #expect(StatusItemLabelView.resolvedFallbackText(claudeText: nil, codexText: "Cx 56/78") == nil)
        #expect(StatusItemLabelView.resolvedFallbackText(claudeText: nil, codexText: nil, antigravityText: "Ag 3/6") == nil)
    }

    @Test
    @MainActor
    func statusItemLengthIsClampedToMinimumVisibleWidth() {
        #expect(StatusItemController.statusItemLength(forContentWidth: 0) == 32)
        #expect(StatusItemController.statusItemLength(forContentWidth: 10) == 32)
        #expect(StatusItemController.statusItemLength(forContentWidth: 40) == 40)
    }
}
