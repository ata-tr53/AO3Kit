//
//  SubscriptionsPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 5.10.2026.
//

import Foundation

internal extension AO3Client {
    // MARK: - Subscription Management

    func toggleSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        if target.isSubscribed {
            try await self.deleteSubscription(for: target)
        } else {
            try await self.addSubscription(for: target)
        }
    }

    func addSubscription(
        for target: AO3SubscriptionTarget,
        invalidationUsername: String? = nil
    ) async throws {
        let username = try await resolveCurrentUsername()
        try await self.addSubscription(
            for: username,
            targetID: target.subscribableID,
            targetType: target.subscribableTypeParam
        )
        await invalidateSubscribableTarget(target, username: invalidationUsername)
    }

    func addSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        let authorUsername = (target as? AO3AuthorMetadata)?.username
        try await self.addSubscription(
            for: target.subscriptionTarget,
            invalidationUsername: authorUsername
        )
    }

    func deleteSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        guard let subscriptionID = target.subscriptionRecordID else { throw AO3ClientError.noSubscription }
        try await self.deleteSubscription(id: subscriptionID)
        let authorUsername = (target as? AO3AuthorMetadata)?.username
        await invalidateSubscribableTarget(target.subscriptionTarget, username: authorUsername)
    }

    func deleteSubscription(id subscriptionID: Int) async throws {
        let username = try await resolveCurrentUsername()
        try await self.deleteSubscription(for: username, subscriptionID: subscriptionID)
    }

    func deleteSubscription(for target: AO3Subscription) async throws {
        try await self.deleteSubscription(id: target.id)
    }

    private func invalidateSubscribableTarget(_ target: AO3SubscriptionTarget, username: String? = nil) async {
        if let endpoint = target.invalidationEndpoint(username: username) {
            await cache.invalidate(for: endpoint)
        }
    }

    /// Creates a new subscription for a given element.
    private func addSubscription(for username: String, targetID: Int, targetType: String) async throws {
        guard let indexURL = AO3Endpoint.user(username: username, route: .subscriptions).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: indexURL,
            tokenFallbackURL: indexURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken),
                URLQueryItem(name: "subscription[subscribable_id]", value: String(targetID)),
                URLQueryItem(name: "subscription[subscribable_type]", value: targetType)
            ]
        }

        let successMessages = ["Successfully subscribed", "You are now following"]
        guard successMessages.contains(where: { responseHTML.contains($0) }) else {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .subscriptions), minimumRelation: .secondary)
    }

    private func deleteSubscription(for username: String, subscriptionID: Int) async throws {
        guard let indexURL = AO3Endpoint.user(username: username, route: .subscriptions).url(host: self.host),
              let actionURL = AO3Endpoint.user(username: username, route: .deleteSubscription(id: subscriptionID)).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let responseHTML = try await performAuthenticatedFormPost(
            url: actionURL,
            tokenFallbackURL: indexURL
        ) { csrfToken in
            [
                URLQueryItem(name: "_method", value: "delete"),
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        let lower = responseHTML.lowercased()
        let isSuccess = lower.contains("successfully unsubscribed")
            || lower.contains("successfully deleted subscription")
            || lower.contains("subscription deleted")

        guard isSuccess else {
            if !responseHTML.contains("edit_subscription_\(subscriptionID)") {
                await cache.invalidate(for: .user(username: username, route: .subscriptions), minimumRelation: .secondary)
                return
            }
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .subscriptions), minimumRelation: .secondary)
    }

    /// Deletes all (or filtered) subscriptions for the currently authenticated user (`POST /users/:username/subscriptions/delete_all`).
    func deleteAllSubscriptions(filter: AO3SubscriptionFilter? = nil) async throws {
        let username = try await resolveCurrentUsername()
        guard let baseConfirmURL = AO3Endpoint.user(username: username, route: .confirmDeleteAllSubscriptions).url(host: self.host),
              let baseDeleteAllURL = AO3Endpoint.user(username: username, route: .deleteAllSubscriptions).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let confirmURL = appendSubscriptionFilter(filter, to: baseConfirmURL)
        let deleteAllURL = appendSubscriptionFilter(filter, to: baseDeleteAllURL)

        let responseHTML = try await performAuthenticatedFormPost(
            url: deleteAllURL,
            tokenFallbackURL: confirmURL
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }

        if responseHTML.contains("errorExplanation") {
            throw AO3ClientError.invalidData
        }

        await cache.invalidate(for: .user(username: username, route: .subscriptions), minimumRelation: .secondary)
    }

    func appendSubscriptionFilter(_ filter: AO3SubscriptionFilter?, to url: URL) -> URL {
        guard let filter,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "type", value: filter.rawValue))
        components.queryItems = items
        return components.url ?? url
    }
}
