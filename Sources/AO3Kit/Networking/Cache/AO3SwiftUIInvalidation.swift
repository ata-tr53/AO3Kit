//
//  AO3SwiftUIInvalidation.swift
//  AO3Kit
//

#if canImport(SwiftUI)
import SwiftUI

private struct AO3LoadedInvalidationTaskID: Hashable {
    let cacheID: AO3CacheID?
    let cacheKey: String?
}

public extension View {
    /// Runs `action` whenever `cache` emits an invalidation, deletion, or full-clear event
    /// that affects `loaded`.
    ///
    /// Pass `nil` while the initial load is still in progress; listening starts automatically
    /// once `loaded` becomes non-`nil` and stops when the view disappears.
    func onAO3Invalidation<Value: Sendable>(
        of loaded: AO3Loaded<Value>?,
        in cache: AO3Cache,
        perform action: @escaping @MainActor (AO3CacheInvalidation) async -> Void
    ) -> some View {
        let taskID = loaded.map { AO3LoadedInvalidationTaskID(cacheID: $0.cacheID, cacheKey: $0.cacheKey) }
        return task(id: taskID) {
            guard let loaded else { return }
            let stream = await cache.invalidations()
            for await event in stream {
                if Task.isCancelled { break }
                if event.affects(loaded) {
                    await action(event)
                }
            }
        }
    }

    /// Runs `action` whenever `client.cache` emits an invalidation, deletion, or full-clear event
    /// that affects `loaded`.
    func onAO3Invalidation<Value: Sendable>(
        of loaded: AO3Loaded<Value>?,
        in client: AO3Client,
        perform action: @escaping @MainActor (AO3CacheInvalidation) async -> Void
    ) -> some View {
        onAO3Invalidation(of: loaded, in: client.cache, perform: action)
    }

    /// Runs `action` whenever `cache` emits an invalidation, deletion, or full-clear event
    /// that affects `endpoint` (including any of its sub-keys or cascaded invalidations).
    func onAO3Invalidation(
        of endpoint: AO3Endpoint,
        in cache: AO3Cache,
        perform action: @escaping @MainActor (AO3CacheInvalidation) async -> Void
    ) -> some View {
        task(id: endpoint) {
            let stream = await cache.invalidations()
            for await event in stream {
                if Task.isCancelled { break }
                if event.affects(endpoint) {
                    await action(event)
                }
            }
        }
    }

    /// Runs `action` whenever `client.cache` emits an invalidation, deletion, or full-clear event
    /// that affects `endpoint` (including any of its sub-keys or cascaded invalidations).
    func onAO3Invalidation(
        of endpoint: AO3Endpoint,
        in client: AO3Client,
        perform action: @escaping @MainActor (AO3CacheInvalidation) async -> Void
    ) -> some View {
        onAO3Invalidation(of: endpoint, in: client.cache, perform: action)
    }
}
#endif
