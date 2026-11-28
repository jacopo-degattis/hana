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
    private static let sizes: [Int] = [16, 32, 128, 256, 512]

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
                guard let retinaData = pngData(from: render(size: size * 2)) else { throw Failure.render }
                try retinaData.write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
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

        NSColor.white.setFill()
        shape.fill()

        // Il fiore nero, centrato sul fondo bianco.
        let markSide = side * 0.62
        let markRect = NSRect(
            x: rect.midX - markSide / 2,
            y: rect.midY - markSide / 2,
            width: markSide,
            height: markSide
        )

        HanaMark.draw(in: markRect, color: .black)
    }

    private static func pngData(from image: NSImage) -> Data? {
        guard let rep = image.representations.first as? NSBitmapImageRep else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
