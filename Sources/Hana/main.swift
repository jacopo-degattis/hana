import AppKit
import Foundation

// Le sonde da riga di comando scrivono su standard output, che quando non e' un
// terminale viene bufferizzato a blocchi: senza questo, un blocco a meta'
// percorso mostrerebbe un output vuoto invece di dire dove si e' fermato.
setvbuf(stdout, nil, _IONBF, 0)

/// Hana e' un'app agente: nessuna icona nel Dock, nessun menu dell'applicazione,
/// solo l'icona nella barra dei menu e l'overlay del notch.
///
/// Per questo l'avvio e' gestito direttamente con AppKit invece che con il
/// protocollo `App` di SwiftUI: tutte le finestre di Hana sono pannelli speciali
/// (non attivanti, sopra la barra dei menu) o finestre che apriamo noi, e le
/// scene di SwiftUI non aggiungerebbero nulla se non un ciclo di vita in piu' da
/// tenere allineato. Le viste restano SwiftUI, ospitate in `NSHostingView`.
let hanaApplication = NSApplication.shared
let hanaDelegate = AppDelegate()
hanaApplication.delegate = hanaDelegate
hanaApplication.setActivationPolicy(.accessory)
hanaApplication.run()
