//
//  ImageGET.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 11.11.2026.
//

import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

#if canImport(Darwin)
private final class AO3ImageFetchDelegate: NSObject, URLSessionTaskDelegate, URLSessionDataDelegate, Sendable {
    let restrictToAO3Hosts: Bool
    let maxBytes: Int
    private let rejectedRedirectLock = Mutex<Bool>(false)
    private let exceededSizeLock = Mutex<Bool>(false)

    var rejectedRedirect: Bool { rejectedRedirectLock.withLock { $0 } }
    var exceededSize: Bool { exceededSizeLock.withLock { $0 } }

    init(restrictToAO3Hosts: Bool, maxBytes: Int) {
        self.restrictToAO3Hosts = restrictToAO3Hosts
        self.maxBytes = maxBytes
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let targetURL = request.url,
              let scheme = targetURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              (!restrictToAO3Hosts || targetURL.isAO3) else {
            rejectedRedirectLock.withLock { $0 = true }
            completionHandler(nil)
            return
        }
        var sanitized = request
        sanitized.httpShouldHandleCookies = false
        completionHandler(sanitized)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        if response.expectedContentLength > 0 && response.expectedContentLength > Int64(maxBytes) {
            exceededSizeLock.withLock { $0 = true }
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }
}
#endif

internal extension AO3Client {
    
    func fetchImageData(for url: URL, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> Data {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw AO3ClientError.invalidURL
        }
        if restrictImagesToAO3Hosts, !url.isAO3 {
            throw AO3ClientError.invalidURL
        }
        
        await waitForPendingCacheClear()
        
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
                if url.isAO3 {
                    try await AO3RateLimiter.shared.waitIfNeeded(maxWait: self.maxAutomaticRetryAfter)
                }
                
                let requestURL = self.resolvingHost(for: url)
                var request = URLRequest(url: requestURL)
                request.httpShouldHandleCookies = false
                request.setValue(self.userAgent, forHTTPHeaderField: "User-Agent")
                if let mockID = self.mockID {
                    request.setValue(mockID, forHTTPHeaderField: AO3MockURLProtocol.mockIDHeader)
                }
                
                let data: Data
                let response: URLResponse
                #if canImport(Darwin)
                let delegate = AO3ImageFetchDelegate(
                    restrictToAO3Hosts: self.restrictImagesToAO3Hosts,
                    maxBytes: self.maxImageBytes
                )
                do {
                    (data, response) = try await self.session.data(for: request, delegate: delegate)
                } catch {
                    if delegate.exceededSize {
                        throw AO3ClientError.invalidData
                    }
                    throw error
                }
                if delegate.rejectedRedirect {
                    throw AO3ClientError.invalidURL
                }
                #else
                (data, response) = try await self.session.data(for: request)
                #endif
                
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw AO3ClientError.invalidResponse
                }
                
                if let finalURL = httpResponse.url {
                    guard let finalScheme = finalURL.scheme?.lowercased(),
                          finalScheme == "http" || finalScheme == "https" else {
                        throw AO3ClientError.invalidURL
                    }
                    if self.restrictImagesToAO3Hosts, !finalURL.isAO3 {
                        throw AO3ClientError.invalidURL
                    }
                }
                
                if httpResponse.statusCode == 429 || httpResponse.statusCode == 503 {
                    let retrySeconds = Self.parseRetryAfter(from: httpResponse)
                    if url.isAO3 || (httpResponse.url?.isAO3 ?? false) {
                        await AO3RateLimiter.shared.imposePenalty(seconds: retrySeconds ?? 5)
                    }
                    throw Self.httpStatusError(httpResponse.statusCode, retryAfter: retrySeconds)
                }
                
                guard (200...299).contains(httpResponse.statusCode) else {
                    throw Self.httpStatusError(httpResponse.statusCode)
                }
                
                guard data.count <= self.maxImageBytes else {
                    throw AO3ClientError.invalidData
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
