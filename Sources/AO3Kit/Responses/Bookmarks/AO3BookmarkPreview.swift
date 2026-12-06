//
//  AO3BookmarkPreview.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 15.09.2026.
//

import Foundation

public struct AO3BookmarkPreview: Identifiable, Sendable, Codable, AO3Response {
    /// A local UUID since these short blurbs do not expose a native AO3 Bookmark ID.
    public var id: UUID = UUID()
    
    public var user: AO3AuthorLink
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
        id: UUID = UUID(),
        user: AO3AuthorLink,
        bookmarkDate: Date,
        visibility: AO3BookmarkVisibility = .public,
        isRec: Bool = false,
        collections: [AO3CollectionLink] = [],
        notes: String? = nil
    ) {
        self.id = id
        self.user = user
        self.bookmarkDate = bookmarkDate
        self.visibility = visibility
        self.isRec = isRec
        self.collections = collections
        self.notes = notes
    }
}
