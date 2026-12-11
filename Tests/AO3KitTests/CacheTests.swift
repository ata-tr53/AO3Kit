//
//  CacheTests.swift
//  AO3KitTests
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
#if canImport(CryptoKit)
import CryptoKit
#endif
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

    // MARK: - Invalidation Stream & AO3Loaded Identity

    @Test("Emits invalidation events on invalidate, delete, and clearAll without firing on set")
    func invalidationStreamDeliversLifecycleEvents() async throws {
        let cache = AO3Cache(storageStrategy: .memoryOnly)
        let workEndpoint = AO3Endpoint.work(id: 505, route: .main)
        let otherEndpoint = AO3Endpoint.work(id: 606, route: .main)
        let workLoaded = AO3Loaded(
            value: SamplePayload(id: 505, title: "Target"),
            source: .network,
            cacheID: AO3CacheID(endpoint: workEndpoint),
            cacheKey: AO3Cache.resolveKey(id: AO3CacheID(endpoint: workEndpoint), manualKey: nil)
        )
        let otherLoaded = AO3Loaded(
            value: SamplePayload(id: 606, title: "Other"),
            source: .network,
            cacheID: AO3CacheID(endpoint: otherEndpoint),
            cacheKey: AO3Cache.resolveKey(id: AO3CacheID(endpoint: otherEndpoint), manualKey: nil)
        )

        let stream = await cache.invalidations()
        var iterator = stream.makeAsyncIterator()

        // Writing should not emit an invalidation event.
        try await cache.set(workLoaded.value, for: workEndpoint)

        await cache.invalidate(for: workEndpoint)
        let invalidated = try #require(await iterator.next())
        #expect(invalidated.reason == .invalidated)
        #expect(invalidated.affects(workLoaded))
        #expect(invalidated.affects(workEndpoint))
        #expect(!invalidated.affects(otherLoaded))
        #expect(!invalidated.affects(otherEndpoint))

        await cache.delete(for: workEndpoint)
        let deleted = try #require(await iterator.next())
        #expect(deleted.reason == .deleted)
        #expect(deleted.affects(workLoaded))
        #expect(!deleted.affects(otherLoaded))

        await cache.clearAll()
        let cleared = try #require(await iterator.next())
        #expect(cleared.reason == .clearedAll)
        #expect(cleared.affects(workLoaded))
        #expect(cleared.affects(otherLoaded))
        #expect(cleared.affects(otherEndpoint))
    }

    @Test("Invalidation events distinguish manual sub-keys and include cascaded related endpoints")
    func invalidationStreamHandlesSubKeysAndCascadingRelations() async throws {
        let cache = AO3Cache(storageStrategy: .memoryOnly)
        let tagEndpoint = AO3Endpoint.tag(name: "Fluff", route: .works)
        let tagID = AO3CacheID(endpoint: tagEndpoint)

        let page1Loaded = AO3Loaded(
            value: SamplePayload(id: 1, title: "Page 1"),
            source: .network,
            cacheID: tagID,
            cacheKey: AO3Cache.resolveKey(id: tagID, manualKey: "page-1")
        )
        let page2Loaded = AO3Loaded(
            value: SamplePayload(id: 2, title: "Page 2"),
            source: .network,
            cacheID: tagID,
            cacheKey: AO3Cache.resolveKey(id: tagID, manualKey: "page-2")
        )

        try await cache.set(page1Loaded.value, for: tagEndpoint, manualKey: "page-1")
        try await cache.set(page2Loaded.value, for: tagEndpoint, manualKey: "page-2")

        let stream = await cache.invalidations()
        var iterator = stream.makeAsyncIterator()

        // Narrow manualKey invalidation should only affect page-2, not page-1.
        await cache.invalidate(for: tagEndpoint, manualKey: "page-2", minimumRelation: nil)
        let page2Event = try #require(await iterator.next())
        #expect(page2Event.affects(page2Loaded))
        #expect(!page2Event.affects(page1Loaded))
        #expect(page2Event.affects(tagEndpoint))

        // Whole-endpoint invalidation should affect both pages.
        await cache.invalidate(for: tagEndpoint)
        let wholeTagEvent = try #require(await iterator.next())
        #expect(wholeTagEvent.affects(page1Loaded))
        #expect(wholeTagEvent.affects(page2Loaded))

        // Cascading invalidation from work .main should also affect immediate related routes (e.g. .fullWork).
        let workMain = AO3Endpoint.work(id: 707, route: .main)
        let workFull = AO3Endpoint.work(id: 707, route: .fullWork)
        let fullWorkLoaded = AO3Loaded(
            value: SamplePayload(id: 707, title: "Full Work"),
            source: .network,
            cacheID: AO3CacheID(endpoint: workFull),
            cacheKey: AO3Cache.resolveKey(id: AO3CacheID(endpoint: workFull), manualKey: nil)
        )

        await cache.invalidate(for: workMain, minimumRelation: .immediate)
        let cascadeEvent = try #require(await iterator.next())
        #expect(cascadeEvent.affects(workMain))
        #expect(cascadeEvent.affects(workFull))
        #expect(cascadeEvent.affects(fullWorkLoaded))
    }

    @Test("AO3Loaded preserves cache identity across map and encodes/decodes cacheKey")
    func loadedPreservesCacheIdentity() throws {
        let endpoint = AO3Endpoint.work(id: 808, route: .main)
        let cacheID = AO3CacheID(endpoint: endpoint)
        let cacheKey = AO3Cache.resolveKey(id: cacheID, manualKey: "metadata")
        let loaded = AO3Loaded(
            value: SamplePayload(id: 808, title: "Original"),
            source: .network,
            cacheID: cacheID,
            cacheKey: cacheKey
        )

        let mapped = loaded.map(\.title)
        #expect(mapped.value == "Original")
        #expect(mapped.cacheID == cacheID)
        #expect(mapped.cacheKey == cacheKey)

        let data = try JSONEncoder().encode(loaded)
        let decoded = try JSONDecoder().decode(AO3Loaded<SamplePayload>.self, from: data)
        #expect(decoded.value == loaded.value)
        #expect(decoded.source == loaded.source)
        #expect(decoded.cacheKey == cacheKey)
        #expect(decoded.cacheID == nil)
    }

    // MARK: - Sensitivity & Disk Cache Policy

    @Test("Classifies public vs sensitive endpoints and elevates logged-in user routes in AO3Client")
    func endpointSensitivityAndDynamicElevation() {
        #expect(AO3Endpoint.work(id: 1, route: .main).cacheSensitivity == .public)
        #expect(AO3Endpoint.user(username: "alice", route: .profile).cacheSensitivity == .public)
        #expect(AO3Endpoint.user(username: "alice", route: .inbox).cacheSensitivity == .sensitive)
        #expect(AO3Endpoint.user(username: "alice", route: .history()).cacheSensitivity == .sensitive)
        #expect(AO3Endpoint.user(username: "alice", route: .preferences()).cacheSensitivity == .sensitive)
        #expect(AO3Endpoint.user(username: "alice", route: .muted).cacheSensitivity == .sensitive)
        #expect(AO3Endpoint.user(username: "alice", route: .blocked).cacheSensitivity == .sensitive)
        #expect(AO3Endpoint.work(id: 1, route: .edit).cacheSensitivity == .sensitive)

        let client = AO3Client(
            session: AO3Session.makeEphemeral(),
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        let aliceProfile = AO3CacheID(endpoint: .user(username: "Alice", route: .profile))
        let bobProfile = AO3CacheID(endpoint: .user(username: "Bob", route: .profile))

        #expect(client.cacheSensitivity(for: aliceProfile) == .public)
        #expect(client.cacheSensitivity(for: nil) == .public)
        client.cachedUsername = "alice"
        #expect(client.cacheSensitivity(for: aliceProfile) == .sensitive)
        #expect(client.cacheSensitivity(for: bobProfile) == .public)
        #expect(client.cacheSensitivity(for: nil) == .sensitive)
    }

    @Test("Disk cache policy .publicOnly keeps sensitive entries out of disk and purges prior disk copies on elevation")
    func diskCachePolicyPublicOnlyVsAll() async throws {
        let tempBase = FileManager.default.temporaryDirectory
        let dirName = "AO3KitTests-Policy-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(dirName)
        defer { try? FileManager.default.removeItem(at: cacheDir) }

        let publicWork = AO3Endpoint.work(id: 901, route: .main)
        let privateInbox = AO3Endpoint.user(username: "alice", route: .inbox)
        let aliceProfile = AO3Endpoint.user(username: "alice", route: .profile)

        let publicOnlyCache = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both(.publicOnly)
        )

        // 1. Public entry writes to both memory and disk; sensitive entry stays in memory only.
        try await publicOnlyCache.set(SamplePayload(id: 1, title: "Work"), for: publicWork)
        try await publicOnlyCache.set(SamplePayload(id: 2, title: "Inbox"), for: privateInbox)

        let workFile = cacheDir.appendingPathComponent(AO3CacheID(endpoint: publicWork).id.ao3DiskFileName)
        let inboxFile = cacheDir.appendingPathComponent(AO3CacheID(endpoint: privateInbox).id.ao3DiskFileName)
        #expect(FileManager.default.fileExists(atPath: workFile.path))
        #expect(!FileManager.default.fileExists(atPath: inboxFile.path))

        // Inbox is still served from memory, and its key must not leak into AO3Cache_Index.json.
        let memInbox: AO3CacheResponse<SamplePayload> = try await publicOnlyCache.get(for: privateInbox)
        #expect(memInbox.state == .upToDate)
        let indexURL = cacheDir.appendingPathComponent("AO3Cache_Index.json")
        let indexData = try Data(contentsOf: indexURL)
        let indexedKeys = try JSONDecoder().decode(Set<String>.self, from: indexData)
        #expect(indexedKeys.contains(AO3CacheID(endpoint: publicWork).id))
        #expect(!indexedKeys.contains(AO3CacheID(endpoint: privateInbox).id))

        // 2. Previously cached public disk file is removed if later elevated to .sensitive.
        try await publicOnlyCache.set(SamplePayload(id: 3, title: "Public Profile"), for: aliceProfile)
        let profileFile = cacheDir.appendingPathComponent(AO3CacheID(endpoint: aliceProfile).id.ao3DiskFileName)
        #expect(FileManager.default.fileExists(atPath: profileFile.path))

        try await publicOnlyCache.set(SamplePayload(id: 3, title: "Own Profile"), for: aliceProfile, sensitivity: .sensitive)
        #expect(!FileManager.default.fileExists(atPath: profileFile.path))
        let memProfile: AO3CacheResponse<SamplePayload> = try await publicOnlyCache.get(for: aliceProfile)
        #expect(memProfile.data?.title == "Own Profile")

        // 3. .diskOnly(.publicOnly) skips sensitive entries cleanly.
        let diskOnlyPublic = AO3Cache(
            diskDirectoryName: dirName + "-diskOnly",
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.publicOnly)
        )
        defer { try? FileManager.default.removeItem(at: tempBase.appendingPathComponent(dirName + "-diskOnly")) }
        try await diskOnlyPublic.set(SamplePayload(id: 4, title: "Secret"), for: privateInbox)
        let skipped: AO3CacheResponse<SamplePayload> = try await diskOnlyPublic.get(for: privateInbox)
        #expect(skipped.state == .notFound)

        // 4. .both(.all) persists sensitive entries to disk when explicitly opted in.
        let allDirName = dirName + "-all"
        let allCache = AO3Cache(
            diskDirectoryName: allDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both(.all)
        )
        defer { try? FileManager.default.removeItem(at: tempBase.appendingPathComponent(allDirName)) }
        try await allCache.set(SamplePayload(id: 5, title: "Persisted Inbox"), for: privateInbox)
        let allInboxFile = tempBase
            .appendingPathComponent(allDirName)
            .appendingPathComponent(AO3CacheID(endpoint: privateInbox).id.ao3DiskFileName)
        #expect(FileManager.default.fileExists(atPath: allInboxFile.path))
    }

    // MARK: - Filesystem Hardening

    @Test("Applies owner-only POSIX permissions (0700/0600) and backup exclusion to AO3Cache and AO3ImageStore")
    func diskHardeningPermissionsAndBackupExclusion() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory

        // 1. AO3Cache
        let cacheDirName = "AO3KitTests-HardenedCache-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(cacheDirName)
        defer { try? fm.removeItem(at: cacheDir) }

        let cache = AO3Cache(
            diskDirectoryName: cacheDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both(.publicOnly),
            fileProtection: .complete
        )
        #expect(await cache.fileProtection == .complete)

        let workEndpoint = AO3Endpoint.work(id: 950, route: .main)
        try await cache.set(SamplePayload(id: 950, title: "Hardened"), for: workEndpoint)

        let dirPerms = try fm.attributesOfItem(atPath: cacheDir.path)[.posixPermissions] as? Int
        #expect(dirPerms == 0o700)

        let workFile = cacheDir.appendingPathComponent(AO3CacheID(endpoint: workEndpoint).id.ao3DiskFileName)
        let indexFile = cacheDir.appendingPathComponent("AO3Cache_Index.json")
        let workPerms = try fm.attributesOfItem(atPath: workFile.path)[.posixPermissions] as? Int
        let indexPerms = try fm.attributesOfItem(atPath: indexFile.path)[.posixPermissions] as? Int
        #expect(workPerms == 0o600)
        #expect(indexPerms == 0o600)

        // Re-hardens directory after clearAll()
        await cache.clearAll()
        let postClearPerms = try fm.attributesOfItem(atPath: cacheDir.path)[.posixPermissions] as? Int
        #expect(postClearPerms == 0o700)

        // 2. AO3ImageStore
        let imageDirName = "AO3KitTests-HardenedImages-\(UUID().uuidString)"
        let imageDir = tempBase.appendingPathComponent(imageDirName)
        defer { try? fm.removeItem(at: imageDir) }

        let imageStore = AO3ImageStore(
            diskDirectoryName: imageDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both,
            fileProtection: .complete
        )
        #expect(await imageStore.fileProtection == .complete)

        let imageKey = "icon-test"
        await imageStore.store(Data([0x89, 0x50, 0x4E, 0x47]), forKey: imageKey)

        let imgDirPerms = try fm.attributesOfItem(atPath: imageDir.path)[.posixPermissions] as? Int
        let imgFile = imageDir.appendingPathComponent(imageKey.ao3DiskFileName)
        let imgFilePerms = try fm.attributesOfItem(atPath: imgFile.path)[.posixPermissions] as? Int
        #expect(imgDirPerms == 0o700)
        #expect(imgFilePerms == 0o600)
    }

    // MARK: - Disk Cache Encryption

    @Test("Supports custom payload encryption with optional filename obfuscation on AO3Cache")
    func customEncryptionClosuresAndFilenameObfuscation() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory
        let dirName = "AO3KitTests-CustomEnc-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(dirName)
        defer { try? fm.removeItem(at: cacheDir) }

        let xorConfig = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x5A }) },
            decryptData: { Data($0.map { $0 ^ 0x5A }) },
            obfuscateFileName: { "obf-\(String($0.reversed()))" }
        )

        let endpoint = AO3Endpoint.work(id: 960, route: .main)
        let payload = SamplePayload(id: 960, title: "SuperSecretTitle")

        let writer = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: xorConfig
        )
        try await writer.set(payload, for: endpoint)

        // Plain filename must not exist; obfuscated filename must exist.
        let plainKey = AO3CacheID(endpoint: endpoint).id
        let plainURL = cacheDir.appendingPathComponent(plainKey.ao3DiskFileName)
        let obfURL = cacheDir.appendingPathComponent("obf-\(String(plainKey.reversed()))".ao3DiskFileName)
        #expect(!fm.fileExists(atPath: plainURL.path))
        #expect(fm.fileExists(atPath: obfURL.path))

        // On-disk payload and index must not contain plaintext strings.
        let rawEntry = try Data(contentsOf: obfURL)
        #expect(rawEntry.range(of: Data("SuperSecretTitle".utf8)) == nil)
        let rawIndex = try Data(contentsOf: cacheDir.appendingPathComponent("AO3Cache_Index.json"))
        #expect((try? JSONDecoder().decode(Set<String>.self, from: rawIndex)) == nil)

        // Fresh instance with the same config reloads index and decrypts payload.
        let reader = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: xorConfig
        )
        let loaded: AO3CacheResponse<SamplePayload> = try await reader.get(for: endpoint)
        #expect(loaded.state == .upToDate)
        #expect(loaded.data == payload)

        // Invalidation preserves encryption flag and marks entry expired.
        await reader.invalidate(for: endpoint)
        let expired: AO3CacheResponse<SamplePayload> = try await reader.get(for: endpoint)
        #expect(expired.state == .expired)
        #expect(expired.data == payload)
    }

    #if canImport(CryptoKit)
    @Test("CryptoKit AES-GCM + HMAC preset encrypts AO3Cache and AO3ImageStore and evicts mismatched entries cleanly")
    func cryptoKitEncryptionAndMismatchEviction() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory
        let keyA = SymmetricKey(size: .bits256)
        let keyB = SymmetricKey(size: .bits256)

        // 1. AO3Cache with CryptoKit + HMAC filename obfuscation
        let cacheDirName = "AO3KitTests-CryptoCache-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(cacheDirName)
        defer { try? fm.removeItem(at: cacheDir) }

        let inboxEndpoint = AO3Endpoint.user(username: "alice", route: .inbox)
        let secretPayload = SamplePayload(id: 970, title: "PrivateInboxMessage")

        let writer = AO3Cache(
            diskDirectoryName: cacheDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: true)
        )
        try await writer.set(secretPayload, for: inboxEndpoint)

        let files = try fm.contentsOfDirectory(atPath: cacheDir.path)
            .filter { $0 != "AO3Cache_Index.json" }
        #expect(files.count == 1)
        let entryFileName = try #require(files.first)
        #expect(entryFileName.count == 64)
        #expect(!entryFileName.contains("alice"))

        let rawEntry = try Data(contentsOf: cacheDir.appendingPathComponent(entryFileName))
        #expect(rawEntry.range(of: Data("PrivateInboxMessage".utf8)) == nil)

        let reader = AO3Cache(
            diskDirectoryName: cacheDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: true)
        )
        let loaded: AO3CacheResponse<SamplePayload> = try await reader.get(for: inboxEndpoint)
        #expect(loaded.state == .upToDate)
        #expect(loaded.data == secretPayload)

        // 2. Mode mismatch (.cryptoKit without filename obfuscation -> .none, and wrong key) evicts cleanly
        let mismatchDirName = "AO3KitTests-CryptoMismatch-\(UUID().uuidString)"
        let mismatchDir = tempBase.appendingPathComponent(mismatchDirName)
        defer { try? fm.removeItem(at: mismatchDir) }

        let workEndpoint = AO3Endpoint.work(id: 971, route: .main)
        let plainFile = mismatchDir.appendingPathComponent(AO3CacheID(endpoint: workEndpoint).id.ao3DiskFileName)

        let encWriter = AO3Cache(
            diskDirectoryName: mismatchDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: false)
        )
        try await encWriter.set(SamplePayload(id: 971, title: "EncryptedWork"), for: workEndpoint)
        #expect(fm.fileExists(atPath: plainFile.path))

        // Reading with wrong key evicts as .notFound.
        let wrongKeyReader = AO3Cache(
            diskDirectoryName: mismatchDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: .cryptoKit(key: keyB, obfuscateFileNames: false)
        )
        let wrongKeyResult: AO3CacheResponse<SamplePayload> = try await wrongKeyReader.get(for: workEndpoint)
        #expect(wrongKeyResult.state == .notFound)
        #expect(!fm.fileExists(atPath: plainFile.path))

        // Re-write encrypted, then read with .none -> evicts as .notFound.
        try await encWriter.set(SamplePayload(id: 971, title: "EncryptedWork"), for: workEndpoint)
        let plainReader = AO3Cache(
            diskDirectoryName: mismatchDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: .none
        )
        let mismatchResult: AO3CacheResponse<SamplePayload> = try await plainReader.get(for: workEndpoint)
        #expect(mismatchResult.state == .notFound)
        #expect(!fm.fileExists(atPath: plainFile.path))

        // 3. AO3ImageStore with CryptoKit encryption
        let imgDirName = "AO3KitTests-CryptoImages-\(UUID().uuidString)"
        let imgDir = tempBase.appendingPathComponent(imgDirName)
        defer { try? fm.removeItem(at: imgDir) }

        let sampleBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x42, 0x43])
        let imgWriter = AO3ImageStore(
            diskDirectoryName: imgDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: true)
        )
        await imgWriter.store(sampleBytes, forKey: "user-avatar-alice")

        let imgFiles = try fm.contentsOfDirectory(atPath: imgDir.path)
            .filter { $0 != "AO3ImageStore_Meta.json" }
        #expect(imgFiles.count == 1)
        let imgFileName = try #require(imgFiles.first)
        #expect(imgFileName.count == 64)
        let rawImg = try Data(contentsOf: imgDir.appendingPathComponent(imgFileName))
        #expect(rawImg != sampleBytes)

        let imgReader = AO3ImageStore(
            diskDirectoryName: imgDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: true)
        )
        #expect(await imgReader.data(forKey: "user-avatar-alice") == sampleBytes)

        // Wrong key on same filename evicts and returns nil.
        let imgPlainNameDir = "AO3KitTests-CryptoImagesMismatch-\(UUID().uuidString)"
        let imgPlainDir = tempBase.appendingPathComponent(imgPlainNameDir)
        defer { try? fm.removeItem(at: imgPlainDir) }

        let imgEncWriter = AO3ImageStore(
            diskDirectoryName: imgPlainNameDir,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: .cryptoKit(key: keyA, obfuscateFileNames: false)
        )
        await imgEncWriter.store(sampleBytes, forKey: "avatar")
        let imgWrongReader = AO3ImageStore(
            diskDirectoryName: imgPlainNameDir,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: .cryptoKit(key: keyB, obfuscateFileNames: false)
        )
        #expect(await imgWrongReader.data(forKey: "avatar") == nil)
        #expect(!fm.fileExists(atPath: imgPlainDir.appendingPathComponent("avatar".ao3DiskFileName).path))
    }
    #endif

    @Test("Evicts version-mismatched encrypted entries on read and sweeps orphaned files in purgeExpired")
    func encryptionVersionMismatchAndPurgeSweep() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory

        #expect(AO3CacheEncryptionConfig.none.version == nil)
        #if canImport(CryptoKit)
        #expect(AO3CacheEncryptionConfig.cryptoKit(key: SymmetricKey(size: .bits256)).version == "cryptoKit-v1")
        #endif

        let dirName = "AO3KitTests-EncVersion-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(dirName)
        defer { try? fm.removeItem(at: cacheDir) }

        let endpoint1 = AO3Endpoint.work(id: 980, route: .main)
        let endpoint2 = AO3Endpoint.work(id: 981, route: .main)

        // Write with custom XOR cipher v1 (no auth tag — would decode garbage if not evicted by version).
        let v1Config = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x11 }) },
            decryptData: { Data($0.map { $0 ^ 0x11 }) },
            obfuscateFileName: nil,
            version: "xor-v1"
        )
        let v1Cache = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: v1Config
        )
        try await v1Cache.set(SamplePayload(id: 980, title: "V1-One"), for: endpoint1)
        try await v1Cache.set(SamplePayload(id: 981, title: "V1-Two"), for: endpoint2)

        let file1 = cacheDir.appendingPathComponent(AO3CacheID(endpoint: endpoint1).id.ao3DiskFileName)
        let file2 = cacheDir.appendingPathComponent(AO3CacheID(endpoint: endpoint2).id.ao3DiskFileName)
        #expect(fm.fileExists(atPath: file1.path))
        #expect(fm.fileExists(atPath: file2.path))

        // 1. Same-filename read on v2 evicts endpoint1 cleanly as .notFound without decoding garbage.
        let v2PlainNameConfig = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x22 }) },
            decryptData: { Data($0.map { $0 ^ 0x22 }) },
            obfuscateFileName: nil,
            version: "xor-v2"
        )
        let v2PlainReader = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: v2PlainNameConfig
        )
        let miss: AO3CacheResponse<SamplePayload> = try await v2PlainReader.get(for: endpoint1)
        #expect(miss.state == .notFound)
        #expect(!fm.fileExists(atPath: file1.path))

        // 2. Even with obfuscated filenames (so endpoint2 is now an orphaned old file), purgeExpired() sweeps it.
        let v2ObfConfig = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x22 }) },
            decryptData: { Data($0.map { $0 ^ 0x22 }) },
            obfuscateFileName: { "v2-\($0)" },
            version: "xor-v2"
        )
        let v2ObfCache = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly(.all),
            encryption: v2ObfConfig
        )
        try await v2ObfCache.set(SamplePayload(id: 982, title: "FreshV2"), for: AO3Endpoint.work(id: 982, route: .main))
        await v2ObfCache.purgeExpired()

        #expect(!fm.fileExists(atPath: file2.path))
        let freshV2: AO3CacheResponse<SamplePayload> = try await v2ObfCache.get(for: AO3Endpoint.work(id: 982, route: .main))
        #expect(freshV2.state == .upToDate)
        #expect(freshV2.data?.title == "FreshV2")
    }

    @Test("clearSensitive removes sensitive entries from memory and disk while preserving public entries")
    func clearSensitivePreservesPublicEntries() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory
        let dirName = "AO3KitTests-ClearSensitive-\(UUID().uuidString)"
        let cacheDir = tempBase.appendingPathComponent(dirName)
        defer { try? fm.removeItem(at: cacheDir) }

        let publicWork = AO3Endpoint.work(id: 990, route: .main)
        let privateInbox = AO3Endpoint.user(username: "alice", route: .inbox)
        let elevatedProfile = AO3Endpoint.user(username: "alice", route: .profile)

        let writer = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both(.all)
        )
        try await writer.set(SamplePayload(id: 1, title: "PublicWork"), for: publicWork)
        try await writer.set(SamplePayload(id: 2, title: "PrivateInbox"), for: privateInbox)
        try await writer.set(SamplePayload(id: 3, title: "OwnProfile"), for: elevatedProfile, sensitivity: .sensitive)

        // Fresh instance simulates a cold launch before any in-memory sensitiveKeys are populated.
        let reloaded = AO3Cache(
            diskDirectoryName: dirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .both(.all)
        )
        let stream = await reloaded.invalidations()
        var iterator = stream.makeAsyncIterator()

        await reloaded.clearSensitive()

        let event = try #require(await iterator.next())
        #expect(event.reason == .deleted)
        #expect(event.affects(privateInbox))
        #expect(event.affects(elevatedProfile))
        #expect(!event.affects(publicWork))

        let workResp: AO3CacheResponse<SamplePayload> = try await reloaded.get(for: publicWork)
        let inboxResp: AO3CacheResponse<SamplePayload> = try await reloaded.get(for: privateInbox)
        let profileResp: AO3CacheResponse<SamplePayload> = try await reloaded.get(for: elevatedProfile)
        #expect(workResp.state == .upToDate)
        #expect(inboxResp.state == .notFound)
        #expect(profileResp.state == .notFound)
    }

    @Test("AO3ImageStore sweeps obsolete image files when encryption version changes and clears on logout/host switch")
    func imageStoreVersionSweepAndSessionHostBoundaryCleanup() async throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory
        let imgDirName = "AO3KitTests-ImgVersion-\(UUID().uuidString)"
        let imgDir = tempBase.appendingPathComponent(imgDirName)
        defer { try? fm.removeItem(at: imgDir) }

        let sample = Data([0x89, 0x50, 0x4E, 0x47, 0x01, 0x02])
        let v1Config = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x33 }) },
            decryptData: { Data($0.map { $0 ^ 0x33 }) },
            obfuscateFileName: { "v1-\($0)" },
            version: "img-xor-v1"
        )
        let v1Store = AO3ImageStore(
            diskDirectoryName: imgDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: v1Config
        )
        await v1Store.store(sample, forKey: "avatar-1")
        let v1File = imgDir.appendingPathComponent("v1-avatar-1".ao3DiskFileName)
        #expect(fm.fileExists(atPath: v1File.path))

        // Opening with v2 sweeps the v1 image directory immediately, including obfuscated files.
        let v2Config = AO3CacheEncryptionConfig(
            encryptData: { Data($0.map { $0 ^ 0x44 }) },
            decryptData: { Data($0.map { $0 ^ 0x44 }) },
            obfuscateFileName: { "v2-\($0)" },
            version: "img-xor-v2"
        )
        let v2Store = AO3ImageStore(
            diskDirectoryName: imgDirName,
            baseDirectoryURL: tempBase,
            storageStrategy: .diskOnly,
            encryption: v2Config
        )
        #expect(!fm.fileExists(atPath: v1File.path))
        #expect(await v2Store.data(forKey: "avatar-1") == nil)

        // Session/host boundary cleanup on AO3Client
        let memCache = AO3Cache(storageStrategy: .memoryOnly)
        let memImages = AO3ImageStore(storageStrategy: .memoryOnly)
        let client = AO3Client(
            session: AO3Session.makeEphemeral(),
            cache: memCache,
            imageStore: memImages,
            cullRequestsOnOutage: false
        )

        let workEndpoint = AO3Endpoint.work(id: 995, route: .main)
        try await memCache.set(SamplePayload(id: 995, title: "BeforeHostSwitch"), for: workEndpoint)
        try client.setHost(.com)
        try await Task.sleep(nanoseconds: 50_000_000)
        let afterHostSwitch: AO3CacheResponse<SamplePayload> = try await memCache.get(for: workEndpoint)
        #expect(afterHostSwitch.state == .notFound)

        await memImages.store(sample, forKey: "user-icon")
        client.account.logout()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await memImages.data(forKey: "user-icon") == nil)
    }

    @Test("refreshSession primes cachedUsername for externally authenticated sessions and clears it when signed out")
    func refreshSessionPrimesAndClearsUsername() async throws {
        final class ModeBox: @unchecked Sendable {
            var loggedIn = true
        }
        let mode = ModeBox()

        let session = AO3Session.makeMock { request in
            let url = request.url!
            let html: String
            if mode.loggedIn {
                html = """
                <html><head><meta name="csrf-token" content="tok123"></head>
                <body><nav id="greeting"><a href="/users/alice">Hi, alice!</a></nav></body></html>
                """
            } else {
                html = """
                <html><head><meta name="csrf-token" content="tok456"></head>
                <body><div id="login">Log in</div></body></html>
                """
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/html; charset=utf-8"]
            )!
            return (Data(html.utf8), response)
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        #expect(!client.account.isLoggedIn)
        let primed = try await client.account.refreshSession()
        #expect(primed == "alice")
        #expect(client.account.cachedUsername == "alice")
        #expect(client.account.isLoggedIn)

        mode.loggedIn = false
        // Also seed a stale user_credentials cookie to verify refreshSession() clears it.
        if let staleCookie = HTTPCookie(properties: [
            .domain: AO3Host.main.rawValue,
            .path: "/",
            .name: "user_credentials",
            .value: "1"
        ]) {
            session.configuration.httpCookieStorage?.setCookie(staleCookie)
        }
        let cleared = try await client.account.refreshSession()
        #expect(cleared == nil)
        #expect(client.account.cachedUsername == nil)
        #expect(!client.account.isLoggedIn)
    }

    private static func makeURL(host: String, path: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        return components.url!
    }

    @Test("Image fetching disables cookies, enforces size cap, blocks non-AO3 final URLs, and reports 429")
    func imageFetchHardening() async throws {
        final class RequestCapture: @unchecked Sendable {
            var lastShouldHandleCookies: Bool?
            var responseMode: String = "ok"
        }
        let capture = RequestCapture()

        let session = AO3Session.makeMock { request in
            capture.lastShouldHandleCookies = request.httpShouldHandleCookies
            let url = request.url!
            switch capture.responseMode {
            case "oversized":
                let response = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "image/png"]
                )!
                return (Data(repeating: 0xAA, count: 64), response)
            case "redirectedOffsite":
                let offsiteURL = Self.makeURL(host: "evil.example", path: "/img.png")
                let response = HTTPURLResponse(
                    url: offsiteURL,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "image/png"]
                )!
                return (Data([0x89, 0x50]), response)
            case "rateLimited":
                let response = HTTPURLResponse(
                    url: url,
                    statusCode: 429,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Retry-After": "1"]
                )!
                return (Data(), response)
            default:
                let response = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "image/png"]
                )!
                return (Data([0x89, 0x50, 0x4E, 0x47]), response)
            }
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            imageStore: AO3ImageStore(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false,
            restrictImagesToAO3Hosts: true,
            maxImageBytes: 32
        )

        let ao3ImageURL = Self.makeURL(host: AO3Host.main.rawValue, path: "/images/test-icon.png")
        let okData = try await client.images.data(for: ao3ImageURL, fallbackStrategy: .throwError)
        #expect(okData == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(capture.lastShouldHandleCookies == false)

        capture.responseMode = "oversized"
        await #expect(throws: AO3ClientError.invalidData) {
            _ = try await client.images.data(for: ao3ImageURL, fallbackStrategy: .throwError)
        }

        capture.responseMode = "redirectedOffsite"
        await #expect(throws: AO3ClientError.invalidURL) {
            _ = try await client.images.data(for: ao3ImageURL, fallbackStrategy: .throwError)
        }

        capture.responseMode = "rateLimited"
        await #expect(throws: AO3ClientError.rateLimited(retryAfter: 1)) {
            _ = try await client.images.data(for: ao3ImageURL, fallbackStrategy: .throwError)
        }
    }

    @Test("Interstitial detection matches real AO3 warning/login pages without false-positiving on work text")
    func interstitialDetectionAvoidsWorkBodyFalsePositives() {
        let client = AO3Client(
            session: AO3Session.makeEphemeral(),
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        let realAdultInterstitial = """
        <html><body><div id="main"><p class="caution notice">
          This work could have adult content. If you continue, you have agreed that you are willing to see such content.
        </p></div></body></html>
        """
        let workQuotingAdultText = """
        <html><body><div id="workskin"><div class="userstuff">
          <p>She remembered the banner: "This work could have adult content" and clicked proceed.</p>
        </div></div></body></html>
        """
        #expect(client.isAdultWarningPage(html: realAdultInterstitial))
        #expect(!client.isAdultWarningPage(html: workQuotingAdultText))

        let realRestrictedLogin = """
        <html><body><p>This work is only available to registered users of the Archive.</p>
        <div id="loginform"><form action="/users/login"></form></div></body></html>
        """
        let workQuotingRestrictedText = """
        <html><body><div id="workskin"><div class="userstuff">
          <p>This work is only available to registered users of the Archive.</p>
        </div></div></body></html>
        """
        #expect(client.isOnlyForRegisteredUsersPage(html: realRestrictedLogin))
        #expect(!client.isOnlyForRegisteredUsersPage(html: workQuotingRestrictedText))
    }

    @Test("downloadWork rejects non-AO3 URLs and HTML interstitials returned for binary formats")
    func downloadWorkValidatesHostAndContentType() async throws {
        final class ModeBox: @unchecked Sendable {
            var mode = "restrictedHTML"
        }
        let box = ModeBox()

        let session = AO3Session.makeMock { request in
            let url = request.url!
            switch box.mode {
            case "restrictedHTML":
                let html = """
                <html><body><p>This work is only available to registered users of the Archive.</p>
                <div id="loginform"><form action="/users/login"></form></div></body></html>
                """
                let resp = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "text/html; charset=utf-8"]
                )!
                return (Data(html.utf8), resp)
            case "genericHTML":
                let resp = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "text/html; charset=utf-8"]
                )!
                return (Data("<html><body>Oops</body></html>".utf8), resp)
            default:
                let resp = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/epub+zip"]
                )!
                return (Data([0x50, 0x4B, 0x03, 0x04]), resp)
            }
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        let offsiteLink = AO3DownloadLink(
            workID: 123,
            title: "Offsite",
            format: .epub,
            url: Self.makeURL(host: "evil.example", path: "/downloads/123/Offsite.epub")
        )
        await #expect(throws: AO3ClientError.invalidURL) {
            _ = try await client.downloadWork(from: offsiteLink)
        }

        let ao3Link = AO3DownloadLink(
            workID: 123,
            title: "Test Work",
            format: .epub,
            url: Self.makeURL(host: AO3Host.main.rawValue, path: "/downloads/123/Test_Work.epub")
        )
        await #expect(throws: AO3ClientError.requiresRegistration) {
            _ = try await client.downloadWork(from: ao3Link)
        }

        box.mode = "genericHTML"
        await #expect(throws: AO3ClientError.invalidData) {
            _ = try await client.downloadWork(from: ao3Link)
        }

        box.mode = "epub"
        let downloaded = try await client.downloadWork(from: ao3Link)
        #expect(downloaded.data == Data([0x50, 0x4B, 0x03, 0x04]))
        #expect(downloaded.suggestedFilename == "Test Work.epub")
    }

    @Test("Synchronizes pending cache clears on logout and host switch before immediate subsequent fetches")
    func synchronizedCacheClearPreventsPostLogoutStaleRead() async throws {
        let session = AO3Session.makeMock { request in
            let resp = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "image/png"]
            )!
            return (Data([0x09, 0x08]), resp)
        }
        let imageStore = AO3ImageStore(storageStrategy: .memoryOnly)
        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            imageStore: imageStore,
            cullRequestsOnOutage: false
        )

        let url = Self.makeURL(host: AO3Host.main.rawValue, path: "/images/sync-test.png")
        await imageStore.store(Data([0x01, 0x02]), forKey: url.absoluteString)

        // Immediately fetch after synchronous logout() with zero sleep — must wait for clear and hit network.
        client.account.logout()
        let fresh = try await client.images.data(for: url, fallbackStrategy: .useCache)
        #expect(fresh == Data([0x09, 0x08]))
    }

    @Test("AO3Session.makeMock prunes deallocated mock sessions and supports explicit removeMockHandler")
    func mockSessionHandlerCleanup() throws {
        var ephemeralID: String?
        do {
            let temporary = AO3Session.makeMock { request in
                (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            ephemeralID = temporary.configuration.httpAdditionalHeaders?[AO3MockURLProtocol.mockIDHeader] as? String
            let id = try #require(ephemeralID)
            #expect(AO3MockURLProtocol.hasScopedHandler(for: id))
        }

        // Creating another mock session prunes the deallocated one automatically.
        let active = AO3Session.makeMock { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let activeID = try #require(active.configuration.httpAdditionalHeaders?[AO3MockURLProtocol.mockIDHeader] as? String)
        let expiredID = try #require(ephemeralID)
        #expect(!AO3MockURLProtocol.hasScopedHandler(for: expiredID))
        #expect(AO3MockURLProtocol.hasScopedHandler(for: activeID))

        // Explicit removal unregisters immediately.
        AO3Session.removeMockHandler(for: active)
        #expect(!AO3MockURLProtocol.hasScopedHandler(for: activeID))
    }

    @Test("AO3CommentThread and AO3CommentParent parse chapter, work, admin post, and tag parents and decode legacy chapter JSON")
    func commentModelRefactorAndParentParsing() throws {
        // 1. Multi-chapter comment with span.parent
        let chapterHTML = """
        <html><body><ol class="thread">
          <li class="comment group user-42" id="comment_1001">
            <h4 class="heading byline">
              <a href="/users/reader/pseuds/reader">reader</a>
              <span class="parent">on <a href="/works/555/chapters/777">Chapter 3</a></span>
              <span class="posted datetime"><abbr class="day">Mon</abbr> <span class="date">01</span> <abbr class="month">Dec</abbr> <span class="year">2026</span> <span class="time">12:00PM</span> <abbr class="timezone">UTC</abbr></span>
            </h4>
            <blockquote class="userstuff"><p>Loved this chapter!</p></blockquote>
          </li>
        </ol></body></html>
        """
        let chapterThreads = try AO3Parser.parseComments(html: chapterHTML)
        let chapterComment = try #require(chapterThreads.first?.rootComment)
        #expect(chapterComment.id == 1001)
        if case .chapter(let link) = chapterComment.parent {
            #expect(link.id == 777)
            #expect(link.workID == 555)
            #expect(link.index == 3)
            #expect(chapterComment.parent?.commentTarget == .chapter(id: 777))
        } else {
            Issue.record("Expected .chapter parent, got \(String(describing: chapterComment.parent))")
        }

        // 2. Standalone admin post comment thread using page-level h3.heading
        let adminPostHTML = """
        <html><body><div id="main">
          <h3 class="heading">Comment on <a href="/admin_posts/321">Site News</a></h3>
          <ol class="thread">
            <li class="comment group" id="comment_2002">
              <h4 class="heading byline"><span>Guest</span></h4>
              <blockquote class="userstuff"><p>Thanks for the update!</p></blockquote>
            </li>
          </ol>
        </div></body></html>
        """
        let adminThreads = try AO3Parser.parseComments(html: adminPostHTML)
        let adminComment = try #require(adminThreads.first?.rootComment)
        #expect(adminComment.parent == .adminPost(id: 321, title: "Site News"))
        #expect(adminComment.parent?.commentTarget == .adminPost(id: 321))

        // 3. Standalone tag wrangling comment thread using page-level h3.heading
        let tagHTML = """
        <html><body><div id="main">
          <h3 class="heading">Comment on <a href="/tags/A*s*B">A/B</a></h3>
          <ol class="thread">
            <li class="comment group" id="comment_3003">
              <h4 class="heading byline"><span>Wrangler</span></h4>
              <blockquote class="userstuff"><p>Canonized!</p></blockquote>
            </li>
          </ol>
        </div></body></html>
        """
        let tagThreads = try AO3Parser.parseComments(html: tagHTML)
        let tagComment = try #require(tagThreads.first?.rootComment)
        #expect(tagComment.parent == .tag(name: "A/B"))
        #expect(tagComment.parent?.commentTarget == .tag(name: "A/B"))

        // 4. Standalone single-chapter work comment thread
        let workHTML = """
        <html><body><div id="main">
          <h3 class="heading">Comment on <a href="/works/888">One Shot</a></h3>
          <ol class="thread">
            <li class="comment group" id="comment_4004">
              <h4 class="heading byline"><span>Reader</span></h4>
              <blockquote class="userstuff"><p>Great oneshot!</p></blockquote>
            </li>
          </ol>
        </div></body></html>
        """
        let workThreads = try AO3Parser.parseComments(html: workHTML)
        let workComment = try #require(workThreads.first?.rootComment)
        #expect(workComment.parent == .work(id: 888, title: "One Shot"))
        #expect(workComment.parent?.commentTarget == .work(id: 888))

        // 5. Legacy JSON with "chapter" key decodes into parent == .chapter(...)
        struct LegacyCommentJSON: Encodable {
            let id: Int
            let postDate: Date
            let contentHTML: String
            let chapter: AO3ChapterLink
            let isDeleted: Bool
        }
        let legacyLink = AO3ChapterLink(id: 99, index: 2, name: "Chapter 2", releaseDate: nil, workID: 42)
        let legacyData = try JSONEncoder().encode(LegacyCommentJSON(
            id: 5005,
            postDate: Date(timeIntervalSince1970: 1_700_000_000),
            contentHTML: "<p>Legacy</p>",
            chapter: legacyLink,
            isDeleted: false
        ))
        let decoded = try JSONDecoder().decode(AO3Comment.self, from: legacyData)
        #expect(decoded.parent == .chapter(legacyLink))
    }
}
