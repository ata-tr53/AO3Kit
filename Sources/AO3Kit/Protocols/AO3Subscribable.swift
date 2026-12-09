//
//  AO3Subscribable.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 5.10.2026.
//

import Foundation

/// Any AO3 resource that a signed-in user can subscribe to (`Subscription::VALID_SUBSCRIBABLES`).
public enum AO3SubscriptionTarget: Sendable, Equatable, Hashable {
    case work(id: Int)
    case series(id: Int)
    case user(id: Int)

    public static func work<Fic: AO3FicModel>(_ fic: Fic) -> Self {
        .work(id: fic.id)
    }

    public static func series<Series: AO3SeriesModel>(_ series: Series) -> Self {
        .series(id: series.id)
    }

    public static func user(_ author: AO3AuthorMetadata) -> Self {
        .user(id: author.id)
    }

    internal var subscribableID: Int {
        switch self {
        case .work(let id), .series(let id), .user(let id):
            return id
        }
    }

    /// Exact `subscription[subscribable_type]` form value expected by AO3 (`Work`, `Series`, or `User`).
    internal var subscribableTypeParam: String {
        switch self {
        case .work: return "Work"
        case .series: return "Series"
        case .user: return "User"
        }
    }

    internal func invalidationEndpoint(username: String? = nil) -> AO3Endpoint? {
        switch self {
        case .work(let id):
            return .work(id: id, route: .main)
        case .series(let id):
            return .series(id: id, route: .main)
        case .user:
            guard let username else { return nil }
            return .user(username: username, route: .profile)
        }
    }
}

/// Filter for listing or bulk-deleting a user's subscriptions (`?type=works|series|users`).
public enum AO3SubscriptionFilter: String, Sendable, Equatable, Hashable, CaseIterable {
    case works = "works"
    case series = "series"
    case users = "users"
}

public protocol AO3Subscribable: AO3Response {
    var subscribableID: Int { get }
    var subscriptionTarget: AO3SubscriptionTarget { get }
    var subscriptionRecordID: Int? { get set }
}

public extension AO3Subscribable {
    var isSubscribed: Bool {
        return self.subscriptionRecordID != nil
    }

    var subscriptionTarget: AO3SubscriptionTarget {
        switch Self.responseType {
        case .series:
            return .series(id: subscribableID)
        case .user:
            return .user(id: subscribableID)
        default:
            return .work(id: subscribableID)
        }
    }
}
