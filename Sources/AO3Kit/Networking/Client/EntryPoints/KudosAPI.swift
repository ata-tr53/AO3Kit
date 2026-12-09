//
//  KudosAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 09.12.2026.
//

/// API scope for fetching kudos lists and leaving kudos on works and AO3 Admin Posts.
public struct AO3KudosAPI: Sendable {
    internal let client: AO3Client

    /// Fetches the list of registered users and guest kudos count for a work or admin post.
    public func list(
        for target: AO3KudosTarget,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.fetchKudos(for: target, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches the kudos list for any `AO3Kudoable` model (`AO3FicModel` or `AO3AdminPost`).
    public func list<Target: AO3Kudoable>(
        for target: Target,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.fetchKudos(for: target.kudosTarget, fallbackStrategy: fallbackStrategy)
    }

    /// Leaves kudos on a work or admin post, returning `.left` or `.alreadyLeft` (HTTP 422).
    @discardableResult
    public func leave(on target: AO3KudosTarget) async throws -> AO3KudosResult {
        try await client.leaveKudos(on: target)
    }

    /// Leaves kudos on any `AO3Kudoable` model (`AO3FicModel` or `AO3AdminPost`), returning `.left` or `.alreadyLeft`.
    @discardableResult
    public func leave<Target: AO3Kudoable>(on target: Target) async throws -> AO3KudosResult {
        try await client.leaveKudos(on: target.kudosTarget)
    }
}
