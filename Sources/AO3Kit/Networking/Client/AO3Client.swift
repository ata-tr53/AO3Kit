//
//  AO3Client.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 2.08.2026.
//

import Synchronization
import Observation
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(OSLog)
import OSLog
#endif

@Observable
public final class AO3Client: Sendable {
    public static let version = AO3KitVersion(0, 5, 0)
    
    #if DEBUG
    private static let didWarnDefaultUserAgent = Mutex<Bool>(false)
    #endif
    
    internal let session: URLSession
    internal let cookieStorage: HTTPCookieStorage?
    internal let mockID: String?
    internal let userAgent: String
    
    public let cache: AO3Cache
    internal let imageStore: AO3ImageStore
    internal let taskTracker = AO3TaskTracker()
    internal let rateLimiter: AO3RateLimiter
    internal let statusMonitor: AO3StatusMonitor
    
    @ObservationIgnored
    private let bypassAdultBlockLock: Mutex<Bool>
    
    /// Controls whether requests append `view_adult=true` to bypass AO3's adult content warning interstitial.
    ///
    /// Cookie synchronization rules:
    /// - Setting this to `true` only updates the client flag and appends `?view_adult=true` per request without
    ///   writing a `view_adult` cookie into `cookieStorage`.
    /// - Setting this to `false` also deletes any existing `view_adult` cookie for `archiveofourown.org` from
    ///   `cookieStorage` so a stale cookie cannot silently defeat the block.
    /// - Calling ``setAdultBlockBypassCookie(enabled:)`` updates both the cookie and this property.
    ///
    /// Changing this from `true` to `false` applies to subsequent network requests; any adult works already
    /// stored in `cache` remain cached until expired or cleared.
    public var bypassAdultBlock: Bool {
        get {
            access(keyPath: \.bypassAdultBlock)
            return bypassAdultBlockLock.withLock { $0 }
        }
        set {
            updateBypassAdultBlockFlag(newValue)
            if !newValue {
                deleteAdultBlockBypassCookie()
            }
        }
    }
    
    @ObservationIgnored
    private let ao3HostLock: Mutex<AO3Host>
    
    /// The active AO3 host used for outgoing requests (defaults to ``AO3Host/main``).
    ///
    /// Only hosts where ``AO3Host/canBeUsedAsHost`` is `true` are accepted; assigning an unsupported host
    /// (such as ``AO3Host/short`` or ``AO3Host/insecure``) logs an error and leaves the current host unchanged.
    /// Use ``setHost(_:)`` if you want an ``AO3ClientError/unsupportedHost(_:)`` error thrown instead.
    public var host: AO3Host {
        get {
            access(keyPath: \.host)
            return ao3HostLock.withLock { $0 }
        }
        set {
            guard newValue.canBeUsedAsHost else {
                Logger.network.error("Ignoring unsupported AO3Host '\(newValue.rawValue)'. Use one of AO3Host.usableHosts instead.")
                return
            }
            applyHost(newValue)
        }
    }
    
    /// Updates ``host`` to `newHost`, throwing ``AO3ClientError/unsupportedHost(_:)`` if `newHost.canBeUsedAsHost` is `false`.
    public func setHost(_ newHost: AO3Host) throws {
        guard newHost.canBeUsedAsHost else {
            Logger.network.error("Rejected unsupported AO3Host '\(newHost.rawValue)'. Use one of AO3Host.usableHosts instead.")
            throw AO3ClientError.unsupportedHost(newHost)
        }
        applyHost(newHost)
    }
    
    @ObservationIgnored
    private let pendingClearLock = Mutex<(id: UInt64, task: Task<Void, Never>?)>((0, nil))

    internal func scheduleCacheClear(includeImages: Bool) {
        let cache = self.cache
        let imageStore = self.imageStore
        pendingClearLock.withLock { state in
            state.id &+= 1
            let clearID = state.id
            let previous = state.task
            let task = Task { [weak self] in
                await previous?.value
                await cache.clearAll()
                if includeImages {
                    await imageStore.clearAll()
                }
                self?.pendingClearLock.withLock { current in
                    if current.id == clearID {
                        current.task = nil
                    }
                }
            }
            state.task = task
        }
    }

    internal func waitForPendingCacheClear() async {
        while let task = pendingClearLock.withLock({ $0.task }) {
            await task.value
        }
    }

    private func applyHost(_ newValue: AO3Host) {
        let changed = withMutation(keyPath: \.host) {
            ao3HostLock.withLock { current -> Bool in
                guard current != newValue else { return false }
                current = newValue
                return true
            }
        }
        if changed {
            cachedCSRFToken = nil
            cachedUsername = nil
            if !bypassAdultBlock {
                deleteAdultBlockBypassCookie()
            }
            scheduleCacheClear(includeImages: false)
        }
    }
    
    internal let cullRequestsOnOutage: Bool
    internal let maxAutomaticRetryAfter: TimeInterval
    internal let restrictImagesToAO3Hosts: Bool
    internal let maxImageBytes: Int
    
