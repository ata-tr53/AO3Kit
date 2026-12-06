//
//  AuthGET.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 18.09.2026.
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SwiftSoup

internal extension AO3Client {
    
    // MARK: - Session Management
    
    /// Synchronously checks local session state and cookie storage to determine if an active session exists.
    var isLoggedIn: Bool {
        if cachedUsername != nil {
            return true
        }
        guard let url = URL(string: "https://archiveofourown.org"),
              let cookies = session.configuration.httpCookieStorage?.cookies(for: url) else {
            return false
        }
        
        return cookies.contains { $0.name == "user_credentials" }
    }
    
    /// Destroys the current user session by deleting AO3 authentication cookies and clearing cached pages.
    func logout() {
        clearLocalSessionState()
        Task {
            await cache.clearAll()
        }
    }

    func clearLocalSessionState() {
        cachedCSRFToken = nil
        cachedUsername = nil
        
        guard let url = URL(string: "https://archiveofourown.org"),
              let cookieStorage = session.configuration.httpCookieStorage,
              let cookies = cookieStorage.cookies(for: url) else {
            return
        }
        
        for cookie in cookies where cookie.name == "_otwarchive_session" || cookie.name == "user_credentials" {
            cookieStorage.deleteCookie(cookie)
        }
    }
    
    
    // MARK: - Current User API
    
    /// Fetches the currently authenticated user's basic info, including their profile picture.
    func fetchCurrentUser(fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorLink> {
        return try await fetchCachedItem(
            endpoint: .home,
            manualKey: "current_user",
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseCurrentUser(from: html)
        }
    }
    
    /// Fetches the full profile metadata for the currently authenticated user.
    func fetchCurrentUserProfile(fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        let currentUser = try await fetchCurrentUser(fallbackStrategy: fallbackStrategy).value
        return try await fetchUserProfile(for: currentUser, fallbackStrategy: fallbackStrategy)
    }

    // MARK: - Subscriptions API
    
    func fetchSubscriptionsPage(
        for username: String,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Subscription>> {
        return try await self.fetchPaginated(
            endpoint: .user(username: username, route: .subscriptions),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseSubscriptions
        )
    }
    
    func fetchAllSubscriptions(
        for username: String,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Subscription]> {
        
        return try await self.fetchAllItems(
            endpoint: .user(username: username, route: .subscriptions),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseSubscriptions
        )
    }

}
