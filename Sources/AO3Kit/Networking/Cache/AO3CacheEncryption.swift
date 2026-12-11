//
//  AO3CacheEncryption.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 11.12.2026.
//

import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

/// Errors thrown by built-in ``AO3CacheEncryptionConfig`` presets.
public enum AO3CacheEncryptionError: Error, Sendable, Equatable {
    /// Ciphertext could not be sealed or opened as a valid combined authenticated box.
    case invalidCiphertext
    /// An Apple Keychain operation failed with the underlying `OSStatus` code.
    case keychainFailure(Int32)
}

/// Configures optional at-rest encryption and filename obfuscation for ``AO3Cache`` and ``AO3ImageStore``.
///
/// Separate closures let apps encrypt cached payloads while choosing whether to obfuscate on-disk
/// filenames as well. Use ``none`` for unencrypted storage, provide custom closures, or use the
/// built-in Apple `CryptoKit` presets (`cryptoKit(keychainAccount:keychainService:obfuscateFileNames:)`
/// or `cryptoKit(key:obfuscateFileNames:)`).
public struct AO3CacheEncryptionConfig: Sendable {
    /// Encrypts raw cache payloads (and `AO3Cache_Index.json`) before writing to disk.
    public let encryptData: (@Sendable (Data) throws -> Data)?
    /// Decrypts raw cache payloads (and `AO3Cache_Index.json`) after reading from disk.
    public let decryptData: (@Sendable (Data) throws -> Data)?
    /// Deterministically transforms a cache key into an opaque filename before filesystem sanitization.
    ///
    /// Because `AO3Cache_Index.json` stores the original keys (encrypted alongside payloads),
    /// filename obfuscation is intentionally one-way and does not require a reverse transform.
    public let obfuscateFileName: (@Sendable (String) -> String)?
    /// Optional identifier written into `AO3Cache` disk envelopes so changing encryption schemes or
    /// rotating keys cleanly evicts obsolete files on read and during `purgeExpired()`.
    public let version: String?

    /// `true` when both ``encryptData`` and ``decryptData`` are configured.
    public var isDataEncrypted: Bool {
        encryptData != nil && decryptData != nil
    }

    /// Disables payload encryption and filename obfuscation (default, `version == nil`).
    public static let none = AO3CacheEncryptionConfig()

    /// Creates a custom encryption configuration.
    ///
    /// - Parameters:
    ///   - encryptData: Closure that encrypts plaintext bytes before writing to disk. Must be paired with `decryptData`.
    ///   - decryptData: Closure that decrypts ciphertext bytes after reading from disk. Must be paired with `encryptData`.
    ///   - obfuscateFileName: Optional deterministic one-way transform applied to cache keys before filename sanitization.
    ///   - version: Optional version string recorded in `AO3Cache` disk envelopes for clean migration eviction.
    public init(
        encryptData: (@Sendable (Data) throws -> Data)? = nil,
        decryptData: (@Sendable (Data) throws -> Data)? = nil,
        obfuscateFileName: (@Sendable (String) -> String)? = nil,
        version: String? = nil
    ) {
        precondition(
            (encryptData == nil) == (decryptData == nil),
            "AO3CacheEncryptionConfig requires both encryptData and decryptData to be provided together, or both nil."
        )
        self.encryptData = encryptData
        self.decryptData = decryptData
        self.obfuscateFileName = obfuscateFileName
        self.version = version
    }
}

