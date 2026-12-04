//
//  AO3NetworkMonitor.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 8.11.2026.
//

import Foundation
#if canImport(Network)
import Network
#endif
#if canImport(OSLog)
import OSLog
#endif

internal actor AO3NetworkMonitor {
    static let shared = AO3NetworkMonitor()
    
    #if canImport(Network)
    private let monitor = NWPathMonitor()
    private var isConnected: Bool = true
    
    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { [weak self] in
                await self?.updateStatus(isSatisfied: path.status == .satisfied)
            }
        }
        monitor.start(queue: DispatchQueue.global(qos: .background))
    }
    
    private func updateStatus(isSatisfied: Bool) {
        self.isConnected = isSatisfied
    }
    
    func requireConnection() throws {
        guard isConnected else {
            Logger.network.warning("Failing fast: No internet connection detected.")
            throw URLError(.notConnectedToInternet)
        }
    }
    #else
    private init() {}
    
    func requireConnection() throws {
        // NWPathMonitor is unavailable on Linux; let URLSession surface connectivity errors directly.
    }
    #endif
}
