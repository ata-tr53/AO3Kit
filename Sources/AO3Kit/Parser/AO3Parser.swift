//
//  AO3Parser.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 13.09.2026.
//

import SwiftSoup
import Foundation
#if canImport(OSLog)
import OSLog
#endif

public enum AO3Parser {
    
    /// Parses an HTML string into a SwiftSoup Document, runs `body`, and guarantees `doc.empty()` (wrapped in an autoreleasepool on Apple platforms).
    internal static func withDocument<T>(html: String, _ body: (Document) throws -> T) throws -> T {
        #if canImport(ObjectiveC)
        try autoreleasepool {
            let doc = try SwiftSoup.parse(html)
            defer { doc.empty() }
            return try body(doc)
        }
        #else
        let doc = try SwiftSoup.parse(html)
        defer { doc.empty() }
        return try body(doc)
        #endif
    }
    
    /// Selects all matching elements in `html` and maps each element with `transform`, guarding against silent total parse failures.
    internal static func parseElements<T>(
        html: String,
        selector: String,
        transform: (Element) throws -> T?
    ) throws -> [T] {
        try withDocument(html: html) { doc in
            let matched = try doc.select(selector).array()
            if matched.isEmpty {
                if try doc.select("#main").isEmpty() {
                    throw AO3ClientError.invalidData
                }
                return []
            }
            let results = matched.compactMap { element in
                try? transform(element)
            }
            if results.isEmpty {
                Logger.parser.error("All \(matched.count) matched elements failed to parse for selector '\(selector)'")
                throw AO3ClientError.invalidData
            }
            if results.count < matched.count {
                Logger.parser.warning("Dropped \(matched.count - results.count) of \(matched.count) items for selector '\(selector)'")
            }
            return results
        }
    }
    
    // MARK: Shared Component Extractors
    
    internal static func parseImage(from imgElement: Element?) -> AO3Image? {
        guard let imgElement,
              let src = try? imgElement.attr("src"),
              !src.isEmpty else { return nil }
        
        let alt = (try? imgElement.attr("alt")) ?? ""
        let fullURL: String
        if src.hasPrefix("http://") || src.hasPrefix("https://") {
            fullURL = src
        } else if src.hasPrefix("//") {
            fullURL = "https:\(src)"
        } else {
            fullURL = "https://archiveofourown.org\(src)"
        }
        return AO3Image(description: alt.isEmpty ? nil : alt, source: fullURL)
    }
    
    static func parseAuthorLink(from linkElement: Element?, profilePicture: AO3Image? = nil) -> AO3AuthorLink? {
        guard let linkElement,
              let href = try? linkElement.attr("href"),
              let name = try? linkElement.text(),
              !name.isEmpty else { return nil }
        
        let path: String
        if let parsedURL = URL(string: href, relativeTo: URL(string: "https://archiveofourown.org")) {
            path = parsedURL.path
        } else {
            path = href
        }
        let components = path.split(separator: "/").map(String.init)
        guard components.count >= 2, components[0] == "users" else { return nil }
        
        let userID = components[1].removingPercentEncoding ?? components[1]
        let pseudID = (components.count >= 4 && components[2] == "pseuds")
            ? (components[3].removingPercentEncoding ?? components[3])
            : userID
        
        return AO3AuthorLink(
            id: userID,
            pseudID: pseudID,
            displayedName: name,
            profilePicture: profilePicture
        )
    }
    
    static func parseAuthorLinks(in container: Element, selector: String = "a[rel=author]") -> [AO3AuthorLink] {
        guard let elements = try? container.select(selector).array() else { return [] }
        return elements.compactMap { parseAuthorLink(from: $0) }
    }
    
    static func parseCollectionLinks(in container: Element, selector: String) -> [AO3CollectionLink] {
        guard let elements = try? container.select(selector).array() else { return [] }
        return elements.compactMap { el in
            guard let href = try? el.attr("href"),
                  let rawID = href.components(separatedBy: "/").last,
                  !rawID.isEmpty,
                  let name = try? el.text() else { return nil }
            return AO3CollectionLink(id: rawID.removingPercentEncoding ?? rawID, displayName: name)
        }
    }
    
    static func parseSeriesLinks(in container: Element, selector: String) -> [AO3SeriesLink] {
        guard let elements = try? container.select(selector).array() else { return [] }
        return elements.compactMap { el in
            guard let href = try? el.attr("href"),
                  let idString = href.components(separatedBy: "/").last,
                  let seriesID = Int(idString),
                  let name = try? el.text() else { return nil }
            
            var partIndex: Int? = nil
            if let parentFullText = try? el.parent()?.text(),
               let matchRange = parentFullText.range(of: #"Part\s+(\d+)\s+of"#, options: .regularExpression) {
                let matched = parentFullText[matchRange]
                if let digitsRange = matched.range(of: #"\d+"#, options: .regularExpression) {
                    partIndex = Int(matched[digitsRange])
                }
            }
            if partIndex == nil {
                let ownText = el.parent()?.ownText() ?? ""
                let fallback = ownText.components(separatedBy: .whitespaces).compactMap(Int.init).first ?? 0
                if fallback > 0 { partIndex = fallback }
            }
            return AO3SeriesLink(id: seriesID, name: name, partIndex: partIndex)
        }
    }
    
