//
//  WorksGET.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 18.09.2026.
//

import Foundation

internal extension AO3Client {
    
    // MARK: - Fic API
    
    func fetchFicMetadata(
        for id: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FicMetadata> {
        let mainEndpoint: AO3Endpoint = .work(id: id, route: .main)
        let navEndpoint: AO3Endpoint = .work(id: id, route: .navigate)
        
        return try await fetchCachedItem(
            endpoint: mainEndpoint,
            manualKey: "metadata",
            fallbackStrategy: fallbackStrategy
        ) { html in
            let chaptersPageHTML: String?
            if let navURL = navEndpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock) {
                chaptersPageHTML = try await self.performRequest(url: navURL)
            } else {
                chaptersPageHTML = nil
            }
            
            return try await AO3Parser.parseFicMetadata(
                html: html,
                chapterHTML: chaptersPageHTML,
                work: mainEndpoint
            )
        }
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: - Single Comment Thread API
    
    func fetchCommentThread(
        for commentID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3CommentThread> {
        return try await fetchCachedItem(
            endpoint: .commentThread(id: commentID),
            fallbackStrategy: fallbackStrategy
        ) { html in
            let threads = try AO3Parser.parseComments(html: html)
            guard let result = threads.first else {
                throw AO3ClientError.invalidData
            }
            return result
        }
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: - Fic Chapters List API
    
    func fetchFicChaptersList(
        for id: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3ChapterLink]> {
        return try await fetchCachedItem(
            endpoint: .work(id: id, route: .navigate),
            fallbackStrategy: fallbackStrategy
        ) { html in
            AO3Parser.parseChaptersNavigate(html: html, workID: id)
        }
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: - Chapter Content API
    
    func fetchAllChapters(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Chapter]> {
        return try await fetchCachedItem(
            endpoint: .work(id: workID, route: .fullWork),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseFullWorkChapters(html: html)
        }
    }
    
    func fetchChapterContent(
        for links: [AO3ChapterLink],
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Chapter]> {
        var chapters: [AO3Chapter] = []
        var earliestCacheDate: Date? = nil
        var anyStale = false
        var anyFromCache = false
        
        for link in links {
            let loaded = try await fetchChapterContent(for: link, fallbackStrategy: fallbackStrategy)
            chapters.append(loaded.value)
            if case .cache(let cachedAt, let isStale) = loaded.source {
                anyFromCache = true
                if isStale { anyStale = true }
                if let existing = earliestCacheDate {
                    earliestCacheDate = min(existing, cachedAt)
                } else {
                    earliestCacheDate = cachedAt
                }
            }
        }
        
        let combinedSource: AO3DataSource = anyFromCache
            ? .cache(cachedAt: earliestCacheDate ?? Date(), isStale: anyStale)
            : .network
        return AO3Loaded(value: chapters, source: combinedSource)
    }
    
    func fetchChapterContent(
        for chapterLink: AO3ChapterLink,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Chapter> {
        return try await fetchCachedItem(
            endpoint: .chapter(id: chapterLink.id, route: .main),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try await AO3Parser.parseChapter(html: html, chapterLink: chapterLink)
        }
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: - Bookmark Previews API (Work, Series, External Work)

    func fetchBookmarkPreviewsPage(
        for target: AO3BookmarkTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await self.fetchPaginated(
            endpoint: target.bookmarksEndpoint,
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarkPreviews
        )
    }

    func fetchAllBookmarkPreviews(
        for target: AO3BookmarkTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await self.fetchAllItems(
            endpoint: target.bookmarksEndpoint,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseBookmarkPreviews
        )
    }

    func fetchWorkBookmarksPage(
        for workID: Int,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3BookmarkPreview>> {
        try await fetchBookmarkPreviewsPage(for: .work(id: workID), page: page, fallbackStrategy: fallbackStrategy)
    }

    func fetchAllWorkBookmarks(
        for workID: Int,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3BookmarkPreview]> {
        try await fetchAllBookmarkPreviews(
            for: .work(id: workID),
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    //-----------------------------------------------------------------------------------

    // MARK: - Kudos List API

    func fetchKudos(
        for target: AO3KudosTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        let resolvedPage = max(1, page)
        guard let baseURL = target.kudosEndpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock),
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw AO3ClientError.invalidEndpoint
        }
        var queryItems = components.queryItems?.filter { $0.name != "page" } ?? []
        if resolvedPage > 1 {
            queryItems.append(URLQueryItem(name: "page", value: String(resolvedPage)))
        }
        components.queryItems = queryItems.isEmpty ? nil : queryItems

        guard let pagedURL = components.url else {
            throw AO3ClientError.invalidURL
        }

        return try await fetchCachedItem(
            url: pagedURL,
            manualKey: "page-\(resolvedPage)",
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseKudos(html: html, target: target)
        }
    }

    func fetchAllKudos(
        for target: AO3KudosTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<AO3Kudos> {
        let pageLimit = maxPages.pageCount
        guard pageLimit == nil || ((pageLimit ?? 1) > 0) else {
            throw AO3ClientError.invalidEndpoint
        }

        var allUsers: [AO3AuthorLink] = []
        var guestCount = 0
        var totalUserCount = 0
        var totalPages = 1
        var currentPage = 1
        var earliestCacheDate: Date? = nil
        var anyFromCache = false
        var anyStale = false

        repeat {
            try Task.checkCancellation()
            let loaded = try await fetchKudos(
                for: target,
                page: currentPage,
                fallbackStrategy: fallbackStrategy
            )
            let pageKudos = loaded.value
            allUsers.append(contentsOf: pageKudos.users)
            guestCount = max(guestCount, pageKudos.guestCount)
            totalUserCount = max(totalUserCount, pageKudos.totalUserCount)
            totalPages = pageKudos.totalPages

            if case .cache(let cachedAt, let isStale) = loaded.source {
                anyFromCache = true
                if isStale { anyStale = true }
                earliestCacheDate = earliestCacheDate.map { min($0, cachedAt) } ?? cachedAt
            }

            let effectiveTotal = pageLimit.map { min(totalPages, $0) } ?? totalPages
            progressHandler?(currentPage, effectiveTotal)

            if let limit = pageLimit, currentPage >= limit {
                break
            }
            currentPage += 1
        } while currentPage <= totalPages

        let combinedSource: AO3DataSource = anyFromCache
            ? .cache(cachedAt: earliestCacheDate ?? Date(), isStale: anyStale)
            : .network
        let aggregated = AO3Kudos(
            target: target,
            users: allUsers,
            guestCount: guestCount,
            totalUserCount: max(totalUserCount, allUsers.count),
            currentPage: 1,
            totalPages: 1
        )
        return AO3Loaded(
            value: aggregated,
            source: combinedSource,
            cacheID: AO3CacheID(endpoint: target.kudosEndpoint)
        )
    }

    func fetchWorkKudos(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await fetchKudos(for: .work(id: workID), fallbackStrategy: fallbackStrategy)
    }
}
