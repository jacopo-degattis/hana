import SwiftUI

/// Le sezioni delle impostazioni.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case providers
    case transcription
    case search
    case shortcut
    case appearance
    case history
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "Generale"
        case .providers: "Provider"
        case .transcription: "Trascrizione"
        case .search: "Ricerca"
        case .shortcut: "Scorciatoia"
        case .appearance: "Aspetto"
        case .history: "Storico"
        case .about: "Informazioni"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .providers: "brain"
        case .transcription: "waveform"
        case .search: "globe"
        case .shortcut: "command"
        case .appearance: "rectangle.topthird.inset.filled"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }
}

/// La finestra delle impostazioni, con la barra laterale delle sezioni.
struct SettingsRootView: View {

    let navigation: SettingsNavigation

    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(SettingsSection.allCases, selection: Binding(
                get: { navigation.section },
                set: { navigation.section = $0 }
            )) { section in
                Label(section.title, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .listStyle(.sidebar)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle(navigation.section.title)
    }

    @ViewBuilder
    private var detail: some View {
        switch navigation.section {
        case .general:
            GeneralSettingsView()
        case .providers:
            ProviderSettingsView()
        case .transcription:
            TranscriptionSettingsView()
        case .search:
            SearchSettingsView()
        case .shortcut:
            ShortcutSettingsView()
        case .appearance:
            AppearanceSettingsView()
        case .history:
            HistorySettingsView()
        case .about:
            AboutView()
        }
    }
}
