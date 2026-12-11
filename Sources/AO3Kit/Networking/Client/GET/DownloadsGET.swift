//
//  DownloadsGET.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 20.11.2026.
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

internal extension AO3Client {

    func fetchDownloadLinks(
        for workID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3DownloadLink]> {
        return try await fetchCachedItem(
            endpoint: .work(id: workID, route: .main),
            manualKey: "download_links",
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseDownloadLinks(html: html, workID: workID)
        }
    }

    func downloadWork(from link: AO3DownloadLink) async throws -> AO3WorkDownload {
        guard let scheme = link.url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              link.url.isAO3 else {
            throw AO3ClientError.invalidURL
        }

        let taskKey = "work_download_\(link.workID)_\(link.format.rawValue)"

        let (data, httpResponse): (Data, HTTPURLResponse) = try await taskTracker.track(key: taskKey) {
            var request = URLRequest(url: link.url)
            request.httpMethod = HTTPMethod.get.rawValue
            request.setValue(self.userAgent, forHTTPHeaderField: "User-Agent")

            return try await self.executeNetworkCallWithResponse(request: request, maxRetries: 3)
        }

        let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        let mimeType = httpResponse.mimeType?.lowercased() ?? ""
        let isHTMLResponse = contentType.contains("text/html") || mimeType == "text/html"

        if isHTMLResponse || link.format == .html {
            if let html = String(data: data, encoding: .utf8) {
                if isAdultWarningPage(html: html) {
                    throw AO3ClientError.adultWarningBlocked
                }
                if isOnlyForRegisteredUsersPage(html: html) {
                    throw AO3ClientError.requiresRegistration
                }
            }
            if isHTMLResponse && link.format != .html {
                throw AO3ClientError.invalidData
            }
        }

        let safeTitle = link.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "..", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = safeTitle.isEmpty ? "work-\(link.workID)" : safeTitle
        let filename = "\(baseName).\(link.format.fileExtension)"

        return AO3WorkDownload(
            workID: link.workID,
            format: link.format,
            suggestedFilename: filename,
            data: data
        )
    }

    func downloadWork(
        workID: Int,
        format: AO3DownloadFormat,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3WorkDownload {
        let links = try await fetchDownloadLinks(for: workID, fallbackStrategy: fallbackStrategy).value
        guard let match = links.first(where: { $0.format == format }) else {
            throw AO3ClientError.noDataFound
        }
        return try await downloadWork(from: match)
    }
}
