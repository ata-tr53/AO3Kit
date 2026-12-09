//
//  DashboardPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 21.11.2026.
//

import Foundation

internal extension AO3Client {

    // MARK: - Related Works

    func fetchRelatedWorks(
        for username: String,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3RelatedWork]> {
        try await fetchCachedItem(
            endpoint: .user(username: username, route: .relatedWorks(.index)),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseRelatedWorks(html: html)
        }
    }

    func approveRelatedWork(id relatedWorkID: Int) async throws {
        let username = try await resolveCurrentUsername()
        guard let listURL = AO3Endpoint.user(username: username, route: .relatedWorks(.index)).url(host: self.host),
              let itemURL = AO3Endpoint.relatedWork(.show(id: relatedWorkID)).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: itemURL,
            tokenFallbackURL: listURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "patch"),
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "commit", value: "Yes, link me!")
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .relatedWorks(.index)), minimumRelation: .secondary)
    }

    func removeRelatedWork(id relatedWorkID: Int) async throws {
        let username = try await resolveCurrentUsername()
        guard let listURL = AO3Endpoint.user(username: username, route: .relatedWorks(.index)).url(host: self.host),
              let itemURL = AO3Endpoint.relatedWork(.show(id: relatedWorkID)).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: itemURL,
            tokenFallbackURL: listURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "delete"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .relatedWorks(.index)), minimumRelation: .secondary)
    }

    // MARK: - Co-Creator Requests (Creatorships)

    func fetchCoCreatorRequests(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3CoCreatorRequest]> {
        let username = try await resolveCurrentUsername()
        return try await fetchCachedItem(
            endpoint: .user(username: username, route: .creatorships),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseCoCreatorRequests(html: html)
        }
    }

    func respondToCoCreatorRequests(ids: [Int], accept: Bool) async throws {
        guard !ids.isEmpty else { return }
        let username = try await resolveCurrentUsername()
        guard let creatorshipsURL = AO3Endpoint.user(username: username, route: .creatorships).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: creatorshipsURL,
            tokenFallbackURL: creatorshipsURL
        ) { csrfToken in
            var items: [URLQueryItem] = [
                URLQueryItem(name: "utf8", value: "✓"),
                URLQueryItem(name: "_method", value: "patch"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
            for id in ids {
                items.append(URLQueryItem(name: "selected[]", value: String(id)))
            }
            items.append(URLQueryItem(name: accept ? "accept" : "reject", value: accept ? "Accept" : "Reject"))
            return items
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .creatorships), minimumRelation: .secondary)
    }

    // MARK: - Gifts

    func toggleGiftRejected(giftID: Int) async throws {
        let username = try await resolveCurrentUsername()
        guard let giftsURL = AO3Endpoint.user(username: username, route: .gifts).url(host: self.host),
              let toggleURL = AO3Endpoint.gift(.toggleRejected(id: giftID)).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: toggleURL,
            tokenFallbackURL: giftsURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .gifts), minimumRelation: .secondary)
    }
}
