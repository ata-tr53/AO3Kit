//
//  AO3BookmarkParsers.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 16.09.2026.
//

import Foundation
import SwiftSoup

public extension AO3Parser {
    
    // MARK: - Bookmark Previews Parser
    
    static func parseBookmarks(html: String) throws -> [AO3FicBookmark] {
        try parseElements(html: html, selector: "li.bookmark.blurb", transform: parseBookmark)
    }
    
    internal static func parseBookmark(from element: Element) throws -> AO3FicBookmark {
        let idString = try element.attr("id").replacingOccurrences(of: "bookmark_", with: "")
        guard let id = Int(idString) else { throw AO3ClientError.invalidData }
        
        let isDeleted = try !element.select("p.message:contains(deleted)").isEmpty()
        let target: AO3BookmarkedItem
        
        if isDeleted {
            target = .deleted
        } else if element.firstAttr("h4.heading a[href^='/works/']", "href") != nil {
            target = .work(try parseFicPreview(from: element))
        } else if element.firstAttr("h4.heading a[href^='/series/']", "href") != nil {
            target = .series(try parseSeriesPreview(from: element))
        } else if let extHref = element.firstAttr("h4.heading a[href^='/external_works/']", "href"),
                  let extIDString = extHref.components(separatedBy: "/").last,
                  let extID = Int(extIDString) {
            let title = element.firstText("h4.heading a[href^='/external_works/']") ?? "Unknown External Work"
            let authors = parseAuthorLinks(in: element, selector: "h4.heading a[rel=author]")
            let fandoms = element.texts("h5.fandoms a.tag")
            target = .externalWork(id: extID, title: title, authors: authors, fandoms: fandoms)
        } else {
            target = .work(try parseFicPreview(from: element))
        }
        
        let userModule = try element.select("div.user.module.group").first()
        let user = parseAuthorLink(from: try userModule?.select("h5.byline.heading a").first())
            ?? AO3AuthorLink(id: "Unknown", pseudID: "Unknown", displayedName: "Unknown")
        
        let bookmarkDate = DateFormatter.ao3BlurbDateFormatter.date(from: userModule?.firstText("p.datetime") ?? "") ?? Date()
        let notes = extractText(from: try userModule?.select("blockquote.notes").first())
        let (visibility, isRec) = try parseBookmarkFlags(in: element)
        let customTags = userModule?.texts("ul.meta.tags a.tag") ?? []
        let collections = userModule.map { parseCollectionLinks(in: $0, selector: "ul.meta.commas:not(.tags) a, ul.meta.collections a") } ?? []
        
        return AO3FicBookmark(
            id: id,
            target: target,
            user: user,
            tags: customTags,
            bookmarkDate: bookmarkDate,
            visibility: visibility,
            isRec: isRec,
            collections: collections,
            notes: notes
        )
    }
    
    // MARK: - Short Bookmark Previews Parser (Work, Series, External Work)

    /// Parses short bookmark previews (`li.user.short.blurb`) rendered on `/works/:id/bookmarks`,
    /// `/series/:id/bookmarks`, and `/external_works/:id/bookmarks`.
    static func parseBookmarkPreviews(html: String) throws -> [AO3BookmarkPreview] {
        try parseElements(html: html, selector: "li.user.short.blurb") { element in
            let user = parseAuthorLink(from: try element.select("h5.byline.heading a").first())
                ?? AO3AuthorLink(id: "Unknown", pseudID: "Unknown", displayedName: "Unknown")
            
            let bookmarkDate = DateFormatter.ao3BlurbDateFormatter.date(from: element.firstText("p.datetime") ?? "") ?? Date()
            let notes = extractText(from: try element.select("blockquote.userstuff").first())
            let (visibility, isRec) = try parseBookmarkFlags(in: element)
            let collections = parseCollectionLinks(in: element, selector: "h6:contains(Bookmark Collections:) + ul.meta a")
            
            return AO3BookmarkPreview(
                user: user,
                bookmarkDate: bookmarkDate,
                visibility: visibility,
                isRec: isRec,
                collections: collections,
                notes: notes
            )
        }
    }

