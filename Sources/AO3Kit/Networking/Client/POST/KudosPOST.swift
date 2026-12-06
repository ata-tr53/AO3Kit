//
//  KudosPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 18.09.2026.
//

import Foundation

internal extension AO3Client {
    
    /// Leaves kudos on a specific work.
    /// - Parameter workID: The ID of the work to kudo.
    /// - Returns: `.left` if kudos were newly recorded, or `.alreadyLeft` if AO3 returned HTTP 422.
    @discardableResult
    func leaveKudos(for workID: Int) async throws -> AO3KudosResult {
        guard let workURL = AO3Endpoint.work(id: workID, route: .main).url(bypassAdultBlock: bypassAdultBlock),
              let kudosURL = AO3Endpoint.kudos.url() else {
            throw AO3ClientError.invalidURL
        }
        
        do {
            _ = try await performAuthenticatedFormPost(
                url: kudosURL,
                tokenFallbackURL: workURL,
                includeXHRHeaders: true,
                additionalHeaders: [
                    "Accept": "*/*;q=0.5, text/javascript, application/javascript"
                ]
            ) { csrfToken in
                [
                    URLQueryItem(name: "utf8", value: "✓"),
                    URLQueryItem(name: "authenticity_token", value: csrfToken),
                    URLQueryItem(name: "kudo[commentable_id]", value: String(workID)),
                    URLQueryItem(name: "kudo[commentable_type]", value: "Work")
                ]
            }
            return .left
        } catch AO3ClientError.httpStatus(422) {
            return .alreadyLeft
        }
    }

    /// Records a view hit for a work (`POST /works/:id/hit_count`).
    func recordHitCount(for workID: Int) async throws {
        guard let workURL = AO3Endpoint.work(id: workID, route: .main).url(bypassAdultBlock: bypassAdultBlock),
              let hitCountURL = AO3Endpoint.work(id: workID, route: .hitCount).url() else {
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
