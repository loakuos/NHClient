import SwiftUI

public struct AppThemeColors {
    public let theme: AppTheme

    public var colorScheme: ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark, .oledBlack: return .dark
        }
    }

    public var canvasBackground: Color {
        switch theme {
        case .oledBlack: return .black
        default: return Color(.systemBackground)
        }
    }

    public var secondarySurface: Color {
        switch theme {
        case .oledBlack: return Color(white: 0.08)
        default: return Color(.secondarySystemBackground)
        }
    }
}

public struct AppCanvasModifier: ViewModifier {
    let theme: AppTheme

    public func body(content: Content) -> some View {
        let colors = AppThemeColors(theme: theme)
        content
            .background(colors.canvasBackground.ignoresSafeArea())
            .preferredColorScheme(colors.colorScheme)
    }
}

public extension View {
    func appThemeCanvas(_ theme: AppTheme) -> some View {
        modifier(AppCanvasModifier(theme: theme))
    }
}
