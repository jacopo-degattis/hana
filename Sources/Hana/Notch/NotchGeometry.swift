import AppKit

/// Dove stanno il notch e la barra dei menu su uno schermo.
///
/// Le misure si leggono a runtime e non si scrivono da nessuna parte: cambiano
/// da modello a modello, con la risoluzione scalata e con gli schermi esterni.
/// Su questa macchina, per esempio, il notch e' largo 185 pt e alto 32, ma su un
/// 16" sono altri numeri.
struct NotchGeometry: Equatable {

    /// Il rettangolo dello schermo, in coordinate AppKit (origine in basso a sinistra).
    let screenFrame: CGRect
    /// La striscia occupata dalla barra dei menu, da bordo a bordo.
    let topStrip: CGRect
    /// L'area coperta dal notch fisico (o dalla capsula virtuale).
    let notchRect: CGRect
    /// `false` su un Mac senza notch o su un monitor esterno.
    let hasPhysicalNotch: Bool
    let scale: CGFloat

    var notchWidth: CGFloat { notchRect.width }
    var menuBarHeight: CGFloat { topStrip.height }
    /// Il centro orizzontale del notch: e' li' che si allinea tutto il resto.
    var centerX: CGFloat { notchRect.midX }

    // MARK: - Lettura

    /// Costruisce la geometria per uno schermo.
    static func make(for screen: NSScreen, forceVirtualNotch: Bool = false) -> NotchGeometry {
        let frame = screen.frame
        let safeTop = screen.safeAreaInsets.top

        // La barra dei menu puo' essere piu' alta dell'area sicura di un punto
        // (la riga di separazione): si prende il valore piu' affidabile dei due.
        let fromVisibleFrame = frame.maxY - screen.visibleFrame.maxY
        let menuBarHeight = max(safeTop, fromVisibleFrame > 0 ? fromVisibleFrame : safeTop, 24)
        let strip = CGRect(x: frame.minX, y: frame.maxY - menuBarHeight, width: frame.width, height: menuBarHeight)

        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX, safeTop > 0 {
            let notch = CGRect(
                x: left.maxX,
                y: strip.minY,
                width: right.minX - left.maxX,
                height: menuBarHeight
            )
            return NotchGeometry(
                screenFrame: frame,
                topStrip: strip,
                notchRect: notch,
                hasPhysicalNotch: true,
                scale: screen.backingScaleFactor
            )
        }

        // Nessun notch fisico: se l'utente lo vuole, se ne disegna uno finto al
        // centro, largo come quello di un MacBook Pro.
        let width: CGFloat = forceVirtualNotch ? 200 : 0
        let notch = CGRect(
            x: strip.midX - width / 2,
            y: strip.minY,
            width: width,
            height: menuBarHeight
        )
        return NotchGeometry(
            screenFrame: frame,
            topStrip: strip,
            notchRect: notch,
            hasPhysicalNotch: false,
            scale: screen.backingScaleFactor
        )
    }

    /// Lo schermo su cui far comparire l'overlay.
    static func targetScreen(followCursor: Bool) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        if followCursor {
            let mouse = NSEvent.mouseLocation
            if let underCursor = screens.first(where: { $0.frame.contains(mouse) }) {
                return underCursor
            }
        }
        return NSScreen.main ?? screens[0]
    }

    // MARK: - Rettangoli dei pannelli

    /// La striscia in alto, larga quanto basta per le due ali ai lati del notch.
    func wingsFrame(wingWidth: CGFloat) -> CGRect {
        wingsFrame(width: notchWidth + wingWidth * 2)
    }

    /// La striscia in alto con una larghezza precisa, centrata sul notch.
    func wingsFrame(width: CGFloat) -> CGRect {
        let finalWidth = max(width, notchWidth)
        return CGRect(
            x: centerX - finalWidth / 2,
            y: topStrip.minY,
            width: finalWidth,
            height: topStrip.height
        )
    }

    /// Evita che la tendina esca dai lati su schermi piccoli o ridimensionati.
    func fittingDrawerWidth(_ preferred: CGFloat, horizontalInset: CGFloat = 16) -> CGFloat {
        max(1, min(preferred, screenFrame.width - horizontalInset * 2))
    }

    /// La tendina sotto la barra dei menu.
    ///
    /// Con `flush: true` il bordo superiore tocca la barra dei menu, cosi' la
    /// capsula e la tendina formano un'unica forma nera. Con `flush: false`
    /// resta un distacco, per quando le larghezze non coincidono e la tendina
    /// deve leggersi come una scheda a se'.
    func drawerFrame(width: CGFloat, height: CGFloat, gap: CGFloat, flush: Bool) -> CGRect {
        let top = flush ? topStrip.minY : topStrip.minY - gap
        return CGRect(
            x: centerX - width / 2,
            y: top - height,
            width: width,
            height: height
        )
    }

    /// Quanto spazio c'e' sotto la barra dei menu prima del bordo dello schermo.
    func availableDrawerHeight(bottomInset: CGFloat = 24) -> CGFloat {
        topStrip.minY - screenFrame.minY - bottomInset
    }

    // MARK: - Forme

    /// I raggi degli angoli della capsula in alto.
    ///
    /// Gli angoli superiori sono sempre squadrati: li' c'e' il bordo dello
    /// schermo, e un arrotondamento si vedrebbe come un difetto. Quando la
    /// tendina e' attaccata sotto, anche gli inferiori restano squadrati,
    /// altrimenti si vedrebbe una rientranza nel punto di giunzione.
    func capsuleCornerRadii(drawerAttached: Bool) -> (top: CGFloat, bottom: CGFloat) {
        (top: 0, bottom: drawerAttached ? 0 : Theme.Metrics.notchCornerRadius)
    }
}
