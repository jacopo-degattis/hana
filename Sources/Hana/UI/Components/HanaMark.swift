import AppKit

/// Il marchio di Hana disegnato con Core Graphics: un fiore a otto petali.
/// Disegnarlo invece di caricare un PNG significa nessun asset binario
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
        let side = min(rect.width, rect.height)
        color.setFill()
        for degrees in stride(from: 0.0, to: 360.0, by: 45.0) {
            let petal = NSBezierPath(ovalIn: NSRect(
                x: -side * 0.09, y: side * 0.12,
                width: side * 0.18, height: side * 0.34
            ))
            let transform = AffineTransform(translationByX: rect.midX, byY: rect.midY)
            var rotation = transform
            rotation.rotate(byDegrees: degrees)
            petal.transform(using: rotation)
            petal.fill()
        }
        NSBezierPath(ovalIn: NSRect(
            x: rect.midX - side * 0.14, y: rect.midY - side * 0.14,
            width: side * 0.28, height: side * 0.28
        )).fill()
    }
}
