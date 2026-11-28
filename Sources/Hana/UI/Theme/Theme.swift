import SwiftUI

/// L'aspetto di Hana in un unico posto.
///
/// Il notch rimane vicino al nero fisico, mentre la tendina adotta una
/// superficie grafite semitrasparente. Le finestre normali seguono il sistema.
nonisolated enum Theme {

    // MARK: - Colori dell'overlay

    enum Notch {
        /// Le ali si confondono con il notch, senza diventare una cornice lucida.
        static let fill = Color(red: 0.035, green: 0.038, blue: 0.045)
        static let fillSolid = Color.black
        /// La tendina e' volutamente meno nera del notch e lascia filtrare
        /// appena il materiale di sistema: evita l'effetto rettangolo incollato.
        static let drawerTint = Color(red: 0.11, green: 0.12, blue: 0.135)
        static let hairline = Color.white.opacity(0.055)
        static let surface = Color(red: 0.19, green: 0.20, blue: 0.22)
        static let surfaceElevated = Color(red: 0.24, green: 0.25, blue: 0.27)
        static let separator = Color.white.opacity(0.075)

        static let textPrimary = Color(white: 0.93)
        static let textSecondary = Color(white: 0.72)
        static let textTertiary = Color(white: 0.54)
        static let codeBackground = Color(red: 0.085, green: 0.09, blue: 0.10)
    }

    /// Stati riconoscibili, ma meno saturi e senza effetto insegna al neon.
    enum Status {
        static let recording = Color(red: 0.88, green: 0.46, blue: 0.44)
        static let processing = Color(red: 0.61, green: 0.73, blue: 0.87)
        static let success = Color(red: 0.58, green: 0.76, blue: 0.65)
        static let warning = Color(red: 0.91, green: 0.71, blue: 0.46)
        static let danger = Color(red: 0.89, green: 0.48, blue: 0.46)
    }

    // MARK: - Misure

    enum Metrics {
        /// Griglia base: tutte le spaziature sono multiple di questo valore.
        static let unit: CGFloat = 4

        static let notchCornerRadius: CGFloat = 10
        static let cardCornerRadius: CGFloat = 16
        static let controlCornerRadius: CGFloat = 10

        static let wingWidth: CGFloat = 36
        static let drawerGap: CGFloat = 8
        static let drawerPadding: CGFloat = 18

        static let peekWidth: CGFloat = 360
        static let expandedWidth: CGFloat = 520
        static let maxExpandedHeight: CGFloat = 560
        static let peekLineLimit = 3
    }

    // MARK: - Tipografia

    enum Font {
        /// SF Pro, anziche' una variante arrotondata, come nei pannelli macOS.
        static func overlayTitle(_ size: CGFloat = 12) -> SwiftUI.Font {
            .system(size: size, weight: .semibold)
        }

        static func overlayBody(_ size: CGFloat = 13) -> SwiftUI.Font {
            .system(size: size, weight: .regular)
        }

        static func overlayCaption(_ size: CGFloat = 11) -> SwiftUI.Font {
            .system(size: size, weight: .medium)
        }

        static func code(_ size: CGFloat = 11.5) -> SwiftUI.Font {
            .system(size: size, weight: .regular, design: .monospaced)
        }

        static func settingsTitle(_ size: CGFloat = 15) -> SwiftUI.Font {
            .system(size: size, weight: .semibold, design: .rounded)
        }
    }

    // MARK: - Scala dei titoli Markdown

    static func headingFont(level: Int) -> SwiftUI.Font {
        switch level {
        case 1: .system(size: 17, weight: .bold)
        case 2: .system(size: 15, weight: .semibold)
        case 3: .system(size: 13.5, weight: .semibold)
        default: .system(size: 13, weight: .semibold)
        }
    }

    static func headingTopPadding(level: Int) -> CGFloat {
        level <= 2 ? 10 : 7
    }
}
