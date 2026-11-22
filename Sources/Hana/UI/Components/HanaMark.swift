import AppKit

/// Il marchio di Hana disegnato con Core Graphics: quattro petali con un foro al
/// centro. Disegnarlo invece di caricare un PNG significa nessun asset binario
/// nel repository e un'icona nitida a qualunque dimensione.
enum HanaMark {

    /// L'immagine per la barra dei menu, come template (si adatta al tema chiaro
    /// e scuro e si scurisce quando il menu e' aperto).
    static var statusItemImage: NSImage {
        image(size: 18, template: true)
    }

    /// L'immagine colorata, per le finestre.
    static func coloredImage(size: CGFloat, color: NSColor) -> NSImage {
        image(size: size, template: false, color: color)
    }

    static func image(size: CGFloat, template: Bool, color: NSColor = .black) -> NSImage {
        let scale: CGFloat = 2
        let pixels = max(Int((size * scale).rounded()), 1)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: NSSize(width: size, height: size))
        }

        rep.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = context
            draw(in: NSRect(x: 0, y: 0, width: size, height: size), color: color)
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(rep)
        image.isTemplate = template
        return image
    }

    /// Il disegno vero e proprio. Separato perche' lo usano sia l'icona della
    /// barra dei menu sia quella dell'app.
    static func draw(in rect: NSRect, color: NSColor) {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        let petalRadius = rect.width * 0.285
        let petalDistance = rect.width * 0.205
        let holeRadius = rect.width * 0.105

        let petals = NSBezierPath()
        for degrees in stride(from: 45.0, to: 360.0, by: 90.0) {
            let radians = degrees * .pi / 180
            let petalCenter = NSPoint(
                x: center.x + cos(radians) * petalDistance,
                y: center.y + sin(radians) * petalDistance
            )
            petals.appendOval(in: NSRect(
                x: petalCenter.x - petalRadius,
                y: petalCenter.y - petalRadius,
                width: petalRadius * 2,
                height: petalRadius * 2
            ))
        }

        let hole = NSBezierPath(ovalIn: NSRect(
            x: center.x - holeRadius,
            y: center.y - holeRadius,
            width: holeRadius * 2,
            height: holeRadius * 2
        ))

        petals.append(hole)
        petals.windingRule = .evenOdd
        color.setFill()
        petals.fill()
    }
}
