//
//  SearchAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for AO3 global search (works, bookmarks, tags, people) and autocomplete endpoints.
public struct AO3SearchAPI: Sendable {
    internal let client: AO3Client
    
    // MARK: - Autocomplete
    
    /// Queries an AO3 autocomplete endpoint (`/autocomplete/:type`) for suggestions matching `term`.
    public func autocomplete(
        scope: AO3AutocompleteScope,
        for term: String,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3AutocompleteResult]> {
        try await client.fetchAutocomplete(scope: scope, term: term, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: - Works Search
    
    /// Fetches a single page of works matching `filter` (`/works/search`).
    public func worksPage(
        filter: AO3WorkSearchFilter,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicPreview>> {
        try await client.fetchPaginated(
            endpoint: .worksSearch(queryItems: filter.queryItems),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }
    
    /// Fetches works matching `filter` across pages up to `maxPages` (`/works/search`).
    public func allWorks(
        filter: AO3WorkSearchFilter,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicPreview]> {
        try await client.fetchAllItems(
            endpoint: .worksSearch(queryItems: filter.queryItems),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }
    
    // MARK: - Bookmarks Search
    
    /// Fetches a single page of bookmarks matching `filter` (`/bookmarks/search`).
    public func bookmarksPage(
        filter: AO3BookmarkSearchFilter,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicBookmark>> {
        try await client.fetchPaginated(
            endpoint: .bookmarksSearch(queryItems: filter.queryItems),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarks
        )
    }
    
    /// Fetches bookmarks matching `filter` across pages up to `maxPages` (`/bookmarks/search`).
    public func allBookmarks(
        filter: AO3BookmarkSearchFilter,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicBookmark]> {
        try await client.fetchAllItems(
            endpoint: .bookmarksSearch(queryItems: filter.queryItems),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarks
        )
    }
    
    // MARK: - Tags Search
    
    /// Fetches a single page of tags matching `filter` (`/tags/search`).
    public func tagsPage(
        filter: AO3TagSearchFilter,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3TagSearchResult>> {
        try await client.fetchPaginated(
            endpoint: .tagsSearch(queryItems: filter.queryItems),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseTagSearchResults
        )
    }
    
    /// Fetches tags matching `filter` across pages up to `maxPages` (`/tags/search`).
    public func allTags(
        filter: AO3TagSearchFilter,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3TagSearchResult]> {
        try await client.fetchAllItems(
            endpoint: .tagsSearch(queryItems: filter.queryItems),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseTagSearchResults
        )
    }
    
    // MARK: - People Search
    
    /// Fetches a single page of users/pseuds matching `filter` (`/people/search`).
    public func peoplePage(
        filter: AO3PeopleSearchFilter,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3PersonSearchResult>> {
        try await client.fetchPaginated(
            endpoint: .peopleSearch(queryItems: filter.queryItems),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parsePeopleSearchResults
        )
    }
    
    /// Fetches users/pseuds matching `filter` across pages up to `maxPages` (`/people/search`).
    public func allPeople(
        filter: AO3PeopleSearchFilter,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3PersonSearchResult]> {
        try await client.fetchAllItems(
            endpoint: .peopleSearch(queryItems: filter.queryItems),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parsePeopleSearchResults
        )
    }

    // MARK: - AsyncSequence Pagination

    /// Streams pages of works matching `filter` lazily one page at a time (`/works/search`).
    public func worksPages(
        filter: AO3WorkSearchFilter,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.worksPage(filter: filter, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of bookmarks matching `filter` lazily one page at a time (`/bookmarks/search`).
    public func bookmarksPages(
        filter: AO3BookmarkSearchFilter,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicBookmark> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.bookmarksPage(filter: filter, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of tags matching `filter` lazily one page at a time (`/tags/search`).
    public func tagsPages(
        filter: AO3TagSearchFilter,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3TagSearchResult> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.tagsPage(filter: filter, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of users/pseuds matching `filter` lazily one page at a time (`/people/search`).
    public func peoplePages(
        filter: AO3PeopleSearchFilter,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3PersonSearchResult> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.peoplePage(filter: filter, page: page, fallbackStrategy: fallbackStrategy)
        }
    }
    
}
