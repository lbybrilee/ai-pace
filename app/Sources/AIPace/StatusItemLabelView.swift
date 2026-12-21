import SwiftUI

struct StatusItemLabelView: View {
    nonisolated static let defaultFallbackText = "AIPace"

    let claudeText: String?
    let codexText: String?
    let claude: ProviderSnapshot
    let codex: ProviderSnapshot
    let showsBars: Bool
    var showsNames = true
    var cornerStyle = MenuBarCornerStyle.rounded
    let theme: AppTheme

    private let now = Date.now

    var body: some View {
        let visibleClaudeText = Self.visibleText(claudeText)
        let visibleCodexText = Self.visibleText(codexText)

        HStack(spacing: 6) {
            if let claudeText = visibleClaudeText {
                pill(text: claudeText, matching: visibleCodexText, color: theme.claudeAccent, snapshot: claude)
            }
            if let codexText = visibleCodexText {
                pill(text: codexText, matching: visibleClaudeText, color: theme.codexAccent, snapshot: codex)
            }
            if let fallbackText = Self.resolvedFallbackText(
                claudeText: visibleClaudeText,
                codexText: visibleCodexText
            ) {
                pill(text: fallbackText, color: Color(red: 0.36, green: 0.38, blue: 0.42))
            }
        }
        .padding(.horizontal, 0)
        .frame(height: 22)
        .allowsHitTesting(false)
    }

    nonisolated static func resolvedFallbackText(claudeText: String?, codexText: String?) -> String? {
        guard visibleText(claudeText) == nil, visibleText(codexText) == nil else {
            return nil
        }
        return defaultFallbackText
    }

    private nonisolated static func visibleText(_ text: String?) -> String? {
        guard let text else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @ViewBuilder
    private func pill(text: String, matching otherText: String? = nil, color: Color, snapshot: ProviderSnapshot? = nil) -> some View {
        if showsBars, let snapshot {
            let palette = BarPalette(provider: snapshot.provider, accent: color)
            HStack(spacing: 4) {
                if showsNames {
                    ZStack {
                        Text(text)
                        if let otherText { Text(otherText).hidden() }
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    usageRow(snapshot.fiveHour, palette: palette)
                    usageRow(snapshot.weekly, palette: palette)
                }
                let delta = WeeklyPacing.delta(for: snapshot.weekly, now: now)
                paceLabel(WeeklyPacing.formattedDelta(for: snapshot.weekly, now: now) ?? "--",
                          delta: Int((delta ?? 0).rounded()), hugsContent: true)
            }
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.leading, 6 + roundInset)
            .padding(.trailing, 6 + roundInset)
            .frame(height: 22)
            .background(palette.container)
            .clipShape(pillShape)
        } else {
            ZStack {
                label(text)
                if let otherText { label(otherText).hidden() }
            }
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.vertical, 3)
            .padding(.horizontal, roundInset)
            .background(color)
            .clipShape(pillShape)
        }
    }

    private var roundInset: CGFloat { cornerStyle == .round ? 3 : 0 }

    private var pillShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerStyle == .round ? 11 : 5, style: .continuous)
    }

    private struct BarPalette {
        let container: Color
        let track: Color
        let fill: Color

        init(provider: ProviderKind, accent: Color) {
            let claude = provider == .claude
            let standard = claude ? AppTheme.defaultTheme.claudeAccent : AppTheme.defaultTheme.codexAccent
            if accent == standard {
                container = AppColorHex.color(from: claude ? "#D2703C" : "#596DDB") ?? accent
                track = AppColorHex.color(from: claude ? "#51301F" : "#25316B") ?? .black
                fill = AppColorHex.color(from: claude ? "#FFD0A3" : "#C7D1FF") ?? .white
            } else {
                container = accent
                track = accent.opacity(0.45)
                fill = accent.opacity(0.32)
            }
        }
    }

    private func usageRow(_ window: UsageWindow, palette: BarPalette) -> some View {
        HStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    palette.track.background(Color.black)
                    palette.fill.background(Color.white)
                        .frame(width: geometry.size.width * fraction(window))
                }
            }
            .frame(width: 30, height: 6)
            .clipShape(Capsule(style: .continuous))

            let countdown = StatusItemFormatter.countdown(until: window.resetsAt, now: now)
            Text(countdown)
                .font(.system(size: 10.5, weight: .semibold))
                .fontWidth(countdown.count > 5 ? .condensed : .init(-0.13))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: 9)
    }

    @ViewBuilder
    private func label(_ text: String) -> some View {
        let space = text.lastIndex(of: " ")
        let paceStart = space.map { text.index(after: $0) } ?? text.startIndex
        if text.hasSuffix("%"), let delta = Int(text[paceStart...].dropLast()) {
            let pace = String(text[paceStart...])
            HStack(spacing: 2) {
                if let space {
                    Text(String(text[..<space]))
                }
                paceLabel(pace, delta: delta)
            }
            .padding(.leading, 6)
            .padding(.trailing, 6)
        } else {
            Text(text).padding(.horizontal, 8)
        }
    }

    /// The text label keeps a fixed width so it doesn't shift as the pace changes;
    /// the bars pill hugs the value so there's no empty space before it.
    private func paceLabel(_ pace: String, delta: Int, hugsContent: Bool = false) -> some View {
        HStack(spacing: 2) {
            if delta < -5 {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.black.opacity(0.8), Self.paceColor(for: delta))
                    .font(.system(size: 9, weight: .bold))
            }
            Text(pace)
        }
        .font(.system(size: delta <= -100 ? 9 : 11, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(hugsContent ? 1 : 0.85)
        .foregroundStyle(.white)
        .frame(width: hugsContent ? nil : 44, alignment: .trailing)
        .fixedSize(horizontal: hugsContent, vertical: false)
    }

    static func paceColor(for delta: Int) -> Color {
        switch delta {
        case ..<(-20): Color(red: 1, green: 0.39, blue: 0.42)
        case -20 ..< -5: Color(red: 1, green: 0.78, blue: 0.2)
        case -5...5: .white
        default: Color(red: 0.54, green: 0.83, blue: 0.65)
        }
    }

    private func fraction(_ window: UsageWindow) -> CGFloat {
        if let reset = window.resetsAt, reset <= now {
            return 0
        }
        return min(max(window.usedPercentage ?? 0, 0), 100) / 100
    }
}
