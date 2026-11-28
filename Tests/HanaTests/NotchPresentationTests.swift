import Testing
@testable import Hana

@Suite("Presentazione del notch")
struct NotchPresentationTests {

    @Test("Un'installazione nuova usa la tendina discreta")
    func compactAppearanceIsTheDefault() {
        let appearance = AppearanceSettings()
        #expect(appearance.widenWingsOnExpand == false)
        #expect(appearance.peekWidth == Theme.Metrics.peekWidth)
        #expect(appearance.peekLineLimit > 0)
    }

    @Test("L'interfaccia distingue espansione e scarto")
    @MainActor
    func presentationStateTransitions() {
        let ui = NotchUIState()
        #expect(!ui.isExpanded)
        #expect(!ui.isDismissed)

        ui.expand()
        #expect(ui.isExpanded)
        ui.collapse()
        #expect(!ui.isExpanded)

        ui.expand()
        ui.markDismissed()
        #expect(ui.isDismissed)
        #expect(!ui.isExpanded)

        ui.beginNewSession()
        #expect(!ui.isDismissed)
        #expect(!ui.isExpanded)
    }
}
