import Foundation
import Security

/// Dove finiscono i segreti.
///
/// Esiste come protocollo per una ragione pratica: il Portachiavi vero non e'
/// utilizzabile da un binario di test non firmato, quindi i test usano una
/// versione in memoria e provano comunque tutto il resto.
protocol SecretStoring: Sendable {
    func secret(for account: String) -> String?
    func hasSecret(for account: String) -> Bool
    func setSecret(_ value: String?, for account: String) throws
    func deleteSecret(for account: String) throws
}

extension SecretStoring {
    func hasSecret(for account: String) -> Bool {
        secret(for: account)?.isEmpty == false
    }
}

/// Le chiavi API, e nient'altro.
///
/// Prova prima il portachiavi "data protection" — lo stesso modello di iOS, che
/// non chiede il permesso a ogni lettura — e ripiega su quello classico se il
/// sistema non lo concede. Succede quando l'app e' firmata ad-hoc, cioe' in
/// sviluppo: senza questo ripiego, la chiave API non si salverebbe affatto.
struct KeychainStore: SecretStoring {

    private final class Cache: @unchecked Sendable {
        let lock = NSLock()
        var values: [String: String] = [:]

        func get(_ account: String) -> String? {
            lock.lock(); defer { lock.unlock() }
            return values[account]
        }

        func put(_ value: String?, for account: String) {
            lock.lock(); defer { lock.unlock() }
            values[account] = value
        }
    }

    private let cache = Cache()

    enum KeychainError: LocalizedError {
        case unexpectedStatus(OSStatus)
        case encodingFailed

        var errorDescription: String? {
            switch self {
            case .unexpectedStatus(let status):
                let message = SecCopyErrorMessageString(status, nil) as? String ?? "codice \(status)"
                return "Portachiavi: \(message)"
            case .encodingFailed:
                return "Non riesco a preparare il dato per il portachiavi."
            }
        }

        var recoverySuggestion: String? {
            "Prova a togliere e rimettere la chiave API nella scheda Provider."
        }
    }

    let service: String

    init(service: String = AppPaths.bundleIdentifier) {
        self.service = service
    }

    // MARK: - Lettura

    func secret(for account: String) -> String? {
        if let cached = cache.get(account) { return cached }
        // Si prova in entrambi i portachiavi, sempre: l'elemento puo' essere
        // stato scritto in uno dei due, e non c'e' modo di saperlo in anticipo.
        for dataProtection in [true, false] {
            var query = baseQuery(account: account, dataProtection: dataProtection)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne

            var item: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &item)
            if status == errSecSuccess, let data = item as? Data {
                let value = String(data: data, encoding: .utf8)
                cache.put(value, for: account)
                return value
            }
        }
        return nil
    }

    // MARK: - Scrittura

    func setSecret(_ value: String?, for account: String) throws {
        guard let value, !value.isEmpty else {
            try deleteSecret(for: account)
            return
        }
        guard let data = value.data(using: .utf8) else { throw KeychainError.encodingFailed }

        var lastError: OSStatus = errSecSuccess

        for dataProtection in [true, false] {
            let query = baseQuery(account: account, dataProtection: dataProtection)
            let update: [String: Any] = [kSecValueData as String: data]

            let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            if updateStatus == errSecSuccess { cache.put(value, for: account); return }
            if updateStatus != errSecItemNotFound {
                lastError = updateStatus
                continue
            }

            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked

            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            if addStatus == errSecSuccess { cache.put(value, for: account); return }
            lastError = addStatus
        }

        throw KeychainError.unexpectedStatus(lastError)
    }

    func deleteSecret(for account: String) throws {
        var lastError: OSStatus?
        for dataProtection in [true, false] {
            let status = SecItemDelete(
                baseQuery(account: account, dataProtection: dataProtection) as CFDictionary
            )
            if status != errSecSuccess && status != errSecItemNotFound { lastError = status }
        }
        cache.put(nil, for: account)
        if let lastError { throw KeychainError.unexpectedStatus(lastError) }
    }

    // MARK: - Interrogazione

    private func baseQuery(account: String, dataProtection: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if dataProtection {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        return query
    }
}

/// Un portachiavi che vive solo in memoria, per i test.
final class InMemorySecretStore: SecretStoring, @unchecked Sendable {

    private let lock = NSLock()
    private var storage: [String: String] = [:]

    init() {}

    func secret(for account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[account]
    }

    func setSecret(_ value: String?, for account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        if let value, !value.isEmpty {
            storage[account] = value
        } else {
            storage[account] = nil
        }
    }

    func deleteSecret(for account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[account] = nil
    }
}