    /// Creates a new `AO3Client`.
    /// - Parameters:
    ///   - session: The `URLSession` used for network requests. Defaults to ``AO3Session/default``.
    ///   - host: The active AO3 host to send requests to. Defaults to ``AO3Host/main``. If an unsupported host (`!host.canBeUsedAsHost`) is passed, logs an error and falls back to ``AO3Host/main``.
    ///   - bypassAdultBlock: Defaults to `false` (clearing any existing `view_adult` cookie in `session`'s cookie storage) so apps present their own age or content-warning consent prompt before opting in. Pass `true` (or set `bypassAdultBlock = true` later) to append `?view_adult=true` per request without injecting a cookie.
    ///   - cullRequestsOnOutage: When `true` (default), fails fast with `AO3ClientError.systemOutage` if AO3 is experiencing a known outage.
    ///   - maxAutomaticRetryAfter: Maximum `Retry-After` duration (in seconds) that `AO3Client` will automatically sleep and retry before throwing `AO3ClientError.rateLimited(retryAfter:)` (or `.httpStatus(503)`). Defaults to `30` seconds.
    ///   - restrictImagesToAO3Hosts: When `true` (default), `client.images.data(for:)` rejects non-AO3 image hosts with `AO3ClientError.invalidURL`. Pass `false` to allow loading embedded third-party artwork.
    ///   - maxImageBytes: Maximum allowed byte size for a single fetched image (defaults to `25 MB`). Larger responses fail with `AO3ClientError.invalidData`.
    public init(
        session: URLSession = AO3Session.default,
        userAgent: AO3UserAgent = .default,
        host: AO3Host = .main,
        bypassAdultBlock: Bool = false,
        cache: AO3Cache = AO3Cache(
            storageStrategy: .memoryOnly,
            memoryCountLimit: 20
        ),
        imageStore: AO3ImageStore = AO3ImageStore(
            storageStrategy: .both,
            memoryCountLimit: 50,
            diskByteLimit: 100 * 1024 * 1024
        ),
        cullRequestsOnOutage: Bool = true,
        maxAutomaticRetryAfter: TimeInterval = 30,
        restrictImagesToAO3Hosts: Bool = true,
        maxImageBytes: Int = 25 * 1024 * 1024
    ) {
        let resolvedHost: AO3Host
        if host.canBeUsedAsHost {
            resolvedHost = host
        } else {
            Logger.network.error("Unsupported AO3Host '\(host.rawValue)' passed to AO3Client.init; falling back to '\(AO3Host.main.rawValue)'.")
            resolvedHost = .main
        }
        let sessionConfig = session.configuration
        self.session = session
        self.cookieStorage = sessionConfig.httpCookieStorage
        self.mockID = sessionConfig.httpAdditionalHeaders?[AO3MockURLProtocol.mockIDHeader] as? String
        self.userAgent = userAgent.value
        
        #if DEBUG
        if userAgent == .default && self.mockID == nil {
            let shouldWarn = Self.didWarnDefaultUserAgent.withLock { warned -> Bool in
                guard !warned else { return false }
                warned = true
                return true
            }
            if shouldWarn {
                Logger.network.warning("AO3Client initialized with AO3UserAgent.default ('\(userAgent.value)'). Please pass a custom AO3UserAgent(appName:appVersion:contact:) so AO3 operators can identify and contact your app.")
            }
        }
        #endif
        self.ao3HostLock = Mutex(resolvedHost)
        self.bypassAdultBlockLock = Mutex(bypassAdultBlock)
        self.cache = cache
        self.imageStore = imageStore
        self.cullRequestsOnOutage = cullRequestsOnOutage
        self.maxAutomaticRetryAfter = max(0, maxAutomaticRetryAfter)
        self.restrictImagesToAO3Hosts = restrictImagesToAO3Hosts
        self.maxImageBytes = max(1, maxImageBytes)
        self.rateLimiter = self.mockID != nil ? AO3RateLimiter() : AO3RateLimiter.shared
        
        self.statusMonitor = AO3StatusMonitor(
            session: session,
            userAgent: userAgent,
            rateLimiter: self.rateLimiter
        )
        
        if !bypassAdultBlock {
            deleteAdultBlockBypassCookie()
        }
    }

    /// Explicitly sets or clears the `view_adult=true` cookie for the active ``host`` in this client's
    /// `cookieStorage`, and updates ``bypassAdultBlock`` to match `enabled`.
    ///
    /// Use this when you explicitly want the cookie persisted or cleared in `cookieStorage` (for example, to
    /// stay in sync with a `WKWebView`). Setting ``bypassAdultBlock`` to `true` alone does not write the
    /// cookie; setting ``bypassAdultBlock`` to `false` automatically clears it.
    public func setAdultBlockBypassCookie(enabled: Bool) {
        updateBypassAdultBlockFlag(enabled)
        if enabled {
            let activeHost = self.host
            if let cookieStorage,
               let adultCookie = HTTPCookie(properties: [
                .domain: activeHost.rawValue,
                .path: "/",
                .name: "view_adult",
                .value: "true",
                .secure: "TRUE",
                .expires: Date().addingTimeInterval(60 * 60 * 24 * 365) // 1 year
            ]) {
                cookieStorage.setCookie(adultCookie)
            }
        } else {
            deleteAdultBlockBypassCookie()
        }
    }

