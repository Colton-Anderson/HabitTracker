//
//  Theme.swift
//  HabitTracker
//
//  Design tokens mirrored from habit-tracker-ui.html.
//

import SwiftUI
import UIKit

enum Theme {
    static let bg         = Color(light: 0xF8FAFC, dark: 0x0B1220)
    static let surface    = Color(light: 0xFFFFFF, dark: 0x111A2E)
    static let border     = Color(light: 0xE2E8F0, dark: 0x25324A)
    static let text       = Color(light: 0x0F172A, dark: 0xE5E7EB)
    static let textMuted  = Color(light: 0x64748B, dark: 0x94A3B8)
    static let accent     = Color(light: 0x2563EB, dark: 0x3B82F6)
    static let success    = Color(light: 0x16A34A, dark: 0x22C55E)
    static let danger     = Color(light: 0xDC2626, dark: 0xEF4444)

    static let radiusSm: CGFloat = 6
    static let radiusMd: CGFloat = 8
    static let radiusLg: CGFloat = 12

    /// Day-cell fill on the red (0) → green (1) scale.
    static func scaleFill(_ fraction: Double, _ scheme: ColorScheme) -> Color {
        let hue = fraction * 120
        return scheme == .dark
            ? Color(hslHue: hue, saturation: 0.50, lightness: 0.16)
            : Color(hslHue: hue, saturation: 0.90, lightness: 0.91)
    }

    /// Day-cell border on the red (0) → green (1) scale.
    static func scaleBorder(_ fraction: Double, _ scheme: ColorScheme) -> Color {
        let hue = fraction * 120
        return scheme == .dark
            ? Color(hslHue: hue, saturation: 0.65, lightness: 0.48)
            : Color(hslHue: hue, saturation: 0.70, lightness: 0.38)
    }

    static let legendGradient = LinearGradient(
        colors: [0, 30, 60, 90, 120].map { Color(hslHue: Double($0), saturation: 0.7, lightness: 0.43) },
        startPoint: .leading, endPoint: .trailing
    )
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: Self { self }

    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    /// A color that switches between two hex values with light/dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// CSS-style HSL (hue in degrees, saturation and lightness 0…1).
    init(hslHue hue: Double, saturation s: Double, lightness l: Double) {
        let brightness = l + s * min(l, 1 - l)
        let sat = brightness == 0 ? 0 : 2 * (1 - l / brightness)
        self.init(hue: hue / 360, saturation: sat, brightness: brightness)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Shared components

/// Rounded square holding a habit's SF Symbol.
struct HabitIconTile: View {
    let systemName: String
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.radiusMd))
    }
}

/// Full-width button matching the HTML `.btn` / `.btn.primary` styles.
struct PanelButtonStyle: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(primary ? Color.white : Theme.text)
            .background(primary ? Theme.accent : Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).strokeBorder(primary ? Theme.accent : Theme.border))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Slight press-down effect for calendar cells.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
