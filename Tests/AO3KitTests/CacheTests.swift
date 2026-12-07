//
//  CacheTests.swift
//  AO3KitTests
//

import Foundation
import Testing
@testable import AO3Kit

@Suite("Cache Key Safety & AO3Cache Behavior")
struct CacheTests {

    private struct SamplePayload: Codable, Sendable, Equatable {
        let id: Int
        let title: String
    }

    // MARK: - Key Sanitization & APFS Collision Hardening

    @Test("ao3CacheKeySafe is injective across tilde, spaces, and reserved characters")
    func cacheKeySafeIsInjective() {
        let candidates = [
            "a b",
            "a~20b",
            "a/b",
            "a~2Fb",
            "a~b",
            "a~7Eb",
            "tag:name?x=1&y=2",
            "tag~3Aname",
        ]
        let encoded = candidates.map(\.ao3CacheKeySafe)
        #expect(Set(encoded).count == candidates.count)
    }

    @Test("ao3DiskFileName avoids case-insensitive filesystem collisions")
    func diskFileNameAvoidsCaseCollisions() {
        let lower = "tag-fluff".ao3DiskFileName
        let upper = "tag-Fluff".ao3DiskFileName
        let allCaps = "TAG-FLUFF".ao3DiskFileName

        #expect(lower != upper)
        #expect(upper != allCaps)
        #expect(lower != allCaps)
        // Lowercased on disk so APFS / HFS+ sees distinct filenames.
        #expect(upper == upper.lowercased())
    }

    @Test("ao3DiskFileName caps long keys while keeping distinct suffixes unique")
    func diskFileNameCapsLongKeys() {
        let prefix = String(repeating: "a", count: 220)
        let first = (prefix + "-one").ao3DiskFileName
        let second = (prefix + "-two").ao3DiskFileName

        #expect(first != second)
        #expect(first.utf8.count <= 220)
        #expect(second.utf8.count <= 220)
    }

    // MARK: - Memory & Disk Round-Trips

    @Test("Stores, retrieves, and tracks cachedAt in memory-only cache")
    func memoryRoundTripAndProvenance() async throws {
        let cache = AO3Cache(storageStrategy: .memoryOnly)
        let endpoint = AO3Endpoint.work(id: 101, route: .main)
        let payload = SamplePayload(id: 101, title: "Memory Test")

        let before = Date()
        try await cache.set(payload, for: endpoint)
        let response: AO3CacheResponse<SamplePayload> = try await cache.get(for: endpoint)

        #expect(response.state == .upToDate)
        #expect(response.data == payload)
        let cachedAt = try #require(response.cachedAt)
        #expect(cachedAt >= before.addingTimeInterval(-1))
    }

    @Test("Persists and reloads entries across disk-only cache instances")
    func diskPersistenceRoundTrip() async throws {
        let dirName = "AO3KitTests-\(UUID().uuidString)"
        let endpoint = AO3Endpoint.work(id: 202, route: .main)
        let payload = SamplePayload(id: 202, title: "Disk Test")

        let writer = AO3Cache(diskDirectoryName: dirName, storageStrategy: .diskOnly)
        try await writer.set(payload, for: endpoint)

        let reader = AO3Cache(diskDirectoryName: dirName, storageStrategy: .diskOnly)
        let response: AO3CacheResponse<SamplePayload> = try await reader.get(for: endpoint)

        #expect(response.state == .upToDate)
        #expect(response.data == payload)
        #expect(response.cachedAt != nil)

        await reader.clearAll()
    }

    // MARK: - Expiration Strategies & Invalidation

    @Test("Respects keepUntilReplaced vs discard expiration strategies")
    func expirationStrategies() async throws {
        let endpoint = AO3Endpoint.work(id: 303, route: .main)
        let payload = SamplePayload(id: 303, title: "Expiring")

        let keepCache = AO3Cache(
            defaultTTL: -1,
            storageStrategy: .memoryOnly,
            expirationStrategy: .keepUntilReplaced
        )
        try await keepCache.set(payload, for: endpoint)
        let firstKeep: AO3CacheResponse<SamplePayload> = try await keepCache.get(for: endpoint)
        let secondKeep: AO3CacheResponse<SamplePayload> = try await keepCache.get(for: endpoint)
        #expect(firstKeep.state == .expired)
        #expect(firstKeep.data == payload)
        #expect(secondKeep.state == .expired)

        let discardCache = AO3Cache(
            defaultTTL: -1,
            storageStrategy: .memoryOnly,
            expirationStrategy: .discard
        )
        try await discardCache.set(payload, for: endpoint)
        let firstDiscard: AO3CacheResponse<SamplePayload> = try await discardCache.get(for: endpoint)
        let secondDiscard: AO3CacheResponse<SamplePayload> = try await discardCache.get(for: endpoint)
        #expect(firstDiscard.state == .discarded)
        #expect(firstDiscard.data == payload)
        #expect(secondDiscard.state == .notFound)
        #expect(secondDiscard.data == nil)
    }

    @Test("Invalidating an endpoint expires its paginated sub-keys too")
    func invalidatesPaginatedSubKeys() async throws {
        let cache = AO3Cache(storageStrategy: .memoryOnly)
        let endpoint = AO3Endpoint.tag(name: "Fluff", route: .works)
        let page1 = SamplePayload(id: 1, title: "Page 1")
        let page2 = SamplePayload(id: 2, title: "Page 2")

        try await cache.set(page1, for: endpoint, manualKey: "page-1")
        try await cache.set(page2, for: endpoint, manualKey: "page-2")

        await cache.invalidate(for: endpoint)

        let r1: AO3CacheResponse<SamplePayload> = try await cache.get(for: endpoint, manualKey: "page-1")
        let r2: AO3CacheResponse<SamplePayload> = try await cache.get(for: endpoint, manualKey: "page-2")
        #expect(r1.state == .expired)
        #expect(r2.state == .expired)
    }

    // MARK: - Schema Versioning

    @Test("Evicts disk entries written with an older schemaVersion as clean cache misses")
    func evictsOutdatedSchemaVersion() async throws {
        let dirName = "AO3KitTests-Schema-\(UUID().uuidString)"
        let cache = AO3Cache(diskDirectoryName: dirName, storageStrategy: .diskOnly)
        let endpoint = AO3Endpoint.work(id: 404, route: .main)

        // Write a valid entry first so the directory exists, then overwrite its file with schemaVersion = 0.
        try await cache.set(SamplePayload(id: 404, title: "Fresh"), for: endpoint)

        let cachesDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let fileURL = cachesDir
            .appendingPathComponent(dirName)
            .appendingPathComponent(AO3CacheID(endpoint: endpoint).id.ao3DiskFileName)

        let legacyPayload = try JSONEncoder().encode(SamplePayload(id: 404, title: "Legacy"))
        struct LegacyEnvelope: Codable {
            let schemaVersion: Int
            let expirationDate: Date
            let cachedAt: Date
            let payload: Data
        }
        let legacyData = try JSONEncoder().encode(
            LegacyEnvelope(
                schemaVersion: 0,
                expirationDate: Date().addingTimeInterval(3600),
                cachedAt: Date(),
                payload: legacyPayload
            )
        )
        try legacyData.write(to: fileURL, options: .atomic)

        let response: AO3CacheResponse<SamplePayload> = try await cache.get(for: endpoint)
        #expect(response.state == .notFound)
        #expect(response.data == nil)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))

        await cache.clearAll()
    }
}
