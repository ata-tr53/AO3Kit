//
//  AO3Cache.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 29.09.2026.
//

import Foundation

public actor AO3Cache {
    
    private final class MemoryEntry: NSObject {
        var expirationDate: Date
        let cachedAt: Date
        let payload: Data
        
        init(expirationDate: Date, cachedAt: Date, payload: Data) {
            self.expirationDate = expirationDate
            self.cachedAt = cachedAt
            self.payload = payload
        }
    }
    
    /// Schema version written into disk cache envelopes. Bump when persisted response models change incompatibly.
    public static let schemaVersion: Int = 1
    
    private struct DiskEntry: Codable {
        let schemaVersion: Int
        let expirationDate: Date
        let cachedAt: Date
        let payload: Data
        
        init(schemaVersion: Int = AO3Cache.schemaVersion, expirationDate: Date, cachedAt: Date, payload: Data) {
            self.schemaVersion = schemaVersion
            self.expirationDate = expirationDate
            self.cachedAt = cachedAt
            self.payload = payload
        }
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 0
            self.expirationDate = try container.decode(Date.self, forKey: .expirationDate)
            self.cachedAt = try container.decodeIfPresent(Date.self, forKey: .cachedAt) ?? self.expirationDate
            self.payload = try container.decode(Data.self, forKey: .payload)
        }
    }
    
    private let fileManager = FileManager.default
    private let diskCacheURL: URL
    
    private static let indexFileName = "AO3Cache_Index.json"
    private var indexURL: URL { diskCacheURL.appendingPathComponent(Self.indexFileName) }
    
    private var trackedKeys: Set<String> = []
    private var fileNameToKey: [String: String] = [:]
    private var invalidationContinuations: [UUID: AsyncStream<AO3CacheInvalidation>.Continuation] = [:]
    
    private let memoryCache = NSCache<NSString, MemoryEntry>()
    
    public let defaultTTL: TimeInterval
    public let storageStrategy: AO3CacheStrategy
    public let expirationStrategy: AO3CacheExpirationStrategy
    public let diskByteLimit: Int
    
    private var usesMemory: Bool { storageStrategy == .memoryOnly || storageStrategy == .both }
    private var usesDisk: Bool { storageStrategy == .diskOnly || storageStrategy == .both }
    
    public init(
        diskDirectoryName: String = "AO3KitCache",
        defaultTTL: TimeInterval = 360,
        storageStrategy: AO3CacheStrategy = .both,
        expirationStrategy: AO3CacheExpirationStrategy = .keepUntilReplaced,
        memoryCountLimit: Int = 100,
        diskByteLimit: Int = 50 * 1024 * 1024
    ) {
        self.defaultTTL = defaultTTL
        self.storageStrategy = storageStrategy
        self.expirationStrategy = expirationStrategy
        self.diskByteLimit = diskByteLimit
        
        self.memoryCache.countLimit = memoryCountLimit
        
        let fallbackDir = fileManager.temporaryDirectory
        let baseCacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fallbackDir
        let cacheDir = baseCacheDir.appendingPathComponent(diskDirectoryName)
        self.diskCacheURL = cacheDir
        
        if storageStrategy != .memoryOnly {
            if !fileManager.fileExists(atPath: cacheDir.path) {
                try? fileManager.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            }
            
            let savedIndexURL = cacheDir.appendingPathComponent(Self.indexFileName)
            if let data = try? Data(contentsOf: savedIndexURL),
               let savedKeys = try? JSONDecoder().decode(Set<String>.self, from: data) {
                self.trackedKeys = savedKeys
                for key in savedKeys {
                    let safeName = Self.computeSafeFileName(for: key)
                    self.fileNameToKey[safeName] = key
                }
            }
        }
    }
    
    deinit {
        for continuation in invalidationContinuations.values {
            continuation.finish()
        }
    }
    
    // MARK: - Invalidation Stream
    
    /// Returns an `AsyncStream` that yields an ``AO3CacheInvalidation`` whenever entries in this cache
    /// are invalidated, deleted, or cleared.
    ///
    /// The stream automatically unregisters itself when the consuming task is cancelled or finishes.
    public func invalidations() -> AsyncStream<AO3CacheInvalidation> {
        let id = UUID()
        return AsyncStream { continuation in
            self.invalidationContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeInvalidationContinuation(id: id)
                }
            }
        }
    }
    
    private func removeInvalidationContinuation(id: UUID) {
        invalidationContinuations.removeValue(forKey: id)
    }
    
    private func emitInvalidation(_ event: AO3CacheInvalidation) {
        guard !invalidationContinuations.isEmpty else { return }
        for continuation in invalidationContinuations.values {
            continuation.yield(event)
        }
    }
    
    // MARK: - Write (AO3CacheID / Manual Key)
    
    public func set<T: Codable & Sendable>(
        _ value: T,
        for id: AO3CacheID? = nil,
        manualKey: String? = nil,
        ttl: TimeInterval? = nil
    ) throws {
        guard let key = Self.resolveKey(id: id, manualKey: manualKey) else { return }
        
        let now = Date()
        let expiration = now.addingTimeInterval(ttl ?? defaultTTL)
        let payload = try JSONEncoder().encode(value)
        let safeName = safeFileName(for: key)
        
        if trackedKeys.insert(key).inserted {
            fileNameToKey[safeName] = key
            persistIndexIfNeeded()
        }
        
        if usesMemory {
            let entry = MemoryEntry(expirationDate: expiration, cachedAt: now, payload: payload)
            memoryCache.setObject(entry, forKey: NSString(string: key))
        }
        
        if usesDisk {
            let diskEntry = DiskEntry(expirationDate: expiration, cachedAt: now, payload: payload)
            let fileURL = diskCacheURL.appendingPathComponent(safeName)
            let entryData = try JSONEncoder().encode(diskEntry)
            try? entryData.write(to: fileURL, options: Self.diskWriteOptions)
            
            enforceDiskLimit()
        }
    }
    
    public func set<T: Codable & Sendable>(
        _ value: T,
        for endpoint: AO3Endpoint,
        manualKey: String? = nil,
        ttl: TimeInterval? = nil
    ) throws {
        try set(value, for: AO3CacheID(endpoint: endpoint), manualKey: manualKey, ttl: ttl)
    }
    
    // MARK: - Read (AO3CacheID / Manual Key)
    
    public func get<T: Codable & Sendable>(
        for id: AO3CacheID? = nil,
        manualKey: String? = nil,
        as type: T.Type = T.self
    ) throws -> AO3CacheResponse<T> {
        guard let key = Self.resolveKey(id: id, manualKey: manualKey) else {
            return AO3CacheResponse(data: nil, state: .notFound)
        }
        
        let safeName = safeFileName(for: key)
        var foundPayload: Data? = nil
        var foundExpiration: Date? = nil
        var foundCachedAt: Date? = nil
        
        if usesMemory, let memoryEntry = memoryCache.object(forKey: NSString(string: key)) {
            foundPayload = memoryEntry.payload
            foundExpiration = memoryEntry.expirationDate
            foundCachedAt = memoryEntry.cachedAt
        } else if usesDisk {
            var fileURL = diskCacheURL.appendingPathComponent(safeName)
            if let entryData = try? Data(contentsOf: fileURL),
               let diskEntry = try? JSONDecoder().decode(DiskEntry.self, from: entryData) {
                if diskEntry.schemaVersion != Self.schemaVersion {
                    removeKeys([key])
                } else {
                    foundPayload = diskEntry.payload
                    foundExpiration = diskEntry.expirationDate
                    foundCachedAt = diskEntry.cachedAt
                    
                    if usesMemory {
                        let memEntry = MemoryEntry(expirationDate: diskEntry.expirationDate, cachedAt: diskEntry.cachedAt, payload: diskEntry.payload)
                        memoryCache.setObject(memEntry, forKey: NSString(string: key))
                    }
                    
                    var resourceValues = URLResourceValues()
                    resourceValues.contentAccessDate = Date()
                    try? fileURL.setResourceValues(resourceValues)
                }
            }
        }
        
        guard let payload = foundPayload, let expiration = foundExpiration else {
            return AO3CacheResponse(data: nil, state: .notFound)
        }
        
        let decodedData = try JSONDecoder().decode(T.self, from: payload)
        
        if expiration > Date() {
            return AO3CacheResponse(data: decodedData, state: .upToDate, cachedAt: foundCachedAt)
        } else {
            if expirationStrategy == .discard {
                removeKeys([key])
                return AO3CacheResponse(data: decodedData, state: .discarded, cachedAt: foundCachedAt)
            }
            return AO3CacheResponse(data: decodedData, state: .expired, cachedAt: foundCachedAt)
        }
    }
    
    public func get<T: Codable & Sendable>(
        for endpoint: AO3Endpoint,
        manualKey: String? = nil,
        as type: T.Type = T.self
    ) throws -> AO3CacheResponse<T> {
        try get(for: AO3CacheID(endpoint: endpoint), manualKey: manualKey, as: type)
    }
    
    // MARK: - Invalidation & Deletion (AO3CacheID / Manual Key)
    
    public func invalidate(
        for id: AO3CacheID? = nil,
        manualKey: String? = nil,
        minimumRelation: AO3CacheRelation? = .immediate
    ) {
        let targets = collectTargets(for: id, manualKey: manualKey, minimumRelation: minimumRelation)
        expireKeys(targets.keys)
        if !targets.keys.isEmpty || !targets.endpoints.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .invalidated, keys: targets.keys, endpoints: targets.endpoints))
        }
    }
    
    public func invalidate(
        for endpoint: AO3Endpoint,
        manualKey: String? = nil,
        minimumRelation: AO3CacheRelation? = .immediate
    ) {
        invalidate(for: AO3CacheID(endpoint: endpoint), manualKey: manualKey, minimumRelation: minimumRelation)
    }
    
    public func delete(
        for id: AO3CacheID? = nil,
        manualKey: String? = nil,
        minimumRelation: AO3CacheRelation? = nil
    ) {
        let targets = collectTargets(for: id, manualKey: manualKey, minimumRelation: minimumRelation)
        removeKeys(targets.keys)
        if !targets.keys.isEmpty || !targets.endpoints.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .deleted, keys: targets.keys, endpoints: targets.endpoints))
        }
    }
    
    public func delete(
        for endpoint: AO3Endpoint,
        manualKey: String? = nil,
        minimumRelation: AO3CacheRelation? = nil
    ) {
        delete(for: AO3CacheID(endpoint: endpoint), manualKey: manualKey, minimumRelation: minimumRelation)
    }
    
    // MARK: - Maintenance
    
    public func clearAll() {
        memoryCache.removeAllObjects()
        trackedKeys.removeAll()
        fileNameToKey.removeAll()
        
        if usesDisk {
            try? fileManager.removeItem(at: diskCacheURL)
            try? fileManager.createDirectory(at: diskCacheURL, withIntermediateDirectories: true)
        }
        
        emitInvalidation(AO3CacheInvalidation(reason: .clearedAll, keys: [], endpoints: []))
    }
    
    /// Sweeps the disk cache and deletes any file whose expiration date has passed.
    public func purgeExpired() {
        guard usesDisk,
              let fileURLs = try? fileManager.contentsOfDirectory(at: diskCacheURL, includingPropertiesForKeys: nil) else { return }
        
        var didRemoveKey = false
        let now = Date()
        
        for fileURL in fileURLs where fileURL.lastPathComponent != Self.indexFileName {
            guard let data = try? Data(contentsOf: fileURL),
                  let entry = try? JSONDecoder().decode(DiskEntry.self, from: data) else { continue }
            
            if entry.schemaVersion != Self.schemaVersion || entry.expirationDate < now {
                try? fileManager.removeItem(at: fileURL)
                if let key = fileNameToKey.removeValue(forKey: fileURL.lastPathComponent) {
                    memoryCache.removeObject(forKey: NSString(string: key))
                    trackedKeys.remove(key)
                    didRemoveKey = true
                }
            }
        }
        
        if didRemoveKey {
            persistIndexIfNeeded()
        }
    }
    
    /// Trims the disk cache down to `diskByteLimit` by evicting Least Recently Used (LRU) files.
    private func enforceDiskLimit() {
        guard usesDisk, diskByteLimit > 0 else { return }
        
        let keys: [URLResourceKey] = [.fileSizeKey, .contentAccessDateKey]
        guard let fileURLs = try? fileManager.contentsOfDirectory(at: diskCacheURL, includingPropertiesForKeys: keys) else { return }
        
        var totalSize = 0
        var cacheFiles: [(url: URL, size: Int, accessDate: Date)] = []
        
        for url in fileURLs where url.lastPathComponent != Self.indexFileName {
            if let resources = try? url.resourceValues(forKeys: Set(keys)),
               let size = resources.fileSize,
               let accessDate = resources.contentAccessDate {
                totalSize += size
                cacheFiles.append((url: url, size: size, accessDate: accessDate))
            }
        }
        
        guard totalSize > diskByteLimit else { return }
        
        cacheFiles.sort { $0.accessDate < $1.accessDate }
        var didRemoveKey = false
        
        for file in cacheFiles {
            try? fileManager.removeItem(at: file.url)
            if let key = fileNameToKey.removeValue(forKey: file.url.lastPathComponent) {
                trackedKeys.remove(key)
                didRemoveKey = true
            }
            totalSize -= file.size
            if totalSize <= diskByteLimit { break }
        }
        
        if didRemoveKey {
            persistIndexIfNeeded()
        }
    }
    
    // MARK: - Deprecated String-Key API
    
    @available(*, deprecated, message: "Use set(_:for:manualKey:ttl:) with AO3CacheID or AO3Endpoint instead.")
    public func set<T: Codable & Sendable>(_ value: T, forKey key: String, ttl: TimeInterval? = nil) throws {
        try set(value, for: nil, manualKey: key, ttl: ttl)
    }
    
    @available(*, deprecated, message: "Use get(for:manualKey:as:) with AO3CacheID or AO3Endpoint instead.")
    public func get<T: Codable & Sendable>(forKey key: String, as type: T.Type = T.self) throws -> AO3CacheResponse<T> {
        try get(for: nil, manualKey: key, as: type)
    }
    
    @available(*, deprecated, message: "Use delete(for:manualKey:minimumRelation:) with AO3CacheID or AO3Endpoint instead.")
    public func delete(forKey key: String) {
        delete(for: nil, manualKey: key)
    }
    
    @available(*, deprecated, message: "Use invalidate(for:manualKey:minimumRelation:) with AO3CacheID or AO3Endpoint instead.")
    public func invalidate(containing substring: String) {
        let matchingKeys = trackedKeys.filter { $0.localizedStandardContains(substring) }
        expireKeys(matchingKeys)
        if !matchingKeys.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .invalidated, keys: matchingKeys, endpoints: []))
        }
    }
    
    @available(*, deprecated, message: "Use invalidate(for:manualKey:minimumRelation:) with AO3CacheID or AO3Endpoint instead.")
    public func invalidate(withPrefix prefix: String) {
        let matchingKeys = trackedKeys.filter { $0.hasPrefix(prefix) }
        expireKeys(matchingKeys)
        if !matchingKeys.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .invalidated, keys: matchingKeys, endpoints: []))
        }
    }
    
    @available(*, deprecated, message: "Use delete(for:manualKey:minimumRelation:) with AO3CacheID or AO3Endpoint instead.")
    public func delete(containing substring: String) {
        let matchingKeys = trackedKeys.filter { $0.localizedStandardContains(substring) }
        removeKeys(matchingKeys)
        if !matchingKeys.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .deleted, keys: matchingKeys, endpoints: []))
        }
    }
    
    @available(*, deprecated, message: "Use delete(for:manualKey:minimumRelation:) with AO3CacheID or AO3Endpoint instead.")
    public func delete(withPrefix prefix: String) {
        let matchingKeys = trackedKeys.filter { $0.hasPrefix(prefix) }
        removeKeys(matchingKeys)
        if !matchingKeys.isEmpty {
            emitInvalidation(AO3CacheInvalidation(reason: .deleted, keys: matchingKeys, endpoints: []))
        }
    }
    
    // MARK: - Helpers
    
    /// Computes the canonical storage key used by ``AO3Cache`` for the given `id` and optional `manualKey`.
    public static func resolveKey(id: AO3CacheID?, manualKey: String?) -> String? {
        switch (id, manualKey) {
        case (let id?, let manual?) where !manual.isEmpty:
            return "\(id.id)-\(manual.ao3CacheKeySafe)"
        case (let id?, _):
            return id.id
        case (nil, let manual?) where !manual.isEmpty:
            return manual
        default:
            return nil
        }
    }
    
    private func collectTargets(
        for id: AO3CacheID?,
        manualKey: String?,
        minimumRelation: AO3CacheRelation?
    ) -> (keys: Set<String>, endpoints: Set<AO3Endpoint>) {
        var keys = Set<String>()
        var endpoints = Set<AO3Endpoint>()
        let hasManualKey = !(manualKey?.isEmpty ?? true)
        
        if let primaryKey = Self.resolveKey(id: id, manualKey: manualKey) {
            keys.insert(primaryKey)
            // If targeting an AO3CacheID without a specific manualKey, also match sub-keyed variants (e.g. pagination).
            if let id, !hasManualKey {
                endpoints.insert(id.endpoint)
                let prefix = primaryKey + "-"
                for tracked in trackedKeys where tracked.hasPrefix(prefix) {
                    keys.insert(tracked)
                }
            }
        }
        
        if let id, let minimumRelation {
            for related in id.relatedEndpoints(minimumRelation: minimumRelation) {
                endpoints.insert(related.endpoint)
                let relatedKey = related.id
                keys.insert(relatedKey)
                let prefix = relatedKey + "-"
                for tracked in trackedKeys where tracked.hasPrefix(prefix) {
                    keys.insert(tracked)
                }
            }
        }
        
        return (keys, endpoints)
    }
    
    private func expireKeys(_ keys: Set<String>) {
        guard !keys.isEmpty else { return }
        
        for key in keys {
            if usesMemory, let memoryEntry = memoryCache.object(forKey: NSString(string: key)) {
                memoryEntry.expirationDate = .distantPast
            }
            
            if usesDisk {
                let fileURL = diskCacheURL.appendingPathComponent(safeFileName(for: key))
                if let entryData = try? Data(contentsOf: fileURL),
                   let diskEntry = try? JSONDecoder().decode(DiskEntry.self, from: entryData) {
                    let expiredEntry = DiskEntry(expirationDate: .distantPast, cachedAt: diskEntry.cachedAt, payload: diskEntry.payload)
                    if let updatedData = try? JSONEncoder().encode(expiredEntry) {
                        try? updatedData.write(to: fileURL, options: Self.diskWriteOptions)
                    }
                }
            }
        }
    }
    
    private func removeKeys(_ keys: Set<String>) {
        guard !keys.isEmpty else { return }
        
        for key in keys {
            let safeName = safeFileName(for: key)
            memoryCache.removeObject(forKey: NSString(string: key))
            if usesDisk {
                let fileURL = diskCacheURL.appendingPathComponent(safeName)
                try? fileManager.removeItem(at: fileURL)
            }
            fileNameToKey.removeValue(forKey: safeName)
            trackedKeys.remove(key)
        }
        
        persistIndexIfNeeded()
    }
    
    private func persistIndexIfNeeded() {
        guard usesDisk else { return }
        try? JSONEncoder().encode(trackedKeys).write(to: indexURL, options: Self.diskWriteOptions)
    }
    
    private static var diskWriteOptions: Data.WritingOptions {
        #if os(iOS) || os(watchOS) || os(tvOS) || os(visionOS)
        return [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        return [.atomic]
        #endif
    }
    
    private func safeFileName(for key: String) -> String {
        Self.computeSafeFileName(for: key)
    }
    
    private static func computeSafeFileName(for key: String) -> String {
        key.ao3DiskFileName
    }
}
