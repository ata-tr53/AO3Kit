//
//  CollectionsAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for browsing and interacting with AO3 collections, subcollections, challenges, participants, and prompts.
public struct AO3CollectionsAPI: Sendable {
    internal let client: AO3Client
    
    /// Fetches a collection's full profile metadata by its slug ID (`/collections/:id/profile`).
    public func profile(for id: String, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3Collection> {
        return try await client.fetchCachedItem(endpoint: .collection(name: id, route: .profile), fallbackStrategy: fallbackStrategy) { html in
            try AO3Parser.parseCollectionProfile(html: html, collectionID: id)
        }
    }
    
    /// Fetches a collection's full profile metadata for any `AO3CollectionModel`.
    public func profile<Collection: AO3CollectionModel>(for collection: Collection, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3Collection> {
        try await self.profile(for: collection.id, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Subcollections
    
    /// Fetches a single page of subcollections inside a collection (`/collections/:id/collections`).
    public func subcollectionsPage(for collectionID: String, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        return try await client.fetchPaginated(
            endpoint: .collection(name: collectionID, route: .collections),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }
    
    /// Fetches a single page of subcollections for any `AO3CollectionModel`.
    public func subcollectionsPage<Collection: AO3CollectionModel>(for collection: Collection, page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await self.subcollectionsPage(for: collection.id, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches subcollections inside a collection across pages up to `maxPages`.
    public func allSubcollections(
        for collectionID: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        return try await client.fetchAllItems(
            endpoint: .collection(name: collectionID, route: .collections),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }
    
    /// Fetches subcollections for any `AO3CollectionModel` across pages up to `maxPages`.
    public func allSubcollections<Collection: AO3CollectionModel>(
        for collection: Collection,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await self.allSubcollections(for: collection.id, maxPages: maxPages, fallbackStrategy: fallbackStrategy, progressHandler: progressHandler)
    }

    // MARK: Browse & Open Challenges

    /// Fetches a single page from AO3's global collections directory (`/collections`).
    public func browsePage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await client.fetchPaginated(
            endpoint: .collectionsIndex(.index),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    /// Fetches collections from AO3's global directory across pages up to `maxPages`.
    public func allBrowse(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await client.fetchAllItems(
            endpoint: .collectionsIndex(.index),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    /// Fetches a single page of open AO3 challenges filtered by `kind` (all, gift exchanges, or prompt memes).
    public func openChallengesPage(
        kind: AO3ChallengeKind = .all,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        try await client.fetchPaginated(
            endpoint: kind.endpoint,
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    /// Fetches open AO3 challenges filtered by `kind` across pages up to `maxPages`.
    public func allOpenChallenges(
        kind: AO3ChallengeKind = .all,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        try await client.fetchAllItems(
            endpoint: kind.endpoint,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    // MARK: Collection Fandoms & Tags

    /// Fetches all fandoms represented in a collection (`/collections/:id/fandoms`).
    public func fandoms(
        in collectionID: String,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FandomEntry]> {
        try await client.fetchCachedItem(
            endpoint: .collection(name: collectionID, route: .fandoms),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseFandomsDirectory(html: html)
        }
    }

    /// Fetches all fandoms represented in any `AO3CollectionModel`.
    public func fandoms<Collection: AO3CollectionModel>(
        in collection: Collection,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FandomEntry]> {
        try await fandoms(in: collection.id, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches all tags used in a collection (`/collections/:id/tags`).
    public func tags(
        in collectionID: String,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FandomEntry]> {
        try await client.fetchCachedItem(
            endpoint: .collection(name: collectionID, route: .tags),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseCollectionTags(html: html)
        }
    }

    /// Fetches all tags used in any `AO3CollectionModel`.
    public func tags<Collection: AO3CollectionModel>(
        in collection: Collection,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FandomEntry]> {
        try await tags(in: collection.id, fallbackStrategy: fallbackStrategy)
    }

    // MARK: People / Participants

    /// Fetches a single page of participants/members in a collection (`/collections/:id/people`).
    public func peoplePage(
        in collectionID: String,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3PersonSearchResult>> {
        try await client.fetchPaginated(
            endpoint: .collection(name: collectionID, route: .people(.index)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parsePeopleSearchResults
        )
    }

    /// Fetches a single page of participants/members in any `AO3CollectionModel`.
    public func peoplePage<Collection: AO3CollectionModel>(
        in collection: Collection,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3PersonSearchResult>> {
        try await peoplePage(in: collection.id, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches participants/members in a collection across pages up to `maxPages`.
    public func allPeople(
        in collectionID: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3PersonSearchResult]> {
        try await client.fetchAllItems(
            endpoint: .collection(name: collectionID, route: .people(.index)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parsePeopleSearchResults
        )
    }

    /// Fetches participants/members in any `AO3CollectionModel` across pages up to `maxPages`.
    public func allPeople<Collection: AO3CollectionModel>(
        in collection: Collection,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3PersonSearchResult]> {
        try await allPeople(
            in: collection.id,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    // MARK: Prompts / Requests

    /// Fetches a single page of challenge prompts/requests in a collection (`/collections/:id/requests`).
    public func requestsPage(
        in collectionID: String,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPrompt>> {
        try await client.fetchPaginated(
            endpoint: .collection(name: collectionID, route: .requests(.index)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPrompts
        )
    }

    /// Fetches a single page of challenge prompts/requests in any `AO3CollectionModel`.
    public func requestsPage<Collection: AO3CollectionModel>(
        in collection: Collection,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPrompt>> {
        try await requestsPage(in: collection.id, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches challenge prompts/requests in a collection across pages up to `maxPages`.
    public func allRequests(
        in collectionID: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPrompt]> {
        try await client.fetchAllItems(
            endpoint: .collection(name: collectionID, route: .requests(.index)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPrompts
        )
    }

    /// Fetches challenge prompts/requests in any `AO3CollectionModel` across pages up to `maxPages`.
    public func allRequests<Collection: AO3CollectionModel>(
        in collection: Collection,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPrompt]> {
        try await allRequests(
            in: collection.id,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    // MARK: Join & Leave

    /// Joins a collection as a participant (`POST /collections/:id/participants/join`).
    public func join(id collectionID: String) async throws {
        try await client.joinCollection(id: collectionID)
    }

    /// Joins any `AO3CollectionModel` as a participant.
    public func join<Collection: AO3CollectionModel>(_ collection: Collection) async throws {
        try await client.joinCollection(id: collection.id)
    }

    /// Leaves a collection (`DELETE /collections/:id/participants`).
    public func leave(id collectionID: String) async throws {
        try await client.leaveCollection(id: collectionID)
    }

    /// Leaves any `AO3CollectionModel`.
    public func leave<Collection: AO3CollectionModel>(_ collection: Collection) async throws {
        try await client.leaveCollection(id: collection.id)
    }

    // MARK: - AsyncSequence Pagination

    /// Streams pages of subcollections inside a collection lazily one page at a time.
    public func subcollectionsPages(
        for collectionID: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.subcollectionsPage(for: collectionID, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of subcollections for any `AO3CollectionModel` lazily one page at a time.
    public func subcollectionsPages<Collection: AO3CollectionModel>(
        for collection: Collection,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        subcollectionsPages(for: collection.id, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages from AO3's global collections directory lazily one page at a time (`/collections`).
    public func browsePages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.browsePage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of open AO3 challenges filtered by `kind` lazily one page at a time.
    public func openChallengesPages(
        kind: AO3ChallengeKind = .all,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.openChallengesPage(kind: kind, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of participants/members in a collection lazily one page at a time.
    public func peoplePages(
        in collectionID: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3PersonSearchResult> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.peoplePage(in: collectionID, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of participants/members in any `AO3CollectionModel` lazily one page at a time.
    public func peoplePages<Collection: AO3CollectionModel>(
        in collection: Collection,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3PersonSearchResult> {
        peoplePages(in: collection.id, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of challenge prompts/requests in a collection lazily one page at a time.
    public func requestsPages(
        in collectionID: String,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPrompt> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.requestsPage(in: collectionID, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of challenge prompts/requests in any `AO3CollectionModel` lazily one page at a time.
    public func requestsPages<Collection: AO3CollectionModel>(
        in collection: Collection,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPrompt> {
        requestsPages(in: collection.id, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }
}
