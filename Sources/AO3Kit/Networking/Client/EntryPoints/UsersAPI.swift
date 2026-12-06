//
//  UsersAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

public struct AO3UsersAPI: Sendable {
    internal let client: AO3Client
    
    public func profile(for username: String, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        try await client.fetchUserProfile(for: username, fallbackStrategy: fallbackStrategy)
    }
    
    public func profile<Author: AO3AuthorModel>(for author: Author, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        try await client.fetchUserProfile(for: author.username, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Pseuds
    
    public func pseuds(for username: String, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<[AO3AuthorPseudLink]> {
        try await client.fetchUserPseuds(for: username, fallbackStrategy: fallbackStrategy)
    }
    
    public func pseuds<Author: AO3AuthorModel>(for author: Author, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<[AO3AuthorPseudLink]> {
        try await client.fetchUserPseuds(for: author.username, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Series
    
    public func seriesPage(for username: String, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await client.fetchUserSeriesPage(for: username, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    public func seriesPage<Author: AO3AuthorModel>(for author: Author, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await client.fetchUserSeriesPage(for: author.username, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    public func allSeries(
        for username: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await client.fetchAllUserSeries(for: username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }
    
    public func allSeries<Author: AO3AuthorModel>(
        for author: Author,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await client.fetchAllUserSeries(for: author.username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }

    public func pseudSeriesPage(
        for username: String,
        pseud: String,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await client.fetchPaginated(
            endpoint: .user(username: username, route: .pseudSeries(name: pseud, action: .index)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseSeriesPreviews
        )
    }

    public func pseudSeriesPage(
        for pseud: AO3AuthorPseudLink,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await pseudSeriesPage(for: pseud.username, pseud: pseud.pseudName, page: page, fallbackStrategy: fallbackStrategy)
    }

    public func allPseudSeries(
        for username: String,
        pseud: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await client.fetchAllItems(
            endpoint: .user(username: username, route: .pseudSeries(name: pseud, action: .index)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseSeriesPreviews
        )
    }

    public func allPseudSeries(
        for pseud: AO3AuthorPseudLink,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await allPseudSeries(
            for: pseud.username,
            pseud: pseud.pseudName,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    // MARK: Collections

    public func collectionsPage(
        for username: String,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await client.fetchPaginated(
            endpoint: .user(username: username, route: .collections),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    public func collectionsPage<Author: AO3AuthorModel>(
        for author: Author,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await collectionsPage(for: author.username, page: page, fallbackStrategy: fallbackStrategy)
    }

    public func allCollections(
        for username: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await client.fetchAllItems(
            endpoint: .user(username: username, route: .collections),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    public func allCollections<Author: AO3AuthorModel>(
        for author: Author,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await allCollections(for: author.username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }
}
