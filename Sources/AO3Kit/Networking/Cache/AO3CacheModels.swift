//
//  AO3CacheModels.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 29.09.2026.
//

import Foundation

/// Controls which entries an ``AO3Cache`` is permitted to persist to disk.
public enum AO3DiskCachePolicy: Sendable, Equatable, Hashable {
    /// Persist only `.public` entries to disk; `.sensitive` entries stay in memory only (or are skipped under `.diskOnly`).
    case publicOnly
    /// Persist both `.public` and `.sensitive` entries to disk.
    case all
}

/// Classifies whether cached data is safe to persist to disk under ``AO3DiskCachePolicy/publicOnly``.
public enum AO3CacheSensitivity: String, Sendable, Equatable, Hashable, Codable {
    /// Publicly accessible Archive data (works, tags, public profiles, news, status).
    case `public`
    /// Account-private or user-specific data (inbox, reading history, preferences, muted/blocked lists, own profile/bookmarks, drafts, forms).
    case sensitive
}

public enum AO3CacheStrategy: Sendable, Equatable, Hashable {
    case memoryOnly
    case diskOnly(AO3DiskCachePolicy)
    case both(AO3DiskCachePolicy)

    /// Disk-only caching with the default ``AO3DiskCachePolicy/publicOnly`` policy.
    public static var diskOnly: AO3CacheStrategy { .diskOnly(.publicOnly) }
    /// Memory + disk caching with the default ``AO3DiskCachePolicy/publicOnly`` policy.
    public static var both: AO3CacheStrategy { .both(.publicOnly) }

    internal var usesMemory: Bool {
        switch self {
        case .memoryOnly, .both: return true
        case .diskOnly: return false
        }
    }

    internal var diskPolicy: AO3DiskCachePolicy? {
        switch self {
        case .memoryOnly: return nil
        case .diskOnly(let policy), .both(let policy): return policy
        }
    }

    internal var usesDisk: Bool { diskPolicy != nil }

    internal func allowsDiskPersistence(for sensitivity: AO3CacheSensitivity) -> Bool {
        guard let policy = diskPolicy else { return false }
        switch policy {
        case .all: return true
        case .publicOnly: return sensitivity == .public
        }
    }
}

/// File-protection class applied to disk cache writes on iOS, watchOS, tvOS, and visionOS.
///
/// On macOS, Linux, and Android, disk cache directories and files still receive owner-only POSIX
/// permissions (`0700` / `0600`) and atomic writes.
public enum AO3FileProtection: Sendable, Equatable, Hashable {
    /// Files remain readable after the device has been unlocked once since boot (allows background reads).
    case completeUntilFirstUserAuthentication
    /// Files are inaccessible whenever the device is locked.
    case complete

    internal var writingOptions: Data.WritingOptions {
        #if os(iOS) || os(watchOS) || os(tvOS) || os(visionOS)
        switch self {
        case .completeUntilFirstUserAuthentication:
            return [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        case .complete:
            return [.atomic, .completeFileProtection]
        }
        #else
        return [.atomic]
        #endif
    }
}

internal enum AO3DiskHardening {
    static func ensurePrivateDirectory(at url: URL, fileManager: FileManager = .default) {
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        #if canImport(Darwin)
        var mutableURL = url
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(resourceValues)
        #endif
    }

    static func writePrivateFile(
        _ data: Data,
        to url: URL,
        protection: AO3FileProtection,
        fileManager: FileManager = .default
    ) {
        do {
            try data.write(to: url, options: protection.writingOptions)
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // Disk cache writes are best-effort; memory cache remains authoritative.
        }
    }
}

public enum AO3CacheExpirationStrategy: Sendable {
    /// The expired data is immediately purged from the cache, but returned one last time to the caller.
    case discard
    /// The expired data remains in the cache and will be returned on future calls until manually overwritten.
    case keepUntilReplaced
}

public enum AO3CacheState: Sendable {
    /// Data was found and is within its Time-To-Live (TTL).
    case upToDate
    /// Data was found but past its TTL. It remains in the cache based on the `keepUntilReplaced` strategy.
    case expired
    /// Data was found but past its TTL. It was successfully returned, but has now been wiped from the cache.
    case discarded
    /// No data was found for this key.
    case notFound
}

public struct AO3CacheResponse<T: Codable & Sendable>: Sendable {
    public let data: T?
    public let state: AO3CacheState
    public let cachedAt: Date?

    public init(data: T?, state: AO3CacheState, cachedAt: Date? = nil) {
        self.data = data
        self.state = state
        self.cachedAt = cachedAt
    }
}

/// Indicates where a loaded AO3Kit result originated.
public enum AO3DataSource: Sendable, Equatable, Hashable, Codable {
    /// Freshly fetched from AO3 over the network.
    case network
    /// Served from local cache. `isStale` is `true` when returned as a fallback after a transient error or via `.prioritiseCache` on an expired entry.
    case cache(cachedAt: Date, isStale: Bool)