    @available(*, deprecated, renamed: "parseBookmarkPreviews(html:)")
    static func parseWorkBookmarks(html: String) throws -> [AO3BookmarkPreview] {
        try parseBookmarkPreviews(html: html)
    }
    
    private static func parseBookmarkFlags(in element: Element) throws -> (visibility: AO3BookmarkVisibility, isRec: Bool) {
        var visibility: AO3BookmarkVisibility = .public
        var isRec = false
        for span in try element.select("p.status span").array() {
            let className = try span.className()
            if className.contains("hidden") {
                visibility = .hidden
            } else if className.contains("private") {
                visibility = .private
            } else if className.contains("public") {
                visibility = .public
            }
            if className.contains("rec") {
                isRec = true
            }
        }
        return (visibility, isRec)
    }

    // MARK: - Single Bookmark & Form Context Parsers

    static func parseSingleBookmark(html: String) throws -> AO3FicBookmark {
        let bookmarks = try parseBookmarks(html: html)
        guard let first = bookmarks.first else {
            throw AO3ClientError.noDataFound
        }
        return first
    }

    internal struct AO3BookmarkFormContext: Sendable {
        let csrfToken: String
        let actionPath: String
        let isEditing: Bool
        let pseudMap: [String: Int]
        let defaultPseudID: Int
    }

    internal static func parseBookmarkFormContext(from html: String) throws -> AO3BookmarkFormContext {
        let csrfToken = try parseCSRFToken(from: html)

        return try withDocument(html: html) { doc in
            guard let form = try doc.select("form#bookmark-form, form.new_bookmark, form.edit_bookmark, form[action*='/bookmarks']").first(),
                  let actionPath = try? form.attr("action"),
                  !actionPath.isEmpty else {
                throw AO3ClientError.invalidData
            }

            let methodInput = form.firstAttr("input[name='_method']", "value")?.lowercased()
            let isEditing = methodInput == "patch" || methodInput == "put"

            var pseudMap: [String: Int] = [:]
            var defaultPseudID: Int? = nil

            let options = try form.select("select[name='bookmark[pseud_id]'] option").array()
            for option in options {
                let name = (try? option.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
                if let id = Int((try? option.attr("value")) ?? "") {
                    pseudMap[name] = id
                    if option.hasAttr("selected") || defaultPseudID == nil {
                        defaultPseudID = id
                    }
                }
            }

            if defaultPseudID == nil,
               let hiddenVal = form.firstAttr("input[name='bookmark[pseud_id]']", "value"),
               let hiddenID = Int(hiddenVal) {
                defaultPseudID = hiddenID
            }

            guard let resolvedDefaultPseudID = defaultPseudID else {
                throw AO3ClientError.pseudNotFound
            }

            return AO3BookmarkFormContext(
                csrfToken: csrfToken,
                actionPath: actionPath,
                isEditing: isEditing,
                pseudMap: pseudMap,
                defaultPseudID: resolvedDefaultPseudID
            )
        }
    }

    internal static func parseBookmarkIDFromResponse(html: String) throws -> Int? {
        try withDocument(html: html) { doc in
            if let blurb = try doc.select("li.bookmark.blurb[id^='bookmark_']").first() {
                let rawID = (try? blurb.attr("id").replacingOccurrences(of: "bookmark_", with: "")) ?? ""
                if let id = Int(rawID) { return id }
            }
            let selectors = [
                "link[rel='canonical'][href*='/bookmarks/']",
                "a[href^='/bookmarks/'][href$='/edit']",
                "form[action^='/bookmarks/']"
            ]
            for selector in selectors {
                if let el = try doc.select(selector).first() {
                    let raw = (try? el.attr("href")).flatMap { $0.isEmpty ? nil : $0 }
                        ?? (try? el.attr("action")) ?? ""
                    let parts = raw.split(separator: "/")
                    if let idx = parts.firstIndex(of: "bookmarks"), idx + 1 < parts.count,
                       let id = Int(parts[idx + 1]) {
                        return id
                    }
                }
            }
            return nil
        }
    }
}
