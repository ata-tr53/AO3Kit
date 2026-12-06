//
//  URLSession+Linux.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 4.12.2026.
//

#if canImport(FoundationNetworking)
import Foundation
import FoundationNetworking
import Synchronization

internal extension URLSession {
    /// Async/await shim for `URLSession.data(for:)` on Linux (`FoundationNetworking`).
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let state = Mutex<(task: URLSessionDataTask?, isCancelled: Bool)>((nil, false))

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = self.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let data, let response {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: URLError(.unknown))
                    }
                }
                let alreadyCancelled = state.withLock { box -> Bool in
                    box.task = task
                    return box.isCancelled
                }
                if alreadyCancelled {
                    task.cancel()
                } else {
                    task.resume()
                }
            }
        } onCancel: {
            let taskToCancel = state.withLock { box -> URLSessionDataTask? in
                box.isCancelled = true
                return box.task
            }
            taskToCancel?.cancel()
        }
    }

    /// Async/await shim for `URLSession.data(from:)` on Linux (`FoundationNetworking`).
    func data(from url: URL) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url))
    }
}
#endif
