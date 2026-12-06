//
//  AO3CacheModels.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 29.09.2026.
//

import Foundation

public enum AO3CacheStrategy: Sendable {
    case memoryOnly
    case diskOnly
    case both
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

/// Wraps a fetched AO3Kit value alongside its `AO3DataSource` provenance.
public struct AO3Loaded<Value: Sendable>: Sendable {
    public let value: Value
    public let source: AO3DataSource

    public init(value: Value, source: AO3DataSource) {
        self.value = value
        self.source = source
    }

    public var isFromCache: Bool { source.isFromCache }
    public var isStale: Bool { source.isStale }
    public var cachedAt: Date? { source.cachedAt }

    public func map<U: Sendable>(_ transform: (Value) throws -> U) rethrows -> AO3Loaded<U> {
        AO3Loaded<U>(value: try transform(value), source: source)
    }
}

extension AO3Loaded: Equatable where Value: Equatable {}
extension AO3Loaded: Hashable where Value: Hashable {}
extension AO3Loaded: Codable where Value: Codable {}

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
