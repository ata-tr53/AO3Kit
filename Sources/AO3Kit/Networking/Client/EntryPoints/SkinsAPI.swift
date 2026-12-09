//
//  SkinsAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 9.12.2026.
//

import Foundation

/// API scope for browsing public AO3 site skins, viewing skin CSS/details, previewing or activating skins,
/// and managing the authenticated user's custom site and work skins.
public struct AO3SkinsAPI: Sendable {
    internal let client: AO3Client

    // MARK: Public Skins (Unauthenticated)

    /// Fetches a single page of public AO3 site skins (`/skins`).
    public func publicPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Skin>> {
        try await client.fetchPublicSkinsPage(page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches public AO3 site skins across pages up to `maxPages`.
    public func allPublic(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Skin]> {
        try await client.fetchAllPublicSkins(
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of public AO3 site skins lazily one page at a time (`/skins`).
    public func publicPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Skin> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.publicPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    // MARK: User Custom Skins (Authenticated)

    /// Fetches a single page of the authenticated user's custom site and work skins.
    public func userPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Skin>> {
        try await client.fetchUserSkinsPage(page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches the authenticated user's custom skins across pages up to `maxPages`.
    public func allUser(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Skin]> {
        try await client.fetchAllUserSkins(
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Streams pages of the authenticated user's custom site and work skins lazily one page at a time.
    public func userPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Skin> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.userPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    // MARK: Details, Preview & Active Skin

    /// Fetches full skin details (including CSS) by numeric skin ID (`/skins/:id`).
    public func details(
        for skinID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3SkinDetails> {
        try await client.fetchSkinDetails(id: skinID, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches full skin details for any `AO3SkinModel`.
    public func details<Skin: AO3SkinModel>(
        for skin: Skin,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3SkinDetails> {
        try await client.fetchSkinDetails(id: skin.id, fallbackStrategy: fallbackStrategy)
    }

    /// Previews a site skin for the current session without saving it to preferences (`GET /skins/:id/preview`).
    public func preview(id skinID: Int) async throws {
        try await client.previewSkin(id: skinID)
    }

    /// Previews any `AO3SkinModel` for the current session.
    public func preview<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.previewSkin(id: skin.id)
    }

    /// Activates a site skin by numeric ID (`POST /skins/:id/set`).
    public func set(id skinID: Int) async throws {
        try await client.setSkin(id: skinID)
    }

    /// Activates a site skin for any `AO3SkinModel`.
    public func set<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.setSkin(id: skin.id)
    }

    /// Reverts the account to AO3's default site skin (`POST /skins/unset`).
    public func unset() async throws {
        try await client.unsetSkin()
    }

    // MARK: Custom Skin CRUD

    /// Creates a new site or work skin (`POST /skins`), returning the created skin ID if parsed.
    @discardableResult
    public func create(_ draft: AO3SkinDraft) async throws -> Int? {
        try await client.createSkin(draft)
    }

    /// Updates an existing custom skin by ID (`PATCH /skins/:id`).
    public func update(id skinID: Int, draft: AO3SkinDraft) async throws {
        try await client.updateSkin(id: skinID, draft: draft)
    }

    /// Updates an existing custom skin for any `AO3SkinModel`.
    public func update<Skin: AO3SkinModel>(_ skin: Skin, draft: AO3SkinDraft) async throws {
        try await client.updateSkin(id: skin.id, draft: draft)
    }

    /// Permanently deletes a custom skin by ID (`DELETE /skins/:id`).
    public func delete(id skinID: Int) async throws {
        try await client.deleteSkin(id: skinID)
    }

    /// Permanently deletes a custom skin for any `AO3SkinModel`.
    public func delete<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.deleteSkin(id: skin.id)
    }
}
