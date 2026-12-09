//
//  WorksAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for reading, commenting on, downloading, and authoring AO3 works and chapters.
public struct AO3WorksAPI: Sendable {
    internal let client: AO3Client
    
    // MARK: Metadata
    
    /// Fetches full work metadata (tags, stats, summary, notes, chapters list, and work skin CSS) by numeric work ID.
    public func metadata(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FicMetadata> {
        try await client.fetchFicMetadata(for: workID, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches full work metadata for any `AO3FicModel`.
    public func metadata<Fic: AO3FicModel>(
        for fic: Fic,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FicMetadata> {
        try await client.fetchFicMetadata(for: fic.id, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Chapters List
    
    /// Fetches the ordered chapter index (`/works/:id/navigate`) for a work by numeric ID.
    public func chaptersList(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3ChapterLink]> {
        try await client.fetchFicChaptersList(for: workID, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches the ordered chapter index for any `AO3FicModel`.
    public func chaptersList<Fic: AO3FicModel>(
        for fic: Fic,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3ChapterLink]> {
        try await client.fetchFicChaptersList(for: fic.id, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: All Chapters
    
    /// Fetches all chapters of a work in a single request using AO3's full-work view (`?view_full_work=true`).
    public func allChapters(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Chapter]> {
        try await client.fetchAllChapters(for: workID, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches all chapters of any `AO3FicModel` in a single request using AO3's full-work view.
    public func allChapters<Fic: AO3FicModel>(
        for fic: Fic,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Chapter]> {
        try await client.fetchAllChapters(for: fic.id, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Chapter Content
    
    /// Fetches the content, notes, and metadata for a single chapter link.
    public func chapterContent(
        for chapterLink: AO3ChapterLink,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Chapter> {
        try await client.fetchChapterContent(for: chapterLink, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches the content for multiple chapters sequentially to respect AO3 rate limits.
    public func chapterContent(
        for links: [AO3ChapterLink],
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Chapter]> {
        try await client.fetchChapterContent(for: links, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Paginated Work Lists (User Works, Gifts, Collections, Tags)
    
    /// Fetches a single page of work previews (`AO3FicPreview`) from an `AO3WorkSource`.
    public func page(
        from source: AO3WorkSource,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicPreview>> {
        try await client.fetchPaginated(
            url: source.url(host: client.host, bypassAdultBlock: client.bypassAdultBlock),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }
    
    /// Fetches work previews from an `AO3WorkSource` across pages up to `maxPages`.
    public func all(
        from source: AO3WorkSource,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicPreview]> {
        try await client.fetchAllItems(
            url: source.url(host: client.host, bypassAdultBlock: client.bypassAdultBlock),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }
    
    // MARK: Comments (Deprecated — moved to `client.comments`)
    
    /// Fetches a single page of comment threads for an `AO3CommentTarget`.
    @available(*, deprecated, message: "Use `client.comments.page(for:page:fallbackStrategy:)` instead.")
    public func commentsPage(
        for target: AO3CommentTarget,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.comments.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches comment threads for an `AO3CommentTarget` across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.comments.all(for:maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allComments(
        for target: AO3CommentTarget,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.comments.all(
            for: target,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }
    
    /// Fetches a single comment thread by its numeric comment ID (`/comments/:id`).
    @available(*, deprecated, message: "Use `client.comments.thread(id:fallbackStrategy:)` instead.")
    public func commentThread(
        for commentID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3ChapterCommentThread> {
        try await client.comments.thread(id: commentID, fallbackStrategy: fallbackStrategy)
    }
    
    // MARK: Mutations
    
    /// Leaves kudos on a work by numeric ID, returning `.left` or `.alreadyLeft` (HTTP 422).
    @available(*, deprecated, message: "Use `client.kudos.leave(on: .work(id:))` instead.")
    @discardableResult
    public func leaveKudos(for workID: Int) async throws -> AO3KudosResult {
        try await client.kudos.leave(on: .work(id: workID))
    }
    
    /// Leaves kudos on any `AO3FicModel`, returning `.left` or `.alreadyLeft`.
    @available(*, deprecated, message: "Use `client.kudos.leave(on:)` instead.")
    @discardableResult
    public func leaveKudos<Fic: AO3FicModel>(for work: Fic) async throws -> AO3KudosResult {
        try await client.kudos.leave(on: work)
    }
    
    /// Posts an authenticated comment or reply on a chapter by ID, returning the created comment ID if available.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as:)` with `.chapter(id:)` or `.comment(id:)` instead.")
    @discardableResult
    public func postComment(
        on chapterID: Int,
        content: String,
        pseudName: String? = nil,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        try await client.postComment(
            content: content,
            pseudName: pseudName,
            chapterID: chapterID,
            replyToCommentID: replyToCommentID
        )
    }
    
    /// Posts an authenticated comment or reply on a chapter using a typed `AO3AuthorPseudLink`.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as: .pseud(_))` with `.chapter(id:)` or `.comment(id:)` instead.")
    @discardableResult
    public func postComment(
        on chapterID: Int,
        content: String,
        pseud: AO3AuthorPseudLink,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        try await client.postComment(
            content: content,
            pseudName: pseud.pseudName,
            chapterID: chapterID,
            replyToCommentID: replyToCommentID
        )
    }
    
    /// Posts an authenticated reply to a specific comment ID on an `AO3ChapterLink`, returning the created comment ID if available.
    @available(*, deprecated, message: "Use `client.comments.post(on: .comment(id:), content:as:)` instead.")
    @discardableResult
    public func postComment(
        on chapter: AO3ChapterLink,
        content: String,
        pseudName: String? = nil,
        replyToCommentID: Int
    ) async throws -> Int? {
        try await client.postComment(
            content: content,
            pseudName: pseudName,
            chapterID: chapter.id,
            replyToCommentID: replyToCommentID
        )
    }
    
    /// Posts an authenticated reply to a specific comment ID on an `AO3ChapterLink` using a typed `AO3AuthorPseudLink`.
    @available(*, deprecated, message: "Use `client.comments.post(on: .comment(id:), content:as: .pseud(_))` instead.")
    @discardableResult
    public func postComment(
        on chapter: AO3ChapterLink,
        content: String,
        pseud: AO3AuthorPseudLink,
        replyToCommentID: Int
    ) async throws -> Int? {
        try await client.postComment(
            content: content,
            pseudName: pseud.pseudName,
            chapterID: chapter.id,
            replyToCommentID: replyToCommentID
        )
    }
    
    /// Marks a work as "Mark for Later" (`true`) or "Mark as Read" (`false`) in the authenticated user's history.
    public func toggleMarkForLater(id workID: Int, isMarkingForLater: Bool) async throws {
        try await client.toggleMarkForLater(workID: workID, isMarkingForLater: isMarkingForLater)
    }
    
    /// Marks any `AO3FicModel` as "Mark for Later" (`true`) or "Mark as Read" (`false`).
    public func toggleMarkForLater<Fic: AO3FicModel>(_ fic: Fic, isMarkingForLater: Bool) async throws {
        try await client.toggleMarkForLater(workID: fic.id, isMarkingForLater: isMarkingForLater)
    }

    // MARK: Downloads

    /// Fetches all available download format links (EPUB, AZW3, MOBI, PDF, HTML) for a work by ID.
    public func downloadLinks(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3DownloadLink]> {
        try await client.fetchDownloadLinks(for: workID, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches all available download format links for any `AO3FicModel`.
    public func downloadLinks<Fic: AO3FicModel>(
        for fic: Fic,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3DownloadLink]> {
        try await client.fetchDownloadLinks(for: fic.id, fallbackStrategy: fallbackStrategy)
    }

    /// Downloads a work by numeric ID in the requested `AO3DownloadFormat`.
    public func download(
        id workID: Int,
        format: AO3DownloadFormat,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3WorkDownload {
        try await client.downloadWork(workID: workID, format: format, fallbackStrategy: fallbackStrategy)
    }

    /// Downloads any `AO3FicModel` in the requested `AO3DownloadFormat`.
    public func download<Fic: AO3FicModel>(
        _ fic: Fic,
        format: AO3DownloadFormat,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3WorkDownload {
        try await client.downloadWork(workID: fic.id, format: format, fallbackStrategy: fallbackStrategy)
    }

    /// Downloads raw work file bytes directly from a previously fetched `AO3DownloadLink`.
    public func download(from link: AO3DownloadLink) async throws -> AO3WorkDownload {
        try await client.downloadWork(from: link)
    }

    // MARK: Kudos List (Deprecated — moved to `client.kudos`)

    /// Fetches the list of registered users and guest kudos count for a work by ID (`/works/:id/kudos`).
    @available(*, deprecated, message: "Use `client.kudos.list(for: .work(id:), fallbackStrategy:)` instead.")
    public func kudos(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.kudos.list(for: .work(id: workID), fallbackStrategy: fallbackStrategy)
    }

    /// Fetches the kudos list for any `AO3FicModel`.
    @available(*, deprecated, message: "Use `client.kudos.list(for:fallbackStrategy:)` instead.")
    public func kudos<Fic: AO3FicModel>(
        for fic: Fic,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3Kudos> {
        try await client.kudos.list(for: fic, fallbackStrategy: fallbackStrategy)
    }

    // MARK: Comment Edit, Delete & Moderation (Deprecated — moved to `client.comments`)

    /// Fetches a single page of comment threads on any `AO3Commentable` model.
    @available(*, deprecated, message: "Use `client.comments.page(for:page:fallbackStrategy:)` instead.")
    public func commentsPage<Target: AO3Commentable>(
        for target: Target,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.comments.page(for: target, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches comment threads on any `AO3Commentable` model across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.comments.all(for:maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allComments<Target: AO3Commentable>(
        for target: Target,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.comments.all(
            for: target,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Posts an authenticated comment or reply on any `AO3Commentable` model.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as:)` instead.")
    @discardableResult
    public func postComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        pseudName: String? = nil
    ) async throws -> Int? {
        let author: AO3CommentAuthor = pseudName.map { .pseud(name: $0) } ?? .defaultPseud
        return try await client.comments.post(on: target, content: content, as: author)
    }

    /// Posts an authenticated comment or reply on any `AO3Commentable` model using a typed `AO3AuthorPseudLink`.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as: .pseud(_))` instead.")
    @discardableResult
    public func postComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        pseud: AO3AuthorPseudLink
    ) async throws -> Int? {
        try await client.comments.post(on: target, content: content, as: .pseud(pseud))
    }

    /// Posts an unauthenticated guest comment or reply on a chapter by ID.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as: .guest(name:email:))` with `.chapter(id:)` or `.comment(id:)` instead.")
    @discardableResult
    public func postGuestComment(
        on chapterID: Int,
        content: String,
        guestName: String,
        guestEmail: String,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        try await client.postGuestComment(
            content: content,
            guestName: guestName,
            guestEmail: guestEmail,
            chapterID: chapterID,
            replyToCommentID: replyToCommentID
        )
    }

    /// Posts an unauthenticated guest reply to a specific comment ID on an `AO3ChapterLink`.
    @available(*, deprecated, message: "Use `client.comments.post(on: .comment(id:), content:as: .guest(name:email:))` instead.")
    @discardableResult
    public func postGuestComment(
        on chapter: AO3ChapterLink,
        content: String,
        guestName: String,
        guestEmail: String,
        replyToCommentID: Int
    ) async throws -> Int? {
        try await client.postGuestComment(
            content: content,
            guestName: guestName,
            guestEmail: guestEmail,
            chapterID: chapter.id,
            replyToCommentID: replyToCommentID
        )
    }

    /// Posts an unauthenticated guest comment or reply on any `AO3Commentable` model.
    @available(*, deprecated, message: "Use `client.comments.post(on:content:as: .guest(name:email:))` instead.")
    @discardableResult
    public func postGuestComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        guestName: String,
        guestEmail: String
    ) async throws -> Int? {
        try await client.comments.post(
            on: target,
            content: content,
            as: .guest(name: guestName, email: guestEmail)
        )
    }

    /// Fetches a single page of unreviewed moderated comments for a work by ID (`/works/:id/comments/unreviewed`).
    @available(*, deprecated, message: "Use `client.comments.unreviewedPage(for: .work(id:), page:fallbackStrategy:)` instead.")
    public func unreviewedCommentsPage(
        for workID: Int,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.comments.unreviewedPage(for: .work(id: workID), page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches a single page of unreviewed moderated comments for any `AO3FicModel`.
    @available(*, deprecated, message: "Use `client.comments.unreviewedPage(for:page:fallbackStrategy:)` instead.")
    public func unreviewedCommentsPage<Fic: AO3FicModel>(
        for fic: Fic,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChapterCommentThread>> {
        try await client.comments.unreviewedPage(for: fic, page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches unreviewed moderated comments for a work across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.comments.allUnreviewed(for: .work(id:), maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allUnreviewedComments(
        for workID: Int,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.comments.allUnreviewed(
            for: .work(id: workID),
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches unreviewed moderated comments for any `AO3FicModel` across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.comments.allUnreviewed(for:maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allUnreviewedComments<Fic: AO3FicModel>(
        for fic: Fic,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChapterCommentThread]> {
        try await client.comments.allUnreviewed(
            for: fic,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Edits the body text of an existing comment (`PATCH /comments/:id`).
    @available(*, deprecated, message: "Use `client.comments.edit(id:content:)` instead.")
    public func editComment(id commentID: Int, content: String) async throws {
        try await client.comments.edit(id: commentID, content: content)
    }

    /// Edits the body text of any `AO3ModerableComment`.
    @available(*, deprecated, message: "Use `client.comments.edit(_:content:)` instead.")
    public func editComment<Comment: AO3ModerableComment>(_ comment: Comment, content: String) async throws {
        try await client.comments.edit(comment, content: content)
    }

    /// Deletes a comment by its numeric ID (`DELETE /comments/:id`).
    @available(*, deprecated, message: "Use `client.comments.delete(id:)` instead.")
    public func deleteComment(id commentID: Int) async throws {
        try await client.comments.delete(id: commentID)
    }

    /// Deletes any `AO3ModerableComment`.
    @available(*, deprecated, message: "Use `client.comments.delete(_:)` instead.")
    public func deleteComment<Comment: AO3ModerableComment>(_ comment: Comment) async throws {
        try await client.comments.delete(comment)
    }

    /// Applies a moderation action (approve, reject, freeze, unfreeze, hide, unhide, etc.) to a comment by ID.
    @available(*, deprecated, message: "Use `client.comments.moderate(id:action:)` instead.")
    public func moderateComment(id commentID: Int, action: AO3CommentModerationAction) async throws {
        try await client.comments.moderate(id: commentID, action: action)
    }

    /// Applies a moderation action to any `AO3ModerableComment`.
    @available(*, deprecated, message: "Use `client.comments.moderate(_:action:)` instead.")
    public func moderateComment<Comment: AO3ModerableComment>(_ comment: Comment, action: AO3CommentModerationAction) async throws {
        try await client.comments.moderate(comment, action: action)
    }

    /// Approves all unreviewed moderated comments on a work by ID (`PUT /works/:id/comments/review_all`).
    @available(*, deprecated, message: "Use `client.comments.reviewAll(for: .work(id:))` instead.")
    public func reviewAllComments(for workID: Int) async throws {
        try await client.comments.reviewAll(for: .work(id: workID))
    }

    /// Approves all unreviewed moderated comments on any `AO3FicModel`.
    @available(*, deprecated, message: "Use `client.comments.reviewAll(for:)` instead.")
    public func reviewAllComments<Fic: AO3FicModel>(for fic: Fic) async throws {
        try await client.comments.reviewAll(for: fic)
    }

    // MARK: Hit Count

    /// Records a view hit for a work by ID (`POST /works/:id/hit_count`) so the author's hit count is credited.
    public func recordHitCount(for workID: Int) async throws {
        try await client.recordHitCount(for: workID)
    }

    /// Records a view hit for any `AO3FicModel`.
    public func recordHitCount<Fic: AO3FicModel>(for fic: Fic) async throws {
        try await client.recordHitCount(for: fic.id)
    }

    // MARK: Work CRUD, Import, Orphan & Creatorship

    /// Creates and posts (or saves as draft) a new work on AO3, returning the new work ID if parsed.
    @discardableResult
    public func create(_ draft: AO3WorkDraft) async throws -> Int? {
        try await client.createWork(draft)
    }

    /// Updates an existing work by ID (`PATCH /works/:id`).
    public func update(id workID: Int, draft: AO3WorkDraft) async throws {
        try await client.updateWork(id: workID, draft: draft)
    }

    /// Updates an existing work for any `AO3FicModel`.
    public func update<Fic: AO3FicModel>(_ fic: Fic, draft: AO3WorkDraft) async throws {
        try await client.updateWork(id: fic.id, draft: draft)
    }

    /// Updates only the tags, rating, warnings, categories, and language of a work (`PATCH /works/:id/update_tags`).
    public func updateTags(id workID: Int, tags: AO3WorkTagsDraft) async throws {
        try await client.updateWorkTags(id: workID, tags: tags)
    }

    /// Updates only the tags and classification fields of any `AO3FicModel`.
    public func updateTags<Fic: AO3FicModel>(_ fic: Fic, tags: AO3WorkTagsDraft) async throws {
        try await client.updateWorkTags(id: fic.id, tags: tags)
    }

    /// Publishes an existing draft work by ID (`PUT /works/:id/post_draft`).
    public func postDraft(id workID: Int) async throws {
        try await client.postWorkDraft(id: workID)
    }

    /// Publishes an existing draft work for any `AO3FicModel`.
    public func postDraft<Fic: AO3FicModel>(_ fic: Fic) async throws {
        try await client.postWorkDraft(id: fic.id)
    }

    /// Permanently deletes a work by ID (`DELETE /works/:id`).
    public func delete(id workID: Int) async throws {
        try await client.deleteWork(id: workID)
    }

    /// Permanently deletes any `AO3FicModel`.
    public func delete<Fic: AO3FicModel>(_ fic: Fic) async throws {
        try await client.deleteWork(id: fic.id)
    }

    /// Imports one or more external URLs into AO3 (`POST /works/import`), returning the created work ID if parsed.
    @discardableResult
    public func importWork(_ draft: AO3WorkImportDraft) async throws -> Int? {
        try await client.importWork(draft)
    }

    /// Permanently orphans a work (`POST /orphans`).
    /// Pass `useDefaultPseud: true` to assign to `orphan_account` (removing your pseud), or `false` to keep a copy of your pseud attached to `orphan_account`.
    /// Optionally pass `pseudID` to restrict orphaning to a single pseud.
    public func orphan(id workID: Int, useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanWork(id: workID, useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }

    /// Permanently orphans any `AO3FicModel`.
    public func orphan<Fic: AO3FicModel>(_ fic: Fic, useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanWork(id: fic.id, useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }

    /// Permanently orphans multiple works in a single request (`POST /orphans` with `work_ids[]`).
    public func orphan(ids workIDs: [Int], useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanWorks(ids: workIDs, useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }

    /// Permanently orphans multiple `AO3FicModel` works in a single request.
    public func orphan<Fic: AO3FicModel>(_ fics: [Fic], useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanWorks(ids: fics.map(\.id), useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }

    /// Removes the authenticated user as a co-creator from a work (`PATCH /works/:id/remove_user_creatorship`).
    public func removeCreatorship(id workID: Int) async throws {
        try await client.removeWorkCreatorship(workID: workID)
    }

    /// Removes the authenticated user as a co-creator from any `AO3FicModel`.
    public func removeCreatorship<Fic: AO3FicModel>(_ fic: Fic) async throws {
        try await client.removeWorkCreatorship(workID: fic.id)
    }

    // MARK: Chapter CRUD & Reordering

    /// Adds a new chapter (or chapter draft) to a work by ID (`POST /works/:id/chapters`).
    public func addChapter(to workID: Int, draft: AO3ChapterDraft) async throws {
        try await client.createChapter(workID: workID, draft: draft)
    }

    /// Adds a new chapter to any `AO3FicModel`.
    public func addChapter<Fic: AO3FicModel>(to fic: Fic, draft: AO3ChapterDraft) async throws {
        try await client.createChapter(workID: fic.id, draft: draft)
    }

    /// Updates an existing chapter by work ID and chapter ID (`PATCH /works/:workID/chapters/:chapterID`).
    public func updateChapter(for workID: Int, chapterID: Int, draft: AO3ChapterDraft) async throws {
        try await client.updateChapter(workID: workID, chapterID: chapterID, draft: draft)
    }

    /// Updates an existing chapter on any `AO3FicModel`.
    public func updateChapter<Fic: AO3FicModel>(for fic: Fic, chapter: AO3ChapterLink, draft: AO3ChapterDraft) async throws {
        try await client.updateChapter(workID: fic.id, chapterID: chapter.id, draft: draft)
    }

    /// Publishes an existing draft chapter (`POST /works/:workID/chapters/:chapterID/post`).
    public func postChapterDraft(for workID: Int, chapterID: Int) async throws {
        try await client.postChapterDraft(workID: workID, chapterID: chapterID)
    }

    /// Publishes an existing draft chapter on any `AO3FicModel`.
    public func postChapterDraft<Fic: AO3FicModel>(for fic: Fic, chapter: AO3ChapterLink) async throws {
        try await client.postChapterDraft(workID: fic.id, chapterID: chapter.id)
    }

    /// Permanently deletes a chapter (`DELETE /works/:workID/chapters/:chapterID`).
    public func deleteChapter(for workID: Int, chapterID: Int) async throws {
        try await client.deleteChapter(workID: workID, chapterID: chapterID)
    }

    /// Permanently deletes a chapter from any `AO3FicModel`.
    public func deleteChapter<Fic: AO3FicModel>(for fic: Fic, chapter: AO3ChapterLink) async throws {
        try await client.deleteChapter(workID: fic.id, chapterID: chapter.id)
    }

    /// Reorders the chapters of a work (`POST /works/:id/chapters/update_positions`).
    public func reorderChapters(for workID: Int, chapterIDsInOrder: [Int]) async throws {
        try await client.reorderChapters(workID: workID, chapterIDsInOrder: chapterIDsInOrder)
    }

    /// Reorders the chapters of any `AO3FicModel` according to the given `AO3ChapterLink` order.
    public func reorderChapters<Fic: AO3FicModel>(for fic: Fic, chaptersInOrder: [AO3ChapterLink]) async throws {
        try await client.reorderChapters(workID: fic.id, chapterIDsInOrder: chaptersInOrder.map(\.id))
    }

    // MARK: Collections & External Works

    /// Adds a work to one or more AO3 collections by collection name.
    public func addToCollections(id workID: Int, collectionNames: [String]) async throws {
        try await client.addWorkToCollections(workID: workID, collectionNames: collectionNames)
    }

    /// Adds any `AO3FicModel` to one or more AO3 collections by collection name.
    public func addToCollections<Fic: AO3FicModel>(_ fic: Fic, collectionNames: [String]) async throws {
        try await client.addWorkToCollections(workID: fic.id, collectionNames: collectionNames)
    }

    /// Fetches metadata for an external work entry by numeric ID (`/external_works/:id`).
    public func externalWork(
        id: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3ExternalWork> {
        try await client.fetchExternalWork(id: id, fallbackStrategy: fallbackStrategy)
    }

    /// Creates an external work bookmark on AO3 (`POST /bookmarks` via `/external_works/new`).
    @available(*, deprecated, message: "Use `client.bookmarks.createExternalWorkBookmark(externalWork:bookmark:)` instead.")
    public func createExternalWorkBookmark(
        externalWork: AO3ExternalWorkDraft,
        bookmark: AO3BookmarkDraft = AO3BookmarkDraft()
    ) async throws {
        try await client.bookmarks.createExternalWorkBookmark(externalWork: externalWork, bookmark: bookmark)
    }

    // MARK: - AsyncSequence Pagination

    /// Streams pages of work previews (`AO3FicPreview`) from an `AO3WorkSource` lazily one page at a time.
    public func pages(
        from source: AO3WorkSource,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.page(from: source, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of comment threads for an `AO3CommentTarget` lazily one page at a time.
    @available(*, deprecated, message: "Use `client.comments.pages(for:startingAt:maxPages:fallbackStrategy:)` instead.")
    public func commentsPages(
        for target: AO3CommentTarget,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        client.comments.pages(for: target, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of comment threads for any `AO3Commentable` model lazily one page at a time.
    @available(*, deprecated, message: "Use `client.comments.pages(for:startingAt:maxPages:fallbackStrategy:)` instead.")
    public func commentsPages<Target: AO3Commentable>(
        for target: Target,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        client.comments.pages(for: target, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of unreviewed moderated comments for a work by ID lazily one page at a time.
    @available(*, deprecated, message: "Use `client.comments.unreviewedPages(for: .work(id:), startingAt:maxPages:fallbackStrategy:)` instead.")
    public func unreviewedCommentsPages(
        for workID: Int,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        client.comments.unreviewedPages(for: .work(id: workID), startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of unreviewed moderated comments for any `AO3FicModel` lazily one page at a time.
    @available(*, deprecated, message: "Use `client.comments.unreviewedPages(for:startingAt:maxPages:fallbackStrategy:)` instead.")
    public func unreviewedCommentsPages<Fic: AO3FicModel>(
        for fic: Fic,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChapterCommentThread> {
        client.comments.unreviewedPages(for: fic, startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }
}
