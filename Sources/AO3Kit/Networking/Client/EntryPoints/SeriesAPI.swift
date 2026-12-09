//
//  SeriesAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for fetching and managing AO3 series.
public struct AO3SeriesAPI: Sendable {
    internal let client: AO3Client
    
    /// Fetches full metadata and work list for a series by its numeric ID (`/series/:id`).
    public func metadata(for id: Int, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3Series> {
        return try await client.fetchCachedItem(endpoint: .series(id: id, route: .main), fallbackStrategy: fallbackStrategy) { html in
            try AO3Parser.parseSeries(html: html, seriesID: id)
        }
    }
    
    /// Fetches full metadata and work list for any `AO3SeriesModel`.
    public func metadata<Series: AO3SeriesModel>(for series: Series, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3Series> {
        try await self.metadata(for: series.id, fallbackStrategy: fallbackStrategy)
    }

    // MARK: Series CRUD & Reordering

    /// Updates a series' title, description, notes, and completion status (`PATCH /series/:id`).
    public func update(id seriesID: Int, draft: AO3SeriesDraft) async throws {
        try await client.updateSeries(id: seriesID, draft: draft)
    }

    /// Updates a series' metadata for any `AO3SeriesModel`.
    public func update<Series: AO3SeriesModel>(_ series: Series, draft: AO3SeriesDraft) async throws {
        try await client.updateSeries(id: series.id, draft: draft)
    }

    /// Permanently deletes a series by its ID (`DELETE /series/:id`). Works in the series are not deleted.
    public func delete(id seriesID: Int) async throws {
        try await client.deleteSeries(id: seriesID)
    }

    /// Permanently deletes a series for any `AO3SeriesModel`.
    public func delete<Series: AO3SeriesModel>(_ series: Series) async throws {
        try await client.deleteSeries(id: series.id)
    }

    /// Reorders the works inside a series using their `serial_work` IDs (`POST /series/:id/update_positions`).
    public func reorderWorks(for seriesID: Int, serialWorkIDsInOrder: [Int]) async throws {
        try await client.reorderSeriesWorks(seriesID: seriesID, serialWorkIDsInOrder: serialWorkIDsInOrder)
    }

    /// Reorders the works inside a series for any `AO3SeriesModel`.
    public func reorderWorks<Series: AO3SeriesModel>(for series: Series, serialWorkIDsInOrder: [Int]) async throws {
        try await client.reorderSeriesWorks(seriesID: series.id, serialWorkIDsInOrder: serialWorkIDsInOrder)
    }

    /// Removes the authenticated user as a co-creator from a series (`PATCH /series/:id/remove_user_creatorship`).
    public func removeCreatorship(id seriesID: Int) async throws {
        try await client.removeSeriesCreatorship(seriesID: seriesID)
    }

    /// Removes the authenticated user as a co-creator from any `AO3SeriesModel`.
    public func removeCreatorship<Series: AO3SeriesModel>(_ series: Series) async throws {
        try await client.removeSeriesCreatorship(seriesID: series.id)
    }

    /// Permanently orphans a series and its works (`POST /orphans` with `series_id`).
    /// Pass `useDefaultPseud: true` to assign to `orphan_account` (removing your pseud), or `false` to keep a copy of your pseud attached to `orphan_account`.
    /// Optionally pass `pseudID` to restrict orphaning to a single pseud.
    public func orphan(id seriesID: Int, useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanSeries(id: seriesID, useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }

    /// Permanently orphans any `AO3SeriesModel` and its works.
    public func orphan<Series: AO3SeriesModel>(_ series: Series, useDefaultPseud: Bool, pseudID: Int? = nil) async throws {
        try await client.orphanSeries(id: series.id, useDefaultPseud: useDefaultPseud, pseudID: pseudID)
    }
}
