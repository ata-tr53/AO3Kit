//
//  NewsAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for fetching AO3 Admin Posts (official news and announcements).
public struct AO3NewsAPI: Sendable {
    internal let client: AO3Client
    
    /// Fetches a single AO3 Admin Post by its numeric ID (`/admin_posts/:id`).
    public func post(id: Int, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AdminPost> {
        return try await client.fetchCachedItem(endpoint: .news(id: id), fallbackStrategy: fallbackStrategy) { html in
            try AO3Parser.parseAdminPost(html: html)
        }
    }
    
    // MARK: Pagination
    
    /// Fetches a single page of AO3 Admin Posts (`/admin_posts`).
    public func page(page: Int = 1, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3PaginatedResult<AO3AdminPost>> {
        
        return try await client.fetchPaginated(
            endpoint: .news(id: nil, route: .main),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseAdminPosts
        )
        
    }
    
    /// Fetches AO3 Admin Posts across pages up to `maxPages` (`/admin_posts`).
    public func all(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3AdminPost]> {
        
        return try await client.fetchAllItems(
            endpoint: .news(id: nil, route: .main),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseAdminPosts
        )
        
    }

    /// Streams pages of AO3 Admin Posts lazily one page at a time (`/admin_posts`).
    public func pages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3AdminPost> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.page(page: page, fallbackStrategy: fallbackStrategy)
        }
    }
}
