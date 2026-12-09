//
//  AO3Chapter.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 2.08.2026.
//

import Foundation

public struct AO3Chapter: Identifiable, Sendable, Codable, AO3Response {
    public let id: Int?
    
    public var index: Int
    public var title: String
    public var summary: String?
    public var notes: String?
    public var endNotes: String?
    
    public var authors: [AO3AuthorLink]
    public var publicationDate: Date?
    
    /// The actual text or HTML body of the chapter.
    public var content: String
    
    public static var responseType: ResponseType { return .chapter }
    
    public init(
        id: Int? = nil,
        index: Int,
        title: String,
        summary: String? = nil,
        notes: String? = nil,
        endNotes: String? = nil,
        authors: [AO3AuthorLink],
        publicationDate: Date? = nil,
        content: String
    ) {
        self.id = id
        self.index = index
        self.title = title
        self.summary = summary
        self.notes = notes
        self.endNotes = endNotes
        self.authors = authors
        self.publicationDate = publicationDate
        self.content = content
    }
}


public struct AO3ChapterLink: Identifiable, Sendable, Codable, Hashable, Equatable, AO3Response {
    public let id: Int
    public var index: Int
    public var name: String
    
    /// can be found within /works/[workID]/navigate
    public var releaseDate: Date?
    
    public var workID: Int?
    
    public init(id: Int, index: Int, name: String, releaseDate: Date? = nil, workID: Int? = nil) {
        self.id = id
        self.index = index
        self.name = name
        self.releaseDate = releaseDate
        self.workID = workID
    }
    
    public var url: URL? {
        url(host: .main)
    }

    public func url(host: AO3Host = .main) -> URL? {
        if let workID {
            return AO3Endpoint.work(id: workID, route: .chapters(.show(id: self.id))).url(host: host)
        } else {
            return AO3Endpoint.chapter(id: self.id, route: .main).url(host: host)
        }
    }
    
    public static var responseType: ResponseType { return .chapter }
}


public extension Array where Element == AO3ChapterLink {
    var chapterIDs: [Int] {
        return self.compactMap { $0.id }
    }
    
    var chapterTitles: [Int: String] {
        var result: [Int: String] = [:]
        
        for link in self {
            result[link.id] = link.name
        }
        
        return result
    }
}
