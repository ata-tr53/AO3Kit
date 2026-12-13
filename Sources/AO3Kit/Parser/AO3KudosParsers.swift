//
//  AO3KudosParsers.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation
import SwiftSoup

public extension AO3Parser {

    /// Parses the kudos list page (`/works/:id/kudos` or `/admin_posts/:id/kudos`) for any `AO3KudosTarget`.
    ///
    /// Supports both paginated `/kudos` index pages (where guest counts appear in `<h3 class="heading">`
    /// and total registered users appear in `<h2 class="heading">`) and embedded `<div id="kudos"><p class="kudos">`
    /// blocks from work or admin post pages.
    static func parseKudos(html: String, target: AO3KudosTarget) throws -> AO3Kudos {
        let pagination = try parsePagination(html: html)

        return try withDocument(html: html) { doc in
            let kudosParagraph = try doc.select("div#kudos p.kudos, p.kudos").first()
            let userLinks = (try? kudosParagraph?.select("a[href^='/users/']").array()) ?? []
            let users = userLinks.compactMap { parseAuthorLink(from: $0) }

            let mainHeadingText = doc.firstText("div#main h2.heading, h2.heading") ?? ""
            let totalUserCount = parseTotalKudosUsers(from: mainHeadingText) ?? users.count

            let guestHeadingText = doc.firstText("div#main h3.heading, h3.heading")
            let paragraphText = (try? kudosParagraph?.text()) ?? ""
            let guestCount = parseGuestKudosCount(from: guestHeadingText)
                ?? parseGuestKudosCount(from: paragraphText)
                ?? 0

            return AO3Kudos(
                target: target,
                users: users,
                guestCount: guestCount,
                totalUserCount: totalUserCount,
                currentPage: pagination.currentPage,
                totalPages: pagination.totalPages
            )
        }
    }

    private static func parseTotalKudosUsers(from headingText: String) -> Int? {
        guard !headingText.isEmpty else { return nil }
        // Multi-page: "1 - 50 of 96 Users Who Left Kudos on ..."
        if let regex = try? NSRegularExpression(pattern: #"of\s+(\d[\d,]*)\s+Users?\s+Who\s+Left\s+Kudos"#, options: .caseInsensitive),
           let match = regex.firstMatch(in: headingText, range: NSRange(headingText.startIndex..., in: headingText)),
           let range = Range(match.range(at: 1), in: headingText) {
            return parseInt(String(headingText[range]))
        }
        // Single-page: "12 Users Who Left Kudos on ..." or "1 User Who Left Kudos on ..."
        if let regex = try? NSRegularExpression(pattern: #"(\d[\d,]*)\s+Users?\s+Who\s+Left\s+Kudos"#, options: .caseInsensitive),
           let match = regex.firstMatch(in: headingText, range: NSRange(headingText.startIndex..., in: headingText)),
           let range = Range(match.range(at: 1), in: headingText) {
            return parseInt(String(headingText[range]))
        }
        return nil
    }

    private static func parseGuestKudosCount(from text: String?) -> Int? {
        guard let text, !text.isEmpty else { return nil }
        if let regex = try? NSRegularExpression(pattern: #"(\d[\d,]*)\s+guests?"#, options: .caseInsensitive),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            return parseInt(String(text[range]))
        }
        if text.localizedCaseInsensitiveContains("a guest") {
            return 1
        }
        return nil
    }

    @available(*, deprecated, message: "Use `parseKudos(html:target:)` instead.")
    static func parseWorkKudos(html: String, workID: Int) throws -> AO3Kudos {
        try parseKudos(html: html, target: .work(id: workID))
    }
}
