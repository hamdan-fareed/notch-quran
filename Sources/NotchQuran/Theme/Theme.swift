import AppKit
import CoreText
import SwiftUI

/// Storm Green Lantern-inspired design tokens:
/// Deep #000000/#060707 dark canvas, alive directional Storm Green lighting on hero controls,
/// bright #FFFFFF active verse text, and muted gray inactive verses.
enum Theme {
    // MARK: - Color Tokens
    static let background = Color(hex: 0x000000)          // #000000 Pure black notch & canvas
    static let cardCanvas = Color(hex: 0x060707)          // #060707 Deep dark notch drawer surface
    static let surfaceElevated = Color(hex: 0x0D1010)     // #0D1010 Dropdowns / Settings cards
    static let surfaceControl = Color(hex: 0x161B1B)      // #161B1B Secondary control pill
    static let stormGreen = Color(hex: 0x113333)          // #113333 Core Storm Green
    static let stormGreenLight = Color(hex: 0x245E5E)     // #245E5E Lit top-left Storm Green sheen
    static let stormGreenDeep = Color(hex: 0x0B2323)      // #0B2323 Shaded bottom-right Storm Green
    static let stormGreenNumber = Color(hex: 0x45A8A8)    // #45A8A8 Legible Storm Green accent for active ayah number
    static let primaryText = Color(hex: 0xFFFFFF)         // #FFFFFF Bright white active text
    static let inactiveVerseText = Color.white.opacity(0.45)
    static let inactiveVerseNumber = Color.white.opacity(0.32)
    static let secondaryText = Color(hex: 0x8E8E93)       // #8E8E93 Muted labels / metadata
    static let hairlineBorder = Color(hex: 0x1A1A1A)      // #1A1A1A 1px dividers
    static let rimHighlight = Color.white.opacity(0.16)
    static let rimSubtle = Color.white.opacity(0.08)
    static let idlePill = Color.white.opacity(0.16)

    static let stormGreenAliveGradient = LinearGradient(
        colors: [stormGreenLight, stormGreen, stormGreenDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let stormGreenPillGradient = LinearGradient(
        colors: [stormGreenLight, stormGreen],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let nsBackground = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    static let nsWindowBackground = NSColor(srgbRed: 0x06 / 255.0, green: 0x07 / 255.0, blue: 0x07 / 255.0, alpha: 1)

    // MARK: - Typography (Figtree)
    enum FigtreeWeight {
        case regular
        case medium
        case semibold

        var postScriptName: String {
            switch self {
            case .regular: return "Figtree-Regular"
            case .medium: return "Figtree-Medium"
            case .semibold: return "Figtree-SemiBold"
            }
        }
    }

    private static var fontsRegistered = false

    static func registerBundledFonts() {
        guard !fontsRegistered else { return }
        fontsRegistered = true

        let fontNames = [
            "Figtree-Regular",
            "Figtree-Medium",
            "Figtree-SemiBold"
        ]

        let candidateBundles: [Bundle] = [Bundle.main, Bundle.module]
        for name in fontNames {
            for bundle in candidateBundles {
                let url = bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                    ?? bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Resources/Fonts")
                    ?? bundle.url(forResource: name, withExtension: "ttf")
                if let url {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                    break
                }
            }
        }
    }

    static func font(size: CGFloat, weight: FigtreeWeight = .regular) -> Font {
        if NSFont(name: weight.postScriptName, size: size) != nil {
            return .custom(weight.postScriptName, size: size)
        }
        let sysWeight: Font.Weight
        switch weight {
        case .regular: sysWeight = .regular
        case .medium: sysWeight = .medium
        case .semibold: sysWeight = .semibold
        }
        return .system(size: size, weight: sysWeight)
    }
}

/// Tactile spring press & subtle hover lift for interactive controls.
struct TactilePressStyle: ButtonStyle {
    var hoverScale: CGFloat = 1.015
    var pressScale: CGFloat = 0.97

    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressScale : (isHovered ? hoverScale : 1.0))
            .offset(y: configuration.isPressed ? 1.0 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.72), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
