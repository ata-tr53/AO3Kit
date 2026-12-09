//
//  AO3TagModel.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 21.11.2026.
//

import Foundation

public protocol AO3TagModel: Identifiable, AO3Response, AO3Commentable {
    var tagName: String { get }
}

public extension AO3TagModel {
    var url: URL? { AO3Endpoint.tag(name: tagName, route: .works).url() }
    static var responseType: ResponseType { .tag }

    /// Targets tag wrangling comments (`/tags/:name/comments`).
    ///
    /// > Important: Tag comments on AO3 are restricted to Tag Wranglers and Archive Admins.
    var commentTarget: AO3CommentTarget { .tag(name: tagName) }
}

public protocol AO3FavoritableTag: AO3TagModel {
    var favoriteRecordID: Int? { get set }
}

public extension AO3FavoritableTag {
    var isFavorited: Bool { favoriteRecordID != nil }
}

// MARK: - Default Conformances

extension AO3TagSearchResult: AO3TagModel {
    public var tagName: String { name }
}
