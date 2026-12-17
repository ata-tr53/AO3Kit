//
//  URLDissectionTests.swift
//  AO3KitTests
//

import Foundation
import Testing
@testable import AO3Kit

@Suite("URL Recognition & Endpoint Dissection")
struct URLDissectionTests {

    private func makeURL(host: String, path: String = "/works/12345") throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        return try #require(components.url)
    }

    @Test("Recognizes all official AO3 mirror hosts and case variations")
    func recognizesOfficialMirrors() throws {
        for host in AO3Host.allCases.map(\.rawValue) {
            let url = try makeURL(host: host)
            #expect(AO3Client.isAO3(url: url), "Expected \(host) to be recognized")
            #expect(url.isAO3)

            let upper = try makeURL(host: host.uppercased())
            #expect(AO3Client.isAO3(url: upper))
        }
    }

    @Test("Recognizes valid subdomains of AO3 hosts")
    func recognizesSubdomains() throws {
        for baseHost in AO3Host.allCases.map(\.rawValue) {
            let url = try makeURL(host: "sub.\(baseHost)")
            #expect(AO3Client.isAO3(url: url))
        }
    }

    @Test("Rejects non-matching hosts and suffix collisions")
    func rejectsInvalidHosts() throws {
        let primary = "archiveofourown.org"
        let invalidHosts = [
            "prefix" + primary,
            primary + ".example.com",
            "example.com",
            "test.example.org",
        ]
        for host in invalidHosts {
            let url = try makeURL(host: host)
            #expect(!AO3Client.isAO3(url: url))
            #expect(AO3Client.dissect(url: url) == .notAO3)
        }
    }

    @Test("Round-trips core AO3 endpoints")
    func roundTripsCoreEndpoints() throws {
        let endpoints: [AO3Endpoint] = [
            .work(id: 123456, route: .main),
            .work(id: 123456, route: .navigate),
            .work(id: 123456, route: .kudos),
            .chapter(id: 654321, route: .main),
            .user(username: "author_one", route: .profile),
            .user(username: "author_one", route: .works),
            .user(username: "author_one", route: .bookmarks),
            .collection(name: "yuletide2026", route: .main),
            .collection(name: "yuletide2026", route: .works),
            .series(id: 9876, route: .main),
            .tag(name: "Fluff", route: .works),
            .tag(name: "Fluff", route: .comments),
            .news(id: 42, route: .main),
            .news(id: 42, route: .kudos),
            .news(id: 42, route: .comments),
            .home,
        ]

        for endpoint in endpoints {
            let url = try #require(endpoint.url())
            let dissected = AO3Client.dissect(url: url)
            #expect(dissected == endpoint, "Failed round-trip for \(endpoint) via \(url)")
        }
    }

    @Test("Builds expected endpoints for all AO3CommentTarget and AO3KudosTarget cases")
    func commentAndKudosTargetEndpoints() throws {
        let workTarget = AO3CommentTarget.work(id: 10)
        #expect(workTarget.commentsEndpoint.url()?.path == "/works/10/comments")
        #expect(workTarget.postCommentEndpoint.url()?.path == "/works/10/comments")

        let chapterTarget = AO3CommentTarget.chapter(id: 20)
        #expect(chapterTarget.commentsEndpoint.url()?.path == "/chapters/20/comments")
        #expect(chapterTarget.postCommentEndpoint.url()?.path == "/chapters/20/comments")

        let postTarget = AO3CommentTarget.adminPost(id: 30)
        let postCommentsURL = try #require(postTarget.commentsEndpoint.url())
        #expect(postCommentsURL.path == "/admin_posts/30/comments")
        #expect(URLComponents(url: postCommentsURL, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "show_comments", value: "true")) == true)
        #expect(postTarget.postCommentEndpoint.url()?.path == "/admin_posts/30/comments")

        let workChapterComments = AO3Endpoint.work(id: 10, route: .chapters(.comments(chapterID: 20, action: .index)))
        let workChapterCommentsURL = try #require(workChapterComments.url())
        #expect(workChapterCommentsURL.path == "/works/10/chapters/20/comments")
        #expect(URLComponents(url: workChapterCommentsURL, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "show_comments", value: "true")) == true)
        #expect(AO3Client.dissect(url: workChapterCommentsURL) == workChapterComments)

        var adminPostComponents = URLComponents()
        adminPostComponents.scheme = "https"
        adminPostComponents.host = AO3Host.main.rawValue
        adminPostComponents.path = "/admin_posts/30"
        adminPostComponents.queryItems = [URLQueryItem(name: "show_comments", value: "true")]
        let adminPostShowCommentsURL = try #require(adminPostComponents.url)
        #expect(AO3Client.dissect(url: adminPostShowCommentsURL) == .news(id: 30, route: .comments(.index)))

        var workChapterComponents = URLComponents()
        workChapterComponents.scheme = "https"
        workChapterComponents.host = AO3Host.main.rawValue
        workChapterComponents.path = "/works/10/chapters/20"
        workChapterComponents.queryItems = [URLQueryItem(name: "show_comments", value: "true")]
        let workChapterShowCommentsURL = try #require(workChapterComponents.url)
        #expect(AO3Client.dissect(url: workChapterShowCommentsURL) == workChapterComments)

        let commentTarget = AO3CommentTarget.comment(id: 40)
        #expect(commentTarget.commentsEndpoint.url()?.path == "/comments/40")
        #expect(commentTarget.postCommentEndpoint.url()?.path == "/comments/40/comments")

        let tagTarget = AO3CommentTarget.tag(name: "A/B")
        #expect(tagTarget.commentsEndpoint.url()?.path == "/tags/A*s*B/comments")
        #expect(tagTarget.postCommentEndpoint.url()?.path == "/tags/A*s*B/comments")

        let workKudos = AO3KudosTarget.work(id: 10)
        #expect(workKudos.kudosEndpoint.url()?.path == "/works/10/kudos")
        #expect(workKudos.commentableType == "Work")

        let postKudos = AO3KudosTarget.adminPost(id: 30)
        #expect(postKudos.kudosEndpoint.url()?.path == "/admin_posts/30/kudos")
        #expect(postKudos.commentableType == "AdminPost")
    }

    @Test("Encodes and decodes AO3 special tag characters (*s*, *a*, *d*, *q*)")
    func encodesAndDecodesSpecialTagCharacters() throws {
        let tagName = "A/B & C.D?E"
        let endpoint = AO3Endpoint.tag(name: tagName, route: .works)
        let url = try #require(endpoint.url())

        #expect(url.path.contains("*s*"))
        #expect(url.path.contains("*a*"))
        #expect(url.path.contains("*d*"))
        #expect(url.path.contains("*q*"))

        let dissected = AO3Client.dissect(url: url)
        #expect(dissected == endpoint)
    }

    @Test("Appends view_adult and page query parameters when requested")
    func appendsQueryParameters() throws {
        let endpoint = AO3Endpoint.work(id: 777, route: .main)
        let url = try #require(endpoint.url(page: 3, bypassAdultBlock: true))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = components.queryItems ?? []

        #expect(items.contains(URLQueryItem(name: "view_adult", value: "true")))
        #expect(items.contains(URLQueryItem(name: "page", value: "3")))
    }

    @Test("Omits page=1 query parameter on first page")
    func omitsPageOneQueryParameter() throws {
        let endpoint = AO3Endpoint.tag(name: "Fluff", route: .works)
        let url = try #require(endpoint.url(page: 1, bypassAdultBlock: false))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = components.queryItems ?? []

        #expect(!items.contains(where: { $0.name == "page" }))
        #expect(!items.contains(where: { $0.name == "view_adult" }))
    }

    @Test("Dissects mirror-host URLs identically to archiveofourown.org")
    func dissectsMirrorHostURLs() throws {
        for host in AO3Host.allCases.map(\.rawValue) {
            let mirrorURL = try makeURL(host: host, path: "/works/424242")
            #expect(AO3Client.dissect(url: mirrorURL) == .work(id: 424242, route: .main))
        }
    }
}
