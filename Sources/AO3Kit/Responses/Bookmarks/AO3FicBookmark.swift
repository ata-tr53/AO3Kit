//
//  AO3FicBookmark.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 2.08.2026.
//

import Foundation

/// The underlying target of an AO3 bookmark blurb.
public enum AO3BookmarkedItem: Sendable, Codable, Hashable {
    case work(AO3FicPreview)
    case series(AO3SeriesPreview)
    case externalWork(id: Int, title: String, authors: [AO3AuthorLink], fandoms: [String])
    case deleted
}

/// Visibility state of an AO3 bookmark.
public enum AO3BookmarkVisibility: String, Sendable, Codable, Hashable {
    /// Public Bookmark
    case `public`
    /// Private Bookmark
    case `private`
    /// This bookmark has been hidden by an admin.
    case hidden
    
    public var displayName: LocalizedStringResource {
        switch self {
        case .public: return "Public Bookmark"
        case .private: return "Private Bookmark"
        case .hidden: return "Hidden"
        }
    }
    
    public var displaySymbol: String {
        switch self {
        case .public: return "eye.fill"
        case .private: return "lock.fill"
        case .hidden: return "eye.slash.fill"
        }
    }
}

public struct AO3FicBookmark: Identifiable, Sendable, Codable, AO3Response {
    public var id: Int
    
    public var target: AO3BookmarkedItem
    
    /// Convenience accessor returning the bookmarked work preview when `target` is `.work`.
    @available(*, deprecated, message: "Use target instead.")
    public var ficPreview: AO3FicPreview? {
        if case .work(let preview) = target {
            return preview
        }
        return nil
    }
    
    public var user: AO3AuthorLink
    public var tags: [String]
    public var bookmarkDate: Date
    public var visibility: AO3BookmarkVisibility
    public var isRec: Bool
    public var collections: [AO3CollectionLink]
    
    public var notes: String?
    
    @available(*, deprecated, message: "Use visibility and isRec instead.")
    public var status: [AO3BookmarkStatus] {
        var result: [AO3BookmarkStatus] = []
        switch visibility {
        case .public: result.append(.public)
        case .private: result.append(.private)
        case .hidden: result.append(.hidden)
        }
        if isRec {
            result.append(.rec)
        }
        return result
    }
    
    public static var responseType: ResponseType { return .bookmark }

    public init(
        id: Int,
        target: AO3BookmarkedItem,
        user: AO3AuthorLink,
        tags: [String] = [],
        bookmarkDate: Date,
        visibility: AO3BookmarkVisibility = .public,
        isRec: Bool = false,
        collections: [AO3CollectionLink] = [],
        notes: String? = nil
    ) {
        self.id = id
        self.target = target
        self.user = user
        self.tags = tags
        self.bookmarkDate = bookmarkDate
        self.visibility = visibility
        self.isRec = isRec
        self.collections = collections
        self.notes = notes
    }
}

@available(*, deprecated, message: "Use AO3BookmarkVisibility and isRec instead.")
public enum AO3BookmarkStatus: String, Sendable, Codable {
    /// Recommended
    case rec
    
    /// Public Bookmark
    case `public`
    
    /// Private Bookmark
    case `private`
    
    /// This bookmark has been hidden by an admin.
    case hidden
    
    public var displayName: LocalizedStringResource {
        switch self {
        case .rec: return "Recommended"
        case .public: return "Public Bookmark"
        case .private: return "Private Bookmark"
        case .hidden: return "Hidden"
        }
    }
    
    public var displaySymbol: String {
        switch self {
        case .rec: return "star.fill"
        case .public: return "eye.fill"
        case .private: return "lock.fill"
        case .hidden: return "eye.slash.fill"
        }
    }
}
