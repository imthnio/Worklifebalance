import AppKit
import SwiftUI

// MARK: - Design tokens

/// Shared visual tokens: every color, radius and surface used across the panel and the banner.
/// Accent colors resolve per appearance so labels keep at least 4.5:1 contrast in light and dark mode.
enum Theme {
    // MARK: Accent colors

    /// Progress ring, statistics bars and the statistics glyph.
    static let accent = dynamic(light: 0xD37000, dark: 0xFF9F0A)
    /// Start / Resume circle button.
    static let startTint = dynamic(light: 0x2FBF55, dark: 0x30D158)
    static let startLabel = dynamic(light: 0x056B2E, dark: 0x3CD468)
    /// Pause circle button.
    static let pauseTint = dynamic(light: 0xF08A00, dark: 0xFF9F0A)
    static let pauseLabel = dynamic(light: 0x9E4400, dark: 0xFFB340)
    /// Banner call-to-action; white text stays above 4.5:1 on both appearances.
    static let alertRed = dynamic(light: 0xD63B2C, dark: 0xD63B2C)
    /// Error text such as a missing alert sound file.
    static let danger = dynamic(light: 0xC7362A, dark: 0xFF7A6E)

    // MARK: Surfaces

    /// Grouped card / tile background.
    static let cardFill = Color.primary.opacity(0.05)
    /// Card background while hovered.
    static let cardHoverFill = Color.primary.opacity(0.09)
    /// Capsule track behind the statistics bars and the progress ring.
    static let trackFill = Color.primary.opacity(0.08)
    /// Row hover highlight in menus and lists.
    static let hoverFill = Color.primary.opacity(0.08)
    /// Row background while pressed.
    static let pressedFill = Color.primary.opacity(0.14)
    /// Quiet fill for compact controls that sit on top of a card.
    static let controlFill = Color.primary.opacity(0.08)
    /// Compact control fill while hovered.
    static let controlHoverFill = Color.primary.opacity(0.12)

    // MARK: Metrics

    enum Radius {
        static let card: CGFloat = 10
        static let row: CGFloat = 6
    }

    enum Duration {
        static let hover = 0.12
        static let press = 0.08
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(srgb: isDark ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(srgb hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

// MARK: - Shared controls

/// Hover flag for borderless controls. A small observable object keeps the controls
/// free of `@State`, which needs the SwiftUI macro plugin that command line toolchains lack.
final class HoverState: ObservableObject {
    @Published var isHovered = false
}

/// Subtle press feedback for borderless buttons that draw their own background.
struct PressableButtonStyle: ButtonStyle {
    var pressedOpacity: CGFloat = 0.7

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(.easeOut(duration: Theme.Duration.press), value: configuration.isPressed)
    }
}

/// Background for row-like buttons (menu rows, cards): idle fill, hover fill and a stronger pressed fill.
struct RowButtonStyle: ButtonStyle {
    let hovered: Bool
    var radius: CGFloat = Theme.Radius.row
    var idleFill: Color = .clear
    var hoverFill: Color = Theme.hoverFill

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(configuration.isPressed ? Theme.pressedFill : (hovered ? hoverFill : idleFill))
            )
            .animation(.easeOut(duration: Theme.Duration.hover), value: hovered)
            .animation(.easeOut(duration: Theme.Duration.press), value: configuration.isPressed)
    }
}

/// Borderless glyph button with a circular hover highlight, tooltip and accessibility label.
struct IconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 26
    var iconSize: CGFloat = 12
    var weight: Font.Weight = .semibold
    var tint: Color = .primary
    var hoverTint: Color?
    var shortcut: KeyboardShortcut?
    let action: () -> Void

    @StateObject private var hover = HoverState()

    var body: some View {
        Group {
            if let shortcut = shortcut {
                button.keyboardShortcut(shortcut)
            } else {
                button
            }
        }
        .help(label)
        .accessibilityLabel(label)
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: weight))
                .foregroundColor(hover.isHovered ? (hoverTint ?? tint) : tint)
                .frame(width: size, height: size)
                .background(Circle().fill(hover.isHovered ? Theme.hoverFill : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hover.isHovered = $0 }
        .animation(.easeOut(duration: Theme.Duration.hover), value: hover.isHovered)
    }
}
