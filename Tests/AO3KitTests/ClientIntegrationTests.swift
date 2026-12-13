//
//  ClientIntegrationTests.swift
//  AO3KitTests
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import AO3Kit

@Suite("AO3Client Integration (Mock Session)", .serialized)
struct ClientIntegrationTests {

    private static func makeURL(host: String, path: String = "/") -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        return components.url!
    }

    private static func httpResponse(
        for request: URLRequest,
        statusCode: Int = 200,
        headers: [String: String]? = nil
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url ?? makeURL(host: "archiveofourown.org"),
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
    }

    private static func adminPostHTML(
        id: Int,
        title: String,
        currentPage: Int? = nil,
        totalPages: Int? = nil
    ) -> Data {
        var paginationHTML = ""
        if let currentPage, let totalPages {
            var items: [String] = []
            for p in 1...totalPages {
                if p == currentPage {
                    items.append("<li><span class=\"current\">\(p)</span></li>")
                } else {
                    items.append("<li><a href=\"/admin_posts?page=\(p)\">\(p)</a></li>")
                }
            }
            paginationHTML = "<ol class=\"pagination\">\(items.joined())</ol>"
        }

        let html = """
        <html>
        <head><meta name="csrf-token" content="test-csrf-token" /></head>
        <body>
          <div id="main">
            \(paginationHTML)
            <div class="news module group" role="article">
              <div class="header">
                <h3 class="heading"><a href="/admin_posts/\(id)">\(title)</a></h3>
                <dl class="meta"><dd class="published">2026-12-01 12:00:00 UTC</dd></dl>
              </div>
              <div class="userstuff"><p>Hello from post \(id)</p></div>
            </div>
          </div>
        </body>
        </html>
        """
        return Data(html.utf8)
    }

    // MARK: - AO3Loaded Provenance & Stale Cache Fallback

    @Test("Reports .network then fresh .cache, and falls back to stale .cache only on transient errors")
    func loadedProvenanceAndStaleFallback() async throws {
        let mode = Mutex<Int>(200)
        let requestCount = Mutex<Int>(0)

        let session = AO3Session.makeMock { request in
            requestCount.withLock { $0 += 1 }
            let status = mode.withLock { $0 }
            if status == 200 {
                return (Self.adminPostHTML(id: 10, title: "Announcement"), Self.httpResponse(for: request, statusCode: 200))
            }
            return (Data(), Self.httpResponse(for: request, statusCode: status))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(defaultTTL: 360, storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false,
            maxAutomaticRetryAfter: 0.01
        )

        // 1. Fresh network fetch
        let first = try await client.news.post(id: 10)
        #expect(first.source == .network)
        #expect(!first.isFromCache)
        #expect(first.value.title == "Announcement")
        #expect(requestCount.withLock { $0 } == 1)

        // 2. Warm cache hit (no extra network request)
        let second = try await client.news.post(id: 10)
        #expect(second.isFromCache)
        #expect(!second.isStale)
        #expect(second.cachedAt != nil)
        #expect(requestCount.withLock { $0 } == 1)

        // 3. Expire cache + simulate transient 503 -> falls back to stale cache under .useCache
        await client.cache.invalidate(for: .news(id: 10, route: .main))
        mode.withLock { $0 = 503 }
        let stale = try await client.news.post(id: 10, fallbackStrategy: .useCache)
        #expect(stale.isFromCache)
        #expect(stale.isStale)
        #expect(stale.value.title == "Announcement")

        // 4. Non-transient 404 must NOT fall back to stale cache
        mode.withLock { $0 = 404 }
        await #expect(throws: AO3ClientError.notFound) {
            _ = try await client.news.post(id: 10, fallbackStrategy: .useCache)
        }
    }

    // MARK: - Typed HTTP Errors & Retry-After Fast-Fail

    @Test("Surfaces typed HTTP 403 and 404 errors without retrying")
    func typedForbiddenAndNotFoundErrors() async throws {
        let statusToReturn = Mutex<Int>(403)
        let requestCount = Mutex<Int>(0)

        let session = AO3Session.makeMock { request in
            requestCount.withLock { $0 += 1 }
            let code = statusToReturn.withLock { $0 }
            return (Data(), Self.httpResponse(for: request, statusCode: code))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        await #expect(throws: AO3ClientError.forbidden) {
            _ = try await client.news.post(id: 1)
        }
        #expect(requestCount.withLock { $0 } == 1)

        statusToReturn.withLock { $0 = 404 }
        await #expect(throws: AO3ClientError.notFound) {
            _ = try await client.news.post(id: 2)
        }
        #expect(requestCount.withLock { $0 } == 2)
    }

    @Test("Fails fast on 429 when Retry-After exceeds maxAutomaticRetryAfter")
    func rateLimitFailsFastWhenExceedingThreshold() async throws {
        let requestCount = Mutex<Int>(0)

        let session = AO3Session.makeMock { request in
            requestCount.withLock { $0 += 1 }
            return (
                Data(),
                Self.httpResponse(for: request, statusCode: 429, headers: ["Retry-After": "0.15"])
            )
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false,
            maxAutomaticRetryAfter: 0.05
        )

        do {
            _ = try await client.news.post(id: 99)
            Issue.record("Expected AO3ClientError.rateLimited to be thrown")
        } catch let error as AO3ClientError {
            if case .rateLimited(let retryAfter) = error {
                #expect(retryAfter == 0.15)
            } else {
                Issue.record("Expected .rateLimited, got \(error)")
            }
        }
        #expect(requestCount.withLock { $0 } == 1)
    }

    // MARK: - AO3KudosAPI & AO3KudosResult

    private static func requestBodyString(from request: URLRequest) -> String {
        if let body = request.httpBody, let text = String(data: body, encoding: .utf8) {
            return text
        }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    @Test("Returns .left on 200 and .alreadyLeft on HTTP 422 for kudos on works and admin posts")
    func kudosResultMapping() async throws {
        let kudosStatus = Mutex<Int>(200)
        let capturedBodies = Mutex<[String]>([])

        let session = AO3Session.makeMock { request in
            if request.httpMethod?.uppercased() == "POST" {
                let body = Self.requestBodyString(from: request)
                capturedBodies.withLock { $0.append(body) }
                let code = kudosStatus.withLock { $0 }
                return (Data("{}".utf8), Self.httpResponse(for: request, statusCode: code))
            }
            if request.url?.path == "/admin_posts/77/kudos" {
                let kudosHTML = """
                <html><body><div id="kudos"><p class="kudos">
                  <a href="/users/reader_one">reader_one</a> as well as 3 guests left kudos on this!
                </p></div></body></html>
                """
                return (Data(kudosHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
            }
            let csrfHTML = "<html><head><meta name=\"csrf-token\" content=\"kudos-token\" /></head><body></body></html>"
            return (Data(csrfHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        let firstResult = try await client.kudos.leave(on: .work(id: 12345))
        #expect(firstResult == .left)

        let postResult = try await client.kudos.leave(on: .adminPost(id: 77))
        #expect(postResult == .left)

        kudosStatus.withLock { $0 = 422 }
        let duplicateResult = try await client.kudos.leave(on: .adminPost(id: 77))
        #expect(duplicateResult == .alreadyLeft)

        let bodies = capturedBodies.withLock { $0 }
        #expect(bodies.count >= 3)
        #expect(bodies[0].contains("commentable_type") && bodies[0].contains("Work"))
        #expect(bodies[1].contains("commentable_type") && bodies[1].contains("AdminPost"))

        let postKudos = try await client.kudos.page(for: .adminPost(id: 77))
        #expect(postKudos.value.target == .adminPost(id: 77))
        #expect(postKudos.value.users.map(\.username) == ["reader_one"])
        #expect(postKudos.value.guestCount == 3)
    }

    @Test("Parses paginated work and admin post kudos pages with h2 totals, h3 guest counts, and multi-page fetching")
    func paginatedKudosListParsingAndFetching() async throws {
        let requestedURLs = Mutex<[String]>([])

        let session = AO3Session.makeMock { request in
            let urlStr = request.url?.absoluteString ?? ""
            requestedURLs.withLock { $0.append(urlStr) }
            let pageParam = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?
                .first(where: { $0.name == "page" })?
                .value
            let page = pageParam.flatMap(Int.init) ?? 1

            if request.url?.path == "/works/69441441/kudos" {
                let html: String
                if page == 1 {
                    html = """
                    <html><body><div id="main" class="kudos-index region" role="main">
                      <h2 class="heading">1 - 2 of 3 Users Who Left Kudos on <a href="/works/69441441">The Green Plan</a></h2>
                      <h3 class="heading">54 guests have also left kudos</h3>
                      <ol role="navigation" aria-label="Pagination" class="pagination actions" title="pagination">
                        <li><span class="current">1</span></li>
                        <li><a rel="next" href="/works/69441441/kudos?page=2">2</a></li>
                        <li class="next"><a rel="next" href="/works/69441441/kudos?page=2">Next →</a></li>
                      </ol>
                      <div id="kudos"><p class="kudos">
                        <a href="/users/whorn0524">whorn0524</a>, and <a href="/users/RazerPlayz">RazerPlayz</a> left kudos on this work!
                      </p></div>
                    </div></body></html>
                    """
                } else {
                    html = """
                    <html><body><div id="main" class="kudos-index region" role="main">
                      <h2 class="heading">3 - 3 of 3 Users Who Left Kudos on <a href="/works/69441441">The Green Plan</a></h2>
                      <h3 class="heading">54 guests have also left kudos</h3>
                      <ol role="navigation" aria-label="Pagination" class="pagination actions" title="pagination">
                        <li><a href="/works/69441441/kudos?page=1">1</a></li>
                        <li><span class="current">2</span></li>
                      </ol>
                      <div id="kudos"><p class="kudos">
                        <a href="/users/third_reader">third_reader</a> left kudos on this work!
                      </p></div>
                    </div></body></html>
                    """
                }
                return (Data(html.utf8), Self.httpResponse(for: request, statusCode: 200))
            }

            // Admin post guest-only kudos page (no registered users, single guest)
            let guestOnlyHTML = """
            <html><body><div id="main" class="kudos-index region" role="main">
              <h2 class="heading">Users Who Left Kudos on <a href="/admin_posts/36906">Five Things</a></h2>
              <h3 class="heading">1 guest has left kudos</h3>
            </div></body></html>
            """
            return (Data(guestOnlyHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        // Single-page fetch (page 1)
        let page1 = try await client.kudos.page(for: .work(id: 69441441))
        #expect(page1.value.users.map(\.username) == ["whorn0524", "RazerPlayz"])
        #expect(page1.value.guestCount == 54)
        #expect(page1.value.totalUserCount == 3)
        #expect(page1.value.totalCount == 57)
        #expect(page1.value.currentPage == 1)
        #expect(page1.value.totalPages == 2)
        #expect(page1.value.hasNextPage == true)

        // Multi-page bulk fetch via client.kudos.all
        let allKudos = try await client.kudos.all(for: .work(id: 69441441))
        #expect(allKudos.value.users.map(\.username) == ["whorn0524", "RazerPlayz", "third_reader"])
        #expect(allKudos.value.guestCount == 54)
        #expect(allKudos.value.totalUserCount == 3)
        #expect(allKudos.value.totalCount == 57)

        // Lazy AsyncSequence via client.kudos.pages
        var streamedUsers: [String] = []
        for try await loaded in client.kudos.pages(for: .work(id: 69441441), fallbackStrategy: .bypassCache) {
            streamedUsers.append(contentsOf: loaded.value.users.map(\.username))
        }
        #expect(streamedUsers == ["whorn0524", "RazerPlayz", "third_reader"])

        // Guest-only admin post kudos page
        let guestOnly = try await client.kudos.page(for: .adminPost(id: 36906))
        #expect(guestOnly.value.users.isEmpty)
        #expect(guestOnly.value.guestCount == 1)
        #expect(guestOnly.value.totalUserCount == 0)
        #expect(guestOnly.value.totalCount == 1)

        // Legacy JSON without pagination fields still decodes cleanly
        let legacyJSON = #"{"target":{"work":{"id":42}},"users":[],"guestCount":7}"#
        let decoded = try JSONDecoder().decode(AO3Kudos.self, from: Data(legacyJSON.utf8))
        #expect(decoded.guestCount == 7)
        #expect(decoded.totalUserCount == 0)
        #expect(decoded.currentPage == 1)
        #expect(decoded.totalPages == 1)
    }

    // MARK: - AO3CommentsAPI Polymorphic Targets

    @Test("Posts guest and authenticated comments/replies to admin posts and comment threads via client.comments")
    func commentsPolymorphicTargets() async throws {
        let fetchedPaths = Mutex<[String]>([])
        let postedPaths = Mutex<[String]>([])

        let session = AO3Session.makeMock { request in
            if request.httpMethod?.uppercased() == "POST" {
                postedPaths.withLock { $0.append(request.url?.path ?? "") }
                let responseHTML = "<html><body><li class=\"comment\" id=\"comment_999\">ok</li></body></html>"
                return (Data(responseHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
            }
            let path = request.url?.path ?? ""
            fetchedPaths.withLock { $0.append(path) }
            // Only /comments/:id/comments/new renders the reply form with comment[pseud_id]
            let pseudInput = path == "/comments/999/comments/new"
                ? "<input type=\"hidden\" name=\"comment[pseud_id]\" value=\"42\" />"
                : ""
            let csrfHTML = "<html><head><meta name=\"csrf-token\" content=\"comment-token\" /></head><body>\(pseudInput)</body></html>"
            return (Data(csrfHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        let postCommentID = try await client.comments.post(
            on: .adminPost(id: 55),
            content: "Great announcement!",
            as: .guest(name: "Reader", email: "reader@example.invalid")
        )
        #expect(postCommentID == 999)

        let replyID = try await client.comments.post(
            on: .comment(id: 999),
            content: "Replying directly!",
            as: .guest(name: "Reader", email: "reader@example.invalid")
        )
        #expect(replyID == 999)

        // Authenticated reply must fetch /comments/999/comments/new to obtain comment[pseud_id]
        client.cachedUsername = "test_reader"
        let authReplyID = try await client.comments.post(
            on: .comment(id: 999),
            content: "Authenticated reply!",
            as: .defaultPseud
        )
        #expect(authReplyID == 999)

        #expect(fetchedPaths.withLock { $0 }.contains("/comments/999/comments/new"))
        #expect(postedPaths.withLock { $0 } == ["/admin_posts/55/comments", "/comments/999/comments", "/comments/999/comments"])
    }

    // MARK: - AO3BookmarksAPI Short Previews Across All Bookmarkable Targets

    @Test("Fetches short bookmark previews for works, series, and external works via client.bookmarks.previewsPage")
    func bookmarkPreviewsAcrossTargets() async throws {
        let requestedPaths = Mutex<[String]>([])

        let shortBlurbHTML = """
        <html><body><div id="main">
          <ol class="bookmark index group">
            <li class="user short blurb group" role="article">
              <div class="header module">
                <h5 class="byline heading"><a href="/users/bookmarker/pseuds/bookmarker">bookmarker</a></h5>
                <p class="datetime">09 Dec 2026</p>
                <p class="status"><span class="rec" title="Rec"></span><span class="public" title="Public Bookmark"></span></p>
              </div>
              <blockquote class="userstuff summary"><p>Loved this!</p></blockquote>
            </li>
          </ol>
        </div></body></html>
        """

        let session = AO3Session.makeMock { request in
            requestedPaths.withLock { $0.append(request.url?.path ?? "") }
            return (Data(shortBlurbHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        let workPage = try await client.bookmarks.previewsPage(for: .work(id: 101))
        let seriesPage = try await client.bookmarks.previewsPage(for: .series(id: 202))
        let externalPage = try await client.bookmarks.previewsPage(for: .externalWork(id: 303))

        #expect(workPage.value.items.count == 1)
        #expect(seriesPage.value.items.first?.user.username == "bookmarker")
        #expect(seriesPage.value.items.first?.isRec == true)
        #expect(externalPage.value.items.first?.notes == "Loved this!")
        #expect(requestedPaths.withLock { $0 } == [
            "/works/101/bookmarks",
            "/series/202/bookmarks",
            "/external_works/303/bookmarks"
        ])
    }

    // MARK: - Subscriptions Target, Filtering & Deletion

    @Test("Supports AO3SubscriptionTarget, filtered subscription listing, and ID-based deletion")
    func subscriptionsTargetAndFilter() async throws {
        let capturedRequests = Mutex<[(method: String, url: String, body: String)]>([])

        let session = AO3Session.makeMock { request in
            let method = request.httpMethod?.uppercased() ?? "GET"
            let urlStr = request.url?.absoluteString ?? ""
            let body = Self.requestBodyString(from: request)
            capturedRequests.withLock { $0.append((method, urlStr, body)) }

            if method == "POST" {
                if request.url?.path.hasSuffix("/subscriptions/777") == true {
                    return (Data("You have successfully unsubscribed from Test Work.".utf8), Self.httpResponse(for: request, statusCode: 200))
                }
                return (Data("You are now following Test Series.".utf8), Self.httpResponse(for: request, statusCode: 200))
            }

            let html = """
            <html>
            <head><meta name="csrf-token" content="sub-csrf" /></head>
            <body>
              <div id="greeting"><a href="/users/test_reader">Hi, test_reader!</a></div>
              <div id="main">
                <dl class="subscription index group">
                  <dt><a href="/series/42">Test Series</a></dt>
                  <dd><form class="edit_subscription" id="edit_subscription_777" action="/users/test_reader/subscriptions/777"><input type="submit" value="Unsubscribe" /></form></dd>
                </dl>
              </div>
            </body>
            </html>
            """
            return (Data(html.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        client.cachedUsername = "test_reader"

        let filteredPage = try await client.account.subscriptionsPage(filter: .series)
        #expect(filteredPage.value.items.count == 1)
        #expect(filteredPage.value.items.first?.id == 777)

        try await client.account.addSubscription(for: .series(id: 42))
        try await client.account.deleteSubscription(id: 777)
        try await client.account.deleteAllSubscriptions(filter: .works)

        let requests = capturedRequests.withLock { $0 }
        #expect(requests.contains { $0.method == "GET" && $0.url.contains("/users/test_reader/subscriptions?type=series") })
        #expect(requests.contains { $0.method == "POST" && $0.body.contains("subscribable_type") && $0.body.contains("Series") && $0.body.contains("42") })
        #expect(requests.contains { $0.method == "POST" && $0.url.contains("/users/test_reader/subscriptions/777") && $0.body.contains("_method=delete") })
        #expect(requests.contains { $0.method == "POST" && $0.url.contains("/users/test_reader/subscriptions/delete_all?type=works") })
    }

    // MARK: - Muting & Blocking by Username, AO3AuthorModel & Record ID

    @Test("Supports blocking/muting by username or AO3AuthorModel and unblocking/unmuting by ID via AO3Endpoint")
    func mutingAndBlockingByUsernameAndID() async throws {
        let capturedRequests = Mutex<[(method: String, url: String, body: String)]>([])

        let session = AO3Session.makeMock { request in
            let method = request.httpMethod?.uppercased() ?? "GET"
            let urlStr = request.url?.absoluteString ?? ""
            let body = Self.requestBodyString(from: request)
            capturedRequests.withLock { $0.append((method, urlStr, body)) }

            if method == "POST" {
                return (Data("<html><body>Done</body></html>".utf8), Self.httpResponse(for: request, statusCode: 200))
            }

            let actionPath: String
            let hiddenMethod: String
            if urlStr.contains("confirm_block") {
                actionPath = "/users/test_reader/blocked/users"
                hiddenMethod = ""
            } else if urlStr.contains("confirm_unblock") {
                actionPath = "/users/test_reader/blocked/users/88"
                hiddenMethod = "<input type=\"hidden\" name=\"_method\" value=\"delete\" />"
            } else if urlStr.contains("confirm_mute") {
                actionPath = "/users/test_reader/muted/users"
                hiddenMethod = ""
            } else {
                actionPath = "/users/test_reader/muted/users/99"
                hiddenMethod = "<input type=\"hidden\" name=\"_method\" value=\"delete\" />"
            }

            let confirmHTML = """
            <html><body>
              <form action="\(actionPath)" method="post">
                \(hiddenMethod)
                <input type="hidden" name="authenticity_token" value="mod-csrf" />
                <input type="submit" name="commit" value="Confirm" />
              </form>
            </body></html>
            """
            return (Data(confirmHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        client.cachedUsername = "test_reader"

        let authorLink = AO3AuthorLink(id: "other_user", pseudID: "other_user", displayedName: "other_user")
        try await client.account.block(authorLink)
        try await client.account.unblock(id: 88)
        try await client.account.mute(username: "noisy_user")
        try await client.account.unmute(id: 99)

        let requests = capturedRequests.withLock { $0 }
        #expect(requests.contains { $0.method == "GET" && $0.url.contains("/users/test_reader/blocked/users/confirm_block?blocked_id=other_user") })
        #expect(requests.contains { $0.method == "POST" && $0.url.hasSuffix("/users/test_reader/blocked/users") })
        #expect(requests.contains { $0.method == "GET" && $0.url.contains("/users/test_reader/blocked/users/88/confirm_unblock") })
        #expect(requests.contains { $0.method == "POST" && $0.url.hasSuffix("/users/test_reader/blocked/users/88") && $0.body.contains("_method=delete") })
        #expect(requests.contains { $0.method == "GET" && $0.url.contains("/users/test_reader/muted/users/confirm_mute?muted_id=noisy_user") })
        #expect(requests.contains { $0.method == "GET" && $0.url.contains("/users/test_reader/muted/users/99/confirm_unmute") })
    }

    // MARK: - Orphaning Works, Multiple Works & Series

    @Test("Orphans works with work_ids[], series with series_id, and optional pseud_id")
    func orphanWorksAndSeries() async throws {
        let postedBodies = Mutex<[String]>([])

        let session = AO3Session.makeMock { request in
            if request.httpMethod?.uppercased() == "POST" {
                let body = Self.requestBodyString(from: request)
                postedBodies.withLock { $0.append(body) }
                return (Data("<html><body>Orphaning was successful.</body></html>".utf8), Self.httpResponse(for: request, statusCode: 200))
            }
            let csrfHTML = "<html><head><meta name=\"csrf-token\" content=\"orphan-csrf\" /></head><body></body></html>"
            return (Data(csrfHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        client.cachedUsername = "test_author"

        try await client.works.orphan(ids: [101, 202], useDefaultPseud: true, pseudID: 55)
        try await client.series.orphan(id: 303, useDefaultPseud: false)

        let bodies = postedBodies.withLock { $0 }
        #expect(bodies.count == 2)
        #expect(bodies[0].contains("work_ids%5B%5D=101") || bodies[0].contains("work_ids[]=101"))
        #expect(bodies[0].contains("work_ids%5B%5D=202") || bodies[0].contains("work_ids[]=202"))
        #expect(bodies[0].contains("pseud_id=55"))
        #expect(bodies[0].contains("use_default=true"))
        #expect(bodies[1].contains("series_id=303"))
        #expect(bodies[1].contains("use_default=false"))
    }

    // MARK: - AO3PageSequence Lazy Pagination

    @Test("AO3PageSequence fetches lazily and stops immediately on break or maxPages")
    func pageSequenceLazyIterationAndBreak() async throws {
        let requestedPages = Mutex<[Int]>([])

        let session = AO3Session.makeMock { request in
            let pageParam = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?
                .first(where: { $0.name == "page" })?
                .value
            let page = pageParam.flatMap(Int.init) ?? 1
            requestedPages.withLock { $0.append(page) }
            let html = Self.adminPostHTML(id: page, title: "Post \(page)", currentPage: page, totalPages: 3)
            return (html, Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )

        var seenPages: [Int] = []
        for try await page in client.news.pages() {
            seenPages.append(page.value.currentPage)
            break
        }
        #expect(seenPages == [1])
        #expect(requestedPages.withLock { $0 } == [1])

        requestedPages.withLock { $0.removeAll() }
        var cappedPages: [Int] = []
        for try await page in client.news.pages(maxPages: .pages(2), fallbackStrategy: .bypassCache) {
            cappedPages.append(page.value.currentPage)
        }
        #expect(cappedPages == [1, 2])
        #expect(requestedPages.withLock { $0 } == [1, 2])
    }

    // MARK: - bypassAdultBlock 3-of-4 Cookie Sync

    @Test("Syncs bypassAdultBlock and view_adult cookie according to the 3-of-4 matrix")
    func bypassAdultBlockCookieSync() throws {
        let ao3URL = Self.makeURL(host: "archiveofourown.org")
        let session = AO3Session.makeMock { request in
            (Data(), Self.httpResponse(for: request, statusCode: 200))
        }
        let storage = try #require(session.configuration.httpCookieStorage)

        func hasAdultCookie() -> Bool {
            (storage.cookies(for: ao3URL) ?? []).contains { $0.name == "view_adult" }
        }

        // 1. init(bypassAdultBlock: true) does NOT write the cookie.
        let client = AO3Client(session: session, bypassAdultBlock: true, cullRequestsOnOutage: false)
        #expect(client.bypassAdultBlock == true)
        #expect(!hasAdultCookie())

        // 2. setAdultBlockBypassCookie(enabled: true) writes cookie AND keeps flag true.
        client.setAdultBlockBypassCookie(enabled: true)
        #expect(client.bypassAdultBlock == true)
        #expect(hasAdultCookie())

        // 3. Setting bypassAdultBlock = false clears the cookie.
        client.bypassAdultBlock = false
        #expect(client.bypassAdultBlock == false)
        #expect(!hasAdultCookie())

        // 4. Setting bypassAdultBlock = true does NOT write the cookie.
        client.bypassAdultBlock = true
        #expect(client.bypassAdultBlock == true)
        #expect(!hasAdultCookie())

        // 5. init(bypassAdultBlock: false) clears a pre-existing stale cookie.
        client.setAdultBlockBypassCookie(enabled: true)
        #expect(hasAdultCookie())
        let strictClient = AO3Client(session: session, bypassAdultBlock: false, cullRequestsOnOutage: false)
        #expect(strictClient.bypassAdultBlock == false)
        #expect(!hasAdultCookie())
    }

    // MARK: - restrictImagesToAO3Hosts & Default Safety Settings

    @Test("Defaults to bypassAdultBlock=false and restrictImagesToAO3Hosts=true on both initializers and blocks external hosts")
    func restrictImagesToAO3Hosts() async throws {
        let requestCount = Mutex<Int>(0)
        let pngBytes = Data([0x89, 0x50, 0x4E, 0x47])

        let session = AO3Session.makeMock { request in
            requestCount.withLock { $0 += 1 }
            return (pngBytes, Self.httpResponse(for: request, statusCode: 200))
        }

        let client = AO3Client(
            session: session,
            imageStore: AO3ImageStore(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        #expect(client.bypassAdultBlock == false)
        #expect(client.restrictImagesToAO3Hosts == true)

        let convenienceClient = AO3Client(
            session: session,
            userAgent: "TestApp/1.0",
            imageStore: AO3ImageStore(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        #expect(convenienceClient.bypassAdultBlock == false)
        #expect(convenienceClient.restrictImagesToAO3Hosts == true)

        let externalURL = Self.makeURL(host: "example.com", path: "/art.png")
        await #expect(throws: AO3ClientError.invalidURL) {
            _ = try await client.images.data(for: externalURL)
        }
        #expect(requestCount.withLock { $0 } == 0)

        let ao3ImageURL = Self.makeURL(host: "archiveofourown.org", path: "/images/icon.png")
        let data = try await client.images.data(for: ao3ImageURL)
        #expect(data == pngBytes)
        #expect(requestCount.withLock { $0 } == 1)
    }

    // MARK: - AO3Host Mirror Selection & Validation

    @Test("Validates usable AO3Host values and routes GET, POST, headers, cookies, and AO3 images through the active host")
    func ao3HostValidationAndRouting() async throws {
        #expect(AO3Host.usableHosts == [.org, .com, .net, .gay, .transformativeworks])
        #expect(AO3Host.short.canBeUsedAsHost == false)
        #expect(AO3Host.insecure.canBeUsedAsHost == false)

        let capturedHosts = Mutex<[(method: String, host: String, refererHost: String?, origin: String?)]>([])
        let pngBytes = Data([0x89, 0x50, 0x4E, 0x47])

        let session = AO3Session.makeMock { request in
            let method = request.httpMethod?.uppercased() ?? "GET"
            let host = request.url?.host ?? ""
            let refererHost = request.value(forHTTPHeaderField: "Referer").flatMap(URL.init(string:))?.host
            let origin = request.value(forHTTPHeaderField: "Origin")
            capturedHosts.withLock { $0.append((method, host, refererHost, origin)) }

            if request.url?.path.hasSuffix(".png") == true {
                return (pngBytes, Self.httpResponse(for: request, statusCode: 200))
            }
            if method == "POST" {
                return (Data("{}".utf8), Self.httpResponse(for: request, statusCode: 200))
            }
            return (Self.adminPostHTML(id: 1, title: "Mirror Post"), Self.httpResponse(for: request, statusCode: 200))
        }

        // Unsupported host in init falls back to .main
        let fallbackClient = AO3Client(session: session, host: .short, cullRequestsOnOutage: false)
        #expect(fallbackClient.host == .main)

        // Valid mirror host in init routes GET, POST (with Referer/Origin), and AO3-hosted images
        let client = AO3Client(
            session: session,
            host: .gay,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            imageStore: AO3ImageStore(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: false
        )
        #expect(client.host == .gay)

        _ = try await client.news.post(id: 1)
        _ = try await client.kudos.leave(on: .work(id: 123))
        _ = try await client.images.data(for: Self.makeURL(host: "archiveofourown.org", path: "/images/icon.png"))

        // Assigning unsupported hosts via property setter is ignored without changing active host
        client.host = .short
        #expect(client.host == .gay)
        client.host = .insecure
        #expect(client.host == .gay)

        // Throwing setter throws .unsupportedHost for unusable hosts
        #expect(throws: AO3ClientError.unsupportedHost(.short)) {
            try client.setHost(.short)
        }
        #expect(throws: AO3ClientError.unsupportedHost(.insecure)) {
            try client.setHost(.insecure)
        }

        // Switching to another valid mirror clears cached session state and routes subsequent requests there
        client.cachedUsername = "mirror_user"
        try client.setHost(.net)
        #expect(client.host == .net)
        #expect(client.cachedUsername == nil)
        #expect(client.cachedCSRFToken == nil)

        _ = try await client.news.post(id: 2)

        let requests = capturedHosts.withLock { $0 }
        let gayRequests = requests.filter { $0.host == "archiveofourown.gay" }
        #expect(gayRequests.count >= 3)
        #expect(gayRequests.contains { $0.method == "POST" && $0.refererHost == "archiveofourown.gay" && $0.origin == "https://archiveofourown.gay" })
        #expect(requests.last?.host == "archiveofourown.net")
    }
}
