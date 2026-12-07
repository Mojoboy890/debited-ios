import SwiftUI
import UIKit

enum Ink {
    static let background = color(0xF4EFE3, 0x0F1112)
    static let surface = color(0xFEFCF6, 0x1A1E1F)
    static let band = color(0xEDE6D3, 0x23282A)
    static let text = color(0x141413, 0xEAE6DA)
    static let muted = color(0x6B645A, 0xA8A29A)
    static let rule = color(0xCFC6B0, 0x2E3335)
    static let ruleStrong = color(0xB8AE95, 0x3A403F)
    static let red = color(0xC41E1E, 0xFF6B6B)

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// Set on the window so that open sheets change too.
    @MainActor
    func apply() {
        let style: UIUserInterfaceStyle
        switch self {
        case .system: style = .unspecified
        case .light: style = .light
        case .dark: style = .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            windowScene.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}
