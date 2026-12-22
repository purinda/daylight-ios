import Foundation
import Security
import Testing
@testable import DaylightAccount

/// The account session in the Keychain of the simulator the tests run on,
/// as the kit's own tests have only a stand-in for it. Each test keeps its
/// session under a service of its own, never the app's, and removes it when
/// it ends. The coordinator and the tokens are made up, and nothing connects.
@Suite(.timeLimit(.minutes(1)))
struct AccountSessionKeychainTests {
    private let service = "org.nerdstorm.daylight.ios.tests.\(UUID().uuidString)"
    private let first: AccountSession
    private let second: AccountSession

    init() throws {
        let origin = try CoordinatorOrigin(#require(URL(string: "https://coordinator.test")))
        func session(_ digits: String) throws -> AccountSession {
            try AccountSession(origin: origin, token: SessionToken(String(repeating: digits, count: 32)),
                               expiresAt: Date(timeIntervalSince1970: 1_900_000_000))
        }
        (first, second) = try (session("a1"), session("b2"))
    }

    @Test func keepsReplacesAndForgetsASession() throws {
        defer { removeAll() }
        #expect(try vault().session() == nil)
        #expect(try vault().replace(with: first) == nil)
        #expect(try vault().session() == first)
        #expect(try vault().replace(with: second) == first)
        // An ending that comes late leaves the session that replaced it.
        try vault().remove(first)
        #expect(try vault().session() == second)
        try vault().remove(second)
        #expect(try vault().session() == nil)
        // Signing out twice is no failure.
        try vault().remove(second)
    }

    @Test func remembersAnUnconfirmedDeletionWithTheSession() throws {
        defer { removeAll() }
        let sentAt = Date(timeIntervalSince1970: 1_890_000_000)
        #expect(try !vault().noteDeletion(of: first, sentAt: sentAt))
        _ = try vault().replace(with: first)
        #expect(try vault().noteDeletion(of: first, sentAt: sentAt))
        #expect(try vault().unconfirmedDeletion(of: first) == sentAt && vault().session() == first)
        #expect(try vault().noteDeletion(of: first, sentAt: nil))
        #expect(try vault().unconfirmedDeletion(of: first) == nil && vault().session() == first)
    }

    @Test func staysOnThisDevice() throws {
        defer { removeAll() }
        _ = try vault().replace(with: first)
        _ = try vault().replace(with: second)
        var found: CFTypeRef?
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrSynchronizable: kSecAttrSynchronizableAny,
                                      kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]
        #expect(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess)
        let items = try #require(found as? [[String: Any]])
        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item[kSecAttrAccessible as String] as? String
                == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect(item[kSecAttrSynchronizable as String] as? Bool != true)
        #expect(item[kSecAttrAccount as String] as? String == "https://coordinator.test")
    }

    private func vault() -> SessionVault { SessionVault(origin: first.origin, service: service) }

    private func removeAll() {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrSynchronizable: kSecAttrSynchronizableAny]
        SecItemDelete(query as CFDictionary)
    }
}