#if canImport(CryptoKit)
extension AO3CacheEncryptionConfig {
    /// Encrypts disk cache payloads and `AO3Cache_Index.json` with AES-GCM using the provided `SymmetricKey`,
    /// and optionally obfuscates on-disk filenames with HMAC-SHA256.
    ///
    /// - Parameters:
    ///   - key: A 256-bit (or other AES-GCM-compatible) symmetric key managed by the caller.
    ///   - obfuscateFileNames: When `true` (default), replaces readable cache filenames with deterministic HMAC-SHA256 hex digests.
    ///   - version: Version identifier recorded in `AO3Cache` disk envelopes (defaults to `"cryptoKit-v1"`).
    public static func cryptoKit(
        key: SymmetricKey,
        obfuscateFileNames: Bool = true,
        version: String? = "cryptoKit-v1"
    ) -> AO3CacheEncryptionConfig {
        let encryptionKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: key,
            info: Data("AO3Kit.CacheEncryption.AESGCM.v1".utf8),
            outputByteCount: 32
        )
        let macKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: key,
            info: Data("AO3Kit.CacheEncryption.FileNameHMAC.v1".utf8),
            outputByteCount: 32
        )

        let encrypt: @Sendable (Data) throws -> Data = { plaintext in
            let sealed = try AES.GCM.seal(plaintext, using: encryptionKey)
            guard let combined = sealed.combined else {
                throw AO3CacheEncryptionError.invalidCiphertext
            }
            return combined
        }

        let decrypt: @Sendable (Data) throws -> Data = { ciphertext in
            let box = try AES.GCM.SealedBox(combined: ciphertext)
            return try AES.GCM.open(box, using: encryptionKey)
        }

        let obfuscate: (@Sendable (String) -> String)?
        if obfuscateFileNames {
            obfuscate = { cacheKey in
                let mac = HMAC<SHA256>.authenticationCode(for: Data(cacheKey.utf8), using: macKey)
                return AO3CacheEncryptionConfig.hexString(for: mac)
            }
        } else {
            obfuscate = nil
        }

        return AO3CacheEncryptionConfig(
            encryptData: encrypt,
            decryptData: decrypt,
            obfuscateFileName: obfuscate,
            version: version
        )
    }

    private static func hexString<S: Sequence>(for bytes: S) -> String where S.Element == UInt8 {
        let hexChars: [UInt8] = Array("0123456789abcdef".utf8)
        var output: [UInt8] = []
        output.reserveCapacity(64)
        for byte in bytes {
            output.append(hexChars[Int(byte >> 4)])
            output.append(hexChars[Int(byte & 0x0F)])
        }
        return String(decoding: output, as: UTF8.self)
    }
}

#if canImport(Security)
extension AO3CacheEncryptionConfig {
    /// Default Keychain service identifier used by ``cryptoKit(keychainAccount:keychainService:obfuscateFileNames:)``.
    public static let defaultKeychainService = "com.ao3kit.cache.encryption"

    /// Loads or generates a 256-bit AES-GCM key stored in the local Apple Keychain
    /// (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and returns a configured `CryptoKit` preset.
    ///
    /// - Parameters:
    ///   - keychainAccount: Account identifier within the Keychain service (defaults to `"default"`).
    ///   - keychainService: Keychain service identifier (defaults to ``defaultKeychainService``).
    ///   - obfuscateFileNames: When `true` (default), replaces readable cache filenames with deterministic HMAC-SHA256 hex digests.
    ///   - version: Version identifier recorded in `AO3Cache` disk envelopes (defaults to `"cryptoKit-v1"`).
    public static func cryptoKit(
        keychainAccount: String = "default",
        keychainService: String = defaultKeychainService,
        obfuscateFileNames: Bool = true,
        version: String? = "cryptoKit-v1"
    ) throws -> AO3CacheEncryptionConfig {
        let key = try loadOrCreateKeychainKey(service: keychainService, account: keychainAccount)
        return .cryptoKit(key: key, obfuscateFileNames: obfuscateFileNames, version: version)
    }

    /// Removes a Keychain-backed cache encryption key previously created by ``cryptoKit(keychainAccount:keychainService:obfuscateFileNames:)``.
    ///
    /// Succeeds without error if no matching key exists in the Keychain.
    public static func deleteKeychainKey(
        keychainAccount: String = "default",
        keychainService: String = defaultKeychainService
    ) throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: keychainAccount,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AO3CacheEncryptionError.keychainFailure(status)
        }
    }

    private static func loadOrCreateKeychainKey(service: String, account: String) throws -> SymmetricKey {
        if let existing = try fetchKeychainKey(service: service, account: account) {
            return existing
        }

        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }

        let addQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData: keyData,
        ]

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return newKey
        }
        if addStatus == errSecDuplicateItem,
           let existing = try fetchKeychainKey(service: service, account: account) {
            return existing
        }
        throw AO3CacheEncryptionError.keychainFailure(addStatus)
    }

    private static func fetchKeychainKey(service: String, account: String) throws -> SymmetricKey? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = item as? Data, !data.isEmpty else {
            throw AO3CacheEncryptionError.keychainFailure(status)
        }
        return SymmetricKey(data: data)
    }
}
#endif
#endif
