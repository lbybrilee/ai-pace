import SwiftUI

struct StatusItemLabelView: View {
    nonisolated static let defaultFallbackText = "AIPace"

    let claudeText: String?
    let codexText: String?
    var antigravityText: String? = nil
    let claude: ProviderSnapshot
    let codex: ProviderSnapshot
    var antigravity = ProviderSnapshot.loading(.antigravity)
    let showsBars: Bool
    var showsNames = true
    var cornerStyle = MenuBarCornerStyle.rounded
    /// Tightens the bars pills, without dropping any values, so all of them fit beside a notch.
    var isCompact = false
    let theme: AppTheme

    private let now = Date.now

    var body: some View {
        let visibleClaudeText = Self.visibleText(claudeText)
        let visibleCodexText = Self.visibleText(codexText)
        let visibleAntigravityText = Self.visibleText(antigravityText)
        let visibleTexts = [visibleClaudeText, visibleCodexText, visibleAntigravityText].compactMap { $0 }

        HStack(spacing: isCompact ? 3 : 6) {
            if let claudeText = visibleClaudeText {
                pill(text: claudeText, matching: visibleTexts, color: theme.claudeAccent, snapshot: claude)
            }
            if let codexText = visibleCodexText {
                pill(text: codexText, matching: visibleTexts, color: theme.codexAccent, snapshot: codex)
            }
            if let antigravityText = visibleAntigravityText {
                pill(text: antigravityText, matching: visibleTexts, color: theme.antigravityAccent, snapshot: antigravity)
            }
            if let fallbackText = Self.resolvedFallbackText(
                claudeText: visibleClaudeText,
                codexText: visibleCodexText,
                antigravityText: visibleAntigravityText
            ) {
                pill(text: fallbackText, color: Color(red: 0.36, green: 0.38, blue: 0.42))
            }
        }
        .padding(.horizontal, 0)
        .frame(height: 22)
        .allowsHitTesting(false)
    }

    nonisolated static func resolvedFallbackText(claudeText: String?, codexText: String?, antigravityText: String? = nil) -> String? {
        guard visibleText(claudeText) == nil, visibleText(codexText) == nil, visibleText(antigravityText) == nil else {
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
    private func pill(text: String, matching allTexts: [String] = [], color: Color, snapshot: ProviderSnapshot? = nil) -> some View {
        if showsBars, let snapshot {
            let palette = BarPalette(provider: snapshot.provider, accent: color)
            HStack(spacing: isCompact ? 3 : 4) {
                if showsNames {
                    ZStack {
                        Text(text)
                        ForEach(allTexts, id: \.self) { Text($0).hidden() }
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
            .foregroundStyle(AppColorHex.textColor(on: palette.container))
            .padding(.horizontal, (isCompact ? 4 : 6) + roundInset)
            .frame(height: 22)
            .background(palette.container)
            .clipShape(pillShape)
        } else {
            ZStack {
                label(text)
                ForEach(allTexts, id: \.self) { label($0).hidden() }
            }
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(AppColorHex.textColor(on: color))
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
            let standard: (accent: Color, container: String, track: String, fill: String) = switch provider {
            case .claude: (AppTheme.defaultTheme.claudeAccent, "#D2703C", "#51301F", "#FFD0A3")
            case .codex: (AppTheme.defaultTheme.codexAccent, "#596DDB", "#25316B", "#C7D1FF")
            case .antigravity: (AppTheme.defaultTheme.antigravityAccent, "#9C6BD3", "#49326A", "#E7CFFF")
            }
            if accent == standard.accent {
                container = AppColorHex.color(from: standard.container) ?? accent
                track = AppColorHex.color(from: standard.track) ?? .black
                fill = AppColorHex.color(from: standard.fill) ?? .white
            } else {
                container = accent
                track = accent.opacity(0.45)
                fill = accent.opacity(0.32)
            }
        }
    }

    private func usageRow(_ window: UsageWindow, palette: BarPalette) -> some View {
        HStack(spacing: isCompact ? 3 : 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    palette.track.background(Color.black)
                    palette.fill.background(Color.white)
                        .frame(width: geometry.size.width * fraction(window))
                }
            }
            .frame(width: isCompact ? 18 : 30, height: 6)
            .clipShape(Capsule(style: .continuous))

            let countdown = StatusItemFormatter.countdown(until: window.resetsAt, now: now)
            Text(countdown)
                .font(.system(size: 10.5, weight: .semibold))
                .fontWidth(isCompact || countdown.count > 5 ? .condensed : .init(-0.13))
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
