//
//  AO3Image.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 12.11.2026.
//

import Foundation


public struct AO3Image: Identifiable, Sendable, Codable, Hashable {
    public var description: String?
    public var source: String
    
    public var url: URL? { return URL(string: self.source) }
    
    public var id: String { self.source }
    
    public var isDefault: Bool {
        self.source.contains("/images/skins/iconsets/default/icon_user.png")
    }
    
    public init(description: String? = nil, source: String) {
        self.description = description
        self.source = source
    }
}


public extension AO3Image {
    static let defaultLight: AO3Image = defaultLight(host: .main)

    static func defaultLight(host: AO3Host = .main) -> AO3Image {
        AO3Image(source: "https://\(host.rawValue)/images/skins/iconsets/default/icon_user.png")
    }
}
