//
//  StatusMonitorTests.swift
//  AO3KitTests
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import AO3Kit

@Suite("AO3StatusMonitor Session & User-Agent", .serialized)
struct StatusMonitorTests {

    private static func makeURL(host: String, path: String = "/") -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        return components.url!
    }

    private static func httpResponse(
        for request: URLRequest,
        statusCode: Int = 200
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url ?? makeURL(host: "www.otwstatus.org"),
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
    }

    @Test("client.status uses the client's session and User-Agent and drives outage culling")
    func statusMonitorUsesClientSessionAndUserAgent() async throws {
        let capturedUserAgents = Mutex<[String: String]>([:])
        let ao3RequestCount = Mutex<Int>(0)

        let atomFeedXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <title>OTW Status</title>
          <entry>
            <id>tag:otwstatus.org,2026:Incident/1</id>
            <title>Archive of Our Own Outage</title>
            <updated>2026-12-10T20:00:00Z</updated>
            <content type="html">&lt;p&gt;&lt;strong&gt;Investigating&lt;/strong&gt; - Service outage.&lt;/p&gt;</content>
          </entry>
        </feed>
        """
        let statusPageHTML = "<html><body><div class=\"page-status status-critical\"><span class=\"status\">Major System Outage</span></div></body></html>"

        let session = AO3Session.makeMock { request in
            let host = request.url?.host ?? ""
            let path = request.url?.path ?? ""
            if let ua = request.value(forHTTPHeaderField: "User-Agent") {
                capturedUserAgents.withLock { $0["\(host)\(path)"] = ua }
            }
            if host == "www.otwstatus.org" {
                if path == "/history.atom" {
                    return (Data(atomFeedXML.utf8), Self.httpResponse(for: request, statusCode: 200))
                }
                return (Data(statusPageHTML.utf8), Self.httpResponse(for: request, statusCode: 200))
            }
            ao3RequestCount.withLock { $0 += 1 }
            return (Data("<html><body>Should Be Culled</body></html>".utf8), Self.httpResponse(for: request, statusCode: 200))
        }

        let customUA = "StatusTestApp/2.0"
        let client = AO3Client(
            session: session,
            userAgent: customUA,
            cache: AO3Cache(storageStrategy: .memoryOnly),
            cullRequestsOnOutage: true
        )

        let status = try await client.status.currentStatus(forceRefresh: true)
        #expect(!status.isOperational)

        let userAgents = capturedUserAgents.withLock { $0 }
        #expect(userAgents["www.otwstatus.org/history.atom"] == customUA)
        #expect(userAgents["www.otwstatus.org"] == customUA)

        // Outage culling should use client.status and fail fast before hitting AO3.
        await #expect(throws: AO3ClientError.systemOutage) {
            _ = try await client.news.post(id: 1)
        }
        #expect(ao3RequestCount.withLock { $0 } == 0)

        // Reset shared rate-limiter operational status so subsequent tests aren't slowed down.
        await AO3RateLimiter.shared.updateStatus(.operational)
    }
}
