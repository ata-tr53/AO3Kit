//
//  AO3Commentable.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 21.11.2026.
//

import Foundation

/// The polymorphic AO3 model type for a commentable resource.
public enum AO3CommentableType: String, Sendable, Codable, Hashable {
    case work = "Work"
    case chapter = "Chapter"
    case adminPost = "AdminPost"
    case comment = "Comment"
    /// Tag wrangling comments (`/tags/:name/comments`).
    ///
    /// > Important: On Archive of Our Own, tag comments are restricted to Tag Wranglers
    /// > and Archive Admins for wrangling coordination. Regular users and guests cannot
    /// > view or post tag comments.
    case tag = "Tag"
}

/// Any AO3 resource that holds comment threads and accepts new comments or replies.
public enum AO3CommentTarget: Sendable, Equatable, Hashable, Codable {
    /// Comments on a work (`/works/:id/comments`).
    case work(id: Int)
    /// Comments on a specific chapter (`/chapters/:id/comments`).
    case chapter(id: Int)
    /// Comments on an AO3 Admin Post (`/admin_posts/:id/comments`).
    case adminPost(id: Int)
    /// Replies to an existing comment thread (`/comments/:id/comments`).
    case comment(id: Int)
    /// Comments on an AO3 tag (`/tags/:name/comments`).
    ///
    /// > Important: On Archive of Our Own, tag comments are restricted to Tag Wranglers
    /// > and Archive Admins for wrangling coordination. Requests by regular users or guests
    /// > will be rejected by AO3.
    case tag(name: String)

    /// The AO3 `commentable_type` corresponding to this target.
    public var commentableType: AO3CommentableType {
        switch self {
        case .work: return .work
        case .chapter: return .chapter
        case .adminPost: return .adminPost
        case .comment: return .comment
        case .tag: return .tag
        }
    }

    /// The endpoint that lists comments for this target.
    public var commentsEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .comments)
        case .chapter(let id):
            return .chapter(id: id, route: .comments)
        case .adminPost(let id):
            return .news(id: id, route: .comments)
        case .comment(let id):
            return .commentThread(id: id)
        case .tag(let name):
            return .tag(name: name, route: .comments)
        }
    }

    /// The page endpoint used to fetch the CSRF token / pseud list and send as `Referer` when posting.
    public var commentHostEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .main)
        case .chapter(let id):
            return .chapter(id: id, route: .main)
        case .adminPost(let id):
            return .news(id: id, route: .main)
        case .comment(let id):
            return .comments(.replies(commentID: id, action: .new))
        case .tag(let name):
            return .tag(name: name, route: .comments)
        }
    }

    /// The endpoint that accepts `POST` submissions for new comments or replies on this target.
    public var postCommentEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .comments(.index))
        case .chapter(let id):
            return .chapter(id: id, route: .comments(.index))
        case .adminPost(let id):
            return .news(id: id, route: .comments(.index))
        case .comment(let id):
            return .comments(.replies(commentID: id, action: .index))
        case .tag(let name):
            return .tag(name: name, route: .comments(.index))
        }
    }

    public static func work<Fic: AO3FicModel>(_ fic: Fic) -> Self { .work(id: fic.id) }
    public static func chapter(_ link: AO3ChapterLink) -> Self { .chapter(id: link.id) }
    public static func adminPost(_ post: AO3AdminPost) -> Self { .adminPost(id: post.id) }
    public static func comment<Comment: AO3ModerableComment>(_ comment: Comment) -> Self { .comment(id: comment.commentID) }
    /// Targets wrangling comments on any `AO3TagModel`.
    ///
    /// > Important: Tag comments on AO3 are only accessible to Tag Wranglers and Archive Admins.
    public static func tag<Tag: AO3TagModel>(_ tag: Tag) -> Self { .tag(name: tag.tagName) }
}

