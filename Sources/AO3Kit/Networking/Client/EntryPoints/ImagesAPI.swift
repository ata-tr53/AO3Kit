//
//  ImagesAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 11.11.2026.
//

import Foundation

/// API scope for fetching and caching user avatars, collection icons, and embedded work images.
public struct AO3ImagesAPI: Sendable {
    internal let client: AO3Client
    
    /// Direct cache inspection and eviction helpers for stored image data.
    public var cache: AO3ImageCacheAPI { AO3ImageCacheAPI(client: self.client) }
    
    /// Fetches raw image data for an `AO3Image`, returning cached data immediately if available.
    public func data(for image: AO3Image, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> Data {
        guard let url = image.url else {
            throw AO3ClientError.invalidURL
        }
        return try await data(for: url, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches raw image data for any valid HTTP/HTTPS image URL, returning cached data immediately if available.
    public func data(for url: URL, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> Data {
        return try await client.fetchImageData(for: url, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches raw icon image data for any `AO3IconPresentable` model (such as a user or collection).
    public func iconData<Item: AO3IconPresentable>(for item: Item, fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> Data {
        return try await self.data(for: item.unwrappedIcon, fallbackStrategy: fallbackStrategy)
    }
}

/// Direct cache management helpers for `AO3ImageStore`.
public struct AO3ImageCacheAPI: Sendable {
    internal let client: AO3Client
    
    /// Retrieves cached image data from memory or disk by raw key without hitting the network.
    public func cachedData(forKey key: String) async -> Data? {
        return await client.imageStore.data(forKey: key)
    }
    
    /// Retrieves cached image data for an `AO3Image` without hitting the network.
    public func cachedData(for image: AO3Image) async -> Data? {
        guard let url = image.url else { return nil }
        return await self.cachedData(forKey: url.absoluteString)
    }
    
    /// Retrieves cached icon image data for an `AO3IconPresentable` item without hitting the network.
    public func cachedData<Item: AO3IconPresentable>(for item: Item) async -> Data? {
        guard let url = item.icon?.url else { return nil }
        return await self.cachedData(forKey: url.absoluteString)
    }
    
    /// Deletes a cached image entry from memory and disk by raw key.
    public func deleteCache(forKey key: String) async {
        await self.client.imageStore.delete(forKey: key)
    }
    
    /// Deletes a cached image entry for the given `AO3Image`.
    public func deleteCache(for image: AO3Image) async {
        guard let url = image.url else { return }
        await self.client.imageStore.delete(forKey: url.absoluteString)
    }
    
    /// Deletes a cached icon entry for the given `AO3IconPresentable` item.
    public func deleteCache<Item: AO3IconPresentable>(for item: Item) async {
        guard let url = item.icon?.url else { return }
        await self.client.imageStore.delete(forKey: url.absoluteString)
    }
    
    /// Clears both memory and disk image caches.
    public func clearCache() async {
        await client.imageStore.clearAll()
    }
}
