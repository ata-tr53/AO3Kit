//
//  ImageGET.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 11.11.2026.
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

internal extension AO3Client {
    
    func fetchImageData(for url: URL, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> Data {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw AO3ClientError.invalidURL
        }
        if restrictImagesToAO3Hosts, !url.isAO3 {
            throw AO3ClientError.invalidURL
        }
        
        let key = url.absoluteString
        let taskKey = "image_fetch_\(key)"
        
        var staleFallbackData: Data? = nil
        
        if fallbackStrategy != .throwError, let response: Data = await imageStore.data(forKey: key) {
            if fallbackStrategy != .bypassCache {
                return response
            } else {
                staleFallbackData = response
            }
        }
        
        do {
            let result = try await taskTracker.track(key: taskKey) {
                try Task.checkCancellation()
                try await AO3NetworkMonitor.shared.requireConnection()
                if url.isAO3 {
                    try await AO3RateLimiter.shared.waitIfNeeded()
                }
                
                var request = URLRequest(url: url)
                request.setValue(self.userAgent, forHTTPHeaderField: "User-Agent")
                if let mockID = self.mockID {
                    request.setValue(mockID, forHTTPHeaderField: AO3MockURLProtocol.mockIDHeader)
                }
                
                let (data, response) = try await self.session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
                    throw AO3ClientError.invalidResponse
                }
                
                return data
            }
            await imageStore.store(result, forKey: key)
            return result
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            if fallbackStrategy != .throwError, let staleData = staleFallbackData {
                return staleData
            }
            throw error
        }
    }
    
}
