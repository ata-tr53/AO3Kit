//
//  CommentPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 29.09.2026.
//

import Foundation
import SwiftSoup
#if canImport(OSLog)
import OSLog
#endif

internal extension AO3Client {
    /// Posts a new comment or replies to an existing one using the Pseud's display name (or the account's default pseud if `nil`).
    @discardableResult
    func postComment(
        content: String,
        pseudName: String? = nil,
        chapterID: Int,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let chapterURL = AO3Endpoint.chapter(id: chapterID, route: .main).url(bypassAdultBlock: self.bypassAdultBlock) else {
            throw AO3ClientError.invalidURL
        }
        
        let pageHTML = try await performRequest(url: chapterURL, method: .get)
        let csrfToken = try AO3Parser.parseCSRFToken(from: pageHTML)
        
        let pseudMap = try AO3Parser.parsePseudIDs(from: pageHTML)
        let resolvedPseudID: Int?
        if let pseudName {
            resolvedPseudID = pseudMap[pseudName]
        } else {
            resolvedPseudID = pseudMap.values.first
        }
        
        guard let pseudIntID = resolvedPseudID else {
            throw AO3ClientError.pseudNotFound
        }
        
        let commentableType = replyToCommentID != nil ? "Comment" : "Chapter"
        let targetID = replyToCommentID != nil ? String(replyToCommentID!) : String(chapterID)
        
        let postURLString: String
        if let replyID = replyToCommentID {
            postURLString = "https://archiveofourown.org/comments/\(replyID)/comments"
        } else {
            postURLString = "https://archiveofourown.org/chapters/\(chapterID)/comments"
        }
        
        guard let postURL = URL(string: postURLString) else {
            throw AO3ClientError.invalidURL
        }
        
        let responseHTML = try await performFormPost(
            url: postURL,
            formItems: [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "comment[commentable_type]", value: commentableType),
                URLQueryItem(name: "comment[commentable_id]", value: targetID),
                URLQueryItem(name: "comment[pseud_id]", value: String(pseudIntID)),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: replyToCommentID != nil ? "Reply" : "Comment")
            ],
            referer: chapterURL
        )
        
        if responseHTML.contains("errorExplanation") {
            Logger.network.error("⚠️ AO3 rejected the comment submission (errorExplanation returned).")
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .chapter(id: chapterID, route: .comments(.index)), minimumRelation: .secondary)
        if let replyID = replyToCommentID {
            await cache.invalidate(for: .commentThread(id: replyID), minimumRelation: .secondary)
        }
        return try? AO3Parser.parseCommentIDFromResponse(html: responseHTML)
    }

    /// Posts a comment or reply on any `AO3Commentable` (work, chapter, admin post, or comment thread).
    @discardableResult
    func postComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        pseudName: String? = nil
    ) async throws -> Int? {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let hostURL = target.commentHostEndpoint.url(bypassAdultBlock: self.bypassAdultBlock),
              let postURL = target.postCommentEndpoint.url() else {
            throw AO3ClientError.invalidURL
        }

        let pageHTML = try await performRequest(url: hostURL, method: .get)
        let csrfToken = try AO3Parser.parseCSRFToken(from: pageHTML)
        let pseudMap = try AO3Parser.parsePseudIDs(from: pageHTML)
        let resolvedPseudID: Int?
        if let pseudName {
            resolvedPseudID = pseudMap[pseudName]
        } else {
            resolvedPseudID = pseudMap.values.first
        }

        guard let pseudIntID = resolvedPseudID else {
            throw AO3ClientError.pseudNotFound
        }

        let isReply = target.commentableType == .comment
        let responseHTML = try await performFormPost(
            url: postURL,
            formItems: [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "comment[commentable_type]", value: target.commentableType.rawValue),
                URLQueryItem(name: "comment[commentable_id]", value: String(target.commentableID)),
                URLQueryItem(name: "comment[pseud_id]", value: String(pseudIntID)),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: isReply ? "Reply" : "Comment")
            ],
            referer: hostURL
        )

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: target.commentsEndpoint, minimumRelation: .secondary)
        return try? AO3Parser.parseCommentIDFromResponse(html: responseHTML)
    }

    /// Posts a guest comment or reply on a chapter without requiring an authenticated session.
    @discardableResult
    func postGuestComment(
        content: String,
        guestName: String,
        guestEmail: String,
        chapterID: Int,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        guard let chapterURL = AO3Endpoint.chapter(id: chapterID, route: .main).url(bypassAdultBlock: self.bypassAdultBlock) else {
            throw AO3ClientError.invalidURL
        }

        let commentableType = replyToCommentID != nil ? "Comment" : "Chapter"
        let targetID = replyToCommentID != nil ? String(replyToCommentID!) : String(chapterID)
        let postURLString = replyToCommentID.map { "https://archiveofourown.org/comments/\($0)/comments" }
            ?? "https://archiveofourown.org/chapters/\(chapterID)/comments"

        guard let postURL = URL(string: postURLString) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: postURL,
            tokenFallbackURL: chapterURL
        ) { csrfToken in
            [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "comment[commentable_type]", value: commentableType),
                URLQueryItem(name: "comment[commentable_id]", value: targetID),
                URLQueryItem(name: "comment[name]", value: guestName),
                URLQueryItem(name: "comment[email]", value: guestEmail),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: replyToCommentID != nil ? "Reply" : "Comment")
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .chapter(id: chapterID, route: .comments(.index)), minimumRelation: .secondary)
        if let replyID = replyToCommentID {
            await cache.invalidate(for: .commentThread(id: replyID), minimumRelation: .secondary)
        }
        return try? AO3Parser.parseCommentIDFromResponse(html: responseHTML)
    }

    /// Posts a guest comment or reply on any `AO3Commentable` without requiring an authenticated session.
    @discardableResult
    func postGuestComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        guestName: String,
        guestEmail: String
    ) async throws -> Int? {
        guard let hostURL = target.commentHostEndpoint.url(bypassAdultBlock: self.bypassAdultBlock),
              let postURL = target.postCommentEndpoint.url() else {
            throw AO3ClientError.invalidURL
        }

        let isReply = target.commentableType == .comment
        let responseHTML = try await performAuthenticatedFormPost(
            url: postURL,
            tokenFallbackURL: hostURL
        ) { csrfToken in
            [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "comment[commentable_type]", value: target.commentableType.rawValue),
                URLQueryItem(name: "comment[commentable_id]", value: String(target.commentableID)),
                URLQueryItem(name: "comment[name]", value: guestName),
                URLQueryItem(name: "comment[email]", value: guestEmail),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: isReply ? "Reply" : "Comment")
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: target.commentsEndpoint, minimumRelation: .secondary)
        return try? AO3Parser.parseCommentIDFromResponse(html: responseHTML)
    }

    /// Edits the body of an existing comment (`PATCH /comments/:id`).
    func editComment(id commentID: Int, content: String) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let editURL = AO3Endpoint.comments(.edit(id: commentID)).url(),
              let postURL = AO3Endpoint.commentThread(id: commentID).url() else {
            throw AO3ClientError.invalidURL
        }

        let editHTML = try await performRequest(url: editURL, method: .get)
        let csrfToken = try AO3Parser.parseCSRFToken(from: editHTML)

        let responseHTML = try await performFormPost(
            url: postURL,
            formItems: [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "_method", value: "patch"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: "Update")
            ],
            referer: editURL
        )

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .commentThread(id: commentID), minimumRelation: .secondary)
    }

    /// Deletes an existing comment (`DELETE /comments/:id`).
    func deleteComment(id commentID: Int) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let commentURL = AO3Endpoint.commentThread(id: commentID).url() else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: commentURL,
            tokenFallbackURL: commentURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "delete"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .commentThread(id: commentID), minimumRelation: .secondary)
    }

    /// Performs a moderation action (approve, reject, review, freeze, unfreeze, hide, unhide) on a comment (`PUT /comments/:id/:action`).
    func moderateComment(id commentID: Int, action: AO3CommentModerationAction) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let commentURL = AO3Endpoint.commentThread(id: commentID).url(),
              let actionURL = action.endpoint(for: commentID).url() else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: actionURL,
            tokenFallbackURL: commentURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "put"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .commentThread(id: commentID), minimumRelation: .secondary)
    }

    /// Approves all unreviewed moderated comments on a work (`PUT /works/:id/comments/review_all`).
    func reviewAllComments(forWorkID workID: Int) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let unreviewedURL = AO3Endpoint.work(id: workID, route: .comments(.unreviewed)).url(),
              let reviewAllURL = AO3Endpoint.work(id: workID, route: .comments(.reviewAll)).url() else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: reviewAllURL,
            tokenFallbackURL: unreviewedURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "put"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .work(id: workID, route: .comments(.index)), minimumRelation: .secondary)
    }
}
