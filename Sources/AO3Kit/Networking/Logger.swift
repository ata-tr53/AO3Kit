//
//  Logger.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 8.11.2026.
//

import Foundation

#if canImport(OSLog)
import OSLog

internal extension Logger {
    private static let subsystem = "com.AO3Kit"
    
    static let network = Logger(subsystem: subsystem, category: "Network")
    static let cache = Logger(subsystem: subsystem, category: "Cache")
    static let parser = Logger(subsystem: subsystem, category: "Parser")
}
#else
internal struct Logger: Sendable {
    private let subsystem: String
    private let category: String

    init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
    }

    private static let subsystem = "com.AO3Kit"

    static let network = Logger(subsystem: subsystem, category: "Network")
    static let cache = Logger(subsystem: subsystem, category: "Cache")
    static let parser = Logger(subsystem: subsystem, category: "Parser")

    func log(_ message: String) {
        #if DEBUG
        print("[\(subsystem):\(category)] \(message)")
        #endif
    }

    func debug(_ message: String) {
        #if DEBUG
        print("[\(subsystem):\(category)][DEBUG] \(message)")
        #endif
    }

    func info(_ message: String) {
        #if DEBUG
        print("[\(subsystem):\(category)][INFO] \(message)")
        #endif
    }

    func warning(_ message: String) {
        #if DEBUG
        print("[\(subsystem):\(category)][WARN] \(message)")
        #endif
    }

    func error(_ message: String) {
        #if DEBUG
        print("[\(subsystem):\(category)][ERROR] \(message)")
        #endif
    }
}
#endif
