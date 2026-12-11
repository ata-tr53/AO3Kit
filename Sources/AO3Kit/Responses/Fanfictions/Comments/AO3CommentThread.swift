//
//  AO3CommentThread.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 15.09.2026.
//

import Foundation

/// A threaded comment tree returned from works, chapters, official admin posts, tags, or standalone comment pages.
public struct AO3CommentThread: Identifiable, Codable, Hashable, Sendable, AO3Response, AO3IconPresentable {
    public let id: Int // html id="comment_[ID]"
    public var rootComment: AO3Comment
    public var replies: [AO3CommentThread]?
    
    public var totalCommentsCount: Int {
        self.childCommentsCount + 1
    }
    
    public var childCommentsCount: Int {
        if let replies {
            return replies.reduce(0) { $0 + $1.totalCommentsCount }
        } else { return 0 }
    }
    
    public static var responseType: ResponseType { return .commentThread }
    public var icon: AO3Image? { return rootComment.icon }
    
    public init(id: Int, rootComment: AO3Comment, replies: [AO3CommentThread]? = nil) {
        self.id = id
        self.rootComment = rootComment
        self.replies = replies
    }
}

/// Identifies the parent AO3 resource a comment belongs to when present in the page markup.
public enum AO3CommentParent: Codable, Hashable, Sendable {
    /// A specific chapter of a multi-chapter work.
    case chapter(AO3ChapterLink)
    /// A work (single-chapter or work-level context).
    case work(id: Int, title: String)
    /// An official AO3 Admin Post (`/admin_posts/:id`).
    case adminPost(id: Int, title: String)
    /// An AO3 tag (`/tags/:name`, restricted to Tag Wranglers and Archive Admins on AO3).
    case tag(name: String)

    /// The corresponding `AO3CommentTarget` for this parent resource.
    public var commentTarget: AO3CommentTarget {
        switch self {
        case .chapter(let link): return .chapter(id: link.id)
        case .work(let id, _): return .work(id: id)
        case .adminPost(let id, _): return .adminPost(id: id)
        case .tag(let name): return .tag(name: name)
        }
    }
}

/// A single comment on an AO3 work, chapter, official admin post, or tag.
public struct AO3Comment: Identifiable, Codable, Hashable, Sendable, AO3Response, AO3IconPresentable {
    public let id: Int
    public var user: AO3CommenterType?
    
    public var ao3userID: Int?
    
    public var postDate: Date
    public var lastEdited: Date?
    
    public var contentHTML: String
    
    /// The parent AO3 resource this comment belongs to, when indicated in the page markup
    /// (for example, a chapter indicator on multi-chapter works or the thread heading on `/comments/:id`).
    public var parent: AO3CommentParent?
    
    /// The chapter this comment was posted on, if ``parent`` is `.chapter(_:)`.
    @available(*, deprecated, message: "Use `parent` instead.")
    public var chapter: AO3ChapterLink? {
        get {
            if case .chapter(let link) = parent { return link }
            return nil
        }
        set {
            parent = newValue.map { .chapter($0) }
        }
    }
    
    public var isDeleted: Bool
    
    public static var responseType: ResponseType { return .comment }
    public var icon: AO3Image? { return user?.displayIcon }
    
    public init(
        id: Int,
        user: AO3CommenterType? = nil,
        ao3userID: Int? = nil,
        postDate: Date,
        lastEdited: Date? = nil,
        contentHTML: String,
        parent: AO3CommentParent? = nil,
        isDeleted: Bool = false
    ) {
        self.id = id
        self.user = user
        self.ao3userID = ao3userID
        self.postDate = postDate
        self.lastEdited = lastEdited
        self.contentHTML = contentHTML
        self.parent = parent
        self.isDeleted = isDeleted
    }
    
    @available(*, deprecated, message: "Use `init(id:user:ao3userID:postDate:lastEdited:contentHTML:parent:isDeleted:)` instead.")
    public init(
        id: Int,
        user: AO3CommenterType? = nil,
        ao3userID: Int? = nil,
        postDate: Date,
        lastEdited: Date? = nil,
        contentHTML: String,
        chapter: AO3ChapterLink?,
        isDeleted: Bool = false
    ) {
        self.init(
            id: id,
            user: user,
            ao3userID: ao3userID,
            postDate: postDate,
            lastEdited: lastEdited,
            contentHTML: contentHTML,
            parent: chapter.map { .chapter($0) },
            isDeleted: isDeleted
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, user, ao3userID, postDate, lastEdited, contentHTML, parent, chapter, isDeleted
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.user = try container.decodeIfPresent(AO3CommenterType.self, forKey: .user)
        self.ao3userID = try container.decodeIfPresent(Int.self, forKey: .ao3userID)
        self.postDate = try container.decode(Date.self, forKey: .postDate)
        self.lastEdited = try container.decodeIfPresent(Date.self, forKey: .lastEdited)
        self.contentHTML = try container.decode(String.self, forKey: .contentHTML)
        if let decodedParent = try container.decodeIfPresent(AO3CommentParent.self, forKey: .parent) {
            self.parent = decodedParent
        } else if let legacyChapter = try container.decodeIfPresent(AO3ChapterLink.self, forKey: .chapter) {
            self.parent = .chapter(legacyChapter)
        } else {
            self.parent = nil
        }
        self.isDeleted = try container.decode(Bool.self, forKey: .isDeleted)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(user, forKey: .user)
        try container.encodeIfPresent(ao3userID, forKey: .ao3userID)
        try container.encode(postDate, forKey: .postDate)
        try container.encodeIfPresent(lastEdited, forKey: .lastEdited)
        try container.encode(contentHTML, forKey: .contentHTML)
        try container.encodeIfPresent(parent, forKey: .parent)
        try container.encode(isDeleted, forKey: .isDeleted)
    }
}

/// Deprecated alias for ``AO3CommentThread``.
@available(*, deprecated, renamed: "AO3CommentThread")
public typealias AO3ChapterCommentThread = AO3CommentThread

/// Deprecated alias for ``AO3Comment``.
@available(*, deprecated, renamed: "AO3Comment")
public typealias AO3ChapterComment = AO3Comment

public enum AO3CommenterType: Codable, Hashable, Sendable {
    case registered(link: AO3AuthorLink)
    case guest(name: String)
    
    public var displayName: String {
        switch self {
        case .registered(let link): return link.displayedName
        case .guest(let name): return name
        }
    }
    
    public var displayIcon: AO3Image? {
        switch self {
        case .registered(let link): return link.profilePicture
        case .guest(_): return .defaultLight
        }
    }
}

public extension Array where Element == AO3CommentThread {
    var totalCommentsCount: Int {
        return self.reduce(0) { $0 + $1.totalCommentsCount }
    }
}


public struct AO3CommentLink: Identifiable, Sendable, Codable, Hashable, AO3Response {
    public let id: Int
    
    public var workID: Int
    public var index: Int
    
    public var workTitle: String
    
    public static var responseType: ResponseType { return .comment }
    
    public init(id: Int, workID: Int, index: Int, workTitle: String) {
        self.id = id
        self.workID = workID
        self.index = index
        self.workTitle = workTitle
    }
}
