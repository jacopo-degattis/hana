import SwiftUI

/// L'aspetto di Hana in un unico posto.
///
/// L'overlay del notch e' sempre scuro, come il notch fisico: quei colori sono
/// costanti. Le finestre normali (impostazioni, storico, onboarding) usano
/// colori semantici e seguono l'aspetto di sistema.
nonisolated enum Theme {

    // MARK: - Colori dell'overlay (sempre scuri)

    enum Notch {
        /// Non proprio nero pieno: 0,94 lascia trasparire un accenno di sfondo e
        /// si fonde meglio con il nero del notch vero, che non e' mai uniforme.
        static let fill = Color(white: 0, opacity: 0.94)
        static let fillSolid = Color.black
        /// Bordo tenue che stacca la capsula dalla barra dei menu sotto.
        static let hairline = Color(white: 1, opacity: 0.14)
        static let surface = Color(white: 0.13)
        static let surfaceElevated = Color(white: 0.17)
        static let separator = Color(white: 1, opacity: 0.10)

        static let textPrimary = Color(white: 0.97)
        static let textSecondary = Color(white: 0.68)
        static let textTertiary = Color(white: 0.45)
        static let codeBackground = Color(white: 0.09)
    }

    /// Colori di stato, validi sia nell'overlay sia nelle finestre.
    enum Status {
        /// Registrazione in corso. Corallo caldo: acceso ma non d'allarme.
        static let recording = Color(red: 1.00, green: 0.36, blue: 0.32)
        /// Il modello sta elaborando.
        static let processing = Color(red: 0.38, green: 0.66, blue: 1.00)
        static let success = Color(red: 0.30, green: 0.80, blue: 0.50)
        static let warning = Color(red: 1.00, green: 0.72, blue: 0.28)
        static let danger = Color(red: 1.00, green: 0.40, blue: 0.38)
    }

    // MARK: - Misure

    enum Metrics {
        /// Griglia base: tutte le spaziature sono multiple di questo valore.
        static let unit: CGFloat = 4

        static let notchCornerRadius: CGFloat = 12
        static let cardCornerRadius: CGFloat = 14
        static let controlCornerRadius: CGFloat = 8

        static let wingWidth: CGFloat = 44
        static let drawerGap: CGFloat = 10
        static let drawerPadding: CGFloat = 16

        static let peekWidth: CGFloat = 380
        static let expandedWidth: CGFloat = 520
        static let maxExpandedHeight: CGFloat = 560
        static let peekLineLimit = 3
    }

    // MARK: - Tipografia

    enum Font {
        /// Titoli e testo dell'overlay: arrotondato, piu' cordiale a quelle dimensioni.
        static func overlayTitle(_ size: CGFloat = 12) -> SwiftUI.Font {
            .system(size: size, weight: .semibold, design: .rounded)
        }

        static func overlayBody(_ size: CGFloat = 13) -> SwiftUI.Font {
            .system(size: size, weight: .regular)
        }

        static func overlayCaption(_ size: CGFloat = 11) -> SwiftUI.Font {
            .system(size: size, weight: .medium, design: .rounded)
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
        case 1: .system(size: 17, weight: .bold, design: .rounded)
        case 2: .system(size: 15, weight: .semibold, design: .rounded)
        case 3: .system(size: 13.5, weight: .semibold, design: .rounded)
        default: .system(size: 13, weight: .semibold, design: .rounded)
        }
    }

    static func headingTopPadding(level: Int) -> CGFloat {
        level <= 2 ? 10 : 7
    }
}
