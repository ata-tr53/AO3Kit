//
//  KudosAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 09.12.2026.
//

/// API scope for fetching paginated kudos lists and leaving kudos on works and AO3 Admin Posts.
public struct AO3KudosAPI: Sendable {
    internal let client: AO3Client

    // MARK: Reading Kudos Lists

    /// Fetches a single page of registered users and the guest kudos count for a work or admin post.
    public func page(
        for target: AO3KudosTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.fetchKudos(for: target, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single page of registered users and the guest kudos count for any `AO3Kudoable` model (`AO3FicModel` or `AO3AdminPost`).
    public func page<Target: AO3Kudoable>(
        for target: Target,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.fetchKudos(for: target.kudosTarget, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single page of registered users and the guest kudos count for a work or admin post.
    @available(*, deprecated, renamed: "page(for:page:fallbackStrategy:)", message: "Use `page(for:page:fallbackStrategy:)` for a single page or `all(for:maxPages:fallbackStrategy:progressHandler:)` for all pages.")
    public func list(
        for target: AO3KudosTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await self.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single page of registered users and the guest kudos count for any `AO3Kudoable` model (`AO3FicModel` or `AO3AdminPost`).
    @available(*, deprecated, renamed: "page(for:page:fallbackStrategy:)", message: "Use `page(for:page:fallbackStrategy:)` for a single page or `all(for:maxPages:fallbackStrategy:progressHandler:)` for all pages.")
    public func list<Target: AO3Kudoable>(
        for target: Target,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await self.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches registered users and the guest kudos count across pages up to `maxPages`.
    public func all(
        for target: AO3KudosTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.fetchAllKudos(
            for: target,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches registered users and the guest kudos count for any `AO3Kudoable` model across pages up to `maxPages`.
    public func all<Target: AO3Kudoable>(
        for target: Target,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await all(
            for: target.kudosTarget,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of kudos lazily one page at a time.
    public func pages(
        for target: AO3KudosTarget,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3KudosPageSequence {
        AO3KudosPageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of kudos lazily one page at a time for any `AO3Kudoable` model.
    public func pages<Target: AO3Kudoable>(
        for target: Target,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3KudosPageSequence {
        pages(
            for: target.kudosTarget,
            startingAt: startPage,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy
        )
    }

    // MARK: Leaving Kudos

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
