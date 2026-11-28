import AppKit
import SwiftUI

/// La finestra della guida introduttiva.
@MainActor
final class OnboardingWindowController: SingleWindowController {

    static let shared = OnboardingWindowController()

    override var title: String { "Welcome to Hana" }
    override var contentSize: NSSize { NSSize(width: 620, height: 520) }
    override var styleMask: NSWindow.StyleMask { [.titled, .closable] }

    override func makeRootView() -> AnyView {
        AnyView(OnboardingView(onFinish: { [weak self] in
            self?.close()
        }))
    }
}
