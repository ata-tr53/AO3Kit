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

    /// Posts a comment or reply on any `AO3CommentTarget` as either a signed-in pseud or a guest.
    @discardableResult
    func postComment(
        on target: AO3CommentTarget,
        content: String,
        as author: AO3CommentAuthor = .defaultPseud
    ) async throws -> Int? {
        switch author {
        case .defaultPseud:
            return try await postComment(on: target, content: content, pseudName: nil)
        case .pseud(let name):
            return try await postComment(on: target, content: content, pseudName: name)
        case .guest(let name, let email):
            return try await postGuestComment(on: target, content: content, guestName: name, guestEmail: email)
        }
    }

    /// Posts an authenticated comment or reply on any `AO3CommentTarget` (work, chapter, admin post, comment thread, or tag).
    @discardableResult
    func postComment(
        on target: AO3CommentTarget,
        content: String,
        pseudName: String? = nil
    ) async throws -> Int? {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let hostURL = target.commentHostEndpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock),
              let postURL = target.postCommentEndpoint.url(host: self.host) else {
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
                URLQueryItem(name: "comment[pseud_id]", value: String(pseudIntID)),
                URLQueryItem(name: "comment[comment_content]", value: content),
                URLQueryItem(name: "commit", value: isReply ? "Reply" : "Comment")
            ],
            referer: hostURL
        )

        if responseHTML.contains("errorExplanation") {
            Logger.network.error("⚠️ AO3 rejected the comment submission (errorExplanation returned).")
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: target.commentsEndpoint, minimumRelation: .secondary)
        return try? AO3Parser.parseCommentIDFromResponse(html: responseHTML)
    }

    /// Posts an authenticated comment or reply on any `AO3Commentable` model.
    @discardableResult
    func postComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        pseudName: String? = nil
    ) async throws -> Int? {
        try await postComment(on: target.commentTarget, content: content, pseudName: pseudName)
    }

    /// Posts a new comment or replies to an existing one on a chapter.
    @discardableResult
    func postComment(
        content: String,
        pseudName: String? = nil,
        chapterID: Int,
        replyToCommentID: Int? = nil
    ) async throws -> Int? {
        let target: AO3CommentTarget = replyToCommentID.map { .comment(id: $0) } ?? .chapter(id: chapterID)
        let createdID = try await postComment(on: target, content: content, pseudName: pseudName)
        if replyToCommentID != nil {
            await cache.invalidate(for: .chapter(id: chapterID, route: .comments(.index)), minimumRelation: .secondary)
        }
        return createdID
    }

    /// Posts a guest comment or reply on any `AO3CommentTarget` without requiring an authenticated session.
    @discardableResult
    func postGuestComment(
        on target: AO3CommentTarget,
        content: String,
        guestName: String,
        guestEmail: String
    ) async throws -> Int? {
        guard !isLoggedIn else { throw AO3ClientError.requiresGuestSession }
        guard let hostURL = target.commentHostEndpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock),
              let postURL = target.postCommentEndpoint.url(host: self.host) else {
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

    /// Posts a guest comment or reply on any `AO3Commentable` model without requiring an authenticated session.
    @discardableResult
    func postGuestComment<Target: AO3Commentable>(
        on target: Target,
        content: String,
        guestName: String,
        guestEmail: String
    ) async throws -> Int? {
        try await postGuestComment(
            on: target.commentTarget,
            content: content,
            guestName: guestName,
            guestEmail: guestEmail
        )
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
        let target: AO3CommentTarget = replyToCommentID.map { .comment(id: $0) } ?? .chapter(id: chapterID)
        let createdID = try await postGuestComment(
            on: target,
            content: content,
            guestName: guestName,
            guestEmail: guestEmail
        )
        if replyToCommentID != nil {
            await cache.invalidate(for: .chapter(id: chapterID, route: .comments(.index)), minimumRelation: .secondary)
        }
        return createdID
    }

    /// Edits the body of an existing comment (`PATCH /comments/:id`).
    func editComment(id commentID: Int, content: String) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let editURL = AO3Endpoint.comments(.edit(id: commentID)).url(host: self.host),
              let postURL = AO3Endpoint.commentThread(id: commentID).url(host: self.host) else {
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
        guard let commentURL = AO3Endpoint.commentThread(id: commentID).url(host: self.host) else {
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
        guard let commentURL = AO3Endpoint.commentThread(id: commentID).url(host: self.host),
              let actionURL = action.endpoint(for: commentID).url(host: self.host) else {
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

    /// Approves all unreviewed moderated comments on a work or admin post (`PUT /works/:id/comments/review_all` or `PUT /admin_posts/:id/comments/review_all`).
    func reviewAllComments(for target: AO3ModeratedCommentTarget) async throws {
        guard isLoggedIn else { throw AO3ClientError.requiresRegistration }
        guard let unreviewedURL = target.unreviewedEndpoint.url(host: self.host),
              let reviewAllURL = target.reviewAllEndpoint.url(host: self.host) else {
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

        await cache.invalidate(for: target.commentsEndpoint, minimumRelation: .secondary)
    }

    /// Approves all unreviewed moderated comments on a work (`PUT /works/:id/comments/review_all`).
    func reviewAllComments(forWorkID workID: Int) async throws {
        try await reviewAllComments(for: .work(id: workID))
    }
}
