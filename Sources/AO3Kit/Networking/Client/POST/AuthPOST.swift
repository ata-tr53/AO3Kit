//
//  AuthPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 18.09.2026.
//

import Foundation

internal extension AO3Client {
    
    /// Authenticates the client with AO3.
    /// - Returns: `true` if login succeeds. Throws an error if credentials fail or the network drops.
    @discardableResult
    func login(username: String, password: String, rememberMe: Bool = true) async throws -> Bool {
        guard let loginURL = AO3Endpoint.usersCollection(.login).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }
        
        cachedCSRFToken = nil
        let loginPageHTML = try await performRequest(url: loginURL, method: .get)
        let csrfToken = try AO3Parser.parseCSRFToken(from: loginPageHTML)
        
        let responseHTML = try await performFormPost(
            url: loginURL,
            formItems: [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "user[login]", value: username),
                URLQueryItem(name: "user[password]", value: password),
                URLQueryItem(name: "user[remember_me]", value: "\(rememberMe ? 1 : 0)"),
                URLQueryItem(name: "commit", value: "Log In")
            ],
            referer: loginURL
        )
        
        let detectedUsername = self.cachedUsername ?? AO3Parser.extractCurrentUsernameFast(from: responseHTML)
        if responseHTML.contains("Successfully logged in") || responseHTML.contains("Hi, \(username)!") || detectedUsername != nil {
            await self.cache.clearAll()
            await self.imageStore.clearAll()
            self.cachedUsername = detectedUsername ?? username
            return true
        } else {
            let lower = responseHTML.lowercased()
            if lower.contains("invalid user name or password")
                || lower.contains("doesn't match our records")
                || lower.contains("does not match our records") {
                throw AO3ClientError.invalidCredentials
            }
            throw AO3ClientError.invalidData
        }
    }

    /// Performs a server-side logout (`DELETE /users/logout`) and clears local session cookies and caches.
    func logoutFromServer() async throws {
        guard isLoggedIn else {
            clearLocalSessionState()
            await cache.clearAll()
            await imageStore.clearAll()
            return
        }
        guard let logoutURL = AO3Endpoint.usersCollection(.logout).url(host: self.host),
              let homeURL = AO3Endpoint.home.url(host: self.host) else {
            clearLocalSessionState()
            await cache.clearAll()
            await imageStore.clearAll()
            throw AO3ClientError.invalidURL
        }

        do {
            _ = try await performAuthenticatedFormPost(
                url: logoutURL,
                tokenFallbackURL: homeURL
            ) { csrfToken in
                [
                    URLQueryItem(name: "_method", value: "delete"),
                    URLQueryItem(name: "authenticity_token", value: csrfToken)
                ]
            }
            clearLocalSessionState()
            await cache.clearAll()
            await imageStore.clearAll()
        } catch {
            clearLocalSessionState()
            await cache.clearAll()
            await imageStore.clearAll()
            throw error
        }
    }
    
    // MARK: History & Marked for Later
    
    func toggleMarkForLater(workID: Int, isMarkingForLater: Bool) async throws {
        let route: AO3WorkRoute = isMarkingForLater ? .markForLater : .markAsRead
        guard let workURL = AO3Endpoint.work(id: workID, route: .main).url(host: self.host, bypassAdultBlock: bypassAdultBlock),
              let postURL = AO3Endpoint.work(id: workID, route: route).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }
        
        _ = try await performAuthenticatedFormPost(
            url: postURL,
            tokenFallbackURL: workURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "_method", value: "patch")
            ]
        }
        
        await self.cache.invalidate(for: .work(id: workID, route: .main))
        if let username = cachedUsername {
            await self.cache.invalidate(for: .user(username: username, route: .history(showToRead: false)))
        }
    }

    /// Removes a specific fic from the user's reading history.
    func deleteFromHistory(readingID: Int) async throws {
        let username = try await resolveCurrentUsername()
        
        guard let historyURL = AO3Endpoint.user(username: username, route: .history(showToRead: false)).url(host: self.host),
              let postURL = AO3Endpoint.user(username: username, route: .historyItem(id: readingID)).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }
        
        _ = try await performAuthenticatedFormPost(
            url: postURL,
            tokenFallbackURL: historyURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "_method", value: "delete"),
                URLQueryItem(name: "reading", value: String(readingID))
            ]
        }
        
        await self.cache.invalidate(for: .user(username: username, route: .history(showToRead: false)))
    }

    /// Wipes the authenticated user's entire reading history.
    func clearHistory() async throws {
        let username = try await resolveCurrentUsername()
        
        guard let historyURL = AO3Endpoint.user(username: username, route: .history(showToRead: false)).url(host: self.host),
              let postURL = AO3Endpoint.user(username: username, route: .clearHistoryAction).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }
        
        _ = try await performAuthenticatedFormPost(
            url: postURL,
            tokenFallbackURL: historyURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }
        
        await self.cache.invalidate(for: .user(username: username, route: .history(showToRead: false)))
    }
}
