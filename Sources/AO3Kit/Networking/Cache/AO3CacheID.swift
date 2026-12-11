//
//  AO3CacheID.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 4.12.2026.
//

public struct AO3CacheID: Identifiable, Sendable, Hashable, Equatable, CustomStringConvertible {
    public var id: String { self.description }
    
    public let endpoint: AO3Endpoint
    
    public init(endpoint: AO3Endpoint) {
        self.endpoint = endpoint
    }
    
    public var sensitivity: AO3CacheSensitivity {
        endpoint.cacheSensitivity
    }
    
    public func relatedEndpoints(minimumRelation: AO3CacheRelation = .immediate) -> [AO3CacheID] {
        return self.endpoint.relatedEndpoints
            .filter { $0.relation <= minimumRelation }
            .map { AO3CacheID(endpoint: $0.endpoint) }
    }
    
    public var description: String { return endpoint.cacheKey }
}