    private func updateBypassAdultBlockFlag(_ value: Bool) {
        withMutation(keyPath: \.bypassAdultBlock) {
            bypassAdultBlockLock.withLock { $0 = value }
        }
    }

    private func deleteAdultBlockBypassCookie() {
        guard let cookieStorage else { return }
        for candidateHost in AO3Host.usableHosts {
            guard let url = candidateHost.baseURL,
                  let cookies = cookieStorage.cookies(for: url) else {
                continue
            }
            for cookie in cookies where cookie.name == "view_adult" {
                cookieStorage.deleteCookie(cookie)
            }
        }
    }

    public convenience init(
        session: URLSession = AO3Session.default,
        userAgent: String,
        host: AO3Host = .main,
        bypassAdultBlock: Bool = false,
        cache: AO3Cache = AO3Cache(
            storageStrategy: .memoryOnly,
            memoryCountLimit: 20
        ),
        imageStore: AO3ImageStore = AO3ImageStore(
            storageStrategy: .both,
            memoryCountLimit: 50,
            diskByteLimit: 100 * 1024 * 1024
        ),
        cullRequestsOnOutage: Bool = true,
        maxAutomaticRetryAfter: TimeInterval = 30,
        restrictImagesToAO3Hosts: Bool = true,
        maxImageBytes: Int = 25 * 1024 * 1024
    ) {
        self.init(
            session: session,
            userAgent: AO3UserAgent(rawValue: userAgent),
            host: host,
            bypassAdultBlock: bypassAdultBlock,
            cache: cache,
            imageStore: imageStore,
            cullRequestsOnOutage: cullRequestsOnOutage,
            maxAutomaticRetryAfter: maxAutomaticRetryAfter,
            restrictImagesToAO3Hosts: restrictImagesToAO3Hosts,
            maxImageBytes: maxImageBytes
        )
    }
    
    //MARK: CSRF Tokens
    
    @ObservationIgnored
    private let csrfTokenLock = Mutex<String?>(nil)
    
    internal var cachedCSRFToken: String? {
        get { csrfTokenLock.withLock { $0 } }
        set { csrfTokenLock.withLock { $0 = newValue } }
    }
    
    //MARK: Current User
    
    @ObservationIgnored
    private let usernameLock = Mutex<String?>(nil)

    public internal(set) var cachedUsername: String? {
        get {
            access(keyPath: \.cachedUsername)
            return usernameLock.withLock { $0 }
        }
        set {
            withMutation(keyPath: \.cachedUsername) {
                usernameLock.withLock { $0 = newValue }
            }
        }
    }

    internal func resolveCurrentUsername() async throws -> String {
        if let existing = cachedUsername {
            return existing
        }
        guard isLoggedIn else {
            throw AO3ClientError.requiresRegistration
        }
        let user = try await fetchCurrentUser(fallbackStrategy: .useCache).value
        self.cachedUsername = user.id
        return user.id
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: URL Recognition
    public static func isAO3(url: URL) -> Bool {
        guard let host = url.host?.lowercased() else {
            return false
        }
        
        return AO3Host(rawValue: host) != nil || AO3Host.allCases.contains { host.hasSuffix(".\($0.rawValue)") }
    }

    /// Rewrites root AO3 mirror hosts to the client's active ``host`` while leaving non-AO3 hosts and subdomains untouched.
    internal func resolvingHost(for url: URL) -> URL {
        let activeHost = self.host
        guard let rawHost = url.host?.lowercased(),
              AO3Host(rawValue: rawHost) != nil,
              rawHost != activeHost.rawValue,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.scheme = "https"
        components.host = activeHost.rawValue
        return components.url ?? url
    }
    
    //-----------------------------------------------------------------------------------
    
    // MARK: GET Helpers
    
    internal func fetchPage<T: Codable & Sendable & AO3Response>(
        for url: URL,
        page: Int,
        parser: (String) throws -> [T]
    ) async throws -> AO3PaginatedResult<T> {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw AO3ClientError.invalidURLComponents
        }
        
        var queryItems = components.queryItems?.filter { $0.name != "page" } ?? []
        queryItems.append(URLQueryItem(name: "page", value: String(page)))
        components.queryItems = queryItems
        
        guard let finalURL = components.url else {
            throw AO3ClientError.invalidURL
        }
        
        let html = try await performRequest(url: finalURL)
        
        let items = try parser(html)
        let pagination = try AO3Parser.parsePagination(html: html)
        
        return AO3PaginatedResult(
            items: items,
            currentPage: pagination.currentPage,
            totalPages: pagination.totalPages
        )
    }
    
