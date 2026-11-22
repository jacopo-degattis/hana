import AppKit
import SwiftUI

/// La finestra dello storico. Il contenuto arriva con la milestone 8.
@MainActor
final class HistoryWindowController: SingleWindowController {

    static let shared = HistoryWindowController()

    override var title: String { "Storico Hana" }
    override var contentSize: NSSize { NSSize(width: 880, height: 600) }
    override var minimumSize: NSSize? { NSSize(width: 700, height: 420) }

    override func makeRootView() -> AnyView {
        AnyView(HistoryWindowView())
    }
}
