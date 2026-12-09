//
//  AO3Kudoable.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 09.12.2026.
//

import Foundation

/// A resource on Archive of Our Own that can receive kudos (`Work` or `AdminPost`).
public enum AO3KudosTarget: Sendable, Equatable, Hashable, Codable {
    /// A fanwork (`/works/:id`).
    case work(id: Int)
    /// An official AO3 Admin Post (`/admin_posts/:id`).
    case adminPost(id: Int)

    /// The numeric AO3 ID of the target resource.
    public var targetID: Int {
        switch self {
        case .work(let id), .adminPost(let id):
            return id
        }
    }

    /// The polymorphic `kudo[commentable_type]` value expected by AO3 (`"Work"` or `"AdminPost"`).
    public var commentableType: String {
        switch self {
        case .work: return "Work"
        case .adminPost: return "AdminPost"
        }
    }

    /// The endpoint that lists kudos for this target (`/works/:id/kudos` or `/admin_posts/:id/kudos`).
    public var kudosEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .kudos)
        case .adminPost(let id):
            return .news(id: id, route: .kudos)
        }
    }

    /// The host page endpoint used as the CSRF fallback and `Referer` when leaving kudos.
    public var hostEndpoint: AO3Endpoint {
        switch self {
        case .work(let id):
            return .work(id: id, route: .main)
        case .adminPost(let id):
            return .news(id: id, route: .main)
        }
    }

    public static func work<Fic: AO3FicModel>(_ fic: Fic) -> Self { .work(id: fic.id) }
    public static func adminPost(_ post: AO3AdminPost) -> Self { .adminPost(id: post.id) }
}

/// A model representing an AO3 resource that supports kudos (`AO3FicModel`, `AO3AdminPost`).
public protocol AO3Kudoable: AO3Response {
    var kudosTarget: AO3KudosTarget { get }
}

public extension AO3Kudoable {
    var kudoableID: Int { kudosTarget.targetID }
    var kudosEndpoint: AO3Endpoint { kudosTarget.kudosEndpoint }
    var kudosHostEndpoint: AO3Endpoint { kudosTarget.hostEndpoint }
}

// MARK: - Default Conformances

extension AO3AdminPost: AO3Kudoable {
    public var kudosTarget: AO3KudosTarget { .adminPost(id: id) }
}
