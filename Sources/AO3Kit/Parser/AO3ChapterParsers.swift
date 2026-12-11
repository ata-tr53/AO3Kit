//
//  AO3ChapterParsers.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 16.09.2026.
//

import Foundation
import SwiftSoup

public extension AO3Parser {
    
    // MARK: Chapter Content
    
    static func parseChapter(html: String, chapterLink: AO3ChapterLink) async throws -> AO3Chapter {
        try withDocument(html: html) { doc in
            let cleanTitle = cleanChapterTitle(
                doc.firstText("div.chapter.preface.group h3.title"),
                fallbackIndex: chapterLink.index
            )
            
            let summary = extractText(from: try doc.select("div#summary blockquote.userstuff").first())
            let notes = extractText(from: try doc.select("div#notes blockquote.userstuff").first())
            let endNotes = extractText(from: try doc.select("div.end.notes.module[id^='chapter_'] blockquote.userstuff, div.chapter div.end.notes blockquote.userstuff, div#work_endnotes blockquote.userstuff").first())
            
            var authors = parseAuthorLinks(in: doc, selector: "div.chapter.preface.group h4.heading.byline a[rel=author], div.chapter.preface.group h3.byline.heading a[rel=author]")
            if authors.isEmpty {
                authors = parseAuthorLinks(in: doc, selector: "h3.byline.heading a[rel=author]")
            }
            
            let contentElement = try doc.select("div.userstuff[role=article]").first()
                              ?? doc.select("div#chapters div.userstuff").first()
            try contentElement?.select("h3.landmark.heading").remove()
            
            return AO3Chapter(
                id: chapterLink.id,
                index: chapterLink.index,
                title: cleanTitle,
                summary: summary,
                notes: notes,
                endNotes: endNotes,
                authors: authors,
                publicationDate: chapterLink.releaseDate,
                content: try contentElement?.html() ?? ""
            )
        }
    }
    
    // MARK: - Navigate Endpoint Parser
    
    internal static func parseChaptersNavigate(html: String, workID: Int? = nil) -> [AO3ChapterLink] {
        (try? withDocument(html: html) { doc in
            let chapterElements = try doc.select("ol.chapter.index.group li").array()
            
            return chapterElements.enumerated().compactMap { index, element in
                guard let href = element.firstAttr("a", "href"),
                      let chapterIDString = href.components(separatedBy: "/").last,
                      let chapterID = Int(chapterIDString) else {
                    return nil
                }
                
                let cleanTitle = cleanChapterTitle(element.firstText("a"), fallbackIndex: index + 1)
                let cleanDateString = element.firstText("span.datetime")?.trimmingCharacters(in: CharacterSet(charactersIn: "() \n")) ?? ""
                let releaseDate = DateFormatter.ao3DateFormatter.date(from: cleanDateString)
                
                return AO3ChapterLink(
                    id: chapterID,
                    index: index + 1,
                    name: cleanTitle,
                    releaseDate: releaseDate,
                    workID: workID
                )
            }
        }) ?? []
    }
    
    // MARK: - Comments Parser
    
    static func parseComments(html: String) throws -> [AO3CommentThread] {
        try withDocument(html: html) { doc in
            guard let root = try doc.select("ol.thread").first() else { return [] }
            let fallbackParent = parsePageLevelCommentParent(from: doc)
            return try parseCommentThread(root, fallbackParent: fallbackParent)
        }
    }
    
    private static func parseCommentThread(
        _ ol: Element,
        fallbackParent: AO3CommentParent?
    ) throws -> [AO3CommentThread] {
        let listItems = try ol.select("> li.comment").array()
        
        return try listItems.map { li in
            let comment = try parseSingleComment(li, fallbackParent: fallbackParent)
            var replies: [AO3CommentThread] = []
            
            if let nestedOl = try li.select("> ol.thread").first() {
                replies = try parseCommentThread(nestedOl, fallbackParent: fallbackParent)
            } else if let sibling = try li.nextElementSibling(),
                      let nestedOl = try sibling.select("> ol.thread").first() {
                replies = try parseCommentThread(nestedOl, fallbackParent: fallbackParent)
            }
            
            return AO3CommentThread(
                id: comment.id,
                rootComment: comment,
                replies: replies.isEmpty ? nil : replies
            )
        }
    }
    
