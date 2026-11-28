import AppKit
import Testing
@testable import Hana

@Suite("Geometria del notch")
struct NotchGeometryTests {

    /// Una geometria costruita a mano, con i numeri di un MacBook Pro da 14".
    ///
    /// I test non possono leggere lo schermo vero: cambierebbe da macchina a
    /// macchina e i risultati non sarebbero confrontabili. La geometria si prova
    /// con valori fissi, e sul Mac vero la controlla la sonda.
    private func makeGeometry(
        screenWidth: CGFloat = 1728,
        screenHeight: CGFloat = 1117,
        menuBarHeight: CGFloat = 33,
        notchWidth: CGFloat = 185
    ) -> NotchGeometry {
        let screenFrame = CGRect(x: 0, y: 0, width: screenWidth, height: screenHeight)
        let strip = CGRect(x: 0, y: screenHeight - menuBarHeight, width: screenWidth, height: menuBarHeight)
        let notch = CGRect(
            x: strip.midX - notchWidth / 2,
            y: strip.minY,
            width: notchWidth,
            height: menuBarHeight
        )
        return NotchGeometry(
            screenFrame: screenFrame,
            topStrip: strip,
            notchRect: notch,
            hasPhysicalNotch: true,
            scale: 2
        )
    }

    @Test("Le ali sono centrate sul notch")
    func wingsAreCenteredOnNotch() {
        let geometry = makeGeometry()
        let wings = geometry.wingsFrame(wingWidth: 44)

        #expect(wings.width == 273)
        #expect(wings.midX == geometry.centerX)
        #expect(wings.minY == geometry.topStrip.minY)
        #expect(wings.height == geometry.menuBarHeight)
    }

    @Test("Le ali non sono mai piu' strette del notch")
    func wingsNeverNarrowerThanNotch() {
        let geometry = makeGeometry()
        // Ali strette: la larghezza resta notch + 2×ali.
        #expect(geometry.wingsFrame(wingWidth: 10).width == 205)
        // Una larghezza esplicita piu' stretta del notch viene alzata al notch.
        #expect(geometry.wingsFrame(width: 50).width == 185)
    }

    @Test("La capsula larga resta centrata sul notch")
    func wideWingsStayCentered() {
        let geometry = makeGeometry()
        let wings = geometry.wingsFrame(width: 520)
        #expect(wings.width == 520)
        #expect(wings.midX == geometry.centerX)
    }

    @Test("La tendina si adatta alla larghezza dello schermo")
    func drawerWidthFitsSmallDisplays() {
        let geometry = makeGeometry(screenWidth: 400)
        #expect(geometry.fittingDrawerWidth(520) == 368)
        #expect(geometry.fittingDrawerWidth(300) == 300)
        #expect(geometry.fittingDrawerWidth(-10) == 1)
    }

    @Test("La tendina attaccata tocca la barra dei menu")
    func flushDrawerTouchesMenuBar() {
        let geometry = makeGeometry()
        let drawer = geometry.drawerFrame(width: 380, height: 100, gap: 10, flush: true)

        #expect(drawer.maxY == geometry.topStrip.minY)
        #expect(drawer.midX == geometry.centerX)
        #expect(drawer.height == 100)
    }

    @Test("La tendina staccata lascia il distacco richiesto")
    func detachedDrawerKeepsGap() {
        let geometry = makeGeometry()
        let drawer = geometry.drawerFrame(width: 380, height: 100, gap: 10, flush: false)
        #expect(drawer.maxY == geometry.topStrip.minY - 10)
    }

    @Test("La tendina non esce mai dallo schermo in basso")
    func drawerStaysOnScreen() {
        let geometry = makeGeometry()
        let available = geometry.availableDrawerHeight()
        let drawer = geometry.drawerFrame(width: 380, height: available, gap: 10, flush: true)

        #expect(drawer.minY >= geometry.screenFrame.minY)
    }

    @Test("Con la tendina attaccata gli angoli inferiori della capsula sono squadrati")
    func attachedCapsuleHasSquareBottom() {
        let geometry = makeGeometry()
        #expect(geometry.capsuleCornerRadii(drawerAttached: true).bottom == 0)
        #expect(geometry.capsuleCornerRadii(drawerAttached: false).bottom == Theme.Metrics.notchCornerRadius)
        // Gli angoli superiori sono squadrati sempre: li' c'e' il bordo dello schermo.
        #expect(geometry.capsuleCornerRadii(drawerAttached: true).top == 0)
    }

    @Test("Le misure si leggono dallo schermo vero")
    func realScreenIsMeasured() throws {
        let screen = try #require(NSScreen.main)
        let geometry = NotchGeometry.make(for: screen)

        #expect(geometry.screenFrame == screen.frame)
        #expect(geometry.menuBarHeight > 0)
        #expect(geometry.topStrip.maxY == screen.frame.maxY)
        // Su questa macchina il notch c'e'; su altre no, e in quel caso la
        // larghezza e' zero finche' non si chiede quello virtuale.
        if geometry.hasPhysicalNotch {
            #expect(geometry.notchWidth > 100)
        }
    }

    @Test("Il notch virtuale compare solo se richiesto")
    func virtualNotchIsOptional() throws {
        let screen = try #require(NSScreen.main)
        guard !NotchGeometry.make(for: screen).hasPhysicalNotch else { return }

        #expect(NotchGeometry.make(for: screen, forceVirtualNotch: false).notchWidth == 0)
        #expect(NotchGeometry.make(for: screen, forceVirtualNotch: true).notchWidth == 200)
    }
}
