//
//  AO3CollectionPreview.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 16.09.2026.
//

import Foundation


public struct AO3CollectionPreview: Identifiable, Sendable, Codable, AO3CollectionModel, AO3IconPresentable {
    /// The unique, URL-safe short name
    public let id: String
    
    /// The formatted display name.
    public var displayName: String
    
    /// The collection's avatar/icon, if it has one.
    public var icon: AO3Image?
    
    /// Users who run and moderate the collection.
    public var maintainers: [AO3AuthorLink]
    
    // MARK: - Profile Text Fields
    
    public var summaryHTML: String?
    
    // MARK: - Configuration Flags
    
    /// Bitmask containing the open/moderated/unrevealed/anonymous states.
    public var options: AO3CollectionOptions
    
    public var isOpen: Bool { options.contains(.open) }
    public var isModerated: Bool { options.contains(.moderated) }
    public var isUnrevealed: Bool { options.contains(.unrevealed) }
    public var isAnonymous: Bool { options.contains(.anonymous) }
    
    
    public var workCount: Int
    public var bookmarkCount: Int
    
    public var date: Date
    
    public static var responseType: ResponseType { return .collection }
    
    public init(
        id: String,
        displayName: String,
        icon: AO3Image? = nil,
        maintainers: [AO3AuthorLink],
        summaryHTML: String? = nil,
        options: AO3CollectionOptions,
        workCount: Int,
        bookmarkCount: Int,
        date: Date
    ) {
        self.id = id
        self.displayName = displayName
        self.icon = icon
        self.maintainers = maintainers
        self.summaryHTML = summaryHTML
        self.options = options
        self.workCount = workCount
        self.bookmarkCount = bookmarkCount
        self.date = date
    }
}
