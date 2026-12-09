//
//  KudosPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 18.09.2026.
//

import Foundation

internal extension AO3Client {

    /// Leaves kudos on a work or admin post (`POST /kudos`).
    /// - Parameter target: The `AO3KudosTarget` (`.work(id:)` or `.adminPost(id:)`) to kudo.
    /// - Returns: `.left` if kudos were newly recorded, or `.alreadyLeft` if AO3 returned HTTP 422.
    @discardableResult
    func leaveKudos(on target: AO3KudosTarget) async throws -> AO3KudosResult {
        guard let hostURL = target.hostEndpoint.url(host: self.host, bypassAdultBlock: bypassAdultBlock),
              let kudosURL = AO3Endpoint.kudos.url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        do {
            _ = try await performAuthenticatedFormPost(
                url: kudosURL,
                tokenFallbackURL: hostURL,
                includeXHRHeaders: true,
                additionalHeaders: [
                    "Accept": "*/*;q=0.5, text/javascript, application/javascript"
                ]
            ) { csrfToken in
                [
                    URLQueryItem(name: "utf8", value: "✓"),
                    URLQueryItem(name: "authenticity_token", value: csrfToken),
                    URLQueryItem(name: "kudo[commentable_id]", value: String(target.targetID)),
                    URLQueryItem(name: "kudo[commentable_type]", value: target.commentableType)
                ]
            }
            await cache.invalidate(for: target.kudosEndpoint, minimumRelation: .immediate)
            return .left
        } catch AO3ClientError.httpStatus(422) {
            return .alreadyLeft
        }
    }

    /// Leaves kudos on a specific work.
    @discardableResult
    func leaveKudos(for workID: Int) async throws -> AO3KudosResult {
        try await leaveKudos(on: .work(id: workID))
    }

    /// Records a view hit for a work (`POST /works/:id/hit_count`).
    func recordHitCount(for workID: Int) async throws {
        guard let workURL = AO3Endpoint.work(id: workID, route: .main).url(host: self.host, bypassAdultBlock: bypassAdultBlock),
              let hitCountURL = AO3Endpoint.work(id: workID, route: .hitCount).url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        _ = try await performAuthenticatedFormPost(
            url: hitCountURL,
            tokenFallbackURL: workURL,
            includeXHRHeaders: true
        ) { csrfToken in
            [
                URLQueryItem(name: "authenticity_token", value: csrfToken)
            ]
        }
    }
}
