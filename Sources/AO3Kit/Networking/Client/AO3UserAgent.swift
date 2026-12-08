//
//  AO3UserAgent.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 5.12.2026.
//

import Foundation

/// Builds a well-formed, cross-platform HTTP `User-Agent` header value for `AO3Client`.
public struct AO3UserAgent: Sendable, Hashable, CustomStringConvertible, ExpressibleByStringLiteral {
    /// The formatted `User-Agent` header string.
    public let value: String

    public var description: String { value }

    /// The current OS platform name detected at compile time.
    public static var currentPlatform: String {
        #if os(visionOS)
        return "visionOS"
        #elseif os(iOS)
        return "iOS"
        #elseif os(macOS)
        return "macOS"
        #elseif os(watchOS)
        return "watchOS"
        #elseif os(tvOS)
        return "tvOS"
        #elseif os(Android)
        return "Android"
        #elseif os(Linux)
        return "Linux"
        #elseif os(Windows)
        return "Windows"
        #else
        return "Unknown"
        #endif
    }

    /// Default library user agent, e.g. `AO3Kit/0.3.0 (macOS)`.
    public static var `default`: AO3UserAgent {
        AO3UserAgent(rawValue: "AO3Kit/\(AO3Client.version) (\(currentPlatform))")
    }

    /// Creates a structured user agent identifying your app and (optionally) contact info,
    /// appending `AO3Kit/<version> (<platform>)` by default.
    public init(
        appName: String,
        appVersion: String? = nil,
        contact: String? = nil,
        includeLibraryInfo: Bool = true
    ) {
        let cleanName = Self.sanitize(appName)
        var parts: [String] = []

        if !cleanName.isEmpty {
            if let appVersion {
                let cleanVersion = Self.sanitize(appVersion)
                parts.append(cleanVersion.isEmpty ? cleanName : "\(cleanName)/\(cleanVersion)")
            } else {
                parts.append(cleanName)
            }
        }

        if let contact {
            let cleanContact = Self.sanitize(contact)
            if !cleanContact.isEmpty {
                parts.append("(\(cleanContact))")
            }
        }

        if includeLibraryInfo || parts.isEmpty {
            parts.append("AO3Kit/\(AO3Client.version) (\(Self.currentPlatform))")
        }

        self.value = parts.joined(separator: " ")
    }

    /// Creates a user agent directly from a raw string (stripping CR/LF control characters).
    public init(rawValue: String) {
        self.value = Self.sanitize(rawValue)
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    private static func sanitize(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