    private static func parseSingleComment(
        _ li: Element,
        fallbackParent: AO3CommentParent?
    ) throws -> AO3Comment {
        let id = Int(try li.attr("id").replacingOccurrences(of: "comment_", with: "")) ?? 0
        let isDeleted = (try? li.select("blockquote.userstuff").isEmpty()) ?? true
        let profilePicture = parseImage(from: try li.select("div.icon img.icon").first())
        
        var user: AO3CommenterType? = nil
        let heading = try li.select("h4.heading.byline").first()
        
        if let author = parseAuthorLink(from: try heading?.select("> a").first(), profilePicture: profilePicture) {
            user = .registered(link: author)
        } else if let guestName = heading?.firstText("> span") {
            user = .guest(name: guestName)
        }
        
        var parsedAO3UserID: Int? = nil
        let classAttr = try li.attr("class")
        if let match = classAttr.range(of: #"user-(\d+)"#, options: .regularExpression) {
            parsedAO3UserID = Int(classAttr[match].dropFirst(5))
        }
        
        let postedDate = try parseCommentDate(from: try li.select("span.posted.datetime").first())
        let lastEdited = try li.select("p.edited.datetime").first().map { try parseCommentDate(from: $0) }
        let contentHTML = isDeleted ? "" : (try li.select("blockquote.userstuff").html())
        
        let parsedParent = (try? li.select("span.parent a").first()).flatMap(parseCommentParent(from:)) ?? fallbackParent
        
        return AO3Comment(
            id: id,
            user: user,
            ao3userID: parsedAO3UserID,
            postDate: postedDate,
            lastEdited: lastEdited,
            contentHTML: contentHTML,
            parent: parsedParent,
            isDeleted: isDeleted
        )
    }

    private static func parsePageLevelCommentParent(from doc: Document) -> AO3CommentParent? {
        guard let heading = try? doc.select("#main > h3.heading, h3.heading").first(),
              let anchor = try? heading.select("a").first() else {
            return nil
        }
        return parseCommentParent(from: anchor)
    }

    private static func parseCommentParent(from anchor: Element) -> AO3CommentParent? {
        guard let href = try? anchor.attr("href"), !href.isEmpty else { return nil }
        let name = (try? anchor.text())?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // Strip scheme/host if absolute, and drop query/fragment before inspecting path segments.
        let pathOnly: String
        if let url = URL(string: href), !url.path.isEmpty {
            pathOnly = url.path
        } else {
            pathOnly = href.split(separator: "?").first.map(String.init) ?? href
        }
        let segments = pathOnly.split(separator: "/").map(String.init)

        if segments.count >= 4, segments[0] == "works", segments[2] == "chapters",
           let chapterID = Int(segments[3]) {
            let workID = Int(segments[1])
            let index = name.range(of: #"\d+"#, options: .regularExpression).flatMap { Int(name[$0]) } ?? 0
            return .chapter(AO3ChapterLink(
                id: chapterID,
                index: index,
                name: name,
                releaseDate: nil,
                workID: workID
            ))
        }

        if segments.count >= 2, segments[0] == "chapters",
           let chapterID = Int(segments[1]) {
            let index = name.range(of: #"\d+"#, options: .regularExpression).flatMap { Int(name[$0]) } ?? 0
            return .chapter(AO3ChapterLink(
                id: chapterID,
                index: index,
                name: name,
                releaseDate: nil,
                workID: nil
            ))
        }

        if segments.count >= 2, segments[0] == "works",
           let workID = Int(segments[1]) {
            return .work(id: workID, title: name)
        }

        if segments.count >= 2, segments[0] == "admin_posts",
           let postID = Int(segments[1]) {
            return .adminPost(id: postID, title: name)
        }

        if segments.count >= 2, segments[0] == "tags" {
            let decodedSlug = (segments[1].removingPercentEncoding ?? segments[1]).ao3TagDecoded
            let tagName = name.isEmpty ? decodedSlug : name
            return .tag(name: tagName)
        }

        return nil
    }
    
    private static func parseCommentDate(from container: Element?) throws -> Date {
        guard let container else { return Date() }
        
        let day = container.firstText("abbr.day") ?? container.firstAttr("abbr.day", "title") ?? ""
        let dateNum = container.firstText("span.date") ?? ""
        let month = container.firstText("abbr.month") ?? container.firstAttr("abbr.month", "title") ?? ""
        let year = container.firstText("span.year") ?? ""
        let time = container.firstText("span.time") ?? ""
        let tz = container.firstText("abbr.timezone") ?? ""
        
        let full = "\(day) \(dateNum) \(month) \(year) \(time) \(tz)"
        return DateFormatter.ao3CommentDateFormatter.date(from: full) ?? Date()
    }

    internal static func parseCommentIDFromResponse(html: String) throws -> Int? {
        try withDocument(html: html) { doc in
            if let commentEl = try doc.select("li.comment[id^='comment_']").last() {
                let rawID = (try? commentEl.attr("id").replacingOccurrences(of: "comment_", with: "")) ?? ""
                if let id = Int(rawID) { return id }
            }
            let selectors = [
                "link[rel='canonical'][href*='/comments/']",
                "a[href^='/comments/'][href$='/edit']",
                "a[href*='#comment_']"
            ]
            for selector in selectors {
                if let el = try doc.select(selector).first(),
                   let href = try? el.attr("href") {
                    if let hashRange = href.range(of: "#comment_") {
                        let digits = href[hashRange.upperBound...].prefix(while: \.isNumber)
                        if let id = Int(digits) { return id }
                    }
                    let parts = href.split(separator: "/")
                    if let idx = parts.firstIndex(of: "comments"), idx + 1 < parts.count,
                       let id = Int(parts[idx + 1]) {
                        return id
                    }
                }
            }
            return nil
        }
    }
}