    static func cleanChapterTitle(_ rawTitle: String?, fallbackIndex: Int) -> String {
        guard var title = rawTitle else { return "Chapter \(fallbackIndex)" }
        if let range = title.range(of: #"^(Chapter \d+:?|\d+\.)\s*"#, options: .regularExpression) {
            title.removeSubrange(range)
        }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Chapter \(fallbackIndex)" : trimmed
    }
    
    // MARK: - Pagination Parser
    
    internal static func parsePagination(html: String) throws -> (currentPage: Int, totalPages: Int) {
        guard html.contains("pagination") else {
            return (1, 1)
        }
        let targetHTML: String
        if let olStart = html.range(of: #"<ol[^>]*class="[^"]*\bpagination\b[^"]*"[^>]*>"#, options: .regularExpression),
           let olEnd = html.range(of: "</ol>", range: olStart.upperBound..<html.endIndex) {
            targetHTML = String(html[olStart.lowerBound..<olEnd.upperBound])
        } else {
            targetHTML = html
        }
        return try withDocument(html: targetHTML) { doc in
            guard let paginationList = try doc.select("ol.pagination").first() else {
                return (1, 1)
            }
            
            let currentPage = paginationList.firstInt(".current") ?? 1
            let pageNumbers = paginationList.texts("li a[href*='page=']").compactMap(Int.init)
            let maxPage = max(currentPage, pageNumbers.max() ?? currentPage)
            
            return (currentPage, maxPage)
        }
    }
    
    
    // MARK: - HTML Extraction Helpers
    
    private static let lineBreakSentinel = "\u{E000}"

    internal static func extractText(from element: Element?) -> String? {
        guard let element = element else { return nil }
        let workingElement = (element.copy() as? Element) ?? element
        if let lineBreaks = try? workingElement.select("br").array() {
            for br in lineBreaks {
                try? br.replaceWith(TextNode(Self.lineBreakSentinel, ""))
            }
        }
        
        let normalizeLineBreaks: (String) -> String = { raw in
            raw
                .components(separatedBy: Self.lineBreakSentinel)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        let paragraphs = (try? workingElement.select("p").array().compactMap { paragraph -> String? in
            guard let text = try? paragraph.text() else { return nil }
            let cleaned = normalizeLineBreaks(text)
            return cleaned.isEmpty ? nil : cleaned
        }) ?? []
        if !paragraphs.isEmpty {
            return paragraphs.joined(separator: "\n\n")
        }
        
        let listItems = (try? workingElement.select("li").array().compactMap { item -> String? in
            guard let text = try? item.text() else { return nil }
            let cleaned = normalizeLineBreaks(text)
            return cleaned.isEmpty ? nil : cleaned
        }) ?? []
        if !listItems.isEmpty {
            return listItems.joined(separator: "\n")
        }
        
        guard let rawText = try? workingElement.text() else { return nil }
        let cleaned = normalizeLineBreaks(rawText)
        return cleaned.isEmpty ? nil : cleaned
    }
    
    internal static func parseInt(_ string: String?) -> Int? {
        guard let string = string else { return nil }
        let cleaned = string.replacingOccurrences(of: ",", with: "")
        return Int(cleaned)
    }
    
    // MARK: - Enum Mapping Helpers
    
    internal static func mapContentRating(_ text: String) -> AO3ContentRating {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "general audiences": return .generalAudiences
        case "teen and up audiences": return .teenAndUpAudiences
        case "mature": return .mature
        case "explicit": return .explicit
        case "not rated", "": return .notGiven
        default:
            Logger.parser.warning("Unrecognized content rating: \(text)")
            return .notGiven
        }
    }
    
    internal static func mapRelationshipCategory(_ text: String) -> AO3RelationshipCategory? {
        switch text {
        case "F/F": return .fxf
        case "F/M": return .fxm
        case "Gen": return .gen
        case "M/M": return .mxm
        case "Multi": return .multi
        case "Other": return .other
        default: return nil
        }
    }
    
    internal static func mapContentWarning(_ text: String) -> AO3ContentWarning? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "graphic depictions of violence": return .graphic
        case "major character death": return .majorDeath
        case "rape/non-con": return .nonCon
        case "underage sex", "underage": return .underage
        case "creator chose not to use archive warnings",
             "choose not to use archive warnings": return .noArchiveWarnings
        case "no archive warnings apply": return .noWarningsApply
        default:
            if !normalized.isEmpty {
                Logger.parser.error("Unrecognized archive warning: \(text)")
            }
            return nil
        }
    }
    
    // MARK: - Work Skin Extraction
    
    static func extractWorkSkinCSS(from doc: Document) -> String? {
        do {
            let styles = try doc.select("style").array()
            let workSkinBlocks = styles.map { $0.data() }.filter { $0.contains("#workskin") }
            return workSkinBlocks.isEmpty ? nil : workSkinBlocks.joined(separator: "\n")
        } catch {
            Logger.parser.error("⚠️ Failed to extract work skin CSS: \(error)")
        }
        return nil
    }
    
    // MARK: - Extract Chapters
    
    internal static func extractChapters(from html: String, forWorkID workID: Int) -> [(id: Int, title: String)] {
        (try? withDocument(html: html) { doc in
            var chapters: [(id: Int, title: String)] = []
            
            if let chapterSelect = try doc.select("select#selected_id, select[name='selected_id']").first() {
                let options = try chapterSelect.select("option").array()
                for (index, option) in options.enumerated() {
                    if let chapterID = Int(try option.attr("value")) {
                        let title = cleanChapterTitle(try option.text(), fallbackIndex: index + 1)
                        chapters.append((id: chapterID, title: title))
                    }
                }
            }
            
            if chapters.isEmpty,
               let regex = try? NSRegularExpression(pattern: "/works/\(workID)/chapters/(\\d+)") {
                let nsRange = NSRange(html.startIndex..., in: html)
                var seen: Set<Int> = []
                for match in regex.matches(in: html, range: nsRange) {
                    guard let range = Range(match.range(at: 1), in: html),
                          let chapterID = Int(html[range]),
                          seen.insert(chapterID).inserted else { continue }
                    chapters.append((id: chapterID, title: "Chapter \(chapters.count + 1)"))
                }
            }
            
            return chapters
        }) ?? []
    }
    
    // MARK: - CSRF Token Parser
    
    public static func parseCSRFToken(from html: String) throws -> String {
        if let token = extractCSRFTokenFast(from: html) {
            return token
        }
        return try withDocument(html: html) { doc in
            guard let token = doc.firstAttr("meta[name=csrf-token]", "content") else {
                throw AO3ClientError.invalidData
            }
            return token
        }
    }
    
    internal static func extractCSRFTokenFast(from html: String) -> String? {
        let headEnd = html.range(of: "</head>", options: .caseInsensitive)?.lowerBound ?? html.endIndex
        let headSlice = html[..<headEnd]
        
        guard let metaRange = headSlice.range(of: #"name="csrf-token""#),
              let lineStart = headSlice[..<metaRange.lowerBound].range(of: "<meta", options: .backwards)?.lowerBound,
              let tagEnd = headSlice[metaRange.upperBound...].range(of: ">")?.upperBound else {
            return nil
        }
        
        let metaTag = headSlice[lineStart..<tagEnd]
        guard let contentStart = metaTag.range(of: #"content=""#)?.upperBound,
              let contentEnd = metaTag[contentStart...].firstIndex(of: "\"") else {
            return nil
        }
        
        let token = String(metaTag[contentStart..<contentEnd])
        return token.isEmpty ? nil : token
    }
    
    //MARK: - Logged In User Fast Parser
    
    internal static let reservedUserSegments: Set<String> = ["login", "logout", "sign_up", "password", "auth"]

    /// Scans the top of an AO3 HTML document for the logged-in username inside `#greeting` without building a DOM tree.
    internal static func extractCurrentUsernameFast(from html: String) -> String? {
        guard let greetingRange = html.range(of: #"id="greeting""#) else {
            return nil
        }
        
        let searchEnd = html.index(greetingRange.upperBound, offsetBy: 1500, limitedBy: html.endIndex) ?? html.endIndex
        let greetingSlice = html[greetingRange.upperBound..<searchEnd]
        
        guard let hrefStart = greetingSlice.range(of: #"href="/users/"#)?.upperBound,
              let hrefEnd = greetingSlice[hrefStart...].firstIndex(where: { $0 == "\"" || $0 == "/" || $0 == "?" }) else {
            return nil
        }
        
        let rawUsername = String(greetingSlice[hrefStart..<hrefEnd])
        let decoded = rawUsername.removingPercentEncoding ?? rawUsername
        guard !decoded.isEmpty, !Self.reservedUserSegments.contains(decoded.lowercased()) else {
            return nil
        }
        return decoded
    }

}



internal extension Element {
    /// Returns the trimmed text of the first element matching `selector`, or `nil` if not found/empty.
    func firstText(_ selector: String) -> String? {
        guard let text = try? select(selector).first()?.text().trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return text
    }
    
    /// Returns the text of all elements matching `selector`.
    func texts(_ selector: String) -> [String] {
        (try? select(selector).array().compactMap { try? $0.text() }) ?? []
    }
    
    /// Parses an integer (stripping commas) from the first element matching `selector`.
    func firstInt(_ selector: String) -> Int? {
        AO3Parser.parseInt(firstText(selector))
    }
    
    /// Returns the attribute value of the first element matching `selector`.
    func firstAttr(_ selector: String, _ attribute: String) -> String? {
        guard let val = try? select(selector).first()?.attr(attribute), !val.isEmpty else { return nil }
        return val
    }
}
