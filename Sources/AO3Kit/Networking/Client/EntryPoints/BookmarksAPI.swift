//
//  BookmarksAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for fetching full bookmark listings, short bookmark previews on bookmarkable targets,
/// and creating, updating, or deleting bookmarks (including external work bookmarks).
public struct AO3BookmarksAPI: Sendable {
    internal let client: AO3Client

    // MARK: Full Bookmark Listings (`AO3FicBookmark`)

    /// Fetches a page of full bookmarks (`AO3FicBookmark`) from a user, pseud, collection, tag, or search.
    public func page(
        from source: AO3BookmarkSource,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicBookmark>> {
        try await client.fetchPaginated(
            url: source.url(host: client.host, bypassAdultBlock: client.bypassAdultBlock),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarks
        )
    }

    /// Fetches all full bookmarks (`AO3FicBookmark`) from a user, pseud, collection, tag, or search.
    public func all(
        from source: AO3BookmarkSource,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicBookmark]> {
        try await client.fetchAllItems(
            url: source.url(host: client.host, bypassAdultBlock: client.bypassAdultBlock),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarks
        )
    }

    /// Streams pages of full bookmarks (`AO3FicBookmark`) lazily one page at a time.
    public func pages(
        from source: AO3BookmarkSource,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicBookmark> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.page(from: source, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    // MARK: Short Bookmark Previews (Work, Series, External Work)

    /// Fetches a page of short bookmark previews (`AO3BookmarkPreview`) for a work, series, or external work.
    public func previewsPage(
        for target: AO3BookmarkTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await client.fetchBookmarkPreviewsPage(
            for: target,
            page: page,
            fallbackStrategy: fallbackStrategy
        )
    }

    /// Fetches a page of short bookmark previews (`AO3BookmarkPreview`) for any `AO3Bookmarkable` model
    /// (`AO3FicModel`, `AO3SeriesModel`, or `AO3ExternalWork`).
    public func previewsPage<Target: AO3Bookmarkable>(
        for target: Target,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await previewsPage(
            for: target.bookmarkTarget,
            page: page,
            fallbackStrategy: fallbackStrategy
        )
    }

    /// Fetches short bookmark previews (`AO3BookmarkPreview`) for a work, series, or external work across pages.
    public func allPreviews(
        for target: AO3BookmarkTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await client.fetchAllBookmarkPreviews(
            for: target,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches short bookmark previews (`AO3BookmarkPreview`) for any `AO3Bookmarkable` model across pages.
    public func allPreviews<Target: AO3Bookmarkable>(
        for target: Target,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await allPreviews(
            for: target.bookmarkTarget,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of short bookmark previews (`AO3BookmarkPreview`) for a work, series, or external work lazily.
    public func previewsPages(
        for target: AO3BookmarkTarget,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3BookmarkPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.previewsPage(for: target, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of short bookmark previews (`AO3BookmarkPreview`) for any `AO3Bookmarkable` model lazily.
    public func previewsPages<Target: AO3Bookmarkable>(
        for target: Target,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3BookmarkPreview> {
        previewsPages(
            for: target.bookmarkTarget,
            startingAt: startPage,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy
        )
    }

    // MARK: Work Specific (Deprecated — use `previewsPage` / `allPreviews` / `previewsPages`)

    /// Fetches a page of short bookmark previews (`AO3BookmarkPreview`) for a specific work.
    @available(*, deprecated, message: "Use `previewsPage(for: .work(id:), page:fallbackStrategy:)` instead.")
    public func workPreviewsPage(
        for workID: Int,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await previewsPage(for: .work(id: workID), page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a page of short bookmark previews (`AO3BookmarkPreview`) for a specific work.
    @available(*, deprecated, message: "Use `previewsPage(for:page:fallbackStrategy:)` instead.")
    public func workPreviewsPage<Fic: AO3FicModel>(
        for work: Fic,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await previewsPage(for: work, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches all short bookmark previews (`AO3BookmarkPreview`) for a specific work.
    @available(*, deprecated, message: "Use `allPreviews(for: .work(id:), maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allWorkPreviews(
        for workID: Int,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await allPreviews(
            for: .work(id: workID),
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches all short bookmark previews (`AO3BookmarkPreview`) for a specific work.
    @available(*, deprecated, message: "Use `allPreviews(for:maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allWorkPreviews<Fic: AO3FicModel>(
        for work: Fic,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await allPreviews(
            for: work,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of short bookmark previews (`AO3BookmarkPreview`) for a specific work lazily.
    @available(*, deprecated, message: "Use `previewsPages(for: .work(id:), startingAt:maxPages:fallbackStrategy:)` instead.")
    public func workPreviewsPages(
        for workID: Int,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3BookmarkPreview> {
        previewsPages(for: .work(id: workID), startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of short bookmark previews (`AO3BookmarkPreview`) for any `AO3FicModel` lazily.
    @available(*, deprecated, message: "Use `previewsPages(for:startingAt:maxPages:fallbackStrategy:)` instead.")
    public func workPreviewsPages<Fic: AO3FicModel>(
        for work: Fic,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3BookmarkPreview> {
        previewsPages(for: work, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    // MARK: Single Bookmark & CRUD

    /// Fetches a single bookmark by its ID (`GET /bookmarks/:id`).
    public func bookmark(
        id: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FicBookmark> {
        try await client.fetchBookmark(id: id, fallbackStrategy: fallbackStrategy)
    }

    /// Creates (or updates if one already exists for the current user) a bookmark on a work, series, or external work.
    @discardableResult
    public func create(
        for target: AO3BookmarkTarget,
        draft: AO3BookmarkDraft
    ) async throws -> Int? {
        try await client.createBookmark(for: target, draft: draft)
    }

    /// Creates (or updates) a bookmark on any `AO3Bookmarkable` model (e.g., `AO3FicMetadata`, `AO3FicPreview`, `AO3Series`, `AO3ExternalWork`).
    @discardableResult
    public func create<Target: AO3Bookmarkable>(
        for target: Target,
        draft: AO3BookmarkDraft
    ) async throws -> Int? {
        try await client.createBookmark(for: target.bookmarkTarget, draft: draft)
    }

    /// Creates a new external work record along with its initial bookmark (`POST /bookmarks` via `/external_works/new`).
    public func createExternalWorkBookmark(
        externalWork: AO3ExternalWorkDraft,
        bookmark: AO3BookmarkDraft = AO3BookmarkDraft()
    ) async throws {
        try await client.createExternalWorkBookmark(externalWork: externalWork, bookmark: bookmark)
    }

    /// Updates an existing bookmark by its ID.
    public func update(
        id: Int,
        draft: AO3BookmarkDraft
    ) async throws {
        try await client.updateBookmark(id: id, draft: draft)
    }

    /// Updates an existing bookmark.
    public func update(
        _ bookmark: AO3FicBookmark,
        draft: AO3BookmarkDraft
    ) async throws {
        try await client.updateBookmark(id: bookmark.id, draft: draft)
    }

    /// Deletes an existing bookmark by its ID.
    public func delete(id: Int) async throws {
        try await client.deleteBookmark(id: id)
    }

    /// Deletes an existing bookmark.
    public func delete(_ bookmark: AO3FicBookmark) async throws {
        try await client.deleteBookmark(id: bookmark.id)
    }

    /// Adds an existing bookmark to one or more collections.
    public func addToCollections(id bookmarkID: Int, collectionNames: [String]) async throws {
        try await client.addBookmarkToCollections(bookmarkID: bookmarkID, collectionNames: collectionNames)
    }

    /// Adds an existing bookmark to one or more collections.
    public func addToCollections(_ bookmark: AO3FicBookmark, collectionNames: [String]) async throws {
        try await client.addBookmarkToCollections(bookmarkID: bookmark.id, collectionNames: collectionNames)
    }
}
