//
//  AO3WorkKudos.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation

public enum AO3KudosResult: String, Sendable, Equatable, Hashable, Codable {
    /// Kudos were newly recorded on the target work or admin post.
    case left
    /// The user (or guest IP) has already left kudos on this target (HTTP 422 from AO3).
    case alreadyLeft
}

/// The list of registered users and guest kudos count for a work or admin post.
///
/// AO3 paginates `/works/:id/kudos` and `/admin_posts/:id/kudos` at 50 registered users per page.
/// ``users`` contains the registered users from the fetched page (or all fetched pages when loaded via
/// ``AO3KudosAPI/all(for:maxPages:fallbackStrategy:progressHandler:)``), while ``totalUserCount``
/// reports the total number of registered users across all pages.
public struct AO3Kudos: Sendable, Codable, Hashable, AO3Response {
    /// The resource (`Work` or `AdminPost`) these kudos belong to.
    public var target: AO3KudosTarget
    /// Registered users included in this result.
    public var users: [AO3AuthorLink]
    /// Total number of guest kudos on the target.
    public var guestCount: Int
    /// Total number of registered users who left kudos across all pages.
    public var totalUserCount: Int
    /// Current 1-based page number.
    public var currentPage: Int
    /// Total number of kudos pages available on AO3.
    public var totalPages: Int

    /// Whether another page of registered users is available after ``currentPage``.
    public var hasNextPage: Bool {
        currentPage < totalPages
    }

    /// Total kudos across all pages (`totalUserCount + guestCount`).
    public var totalCount: Int {
        totalUserCount + guestCount
    }

    /// Count of users present in this result plus `guestCount`.
    /// For paginated single-page fetches, prefer ``totalCount`` for the full total across all pages.
    public var totalDisplayed: Int {
        users.count + guestCount
    }

    public static var responseType: ResponseType { .kudos }

    public init(
        target: AO3KudosTarget,
        users: [AO3AuthorLink],
        guestCount: Int,
        totalUserCount: Int? = nil,
        currentPage: Int = 1,
        totalPages: Int = 1
    ) {
        self.target = target
        self.users = users
        self.guestCount = max(0, guestCount)
        self.totalUserCount = max(users.count, totalUserCount ?? users.count)
        self.currentPage = max(1, currentPage)
        self.totalPages = max(self.currentPage, totalPages)
    }

    private enum CodingKeys: String, CodingKey {
        case target, users, guestCount, totalUserCount, currentPage, totalPages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let target = try container.decode(AO3KudosTarget.self, forKey: .target)
        let users = try container.decode([AO3AuthorLink].self, forKey: .users)
        let guestCount = try container.decode(Int.self, forKey: .guestCount)
        let totalUserCount = try container.decodeIfPresent(Int.self, forKey: .totalUserCount)
        let currentPage = try container.decodeIfPresent(Int.self, forKey: .currentPage) ?? 1
        let totalPages = try container.decodeIfPresent(Int.self, forKey: .totalPages) ?? 1
        self.init(
            target: target,
            users: users,
            guestCount: guestCount,
            totalUserCount: totalUserCount,
            currentPage: currentPage,
            totalPages: totalPages
        )
    }

    @available(*, deprecated, message: "Use `target` instead.")
    public var workID: Int {
        get { target.targetID }
        set { target = .work(id: newValue) }
    }

    @available(*, deprecated, message: "Use `init(target:users:guestCount:totalUserCount:currentPage:totalPages:)` instead.")
    public init(workID: Int, users: [AO3AuthorLink], guestCount: Int) {
        self.init(target: .work(id: workID), users: users, guestCount: guestCount)
    }
}

/// A lazy `AsyncSequence` that fetches paginated ``AO3Kudos`` pages one page at a time.
public struct AO3KudosPageSequence: AsyncSequence, Sendable {
    public typealias Element = AO3Loaded<AO3Kudos>

    public let startPage: Int
    public let maxPages: AO3PageLimit
    private let fetchPage: @Sendable (Int) async throws -> Element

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

@available(*, deprecated, renamed: "AO3Kudos")
public typealias AO3WorkKudos = AO3Kudos
