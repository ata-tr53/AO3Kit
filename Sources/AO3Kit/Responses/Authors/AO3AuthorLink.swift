//
//  AO3AuthorLink.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 15.09.2026.
//

import Foundation


public struct AO3AuthorLink: Identifiable, Sendable, Codable, Hashable, AO3AuthorModel, AO3IconPresentable {
    /// /users/[id]/pseuds/[pseudID]
    public let id: String
    
    public var pseudID: String
    
    /// Can be either "pseudDisplayName (actualName)" or "actualName"
    public var displayedName: String
    
    public var profilePicture: AO3Image?
    
    public static var responseType: ResponseType { return .user }
    
    public var url: URL? {
        url(host: .main)
    }

    public func url(host: AO3Host = .main) -> URL? {
        AO3Endpoint.user(username: id, route: .dashboard).url(host: host)
    }
    
    public var profileURL: URL? {
        profileURL(host: .main)
    }

    public func profileURL(host: AO3Host = .main) -> URL? {
        AO3Endpoint.user(username: id, route: .profile).url(host: host)
    }
    
    public var profileImageURL: URL? {
        profileImageURL(host: .main)
    }

    public func profileImageURL(host: AO3Host = .main) -> URL? {
        self.profilePicture?.url ?? AO3Image.defaultLight(host: host).url
    }
    
    public var username: String { self.id }
    public var icon: AO3Image? { return self.profilePicture }
    
    public init(id: String, pseudID: String, displayedName: String, profilePicture: AO3Image? = nil) {
        self.id = id
        self.pseudID = pseudID
        self.displayedName = displayedName
        self.profilePicture = profilePicture
    }
}

public struct AO3MutedBlockedLink: Identifiable, Sendable, Codable, Hashable, AO3AuthorModel, AO3Mutable, AO3Blockable, AO3IconPresentable {
    public var id: String { return authorLink.id }
    public var username: String { return authorLink.id }
    public static var responseType: ResponseType { return AO3AuthorLink.responseType }
    public var icon: AO3Image? { return authorLink.icon }
    
    public var authorLink: AO3AuthorLink
    
    public var unmuteActionID: Int?
    public var unblockActionID: Int?
    
    public init(authorLink: AO3AuthorLink, unmuteActionID: Int? = nil, unblockActionID: Int? = nil) {
        self.authorLink = authorLink
        self.unmuteActionID = unmuteActionID
        self.unblockActionID = unblockActionID
    }
}
