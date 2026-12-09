//
//  MutedBlockedPOST.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 6.10.2026.
//

import Foundation
import SwiftSoup

internal extension AO3Client {

    private func executeActionViaConfirmEndpoint(_ endpoint: AO3Endpoint) async throws {
        guard let confirmURL = endpoint.url(host: self.host) else {
            throw AO3ClientError.invalidURL
        }

        let html = try await performRequest(url: confirmURL, method: .get)
        let doc = try SwiftSoup.parse(html)

        guard let form = try doc.select("form:has(input[name=authenticity_token])").first() else {
            throw AO3ClientError.invalidData
        }

        let actionPath = try form.attr("action")
        guard let actionURL = URL(string: actionPath, relativeTo: confirmURL)?.absoluteURL else {
            throw AO3ClientError.invalidURL
        }

        var formItems: [URLQueryItem] = []

        for input in try form.select("input[type=hidden]").array() {
            let name = try input.attr("name")
            if !name.isEmpty {
                formItems.append(URLQueryItem(name: name, value: try input.attr("value")))
            }
        }

        if let submitBtn = try form.select("input[type=submit]").first() {
            let name = try submitBtn.attr("name")
            if !name.isEmpty {
                formItems.append(URLQueryItem(name: name, value: try submitBtn.attr("value")))
            }
        }

        _ = try await performFormPost(
            url: actionURL,
            formItems: formItems,
            referer: confirmURL
        )
    }

    // MARK: - Block / Unblock POST

    func blockUser(username targetUser: String) async throws {
        let currentUser = try await resolveCurrentUsername()
        try await executeActionViaConfirmEndpoint(
            .user(username: currentUser, route: .confirmBlock(targetUsername: targetUser))
        )
        await self.cache.invalidate(for: .user(username: currentUser, route: .blocked))
        await self.cache.invalidate(for: .user(username: targetUser, route: .profile), minimumRelation: .secondary)
    }

    func unblockUser(id actionID: Int, targetUsername: String? = nil) async throws {
        let currentUser = try await resolveCurrentUsername()
        try await executeActionViaConfirmEndpoint(
            .user(username: currentUser, route: .confirmUnblock(id: actionID))
        )
        await self.cache.invalidate(for: .user(username: currentUser, route: .blocked))
        if let targetUsername {
            await self.cache.invalidate(for: .user(username: targetUsername, route: .profile), minimumRelation: .secondary)
        }
    }

    func unblockUser<User: AO3Blockable>(target: User) async throws {
        guard let actionID = target.unblockActionID else { throw AO3ClientError.invalidEndpoint }
        try await unblockUser(id: actionID, targetUsername: target.username)
    }

    // MARK: - Mute / Unmute POST

    func muteUser(username targetUser: String) async throws {
        let currentUser = try await resolveCurrentUsername()
        try await executeActionViaConfirmEndpoint(
            .user(username: currentUser, route: .confirmMute(targetUsername: targetUser))
        )
        await self.cache.invalidate(for: .user(username: currentUser, route: .muted))
        await self.cache.invalidate(for: .user(username: targetUser, route: .profile), minimumRelation: .secondary)
    }

    func unmuteUser(id actionID: Int, targetUsername: String? = nil) async throws {
        let currentUser = try await resolveCurrentUsername()
        try await executeActionViaConfirmEndpoint(
            .user(username: currentUser, route: .confirmUnmute(id: actionID))
        )
        await self.cache.invalidate(for: .user(username: currentUser, route: .muted))
        if let targetUsername {
            await self.cache.invalidate(for: .user(username: targetUsername, route: .profile), minimumRelation: .secondary)
        }
    }

    func unmuteUser<User: AO3Mutable>(target: User) async throws {
        guard let actionID = target.unmuteActionID else { throw AO3ClientError.invalidEndpoint }
        try await unmuteUser(id: actionID, targetUsername: target.username)
    }
}