    internal func fetchAll<T: Codable & Sendable & AO3Response>(
        for url: URL,
        maxPages: AO3PageLimit = .pages(10),
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil,
        parser: (String) throws -> [T]
    ) async throws -> [T] {
        let pageLimit = maxPages.pageCount
        guard pageLimit == nil || ((pageLimit ?? 1) > 0) else {
            throw AO3ClientError.invalidEndpoint
        }
        
        var allItems: [T] = []
        var currentPage = 1
        var totalPages = 1
        
        repeat {
            let result = try await fetchPage(for: url, page: currentPage, parser: parser)
            allItems.append(contentsOf: result.items)
            totalPages = result.totalPages
            
            let effectiveTotal = {
                if let pageLimit {
                    return min(totalPages, pageLimit)
                } else { return totalPages }
            }()
            progressHandler?(currentPage, effectiveTotal)
            
            if let max = pageLimit, currentPage >= max {
                break
            }
            
            currentPage += 1
        } while currentPage <= totalPages
        
        return allItems
    }
    
    private static func filteredQueryCacheSuffix(for url: URL, dissected: AO3Endpoint) -> String {
        switch dissected {
        case .worksSearch, .tagsSearch, .bookmarksSearch, .peopleSearch, .autocomplete:
            return ""
        default:
            break
        }
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return ""
        }
        let relevant = items.filter { $0.name != "page" && $0.name != "view_adult" }
        return relevant.ao3CacheKey
    }

    @inline(__always)
    internal func fetchPaginated<T: Codable & Sendable & AO3Response>(
        url: URL?,
        page: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<AO3PaginatedResult<T>> {
        guard let validURL = url else { throw AO3ClientError.invalidURL }
        let dissected = AO3Client.dissect(url: validURL)
        let cacheID: AO3CacheID? = (dissected != .unknown) ? AO3CacheID(endpoint: dissected) : nil
        let querySuffix = Self.filteredQueryCacheSuffix(for: validURL, dissected: dissected)
        let manualKey: String
        if cacheID != nil {
            manualKey = querySuffix.isEmpty ? "page-\(page)" : "page-\(page)-\(querySuffix)"
        } else {
            manualKey = "\(validURL.absoluteString)&page=\(page)"
        }
        return try await fetchPaginated(
            url: validURL,
            cacheID: cacheID,
            manualKey: manualKey,
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: parser
        )
    }

    @inline(__always)
    internal func fetchPaginated<T: Codable & Sendable & AO3Response>(
        endpoint: AO3Endpoint,
        page: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<AO3PaginatedResult<T>> {
        guard let url = endpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock) else {
            throw AO3ClientError.invalidEndpoint
        }
        return try await fetchPaginated(
            url: url,
            cacheID: AO3CacheID(endpoint: endpoint),
            manualKey: "page-\(page)",
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: parser
        )
    }

    private func fetchPaginated<T: Codable & Sendable & AO3Response>(
        url validURL: URL,
        cacheID: AO3CacheID?,
        manualKey: String,
        page: Int,
        fallbackStrategy: AO3CacheFallbackStrategy,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<AO3PaginatedResult<T>> {
        await waitForPendingCacheClear()
        let cacheKey = AO3Cache.resolveKey(id: cacheID, manualKey: manualKey)
        let taskKey = cacheID.map { "\($0.id)-\(manualKey)" } ?? manualKey
        var staleFallbackData: (data: AO3PaginatedResult<T>, cachedAt: Date)? = nil

        if fallbackStrategy != .bypassCache,
           let response: AO3CacheResponse<AO3PaginatedResult<T>> = try? await cache.get(for: cacheID, manualKey: manualKey) {
            if let data = response.data {
                let cachedAt = response.cachedAt ?? Date()
                if response.state == .upToDate {
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: false), cacheID: cacheID, cacheKey: cacheKey)
                }
                if fallbackStrategy == .prioritiseCache {
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
                }
                staleFallbackData = (data, cachedAt)
            }
        }

        do {
            let result = try await taskTracker.track(key: taskKey) {
                return try await self.fetchPage(for: validURL, page: page, parser: parser)
            }
            try? await cache.set(result, for: cacheID, manualKey: manualKey, sensitivity: cacheSensitivity(for: cacheID))
            return AO3Loaded(value: result, source: .network, cacheID: cacheID, cacheKey: cacheKey)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            if fallbackStrategy == .useCache, let stale = staleFallbackData, Self.isTransientError(error) {
                return AO3Loaded(value: stale.data, source: .cache(cachedAt: stale.cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
            }
            throw error
        }
    }

    @inline(__always)
    internal func fetchAllItems<T: Codable & Sendable & AO3Response>(
        url: URL?,
        maxPages: AO3PageLimit = .pages(10),
        progressHandler: (@Sendable (Int, Int) -> Void)?,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<[T]> {
        guard maxPages.pageCount == nil || ((maxPages.pageCount ?? 1) > 0) else {
            throw AO3ClientError.invalidEndpoint
        }
        guard let validURL = url else { throw AO3ClientError.invalidURL }

        let dissected = AO3Client.dissect(url: validURL)
        let cacheID: AO3CacheID? = (dissected != .unknown) ? AO3CacheID(endpoint: dissected) : nil
        let limitSuffix = maxPages.cacheKeySuffix
        let querySuffix = Self.filteredQueryCacheSuffix(for: validURL, dissected: dissected)
        let manualKey: String
        if cacheID != nil {
            manualKey = querySuffix.isEmpty ? limitSuffix : "\(limitSuffix)-\(querySuffix)"
        } else {
            manualKey = "\(validURL.absoluteString)_\(limitSuffix)"
        }

        return try await fetchAllItems(
            url: validURL,
            cacheID: cacheID,
            manualKey: manualKey,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: parser
        )
    }

    @inline(__always)
    internal func fetchAllItems<T: Codable & Sendable & AO3Response>(
        endpoint: AO3Endpoint,
        maxPages: AO3PageLimit = .pages(10),
        progressHandler: (@Sendable (Int, Int) -> Void)?,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<[T]> {
        guard maxPages.pageCount == nil || ((maxPages.pageCount ?? 1) > 0) else {
            throw AO3ClientError.invalidEndpoint
        }
        guard let url = endpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock) else {
            throw AO3ClientError.invalidEndpoint
        }

        let limitSuffix = maxPages.cacheKeySuffix
        return try await fetchAllItems(
            url: url,
            cacheID: AO3CacheID(endpoint: endpoint),
            manualKey: limitSuffix,
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: parser
        )
    }

    private func fetchAllItems<T: Codable & Sendable & AO3Response>(
        url validURL: URL,
        cacheID: AO3CacheID?,
        manualKey: String,
        maxPages: AO3PageLimit,
        progressHandler: (@Sendable (Int, Int) -> Void)?,
        fallbackStrategy: AO3CacheFallbackStrategy,
        parser: @Sendable @escaping (String) throws -> [T]
    ) async throws -> AO3Loaded<[T]> {
        await waitForPendingCacheClear()
        let cacheKey = AO3Cache.resolveKey(id: cacheID, manualKey: manualKey)
        let taskKey = cacheID.map { "\($0.id)-\(manualKey)" } ?? manualKey
        var staleFallbackData: (data: [T], cachedAt: Date)? = nil

        if fallbackStrategy != .bypassCache,
           let response: AO3CacheResponse<[T]> = try? await cache.get(for: cacheID, manualKey: manualKey) {
            if let data = response.data {
                let cachedAt = response.cachedAt ?? Date()
                if response.state == .upToDate {
                    progressHandler?(1, 1)
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: false), cacheID: cacheID, cacheKey: cacheKey)
                }
                if fallbackStrategy == .prioritiseCache {
                    progressHandler?(1, 1)
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
                }
                staleFallbackData = (data, cachedAt)
            }
        }

        do {
            let result = try await taskTracker.track(key: taskKey) {
                return try await self.fetchAll(for: validURL, maxPages: maxPages, progressHandler: progressHandler, parser: parser)
            }
            try? await cache.set(result, for: cacheID, manualKey: manualKey, sensitivity: cacheSensitivity(for: cacheID))
            return AO3Loaded(value: result, source: .network, cacheID: cacheID, cacheKey: cacheKey)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            if fallbackStrategy == .useCache, let stale = staleFallbackData, Self.isTransientError(error) {
                progressHandler?(1, 1)
                return AO3Loaded(value: stale.data, source: .cache(cachedAt: stale.cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
            }
            throw error
        }
    }
    
    
    //-----------------------------------------------------------------------------------
    
    //MARK: POST Helpers
    
    internal func resolveCSRFToken(fallbackURL: URL, forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let existing = cachedCSRFToken {
            return existing
        }
        let html = try await performRequest(url: fallbackURL, method: .get)
        let token = try AO3Parser.parseCSRFToken(from: html)
        self.cachedCSRFToken = token
        return token
    }
    
    internal func performAuthenticatedFormPost(
        url: URL,
        tokenFallbackURL: URL,
        includeXHRHeaders: Bool = false,
        additionalHeaders: [String: String]? = nil,
        buildFormItems: (_ csrfToken: String) -> [URLQueryItem]
    ) async throws -> String {
        for isRetry in [false, true] {
            let token = try await resolveCSRFToken(fallbackURL: tokenFallbackURL, forceRefresh: isRetry)
            var headers = additionalHeaders ?? [:]
            if includeXHRHeaders {
                let resolvedURL = resolvingHost(for: url)
                headers["X-Requested-With"] = "XMLHttpRequest"
                headers["X-CSRF-Token"] = token
                if let scheme = resolvedURL.scheme, let host = resolvedURL.host {
                    headers["Origin"] = "\(scheme)://\(host)"
                } else {
                    headers["Origin"] = "https://\(self.host.rawValue)"
                }
            }
            
            do {
                let responseHTML = try await performFormPost(
                    url: url,
                    formItems: buildFormItems(token),
                    referer: tokenFallbackURL,
                    additionalHeaders: headers
                )
                
                if !isRetry && responseHTML.contains("flash error") && responseHTML.contains("Authenticity token") {
                    continue
                }
                return responseHTML
            } catch where !isRetry && Self.httpStatusCode(from: error) == 422 {
                continue
            }
        }
        throw AO3ClientError.invalidData
    }
    
    internal func performFormPost(
        url: URL,
        formItems: [URLQueryItem],
        referer: URL? = nil,
        additionalHeaders: [String: String]? = nil
    ) async throws -> String {
        var headers = additionalHeaders ?? [:]
        if let referer {
            headers["Referer"] = referer.absoluteString
        }
        let body = try formItems.formURLEncodedData()
        return try await performRequest(
            url: url,
            method: .post,
            body: body,
            headers: headers
        )
    }
    
    //-----------------------------------------------------------------------------------
    
    //MARK: Cache Helpers
    
    @inline(__always)
    internal func fetchCachedItem<T: Codable & Sendable>(
        url: URL?,
        manualKey: String? = nil,
        headers: [String: String]? = nil,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        sensitivity: AO3CacheSensitivity? = nil,
        parser: @Sendable @escaping (String) async throws -> T
    ) async throws -> AO3Loaded<T> {
        guard let validURL = url else { throw AO3ClientError.invalidURL }
        let dissected = AO3Client.dissect(url: validURL)
        let cacheID: AO3CacheID? = (dissected != .unknown) ? AO3CacheID(endpoint: dissected) : nil
        let effectiveManualKey = cacheID != nil ? manualKey : (manualKey ?? validURL.absoluteString)
        return try await fetchCachedItem(
            url: validURL,
            cacheID: cacheID,
            manualKey: effectiveManualKey,
            headers: headers,
            fallbackStrategy: fallbackStrategy,
            sensitivity: sensitivity,
            parser: parser
        )
    }
    
    @inline(__always)
    internal func fetchCachedItem<T: Codable & Sendable>(
        endpoint: AO3Endpoint,
        manualKey: String? = nil,
        headers: [String: String]? = nil,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        sensitivity: AO3CacheSensitivity? = nil,
        parser: @Sendable @escaping (String) async throws -> T
    ) async throws -> AO3Loaded<T> {
        guard let url = endpoint.url(host: self.host, bypassAdultBlock: self.bypassAdultBlock) else {
            throw AO3ClientError.invalidURL
        }
        return try await fetchCachedItem(
            url: url,
            cacheID: AO3CacheID(endpoint: endpoint),
            manualKey: manualKey,
            headers: headers,
            fallbackStrategy: fallbackStrategy,
            sensitivity: sensitivity,
            parser: parser
        )
    }

    private func fetchCachedItem<T: Codable & Sendable>(
        url validURL: URL,
        cacheID: AO3CacheID?,
        manualKey: String?,
        headers: [String: String]?,
        fallbackStrategy: AO3CacheFallbackStrategy,
        sensitivity: AO3CacheSensitivity?,
        parser: @Sendable @escaping (String) async throws -> T
    ) async throws -> AO3Loaded<T> {
        await waitForPendingCacheClear()
        let cacheKey = AO3Cache.resolveKey(id: cacheID, manualKey: manualKey)
        let taskKey: String
        switch (cacheID, manualKey) {
        case (let id?, let manual?) where !manual.isEmpty:
            taskKey = "\(id.id)-\(manual)"
        case (let id?, _):
            taskKey = id.id
        case (nil, let manual?) where !manual.isEmpty:
            taskKey = manual
        default:
            taskKey = validURL.absoluteString
        }

        var staleFallbackData: (data: T, cachedAt: Date)? = nil

        if fallbackStrategy != .bypassCache,
           let response: AO3CacheResponse<T> = try? await cache.get(for: cacheID, manualKey: manualKey) {
            if let data = response.data {
                let cachedAt = response.cachedAt ?? Date()
                if response.state == .upToDate {
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: false), cacheID: cacheID, cacheKey: cacheKey)
                }
                if fallbackStrategy == .prioritiseCache {
                    return AO3Loaded(value: data, source: .cache(cachedAt: cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
                }
                staleFallbackData = (data, cachedAt)
            }
        }

        do {
            let result = try await taskTracker.track(key: taskKey) {
                let html = try await self.performRequest(url: validURL, method: .get, headers: headers)
                return try await parser(html)
            }
            let effectiveSensitivity = sensitivity ?? cacheSensitivity(for: cacheID)
            try? await cache.set(result, for: cacheID, manualKey: manualKey, sensitivity: effectiveSensitivity)
            return AO3Loaded(value: result, source: .network, cacheID: cacheID, cacheKey: cacheKey)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            if fallbackStrategy == .useCache, let stale = staleFallbackData, Self.isTransientError(error) {
                return AO3Loaded(value: stale.data, source: .cache(cachedAt: stale.cachedAt, isStale: true), cacheID: cacheID, cacheKey: cacheKey)
            }
            throw error
        }
    }

    internal func cacheSensitivity(for cacheID: AO3CacheID?) -> AO3CacheSensitivity {
        guard let endpoint = cacheID?.endpoint else {
            return isLoggedIn ? .sensitive : .public
        }
        if endpoint.cacheSensitivity == .sensitive {
            return .sensitive
        }
        if case .user(let username, _) = endpoint,
           let currentUser = cachedUsername,
           currentUser.caseInsensitiveCompare(username) == .orderedSame {
            return .sensitive
        }
        return .public
    }



    //-----------------------------------------------------------------------------------
    
    //MARK: Networking
    
    internal func performRequest(
        url: URL,
        method: HTTPMethod = .get,
        body: Data? = nil,
        headers: [String: String]? = nil,
        maxRetries: Int = 3
    ) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.httpBody = body
        request.setValue(self.userAgent, forHTTPHeaderField: "User-Agent")

        if method == .post {
            request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }
        
        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
        
        let data = try await executeNetworkCall(request: request, maxRetries: maxRetries)
        
        guard let html = String(data: data, encoding: .utf8) else {
            throw URLError(.badServerResponse)
        }
        
        if let freshToken = AO3Parser.extractCSRFTokenFast(from: html) {
            self.cachedCSRFToken = freshToken
        }
        
        if let detectedUser = AO3Parser.extractCurrentUsernameFast(from: html) {
            self.cachedUsername = detectedUser
        } else if html.contains(#"id="login""#) {
            self.cachedUsername = nil
        }
        
        guard !isAdultWarningPage(html: html) else {
            Logger.network.error("❌ AO3 adult content warning blocked fetch.")
            throw AO3ClientError.adultWarningBlocked
        }
        
        guard !isOnlyForRegisteredUsersPage(html: html) else {
            throw AO3ClientError.requiresRegistration
        }
        
        return html
    }
    
    internal func executeNetworkCall(request: URLRequest, maxRetries: Int) async throws -> Data {
        try await executeNetworkCallWithResponse(request: request, maxRetries: maxRetries).0
    }

    internal func executeNetworkCallWithResponse(request: URLRequest, maxRetries: Int) async throws -> (Data, HTTPURLResponse) {
        var outgoingRequest = request
        if let url = outgoingRequest.url {
            outgoingRequest.url = resolvingHost(for: url)
        }
        if let referer = outgoingRequest.value(forHTTPHeaderField: "Referer"),
           let refererURL = URL(string: referer) {
            outgoingRequest.setValue(resolvingHost(for: refererURL).absoluteString, forHTTPHeaderField: "Referer")
        }
        if let origin = outgoingRequest.value(forHTTPHeaderField: "Origin"),
           let originURL = URL(string: origin) {
            let resolvedOrigin = resolvingHost(for: originURL)
            if let scheme = resolvedOrigin.scheme, let host = resolvedOrigin.host {
                outgoingRequest.setValue("\(scheme)://\(host)", forHTTPHeaderField: "Origin")
            }
        }
        if let mockID {
            outgoingRequest.setValue(mockID, forHTTPHeaderField: AO3MockURLProtocol.mockIDHeader)
        }
        var attempt = 0
        
        if cullRequestsOnOutage {
            let status = try? await self.statusMonitor.currentStatus()
            if let isOperational = status?.isOperational, !isOperational {
                Logger.network.error("Request culled due to known system outage.")
                throw AO3ClientError.systemOutage
            }
        }
        
        while true {
            attempt += 1
            var lastRetryAfter: TimeInterval? = nil
            do {
                try Task.checkCancellation()
                
                try await rateLimiter.waitIfNeeded(maxWait: maxAutomaticRetryAfter)
                
                Logger.network.debug("Fetching \(outgoingRequest.url?.absoluteString ?? "unknown URL") (Attempt \(attempt))")
                let (data, response) = try await session.data(for: outgoingRequest)
                
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw URLError(.badServerResponse)
                }
                
                if httpResponse.statusCode == 429 || httpResponse.statusCode == 503 {
                    let retrySeconds = Self.parseRetryAfter(from: httpResponse)
                    lastRetryAfter = retrySeconds
                    let penaltySeconds = retrySeconds ?? 5
                    if let retrySeconds {
                        Logger.network.warning("HTTP \(httpResponse.statusCode). AO3 requested backoff of \(retrySeconds)s.")
                    } else {
                        Logger.network.warning("HTTP \(httpResponse.statusCode) without Retry-After header. Applying default \(penaltySeconds)s backoff.")
                    }
                    await rateLimiter.imposePenalty(seconds: penaltySeconds)
                    throw Self.httpStatusError(httpResponse.statusCode, retryAfter: retrySeconds)
                }
                
                if !(200...299).contains(httpResponse.statusCode) {
                    throw Self.httpStatusError(httpResponse.statusCode)
                }
                
                return (data, httpResponse)
                
            } catch {
                
                if error is CancellationError || (error as? URLError)?.code == .cancelled {
                    Logger.network.info("Task cancelled for \(request.url?.absoluteString ?? "")")
                    throw error
                }
                
                if let retryAfter = lastRetryAfter, retryAfter > maxAutomaticRetryAfter {
                    Logger.network.warning("Retry-After (\(retryAfter)s) exceeds maxAutomaticRetryAfter (\(self.maxAutomaticRetryAfter)s); failing fast.")
                    throw error
                }
                
                if shouldRetry(for: error, request: request, currentAttempt: attempt, maxRetries: maxRetries) {
                    let baseDelay = Double(1 << min(attempt, 30)) // 2, 4 seconds for default maxRetries = 3
                    let jitter = Double.random(in: 0...1.0)
                    let totalDelay = baseDelay + jitter
                    let backoffDelay = UInt64(totalDelay * 1_000_000_000)
                    let roundedDelay = (totalDelay * 100).rounded() / 100
                    
                    Logger.network.debug("Request failed. Retrying in \(roundedDelay)s...")
                    try await Task.sleep(nanoseconds: backoffDelay)
                    continue
                } else {
                    Logger.network.error("Network call failed after \(attempt) attempts: \(error.localizedDescription)")
                    throw error
                }
            }
        }
    }
    
    private func shouldRetry(for error: Error, request: URLRequest, currentAttempt: Int, maxRetries: Int) -> Bool {
        guard currentAttempt < maxRetries else { return false }
        
        if request.httpMethod?.uppercased() != "GET" {
            return false
        }
        
        if let statusCode = Self.httpStatusCode(from: error),
           [429, 500, 502, 503, 504].contains(statusCode) {
            return true
        }
        
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                return true
            default: return false
            }
        }
        return false
    }

    internal static func parseRetryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        if let seconds = TimeInterval(raw), seconds.isFinite, seconds > 0 {
            return seconds
        }
        if let date = DateFormatter.httpDateFormatter.date(from: raw) {
            let delta = date.timeIntervalSinceNow
            return delta > 0 ? delta : nil
        }
        return nil
    }

    internal static func httpStatusError(_ statusCode: Int, retryAfter: TimeInterval? = nil) -> AO3ClientError {
        switch statusCode {
        case 403: return .forbidden
        case 404: return .notFound
        case 429: return .rateLimited(retryAfter: retryAfter)
        default: return .httpStatus(statusCode)
        }
    }

    internal static func httpStatusCode(from error: Error) -> Int? {
        if let clientError = error as? AO3ClientError {
            switch clientError {
            case .forbidden: return 403
            case .notFound: return 404
            case .rateLimited: return 429
            case .httpStatus(let code): return code
            default: return nil
            }
        }
        if let urlError = error as? URLError, urlError.code.rawValue > 0 {
            return urlError.code.rawValue
        }
        return nil
    }

    private static func isTransientError(_ error: Error) -> Bool {
        if let clientError = error as? AO3ClientError {
            switch clientError {
            case .systemOutage, .rateLimited:
                return true
            case .httpStatus(let code) where (500...599).contains(code):
                return true
            default:
                return false
            }
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                return true
            default:
                return false
            }
        }
        return false
    }


    internal func isAdultWarningPage(html: String) -> Bool {
        guard html.contains("This work could have adult content") else { return false }
        return html.contains(#"class="caution notice""#) && !html.contains(#"id="workskin""#)
    }
    
    internal func isOnlyForRegisteredUsersPage(html: String) -> Bool {
        guard html.contains("This work is only available to registered users of the Archive.") else { return false }
        return html.contains(#"id="loginform""#) && !html.contains(#"id="workskin""#)
    }
    
    internal enum HTTPMethod: String {
        case get = "GET"
        case post = "POST"
    }
}


public extension URL {
    var isAO3: Bool { return AO3Client.isAO3(url: self) }
}

internal extension String {
    /// Encodes special characters into AO3's custom asterisk format for URLs.
    var ao3TagEncoded: String {
        self.replacingOccurrences(of: "/", with: "*s*")
            .replacingOccurrences(of: "&", with: "*a*")
            .replacingOccurrences(of: ".", with: "*d*")
            .replacingOccurrences(of: "?", with: "*q*")
    }
    
    /// Decodes AO3's custom asterisk format back into standard text.
    var ao3TagDecoded: String {
        self.replacingOccurrences(of: "*s*", with: "/")
            .replacingOccurrences(of: "*a*", with: "&")
            .replacingOccurrences(of: "*d*", with: ".")
            .replacingOccurrences(of: "*q*", with: "?")
    }
}
