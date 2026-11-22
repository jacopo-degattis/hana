import Foundation

/// Piccolo strato sopra `UserDefaults` che salva valori `Codable` come JSON.
///
/// Salvare JSON invece di tanti singoli valori scalari rende banale aggiungere
/// un campo a un gruppo di impostazioni: le chiavi mancanti usano il valore
/// predefinito e le impostazioni vecchie continuano a leggersi.
nonisolated struct PreferencesStore {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {        self.defaults = defaults
    }

    func read<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            // Impostazioni illeggibili (formato vecchio o file corrotto): si
            // riparte dai valori predefiniti invece di impedire l'avvio.
            Log.store.error("Impostazioni illeggibili per la chiave \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func write<T: Encodable>(_ value: T, key: String) {
        do {
            defaults.set(try encoder.encode(value), forKey: key)
        } catch {
            Log.store.error("Non riesco a salvare \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    func remove(key: String) {
        defaults.removeObject(forKey: key)
    }
}