/// An AO3 resource that supports moderated-comment queues (`/comments/unreviewed` and `/comments/review_all`).
public enum AO3ModeratedCommentTarget: Sendable, Equatable, Hashable, Codable {
    /// Moderated comments on a work (`/works/:id/comments/unreviewed`).
    case work(id: Int)
    /// Moderated comments on an AO3 Admin Post (`/admin_posts/:id/comments/unreviewed`).
    case adminPost(id: Int)

    public var unreviewedEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .comments(.unreviewed))
        case .adminPost(let id):
            return .news(id: id, route: .comments(.unreviewed))
        }
    }

    public var reviewAllEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .comments(.reviewAll))
        case .adminPost(let id):
            return .news(id: id, route: .comments(.reviewAll))
        }
    }

    public var commentsEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .comments(.index))
        case .adminPost(let id):
            return .news(id: id, route: .comments(.index))
        }
    }

    public static func work<Fic: AO3FicModel>(_ fic: Fic) -> Self { .work(id: fic.id) }
    public static func adminPost(_ post: AO3AdminPost) -> Self { .adminPost(id: post.id) }
}

/// A model representing an AO3 resource that can be commented on or replied to.
///
/// Conforming types include works (`AO3FicModel`), chapters (`AO3ChapterLink`),
/// official news posts (`AO3AdminPost`), comments (`AO3ChapterCommentThread`,
/// `AO3ChapterComment`, `AO3CommentLink`, `AO3Notification`), and tags (`AO3TagModel`,
/// restricted to Tag Wranglers and Archive Admins on AO3).
public protocol AO3Commentable: AO3Response {
    var commentTarget: AO3CommentTarget { get }
    var commentableType: AO3CommentableType { get }
    var commentsEndpoint: AO3Endpoint { get }
    var commentHostEndpoint: AO3Endpoint { get }
    var postCommentEndpoint: AO3Endpoint { get }
}

public extension AO3Commentable {
    var commentableType: AO3CommentableType { commentTarget.commentableType }
    var commentsEndpoint: AO3Endpoint { commentTarget.commentsEndpoint }
    var commentHostEndpoint: AO3Endpoint { commentTarget.commentHostEndpoint }
    var postCommentEndpoint: AO3Endpoint { commentTarget.postCommentEndpoint }
}

/// Identifies who is posting a comment on Archive of Our Own.
public enum AO3CommentAuthor: Sendable, Equatable, Hashable {
    /// Posts as the signed-in user's default pseud.
    case defaultPseud
    /// Posts as a specific pseud belonging to the signed-in user.
    case pseud(name: String)
    /// Posts as an unauthenticated guest (requires both name and email; the client must be signed out).
    case guest(name: String, email: String)

    /// Posts as a specific typed `AO3AuthorPseudLink` belonging to the signed-in user.
    public static func pseud(_ link: AO3AuthorPseudLink) -> Self {
        .pseud(name: link.pseudName)
    }
}

/// A model representing an existing AO3 comment that can be edited, deleted, or moderated.
public protocol AO3ModerableComment: AO3Response {
    var commentID: Int { get }
}

// MARK: - Default Conformances

extension AO3ChapterLink: AO3Commentable {
    public var commentTarget: AO3CommentTarget { .chapter(id: id) }
}

extension AO3AdminPost: AO3Commentable {
    public var commentTarget: AO3CommentTarget { .adminPost(id: id) }
}

extension AO3ChapterCommentThread: AO3Commentable, AO3ModerableComment {
    public var commentTarget: AO3CommentTarget { .comment(id: id) }
    public var commentID: Int { id }
}

extension AO3ChapterComment: AO3Commentable, AO3ModerableComment {
    public var commentTarget: AO3CommentTarget { .comment(id: id) }
    public var commentID: Int { id }
}

extension AO3CommentLink: AO3Commentable, AO3ModerableComment {
    public var commentTarget: AO3CommentTarget { .comment(id: id) }
    public var commentID: Int { id }
}

extension AO3Notification: AO3Commentable, AO3ModerableComment {
    public var commentTarget: AO3CommentTarget { .comment(id: commentLocation.id) }
    public var commentID: Int { commentLocation.id }
}
