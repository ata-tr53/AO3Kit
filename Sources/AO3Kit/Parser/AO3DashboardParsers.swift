//
//  AO3DashboardParsers.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 21.11.2026.
//

import Foundation
import SwiftSoup

public extension AO3Parser {

    // MARK: - Collection Tags Parser (/collections/:id/tags)

    static func parseCollectionTags(html: String) throws -> [AO3FandomEntry] {
        try parseElements(html: html, selector: "ol.tag.index li, ul.tags.cloud li, ol.alphabet.tag.index li ul.tags li") { element in
            guard let link = try element.select("a.tag").first(),
                  let name = try? link.text().trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else {
                return nil
            }

            let ownText = element.ownText()
            var count = 0
            if let regex = try? NSRegularExpression(pattern: #"\(([\d,]+)\)"#),
               let match = regex.firstMatch(in: ownText, range: NSRange(ownText.startIndex..., in: ownText)),
               let range = Range(match.range(at: 1), in: ownText) {
                count = parseInt(String(ownText[range])) ?? 0
            }

            return AO3FandomEntry(name: name, workCount: count)
        }
    }

    // MARK: - Related Works Parser (/users/:username/related_works)

    static func parseRelatedWorks(html: String) throws -> [AO3RelatedWork] {
        try withDocument(html: html) { doc in
            var results: [AO3RelatedWork] = []

            func resolveURL(_ href: String?) -> URL? {
                guard let href, !href.isEmpty else { return nil }
                return URL(string: href.hasPrefix("http") ? href : "https://archiveofourown.org\(href)")
            }

            func extractRelatedID(in element: Element) -> Int? {
                guard let relLink = try? element.select("a[href*='/related_works/'], form[action*='/related_works/']").first() else {
                    return nil
                }
                let rawPath = (try? relLink.attr("href")).flatMap { $0.isEmpty ? nil : $0 }
                    ?? (try? relLink.attr("action")) ?? ""
                return rawPath.split(separator: "/").compactMap { Int($0) }.last
            }

            // 1. Translations tables (#translationsofme and #translationsbyme)
            for (tableSelector, translationIsFirstColumn) in [("table#translationsofme tbody tr", true), ("table#translationsbyme tbody tr", false)] {
                let rows = try doc.select(tableSelector).array()
                for row in rows {
                    let cells = try row.select("td").array()
                    guard cells.count >= 2 else { continue }

                    let workCell = translationIsFirstColumn ? cells[0] : cells[1]
                    let parentCell = translationIsFirstColumn ? cells[1] : cells[0]

                    let workLink = try workCell.select("a[href^='/works/']").first()
                    let workTitle = (try? workLink?.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
                    guard !workTitle.isEmpty else { continue }

                    let workURL = resolveURL(try? workLink?.attr("href"))
                    let authorName = workCell.firstText("a[rel=author]") ?? parentCell.firstText("a[rel=author]")

                    let parentLink = try parentCell.select("a[href^='/works/'], a[href^='/external_works/']").first()
                    let parentTitle = try? parentLink?.text().trimmingCharacters(in: .whitespacesAndNewlines)
                    let parentURL = resolveURL(try? parentLink?.attr("href"))

                    let rowText = (try? row.text()) ?? ""
                    let isApproved = !rowText.localizedCaseInsensitiveContains("approve")
                    let relatedID = extractRelatedID(in: row) ?? (results.count + 1)

                    results.append(
                        AO3RelatedWork(
                            id: relatedID,
                            workTitle: workTitle,
                            workURL: workURL,
                            authorName: authorName,
                            parentTitle: parentTitle,
                            parentURL: parentURL,
                            isTranslation: true,
                            isApproved: isApproved
                        )
                    )
                }
            }

            // 2. Inspired works (<dl class="inspired index group">)
            let dtElements = try doc.select("dl.index dt").array()
            for dt in dtElements {
                let workLink = try dt.select("a[href^='/works/']").first()
                let workTitle = (try? workLink?.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
                guard !workTitle.isEmpty else { continue }

                let workURL = resolveURL(try? workLink?.attr("href"))
                let authorName = dt.firstText("a[rel=author]")

                var relatedID = results.count + 1
                var parentTitle: String? = nil
                var parentURL: URL? = nil
                var isTranslation = false
                var isApproved = true

                if let dd = try? dt.nextElementSibling(), dd.tagName().lowercased() == "dd" {
                    let ddText = (try? dd.text()) ?? ""
                    isTranslation = ddText.localizedCaseInsensitiveContains("translation")
                    isApproved = !ddText.localizedCaseInsensitiveContains("approve")

                    if let parentLink = try dd.select("a[href^='/works/'], a[href^='/external_works/']").first() {
                        parentTitle = try? parentLink.text().trimmingCharacters(in: .whitespacesAndNewlines)
                        parentURL = resolveURL(try? parentLink.attr("href"))
                    }

                    if let parsedID = extractRelatedID(in: dd) {
                        relatedID = parsedID
                    }
                }

                results.append(
                    AO3RelatedWork(
                        id: relatedID,
                        workTitle: workTitle,
                        workURL: workURL,
                        authorName: authorName,
                        parentTitle: parentTitle,
                        parentURL: parentURL,
                        isTranslation: isTranslation,
                        isApproved: isApproved
                    )
                )
            }

            return results
        }
    }

    // MARK: - Co-Creator Requests Parser (/users/:username/creatorships)

    static func parseCoCreatorRequests(html: String) throws -> [AO3CoCreatorRequest] {
        try parseElements(html: html, selector: "fieldset.creatorships table tr:has(td), ol.creatorship.index li, ul.creatorship.index li, table#creatorships tbody tr") { element in
            guard let idVal = element.firstAttr("input[type=checkbox][name*='selected']", "value")
                ?? element.firstAttr("input[type=checkbox]", "value")
                ?? element.firstAttr("input[name*='creatorship']", "value"),
                  let id = Int(idVal) else {
                return nil
            }

            let creationLink = try element.select("a[href^='/works/'], a[href^='/series/'], a[href^='/chapters/']").first()
            let title = (try? creationLink?.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? "Untitled"
            let href = (try? creationLink?.attr("href")) ?? ""
            let url = href.isEmpty ? nil : URL(string: href.hasPrefix("http") ? href : "https://archiveofourown.org\(href)")

            let cells = (try? element.select("td").array()) ?? []
            let creationType: String
            if cells.count >= 2, let typeCell = try? cells[1].text().trimmingCharacters(in: .whitespacesAndNewlines), !typeCell.isEmpty {
                creationType = typeCell
            } else if href.contains("/series/") {
                creationType = "Series"
            } else if href.contains("/chapters/") {
                creationType = "Chapter"
            } else {
                creationType = "Work"
            }

            let pseudName = element.firstText("a[href*='/pseuds/']")
                ?? (cells.count >= 3 ? (try? cells[2].text().trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } : nil)

            return AO3CoCreatorRequest(
                id: id,
                creationTitle: title,
                creationURL: url,
                creationType: creationType,
                pseudName: pseudName
            )
        }
    }
}
