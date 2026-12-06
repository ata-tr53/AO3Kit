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
