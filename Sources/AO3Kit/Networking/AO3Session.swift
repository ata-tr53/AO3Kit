//
//  AO3Session.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 7.12.2026.
//

import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Factory and presets for `URLSession` instances configured for `AO3Client`.
public enum AO3Session {

    /// Shared default `URLSession` tuned for AO3 (ephemeral configuration with no `URLCache`,
    /// `.reloadIgnoringLocalAndRemoteCacheData`, 30s request / 120s resource timeouts, and
    /// `HTTPCookieStorage.shared` for persistent logins).
    public static let `default`: URLSession = makeDefault()

    /// Creates a new `URLSession` tuned for AO3 without double-caching behind `AO3Cache`.
    ///
    /// Built from `URLSessionConfiguration.ephemeral` so Foundation does not create on-disk
    /// HTTP caches or credential stores, while explicitly attaching `cookieStorage` (defaulting
    /// to `HTTPCookieStorage.shared` for persistent sessions).
    public static func makeDefault(
        requestTimeout: TimeInterval = 30,
        resourceTimeout: TimeInterval = 120,
        cookieStorage: HTTPCookieStorage? = .shared,
        waitsForConnectivity: Bool = false
    ) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.httpCookieStorage = cookieStorage
        config.httpCookieAcceptPolicy = .always
        #if canImport(Darwin)
        config.waitsForConnectivity = waitsForConnectivity
        #endif
        return URLSession(configuration: config)
    }

    /// Creates an isolated `URLSession` with its own in-memory cookie jar (never touching
    /// `HTTPCookieStorage.shared`).
    public static func makeEphemeral(
        requestTimeout: TimeInterval = 30,
        resourceTimeout: TimeInterval = 120,
        waitsForConnectivity: Bool = false
    ) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.httpCookieAcceptPolicy = .always
        #if canImport(Darwin)
        config.waitsForConnectivity = waitsForConnectivity
        #endif
        return URLSession(configuration: config)
    }

    // MARK: - Testing / Mock

    /// Request handler closure used to stub network responses in mock sessions.
    public typealias MockHandler = @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    /// Shared mock `URLSession` backed by `AO3MockURLProtocol`.
    /// Configure responses with `AO3Session.setMockHandler(_:)`.
    public static let mock: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.protocolClasses = [AO3MockURLProtocol.self]
        return URLSession(configuration: config)
    }()

    /// Sets or clears the request handler used by `AO3Session.mock`.
    public static func setMockHandler(_ handler: MockHandler?) {
        AO3MockURLProtocol.defaultHandler.withLock { $0 = handler }
    }

    /// Creates an isolated mock `URLSession` with its own request handler and in-memory cookie jar,
    /// safe for parallel test execution.
    ///
    /// Handlers for deallocated mock sessions are automatically pruned on subsequent `makeMock(handler:)`
    /// calls; call ``removeMockHandler(for:)`` to unregister a session's handler immediately.
    public static func makeMock(handler: @escaping MockHandler) -> URLSession {
        let mockID = UUID().uuidString

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.protocolClasses = [AO3MockURLProtocol.self]
        config.httpAdditionalHeaders = [AO3MockURLProtocol.mockIDHeader: mockID]
        let session = URLSession(configuration: config)

        AO3MockURLProtocol.registerScopedHandler(handler, for: mockID, session: session)
        return session
    }

    /// Explicitly unregisters the mock handler associated with a session created by ``makeMock(handler:)``.
    ///
    /// Also prunes any entries belonging to previously deallocated mock sessions.
    public static func removeMockHandler(for session: URLSession) {
        let mockID = session.configuration.httpAdditionalHeaders?[AO3MockURLProtocol.mockIDHeader] as? String
        AO3MockURLProtocol.unregisterScopedHandler(for: mockID)
    }
}

internal final class AO3MockURLProtocol: URLProtocol {
    private struct ScopedEntry: @unchecked Sendable {
        weak var session: AnyObject?
        let handler: AO3Session.MockHandler
    }

    static let mockIDHeader = "X-AO3Kit-Mock-ID"
    static let defaultHandler = Mutex<AO3Session.MockHandler?>(nil)
    private static let scopedHandlers = Mutex<[String: ScopedEntry]>([:])

    static func registerScopedHandler(
        _ handler: @escaping AO3Session.MockHandler,
        for mockID: String,
        session: URLSession
    ) {
        scopedHandlers.withLock { entries in
            entries = entries.filter { $0.value.session != nil }
            entries[mockID] = ScopedEntry(session: session, handler: handler)
        }
    }

    static func unregisterScopedHandler(for mockID: String?) {
        scopedHandlers.withLock { entries in
            if let mockID {
                entries.removeValue(forKey: mockID)
            }
            entries = entries.filter { $0.value.session != nil }
        }
    }

    static func hasScopedHandler(for mockID: String) -> Bool {
        scopedHandlers.withLock { $0[mockID] != nil }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let handler: AO3Session.MockHandler?
        if let mockID = request.value(forHTTPHeaderField: Self.mockIDHeader) {
            handler = Self.scopedHandlers.withLock { $0[mockID]?.handler }
        } else {
            handler = Self.defaultHandler.withLock { $0 }
        }

        guard let handler else {
            client?.urlProtocol(self, didFailWithError: AO3ClientError.invalidResponse)
            return
        }

        do {
            let (data, response) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
