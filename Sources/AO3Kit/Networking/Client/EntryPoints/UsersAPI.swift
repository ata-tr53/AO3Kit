//
//  UsersAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for fetching public AO3 user profiles, pseuds, series, and collections.
public struct AO3UsersAPI: Sendable {
    internal let client: AO3Client
    
    /// Fetches a user's public profile metadata by username (`/users/:username/profile`).
    public func profile(for username: String, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        try await client.fetchUserProfile(for: username, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches a user's public profile metadata for any `AO3AuthorModel`.
    public func profile<Author: AO3AuthorModel>(for author: Author, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        try await client.fetchUserProfile(for: author.username, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Pseuds
    
    /// Fetches all public pseuds belonging to a user (`/users/:username/pseuds`).
    public func pseuds(for username: String, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<[AO3AuthorPseudLink]> {
        try await client.fetchUserPseuds(for: username, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches all public pseuds belonging to any `AO3AuthorModel`.
    public func pseuds<Author: AO3AuthorModel>(for author: Author, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<[AO3AuthorPseudLink]> {
        try await client.fetchUserPseuds(for: author.username, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Series
    
    /// Fetches a single page of series created by a user (`/users/:username/series`).
    public func seriesPage(for username: String, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await client.fetchUserSeriesPage(for: username, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches a single page of series created by any `AO3AuthorModel`.
    public func seriesPage<Author: AO3AuthorModel>(for author: Author, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await client.fetchUserSeriesPage(for: author.username, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches series created by a user across pages up to `maxPages`.
    public func allSeries(
        for username: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await client.fetchAllUserSeries(for: username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }
    
    /// Fetches series created by any `AO3AuthorModel` across pages up to `maxPages`.
    public func allSeries<Author: AO3AuthorModel>(
        for author: Author,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3SeriesPreview]> {
        try await client.fetchAllUserSeries(for: author.username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }

    /// Fetches a single page of series created under a specific pseud (`/users/:username/pseuds/:pseud/series`).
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

    /// Fetches a single page of series created under an `AO3AuthorPseudLink`.
    public func pseudSeriesPage(
        for pseud: AO3AuthorPseudLink,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3SeriesPreview>> {
        try await pseudSeriesPage(for: pseud.username, pseud: pseud.pseudName, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches series created under a specific pseud across pages up to `maxPages`.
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

    /// Fetches series created under an `AO3AuthorPseudLink` across pages up to `maxPages`.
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

    /// Fetches a single page of collections associated with a user (`/users/:username/collections`).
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

    /// Fetches a single page of collections associated with any `AO3AuthorModel`.
    public func collectionsPage<Author: AO3AuthorModel>(
        for author: Author,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await collectionsPage(for: author.username, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches collections associated with a user across pages up to `maxPages`.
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

    /// Fetches collections associated with any `AO3AuthorModel` across pages up to `maxPages`.
    public func allCollections<Author: AO3AuthorModel>(
        for author: Author,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await allCollections(for: author.username, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }

    // MARK: - AsyncSequence Pagination

    /// Streams pages of series created by a user lazily one page at a time (`/users/:username/series`).
    public func seriesPages(
        for username: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3SeriesPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.seriesPage(for: username, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of series created by any `AO3AuthorModel` lazily one page at a time.
    public func seriesPages<Author: AO3AuthorModel>(
        for author: Author,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3SeriesPreview> {
        seriesPages(for: author.username, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of series created under a specific pseud lazily one page at a time.
    public func pseudSeriesPages(
        for username: String,
        pseud: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3SeriesPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.pseudSeriesPage(for: username, pseud: pseud, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of series created under an `AO3AuthorPseudLink` lazily one page at a time.
    public func pseudSeriesPages(
        for pseud: AO3AuthorPseudLink,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3SeriesPreview> {
        pseudSeriesPages(for: pseud.username, pseud: pseud.pseudName, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of collections associated with a user lazily one page at a time (`/users/:username/collections`).
    public func collectionsPages(
        for username: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.collectionsPage(for: username, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of collections associated with any `AO3AuthorModel` lazily one page at a time.
    public func collectionsPages<Author: AO3AuthorModel>(
        for author: Author,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        collectionsPages(for: author.username, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }
}
