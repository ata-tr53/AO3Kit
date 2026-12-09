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
    static func parseKudos(html: String, target: AO3KudosTarget) throws -> AO3Kudos {
        try withDocument(html: html) { doc in
            guard let kudosParagraph = try doc.select("div#kudos p.kudos, p.kudos").first() else {
                return AO3Kudos(target: target, users: [], guestCount: 0)
            }

            let userLinks = (try? kudosParagraph.select("a[href^='/users/']").array()) ?? []
            let users = userLinks.compactMap { parseAuthorLink(from: $0) }

            let fullText = (try? kudosParagraph.text()) ?? ""
            var guestCount = 0
            if let regex = try? NSRegularExpression(pattern: #"(\d[\d,]*)\s+guests?"#, options: .caseInsensitive),
               let match = regex.firstMatch(in: fullText, range: NSRange(fullText.startIndex..., in: fullText)),
               let range = Range(match.range(at: 1), in: fullText) {
                guestCount = parseInt(String(fullText[range])) ?? 0
            } else if fullText.localizedCaseInsensitiveContains("a guest") {
                guestCount = 1
            }

            return AO3Kudos(
                target: target,
                users: users,
                guestCount: guestCount
            )
        }
    }

    @available(*, deprecated, message: "Use `parseKudos(html:target:)` instead.")
    static func parseWorkKudos(html: String, workID: Int) throws -> AO3Kudos {
        try parseKudos(html: html, target: .work(id: workID))
    }
}
