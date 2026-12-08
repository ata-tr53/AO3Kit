//
//  AO3LanguageParsers.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation
import SwiftSoup

public extension AO3Parser {

    static func parseLanguages(html: String) throws -> [AO3Language] {
        try withDocument(html: html) { doc in
            let dtElements = try doc.select("dl.language.index dt, dl.index dt").array()
            var results: [AO3Language] = []
            var seenIDs: Set<String> = []

            for dt in dtElements {
                let dd = (try? dt.nextElementSibling()).flatMap {
                    $0.tagName().lowercased() == "dd" ? $0 : nil
                }

                // Live AO3 puts the language name in <dt> (often with lang="en")
                // and the /languages/<id>/works link inside either <dt> or <dd>.
                let dtLink = try dt.select("a[href^='/languages/']").first()
                let ddLink = try dd?.select("a[href^='/languages/']").first()
                let link = dtLink ?? ddLink

                let name = dt.firstText("span[lang]")
                    ?? (try? dt.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
                guard !name.isEmpty else { continue }

                var langID: String? = nil
                if let href = try? link?.attr("href") {
                    let parts = href.split(separator: "/").map(String.init)
                    if let langIdx = parts.firstIndex(of: "languages"), langIdx + 1 < parts.count {
                        langID = parts[langIdx + 1]
                    }
                }
                if langID == nil {
                    let langAttr = (try? dt.attr("lang")) ?? (try? dt.select("[lang]").first()?.attr("lang")) ?? ""
                    let trimmedAttr = langAttr.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedAttr.isEmpty {
                        langID = trimmedAttr
                    }
                }

                guard let resolvedID = langID, !resolvedID.isEmpty, seenIDs.insert(resolvedID).inserted else {
                    continue
                }

                var workCount = 0
                if let dd {
                    let ddText = (try? dd.text()) ?? ""
                    let digits = ddText.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                    workCount = Int(digits) ?? 0
                }

                results.append(AO3Language(id: resolvedID, name: name, workCount: workCount))
            }

            return results
        }
    }
}
