import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// CraftLink's shadcn look, copied by hand: flat surfaces that step up in tone,
/// Geist type, 8-point corners, one solid main colour. Here the greys are
/// shadcn "stone" and the main colour is walnut brown, to match the board.
enum Theme {
    // Surfaces, darkest to lightest.
    static let background = Color(hex: 0x0C0A09)  // stone-950
    static let surface = Color(hex: 0x1C1917)     // stone-900: rows, cards
    static let surfaceHigh = Color(hex: 0x292524) // stone-800: controls, borders
    static let surfaceTop = Color(hex: 0x44403C)  // stone-700: selected
    // Text.
    static let foreground = Color(hex: 0xFAFAF9)  // stone-50
    static let muted = Color(hex: 0xA8A29E)       // stone-400
    static let faint = Color(hex: 0x78716C)       // stone-500
    // Main colour and states.
    static let primary = Color(hex: 0x8F5E3B)     // walnut
    static let primaryForeground = Color(hex: 0xFAFAF9)
    static let primarySoft = Color(hex: 0xC49A6C)
    static let destructive = Color(hex: 0xEF4444)

    static let uiBackground = UIColor(hex: 0x0C0A09)
    static let uiForeground = UIColor(hex: 0xFAFAF9)

    /// Geist, CraftLink's typeface (SIL OFL, licence in Fonts/Geist-OFL.txt).
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(geistName(weight), fixedSize: size)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .custom(geistName(weight, mono: true), fixedSize: size)
    }

    static func uiFont(_ size: CGFloat, _ weight: Font.Weight) -> UIFont {
        UIFont(name: geistName(weight), size: size) ?? .systemFont(ofSize: size)
    }

    private static func geistName(_ w: Font.Weight, mono: Bool = false) -> String {
        let family = mono ? "GeistMono" : "Geist"
        let face: String = switch w {
        case .bold, .heavy, .black: "Bold"
        case .semibold: "SemiBold"
        case .medium: "Medium"
        default: "Regular"
        }
        return "\(family)-\(face)"
    }

    static func applyAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = uiBackground
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.font: uiFont(17, .semibold), .foregroundColor: uiForeground]
        nav.largeTitleTextAttributes = [.font: uiFont(32, .bold), .foregroundColor: uiForeground]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = uiForeground
    }
}

enum BoardTheme: String, CaseIterable, Identifiable {
    case walnut, club, slate, stone

    var id: String { rawValue }
    var name: String {
        switch self {
        case .walnut: "Walnut"
        case .club: "Green"
        case .slate: "Slate"
        case .stone: "Stone"
        }
    }
    var lightHex: UInt32 {
        switch self {
        case .walnut: 0xE9D3B1
        case .club: 0xE6E4CF
        case .slate: 0xDDE2E5
        case .stone: 0xD6D3D1
        }
    }
    var darkHex: UInt32 {
        switch self {
        case .walnut: 0xA67A54
        case .club: 0x739468
        case .slate: 0x7B8A93
        case .stone: 0x78716C
        }
    }
    var light: Color { Color(hex: lightHex) }
    var dark: Color { Color(hex: darkHex) }
}

// MARK: - Controls

/// shadcn button variants.
struct ShadButton: ButtonStyle {
    enum Variant { case primary, secondary, outline, ghost, destructive }
    var variant: Variant = .primary
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        let (bg, fg): (Color, Color) = switch variant {
        case .primary: (Theme.primary, Theme.primaryForeground)
        case .secondary: (Theme.surfaceHigh, Theme.foreground)
        case .outline, .ghost: (.clear, Theme.foreground)
        case .destructive: (Theme.destructive, Theme.foreground)
        }
        return configuration.label
            .font(Theme.font(15, .medium))
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                if variant == .outline {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.surfaceHigh)
                }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// shadcn tabs: a muted track with the chosen option raised.
struct ShadTabs<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { i in
                let (value, label) = options[i]
                let on = value == selection
                Button { selection = value } label: {
                    Text(label)
                        .font(Theme.font(14, .medium))
                        .foregroundStyle(on ? Theme.foreground : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? Theme.surfaceTop : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Small label above a control.
struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.font(14, .medium))
            .foregroundStyle(Theme.muted)
    }
}

/// Short-lived message at the top of the screen.
struct ToastView: View {
    let text: String?
    var body: some View {
        VStack {
            if let text {
                Text(text)
                    .font(Theme.font(14, .medium))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.surfaceHigh))
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .padding(.top, 6)
        .animation(.easeOut(duration: 0.2), value: text)
        .allowsHitTesting(false)
    }
}

extension View {
    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }
}
