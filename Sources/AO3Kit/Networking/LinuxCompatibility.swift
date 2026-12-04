//
//  LinuxCompatibility.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 4.12.2026.
//

#if !canImport(Darwin)
import Foundation

/// Cross-platform fallback for Apple's `Foundation.LocalizedStringResource` on non-Apple platforms.
public typealias LocalizedStringResource = String

internal extension String {
    /// Cross-platform fallback for `String(localized:)` on non-Apple platforms.
    init(localized value: String) {
        self = value
    }
}
#endif
