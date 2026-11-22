import AppKit

/// Costruisce l'icona dell'app.
///
/// Si avvia con `Hana --make-icon <file.icns>` e disegna tutte le dimensioni
/// necessarie con Core Graphics, poi le impacchetta con `iconutil`.
///
/// Il disegno sta qui e non in uno script a parte per una ragione sola: il
/// marchio di Hana e' gia' disegnato in `HanaMark`, e averne due copie
/// significherebbe vederle divergere alla prima modifica.
@MainActor
enum IconBuilder {

    static var requestedPath: String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--make-icon"), index + 1 < arguments.count else {
            return nil
        }
        return arguments[index + 1]
    }

    /// Le dimensioni che servono a un `.icns` completo.
    private static let sizes: [Int] = [16, 32, 64, 128, 256, 512, 1024]

    static func run(outputPath: String) {
        print("── Icona di Hana ───────────────────────────────────────")

        let output = URL(fileURLWithPath: outputPath)
        let iconset = FileManager.default.temporaryDirectory
            .appendingPathComponent("Hana-\(UUID().uuidString).iconset", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

            for size in sizes {
                let image = render(size: size)
                guard let data = pngData(from: image) else {
                    throw Failure.render
                }

                // `iconutil` vuole nomi precisi: le dimensioni "1x" e "2x" di
                // ogni taglia, e i file piu' piccoli devono esistere tutti.
                try data.write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
                if size <= 512 {
                    try data.write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
                }
                print("  \(size)×\(size)")
            }

            try FileManager.default.createDirectory(
                at: output.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: output.path) {
                try FileManager.default.removeItem(at: output)
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
            process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else { throw Failure.iconutil(process.terminationStatus) }

            try? FileManager.default.removeItem(at: iconset)
            print("creata: \(output.path)")
        } catch {
            try? FileManager.default.removeItem(at: iconset)
            print("errore: \(error.localizedDescription)")
            exit(1)
        }

        print("────────────────────────────────────────────────────────")
        exit(0)
    }

    enum Failure: LocalizedError {
        case render
        case iconutil(Int32)

        var errorDescription: String? {
            switch self {
            case .render: "Non riesco a disegnare l'icona."
            case .iconutil(let status): "iconutil è uscito con codice \(status)."
            }
        }
    }

    // MARK: - Disegno

    private static func render(size: Int) -> NSImage {
        let side = CGFloat(size)
        let image = NSImage(size: NSSize(width: side, height: side))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size,
            pixelsHigh: size,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return image }

        rep.size = NSSize(width: side, height: side)
        image.addRepresentation(rep)

        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = context
            draw(in: NSRect(x: 0, y: 0, width: side, height: side))
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        return image
    }

    private static func draw(in rect: NSRect) {
        let side = rect.width

        // Lo sfondo segue la forma delle icone di macOS: un quadrato con gli
        // angoli molto arrotondati e un margine attorno.
        let inset = side * 0.06
        let background = rect.insetBy(dx: inset, dy: inset)
        let radius = background.width * 0.2237

        let shape = NSBezierPath(roundedRect: background, xRadius: radius, yRadius: radius)

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()

        let gradient = NSGradient(colors: [
            NSColor(srgbRed: 0.20, green: 0.13, blue: 0.42, alpha: 1),
            NSColor(srgbRed: 0.55, green: 0.20, blue: 0.52, alpha: 1),
            NSColor(srgbRed: 1.00, green: 0.42, blue: 0.36, alpha: 1),
        ])
        gradient?.draw(in: background, angle: -55)

        // Un riflesso tenue in alto, per non lasciare il fondo piatto.
        let highlight = NSBezierPath(ovalIn: NSRect(
            x: background.minX - background.width * 0.3,
            y: background.midY,
            width: background.width * 1.6,
            height: background.height * 1.1
        ))
        NSColor(white: 1, alpha: 0.10).setFill()
        highlight.fill()

        NSGraphicsContext.restoreGraphicsState()

        // Il marchio, in bianco, al centro.
        let markSide = side * 0.52
        let markRect = NSRect(
            x: rect.midX - markSide / 2,
            y: rect.midY - markSide / 2,
            width: markSide,
            height: markSide
        )

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
        shadow.shadowBlurRadius = side * 0.02
        shadow.shadowOffset = NSSize(width: 0, height: -side * 0.008)
        shadow.set()
        HanaMark.draw(in: markRect, color: .white)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func pngData(from image: NSImage) -> Data? {
        guard let rep = image.representations.first as? NSBitmapImageRep else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
