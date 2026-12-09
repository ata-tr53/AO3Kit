//
//  AO3Host.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 9.12.2026.
//

import Foundation

/// Official Archive of Our Own (AO3) domains recognized by ``AO3Client``.
public enum AO3Host: String, Identifiable, Sendable, Codable, CaseIterable, CustomStringConvertible {
    public var id: String { self.description }

    case org = "archiveofourown.org"
    case com = "archiveofourown.com"
    case net = "archiveofourown.net"
    case gay = "archiveofourown.gay"
    case short = "ao3.org"
    case transformativeworks = "archive.transformativeworks.org"
    case insecure = "insecure.archiveofourown.org"

    public var description: String { self.rawValue }

    /// The primary canonical AO3 host (`archiveofourown.org`).
    public static let main: Self = .org

    /// All recognized AO3 hosts as a `Set`.
    public static let allCasesSet: Set<AO3Host> = Set(Self.allCases)

    /// Active AO3 mirror hosts that can be safely assigned to ``AO3Client/host``.
    public static let usableHosts: [AO3Host] = Self.allCases.filter(\.canBeUsedAsHost)

    /// Indicates whether this domain can be used as an active ``AO3Client/host`` for requests.
    ///
    /// Redirect-only shorteners (`.short`) and legacy HTTP-only aliases (`.insecure`) are still recognized
    /// by ``AO3Client/isAO3(url:)`` and ``AO3Client/dissect(url:)``, but return `false` here.
    public var canBeUsedAsHost: Bool {
        switch self {
        case .org, .com, .net, .gay, .transformativeworks:
            return true
        case .short, .insecure:
            return false
        }
    }

    internal var baseURL: URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = rawValue
        return components.url
    }
}
