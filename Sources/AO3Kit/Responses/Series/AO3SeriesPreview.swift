//
//  AO3SeriesPreview.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 2.08.2026.
//

import Foundation

public struct AO3SeriesPreview: Identifiable, Sendable, Codable, AO3SeriesModel {
    public let id: Int
    
    public var name: String
    public var creators: [AO3AuthorLink]
    public var updateDate: Date?
    
    public var description: String?
    
    public var wordCount: Int
    public var ficCount: Int
    public var bookmarks: Int
    
    public var status: AO3FicStatus
    public var contentRating: AO3ContentRating
    public var relationshipCategories: [AO3RelationshipCategory]
    public var archiveWarnings: [AO3ContentWarning]
    
    public var fandoms: [String]
    public var relationships: [String]
    public var characters: [String]
    public var additionalTags: [String]
    
    public static var responseType: ResponseType { return .series }
    
    public init(
        id: Int,
        name: String,
        creators: [AO3AuthorLink],
        updateDate: Date? = nil,
        description: String? = nil,
        wordCount: Int,
        ficCount: Int,
        bookmarks: Int,
        status: AO3FicStatus,
        contentRating: AO3ContentRating,
        relationshipCategories: [AO3RelationshipCategory],
        archiveWarnings: [AO3ContentWarning],
        fandoms: [String],
        relationships: [String],
        characters: [String],
        additionalTags: [String]
    ) {
        self.id = id
        self.name = name
        self.creators = creators
        self.updateDate = updateDate
        self.description = description
        self.wordCount = wordCount
        self.ficCount = ficCount
        self.bookmarks = bookmarks
        self.status = status
        self.contentRating = contentRating
        self.relationshipCategories = relationshipCategories
        self.archiveWarnings = archiveWarnings
        self.fandoms = fandoms
        self.relationships = relationships
        self.characters = characters
        self.additionalTags = additionalTags
    }
}

