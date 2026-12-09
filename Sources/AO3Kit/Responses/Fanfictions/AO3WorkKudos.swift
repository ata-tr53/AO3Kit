//
//  AO3WorkKudos.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation

public enum AO3KudosResult: String, Sendable, Equatable, Hashable, Codable {
    /// Kudos were newly recorded on the target work or admin post.
    case left
    /// The user (or guest IP) has already left kudos on this target (HTTP 422 from AO3).
    case alreadyLeft
}

/// The list of registered users and guest kudos count for a work or admin post.
public struct AO3Kudos: Sendable, Codable, Hashable, AO3Response {
    /// The resource (`Work` or `AdminPost`) these kudos belong to.
    public var target: AO3KudosTarget
    public var users: [AO3AuthorLink]
    public var guestCount: Int

    public var totalDisplayed: Int {
        users.count + guestCount
    }

    public static var responseType: ResponseType { .kudos }

    public init(target: AO3KudosTarget, users: [AO3AuthorLink], guestCount: Int) {
        self.target = target
        self.users = users
        self.guestCount = guestCount
    }

    @available(*, deprecated, message: "Use `target` instead.")
    public var workID: Int {
        get { target.targetID }
        set { target = .work(id: newValue) }
    }

    @available(*, deprecated, message: "Use `init(target:users:guestCount:)` instead.")
    public init(workID: Int, users: [AO3AuthorLink], guestCount: Int) {
        self.init(target: .work(id: workID), users: users, guestCount: guestCount)
    }
}

@available(*, deprecated, renamed: "AO3Kudos")
public typealias AO3WorkKudos = AO3Kudos
