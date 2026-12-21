import Foundation
import Security

/// Keeps this device's record in the Keychain, as one password item that
/// stays on this device: it is neither synchronised nor restored to another
/// device, and can be read once this device has been unlocked since it
/// started, as DaylightIdentity asks of the identity. If the Keychain
/// refuses, it throws, and never keeps the record anywhere else.
struct DeviceKeychainStorage: DeviceIdentityStorage {
    /// The service the app's record is kept under. Tests keep theirs under
    /// services of their own.
    static let appService = "app.daylight.ios.pairing"

    let service: String

    init(service: String = Self.appService) {
        self.service = service
    }

    func read() throws -> Data? {
        var request = query
        request[kSecReturnData] = true
        request[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw DeviceIdentityError.keychain(status) }
        guard let data = item as? Data else { throw DeviceIdentityError.invalidRecord }
        return data
    }

    func create(_ data: Data) throws -> Bool {
        var item = query
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecAttrLabel] = "Daylight pairing identity"
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        guard status == errSecSuccess else { throw DeviceIdentityError.keychain(status) }
        return true
    }

    func replace(_ data: Data) throws {
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard status == errSecSuccess else { throw DeviceIdentityError.keychain(status) }
    }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "device"]
    }
}
