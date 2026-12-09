//
//  SiteAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 25.11.2026.
//

import Foundation

/// API scope for AO3 site-level pages (FAQ, known issues, static legal/info pages, abuse reports, and support requests).
public struct AO3SiteAPI: Sendable {
    internal let client: AO3Client

    // MARK: FAQ

    /// Fetches all AO3 FAQ categories (`/faq`).
    public func faqCategories(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FAQCategory]> {
        try await client.fetchCachedItem(
            endpoint: .faq(.index),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseFAQCategories(html: html)
        }
    }

    /// Fetches a specific AO3 FAQ page by its slug/ID (`/faq/:id`).
    public func faqPage(
        for id: String,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FAQPage> {
        try await client.fetchCachedItem(
            endpoint: .faq(.show(id: id)),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseFAQPage(html: html, id: id)
        }
    }

    /// Fetches the AO3 FAQ page for a given `AO3FAQCategory`.
    public func faqPage(
        for category: AO3FAQCategory,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3FAQPage> {
        try await faqPage(for: category.id, fallbackStrategy: fallbackStrategy)
    }

    // MARK: Known Issues & Static Pages

    /// Fetches AO3's current known issues list (`/known_issues`).
    public func knownIssues(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3KnownIssue]> {
        try await client.fetchCachedItem(
            endpoint: .knownIssue(.index),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseKnownIssues(html: html)
        }
    }

    /// Fetches a static AO3 informational page such as Terms of Service, Privacy Policy, or About.
    public func staticPage(
        _ page: AO3StaticPage,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3StaticPageContent> {
        try await client.fetchCachedItem(
            endpoint: .staticPage(page),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseStaticPage(html: html, page: page)
        }
    }

    // MARK: Public Invitation Queue

    /// Adds an email address to AO3's public invitation queue (`POST /invite_requests`).
    public func requestInvitation(email: String) async throws {
        try await client.requestInvitation(email: email)
    }

    /// Checks the public invitation queue position and estimated send date for an email address (`GET /invite_requests/status`).
    public func inviteQueueStatus(for email: String) async throws -> AO3InviteQueueStatus {
        try await client.fetchInviteQueueStatus(email: email)
    }

    // MARK: Abuse Reports & Support

    /// Submits a Policy & Abuse report to AO3 (`POST /abuse_reports`).
    public func submitAbuseReport(_ draft: AO3AbuseReportDraft) async throws {
        try await client.submitAbuseReport(draft)
    }

    /// Submits a Technical Support & Feedback request to AO3 (`POST /support`).
    public func submitSupportRequest(_ draft: AO3SupportRequestDraft) async throws {
        try await client.submitSupportRequest(draft)
    }
}
