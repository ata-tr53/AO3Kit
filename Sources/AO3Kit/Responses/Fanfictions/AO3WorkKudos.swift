//
//  AO3WorkKudos.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation

public enum AO3KudosResult: String, Sendable, Equatable, Hashable, Codable {
    /// Kudos were newly recorded on the work.
    case left
    /// The user (or guest IP) has already left kudos on this work (HTTP 422 from AO3).
    case alreadyLeft
}

public struct AO3WorkKudos: Sendable, Codable, Hashable, AO3Response {
    public var workID: Int
    public var users: [AO3AuthorLink]
    public var guestCount: Int

    public var totalDisplayed: Int {
        users.count + guestCount
    }

    public static var responseType: ResponseType { .kudos }

    public init(workID: Int, users: [AO3AuthorLink], guestCount: Int) {
        self.workID = workID
        self.users = users
        self.guestCount = guestCount
    }
}