    public var isFromCache: Bool {
        if case .cache = self { return true }
        return false
    }

    public var isStale: Bool {
        if case .cache(_, let stale) = self { return stale }
        return false
    }

    public var cachedAt: Date? {
        if case .cache(let date, _) = self { return date }
        return nil
    }
}

/// Wraps a fetched AO3Kit value alongside its `AO3DataSource` provenance and optional cache identity.
public struct AO3Loaded<Value: Sendable>: Sendable {
    public let value: Value
    public let source: AO3DataSource
    public let cacheID: AO3CacheID?
    public let cacheKey: String?

    public init(
        value: Value,
        source: AO3DataSource,
        cacheID: AO3CacheID? = nil,
        cacheKey: String? = nil
    ) {
        self.value = value
        self.source = source
        self.cacheID = cacheID
        self.cacheKey = cacheKey
    }

    public var isFromCache: Bool { source.isFromCache }
    public var isStale: Bool { source.isStale }
    public var cachedAt: Date? { source.cachedAt }

    public func map<U: Sendable>(_ transform: (Value) throws -> U) rethrows -> AO3Loaded<U> {
        AO3Loaded<U>(
            value: try transform(value),
            source: source,
            cacheID: cacheID,
            cacheKey: cacheKey
        )
    }
}

extension AO3Loaded: Equatable where Value: Equatable {}
extension AO3Loaded: Hashable where Value: Hashable {}
extension AO3Loaded: Codable where Value: Codable {
    private enum CodingKeys: String, CodingKey {
        case value
        case source
        case cacheKey
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try container.decode(Value.self, forKey: .value)
        self.source = try container.decode(AO3DataSource.self, forKey: .source)
        self.cacheID = nil
        self.cacheKey = try container.decodeIfPresent(String.self, forKey: .cacheKey)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(value, forKey: .value)
        try container.encode(source, forKey: .source)
        try container.encodeIfPresent(cacheKey, forKey: .cacheKey)
    }
}

/// Describes a cache invalidation, deletion, or full-clear event emitted by ``AO3Cache``.
public struct AO3CacheInvalidation: Sendable, Equatable, Hashable {
    /// Why the affected cache entries became invalid.
    public enum Reason: Sendable, Equatable, Hashable {
        /// One or more entries were expired via `invalidate(...)`.
        case invalidated
        /// One or more entries were removed via `delete(...)`.
        case deleted
        /// The entire cache was cleared via `clearAll()`.
        case clearedAll
    }

    public let reason: Reason
    /// Resolved cache keys affected by this event. Empty for `.clearedAll`.
    public let keys: Set<String>
    /// Typed endpoints affected as a whole by this event (including cascaded `relatedEndpoints`). Empty for `.clearedAll`, manual-key-only targets, or raw string-key invalidations.
    public let endpoints: Set<AO3Endpoint>

    public init(reason: Reason, keys: Set<String>, endpoints: Set<AO3Endpoint>) {
        self.reason = reason
        self.keys = keys
        self.endpoints = endpoints
    }

    /// Returns `true` if this event invalidates or removes the given loaded result.
    public func affects<Value: Sendable>(_ loaded: AO3Loaded<Value>) -> Bool {
        if reason == .clearedAll { return true }
        if let cacheKey = loaded.cacheKey, keys.contains(cacheKey) {
            return true
        }
        if let cacheID = loaded.cacheID {
            if endpoints.contains(cacheID.endpoint) {
                return true
            }
            if loaded.cacheKey == nil {
                if keys.contains(cacheID.id) {
                    return true
                }
                let prefix = cacheID.id + "-"
                if keys.contains(where: { $0.hasPrefix(prefix) }) {
                    return true
                }
            }
        }
        return false
    }

    /// Returns `true` if this event invalidates or removes the given endpoint (including any of its sub-keys).
    public func affects(_ endpoint: AO3Endpoint) -> Bool {
        if reason == .clearedAll { return true }
        if endpoints.contains(endpoint) { return true }
        let baseKey = AO3CacheID(endpoint: endpoint).id
        if keys.contains(baseKey) { return true }
        let prefix = baseKey + "-"
        return keys.contains { $0.hasPrefix(prefix) }
    }
}

public enum AO3CacheFallbackStrategy: Sendable {
    /// If the network fetch fails, return the expired/stale cached data if available.
    case useCache
    /// If the network fetch fails, throw the error immediately, ignoring any stale cached data.
    case throwError
    /// Instantly returns cached data if it exists, completely ignoring its expiration date and skipping the network.
    case prioritiseCache
    /// Skips reading from the cache entirely and forces a network fetch. The new data will still be saved to the cache.
    case bypassCache
}
