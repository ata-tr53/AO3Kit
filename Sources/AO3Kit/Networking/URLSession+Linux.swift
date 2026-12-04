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
        let taskBox = Mutex<URLSessionDataTask?>(nil)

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
                taskBox.withLock { $0 = task }
                task.resume()
            }
        } onCancel: {
            taskBox.withLock { $0?.cancel() }
        }
    }

    /// Async/await shim for `URLSession.data(from:)` on Linux (`FoundationNetworking`).
    func data(from url: URL) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url))
    }
}
#endif
