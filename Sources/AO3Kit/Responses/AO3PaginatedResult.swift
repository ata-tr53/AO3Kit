//
//  AO3PaginatedResult.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 13.09.2026.
//

import Foundation

/// Controls the maximum number of pages fetched by `all...` bulk pagination methods.
public enum AO3PageLimit: Sendable, Equatable, Hashable, ExpressibleByIntegerLiteral {
    /// Stops after fetching at most the specified number of pages (must be > 0).
    case pages(Int)
    /// Fetches every available page until the last page is reached.
    case unlimited

    public init(integerLiteral value: Int) {
        self = .pages(value)
    }

    internal var pageCount: Int? {
        switch self {
        case .pages(let count): return count
        case .unlimited: return nil
        }
    }

    internal var cacheKeySuffix: String {
        switch self {
        case .pages(let count): return "fetchAll-limit-\(count)"
        case .unlimited: return "fetchAll-unlimited"
        }
    }
}

public struct AO3PaginatedResult<T: Sendable & Codable & AO3Response>: Sendable, Codable, AO3Response {
    public let items: [T]
    public let currentPage: Int
    public let totalPages: Int
    
    public var hasNextPage: Bool {
        return currentPage < totalPages
    }
    
    public static var responseType: ResponseType { return T.responseType }
    
    public init(items: [T], currentPage: Int, totalPages: Int) {
        self.items = items
        self.currentPage = currentPage
        self.totalPages = totalPages
    }
}

/// A lazy `AsyncSequence` that fetches paginated AO3 results one page at a time.
///
/// Iteration stops automatically when the last page is reached, when `maxPages` pages have been
/// yielded, or when the enclosing `Task` is cancelled.
public struct AO3PageSequence<Item: Sendable & Codable & AO3Response>: AsyncSequence, Sendable {
    public typealias Element = AO3Loaded<AO3PaginatedResult<Item>>

    public let startPage: Int
    public let maxPages: AO3PageLimit
    private let fetchPage: @Sendable (Int) async throws -> Element

    /// Creates a lazy page sequence starting at `startPage` (clamped to at least 1).
    public init(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fetchPage: @escaping @Sendable (Int) async throws -> Element
    ) {
        self.startPage = Swift.max(1, startPage)
        self.maxPages = maxPages
        self.fetchPage = fetchPage
    }

    public func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(startPage: startPage, maxPages: maxPages, fetchPage: fetchPage)
    }

    public struct AsyncIterator: AsyncIteratorProtocol {
        private var nextPage: Int
        private var pagesFetched: Int = 0
        private var finished: Bool = false
        private let maxPages: AO3PageLimit
        private let fetchPage: @Sendable (Int) async throws -> Element

        fileprivate init(
            startPage: Int,
            maxPages: AO3PageLimit,
            fetchPage: @escaping @Sendable (Int) async throws -> Element
        ) {
            self.nextPage = startPage
            self.maxPages = maxPages
            self.fetchPage = fetchPage
        }

        public mutating func next() async throws -> Element? {
            if finished { return nil }
            if let limit = maxPages.pageCount, pagesFetched >= limit {
                finished = true
                return nil
            }
            try Task.checkCancellation()

            do {
                let loaded = try await fetchPage(nextPage)
                pagesFetched += 1
                nextPage += 1
                if !loaded.value.hasNextPage {
                    finished = true
                }
                return loaded
            } catch {
                finished = true
                throw error
            }
        }
    }
}
