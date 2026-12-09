//
//  CommentsAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 09.12.2026.
//

/// API scope for reading, posting, editing, deleting, and moderating comments across AO3.
///
/// Supports works, chapters, official admin posts, comment thread replies, and tag wrangling comments.
///
/// > Important: On Archive of Our Own, tag comments (`AO3CommentTarget.tag(name:)` and `AO3TagModel`
/// > conformances) are restricted to Tag Wranglers and Archive Admins for wrangling coordination.
/// > Regular users and guests will receive an access-denied response from AO3.
public struct AO3CommentsAPI: Sendable {
    internal let client: AO3Client

    // MARK: Reading Comment Threads

    /// Fetches a single page of comment threads for an `AO3CommentTarget`.
    ///
    /// > Important: `.tag(name:)` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func page(
        for target: AO3CommentTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.fetchPaginated(
            endpoint: target.commentsEndpoint,
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseComments
        )
    }

    /// Fetches a single page of comment threads for any `AO3Commentable` model.
    ///
    /// > Important: `AO3TagModel` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func page<Target: AO3Commentable>(
        for target: Target,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await self.page(for: target.commentTarget, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches comment threads for an `AO3CommentTarget` across pages up to `maxPages`.
    ///
    /// > Important: `.tag(name:)` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func all(
        for target: AO3CommentTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.fetchAllItems(
            endpoint: target.commentsEndpoint,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseComments
        )
    }

    /// Fetches comment threads for any `AO3Commentable` model across pages up to `maxPages`.
    ///
    /// > Important: `AO3TagModel` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func all<Target: AO3Commentable>(
        for target: Target,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await all(
            for: target.commentTarget,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of comment threads for an `AO3CommentTarget` lazily one page at a time.
    ///
    /// > Important: `.tag(name:)` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func pages(
        for target: AO3CommentTarget,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of comment threads for any `AO3Commentable` model lazily one page at a time.
    ///
    /// > Important: `AO3TagModel` comments are restricted by AO3 to Tag Wranglers and Archive Admins.
    public func pages<Target: AO3Commentable>(
        for target: Target,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        pages(
            for: target.commentTarget,
            startingAt: startPage,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy
        )
    }

    /// Fetches a single comment thread by its numeric comment ID (`/comments/:id`).
    public func thread(
        id commentID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3ChapterCommentThread> {
        try await client.fetchCommentThread(for: commentID, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single comment thread for any `AO3ModerableComment` (e.g. `AO3CommentLink`, `AO3Notification`, `AO3ChapterComment`).
    public func thread<Comment: AO3ModerableComment>(
        for comment: Comment,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3ChapterCommentThread> {
        try await client.fetchCommentThread(for: comment.commentID, fallbackStrategy: fallbackStrategy)
    }

    // MARK: Posting Comments

    /// Posts a comment or reply on any `AO3CommentTarget` as either a signed-in pseud (`.defaultPseud` / `.pseud(...)`)
    /// or an unauthenticated guest (`.guest(name:email:)`), returning the created comment ID if available.
    ///
    /// - Throws: `AO3ClientError.requiresRegistration` if posting as a pseud while signed out,
    ///   or `AO3ClientError.requiresGuestSession` if posting as `.guest` while signed in.
    ///
    /// > Important: Posting to `.tag(name:)` is restricted by AO3 to Tag Wranglers and Archive Admins.
    @discardableResult
    public func post(
        on target: AO3CommentTarget,
        content: String,
        as author: AO3CommentAuthor = .defaultPseud
    ) async throws -> Int? {
        try await client.postComment(on: target, content: content, as: author)
    }

    /// Posts a comment or reply on any `AO3Commentable` model as either a signed-in pseud or a guest,
    /// returning the created comment ID if available.
    ///
    /// - Throws: `AO3ClientError.requiresRegistration` if posting as a pseud while signed out,
    ///   or `AO3ClientError.requiresGuestSession` if posting as `.guest` while signed in.
    ///
    /// > Important: Posting to an `AO3TagModel` is restricted by AO3 to Tag Wranglers and Archive Admins.
    @discardableResult
    public func post<Target: AO3Commentable>(
        on target: Target,
        content: String,
        as author: AO3CommentAuthor = .defaultPseud
    ) async throws -> Int? {
        try await client.postComment(on: target.commentTarget, content: content, as: author)
    }

    // MARK: Edit, Delete & Moderation

    /// Edits the body text of an existing comment (`PATCH /comments/:id`).
    public func edit(id commentID: Int, content: String) async throws {
        try await client.editComment(id: commentID, content: content)
    }

    /// Edits the body text of any `AO3ModerableComment`.
    public func edit<Comment: AO3ModerableComment>(_ comment: Comment, content: String) async throws {
        try await client.editComment(id: comment.commentID, content: content)
    }

    /// Deletes a comment by its numeric ID (`DELETE /comments/:id`).
    public func delete(id commentID: Int) async throws {
        try await client.deleteComment(id: commentID)
    }

    /// Deletes any `AO3ModerableComment`.
    public func delete<Comment: AO3ModerableComment>(_ comment: Comment) async throws {
        try await client.deleteComment(id: comment.commentID)
    }

    /// Applies a moderation action (approve, reject, review, freeze, unfreeze, hide, unhide) to a comment by ID.
    public func moderate(id commentID: Int, action: AO3CommentModerationAction) async throws {
        try await client.moderateComment(id: commentID, action: action)
    }

    /// Applies a moderation action to any `AO3ModerableComment`.
    public func moderate<Comment: AO3ModerableComment>(_ comment: Comment, action: AO3CommentModerationAction) async throws {
        try await client.moderateComment(id: comment.commentID, action: action)
    }

    // MARK: Moderated (Unreviewed) Queues

    /// Fetches a single page of unreviewed moderated comments for a work or admin post.
    public func unreviewedPage(
        for target: AO3ModeratedCommentTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.fetchPaginated(
            endpoint: target.unreviewedEndpoint,
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseComments
        )
    }

    /// Fetches a single page of unreviewed moderated comments for any `AO3FicModel`.
    public func unreviewedPage<Fic: AO3FicModel>(
        for fic: Fic,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await unreviewedPage(for: .work(id: fic.id), page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single page of unreviewed moderated comments for an `AO3AdminPost`.
    public func unreviewedPage(
        for post: AO3AdminPost,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await unreviewedPage(for: .adminPost(id: post.id), page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches unreviewed moderated comments for a work or admin post across pages up to `maxPages`.
    public func allUnreviewed(
        for target: AO3ModeratedCommentTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.fetchAllItems(
            endpoint: target.unreviewedEndpoint,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseComments
        )
    }

    /// Fetches unreviewed moderated comments for any `AO3FicModel` across pages up to `maxPages`.
    public func allUnreviewed<Fic: AO3FicModel>(
        for fic: Fic,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await allUnreviewed(
            for: .work(id: fic.id),
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches unreviewed moderated comments for an `AO3AdminPost` across pages up to `maxPages`.
    public func allUnreviewed(
        for post: AO3AdminPost,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await allUnreviewed(
            for: .adminPost(id: post.id),
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of unreviewed moderated comments for a work or admin post lazily one page at a time.
    public func unreviewedPages(
        for target: AO3ModeratedCommentTarget,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.unreviewedPage(for: target, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of unreviewed moderated comments for any `AO3FicModel` lazily one page at a time.
    public func unreviewedPages<Fic: AO3FicModel>(
        for fic: Fic,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        unreviewedPages(
            for: .work(id: fic.id),
            startingAt: startPage,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy
        )
    }

    /// Streams pages of unreviewed moderated comments for an `AO3AdminPost` lazily one page at a time.
    public func unreviewedPages(
        for post: AO3AdminPost,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        unreviewedPages(
            for: .adminPost(id: post.id),
            startingAt: startPage,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy
        )
    }

    /// Approves all unreviewed moderated comments on a work or admin post (`PUT .../comments/review_all`).
    public func reviewAll(for target: AO3ModeratedCommentTarget) async throws {
        try await client.reviewAllComments(for: target)
    }

    /// Approves all unreviewed moderated comments on any `AO3FicModel`.
    public func reviewAll<Fic: AO3FicModel>(for fic: Fic) async throws {
        try await client.reviewAllComments(for: .work(id: fic.id))
    }

    /// Approves all unreviewed moderated comments on an `AO3AdminPost`.
    public func reviewAll(for post: AO3AdminPost) async throws {
        try await client.reviewAllComments(for: .adminPost(id: post.id))
    }
}
