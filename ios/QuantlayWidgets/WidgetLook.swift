import SwiftUI
import WidgetKit

extension Color {
    /// A colour as the app sends it, 0xAARRGGBB.
    init(argb: ARGB) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}

/// The app's palette in the reader's appearance.
struct Tones {
    let ground, surface, ink, quiet, accent, rule: Color

    init(_ palette: SitePalette, _ scheme: ColorScheme) {
        let t = scheme == .dark ? palette.dark : palette.light
        ground = Color(argb: t.ground)
        surface = Color(argb: t.surface)
        ink = Color(argb: t.ink)
        quiet = Color(argb: t.quiet)
        accent = Color(argb: t.accent)
        rule = Color(argb: t.rule)
    }
}

/// The app's kicker: small capitals in the mono face, spaced.
struct Kicker: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .tracking(1.2)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// A side's mark: its code on its team field, as the app's cards draw a side.
struct TeamChip: View {
    let team: TeamMark
    var size: CGFloat = 13
    var body: some View {
        Text(team.code)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(argb: team.ink))
            .padding(.horizontal, size * 0.5)
            .padding(.vertical, size * 0.2)
            .background(Capsule().fill(Color(argb: team.field)))
            .lineLimit(1)
            .fixedSize()
    }
}

/// Who wins in the two teams' fields, the home share from the right.
struct WinBar: View {
    let away: TeamMark
    let home: TeamMark
    let homeWin: Int
    var body: some View {
        GeometryReader { box in
            let home = box.size.width * CGFloat(min(max(homeWin, 0), 100)) / 100
            HStack(spacing: 2) {
                Capsule().fill(Color(argb: away.field))
                    .frame(width: max(0, box.size.width - home - 2))
                Capsule().fill(Color(argb: self.home.field))
                    .frame(width: home)
            }
        }
        .frame(height: 6)
    }
}

extension View {
    /// The widget's ground: the app's own, behind the content (iOS 17's container background where it exists).
    @ViewBuilder
    func widgetGround(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(color, for: .widget)
        } else {
            background(color)
        }
    }
}
