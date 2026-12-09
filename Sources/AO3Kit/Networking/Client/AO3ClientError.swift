//
//  AO3ClientError.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 14.09.2026.
//

import Foundation


public enum AO3ClientError: Error, Equatable, Sendable {
    case invalidURL
    case invalidResponse
    case invalidData
    case noDataFound
    case invalidStatusCode
    case httpStatus(Int)
    case notFound
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case invalidJSON
    case invalidURLResponse
    case invalidURLQuery
    case invalidURLComponents
    case invalidURLComponentsQuery
    case adultWarningBlocked
    case invalidEndpoint
    case requiresRegistration
    case requiresGuestSession
    case invalidCredentials
    case pseudNotFound
    case noSubscription
    case unsupportedHost(AO3Host)
    case systemOutage
    case notImplemented
}

extension AO3ClientError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return String(localized: "The requested URL is invalid.")
            
        case .invalidResponse:
            return String(localized: "The server returned an unexpected response.")
            
        case .invalidData:
            return String(localized: "The response data is malformed or missing.")
            
        case .noDataFound:
            return String(localized: "The response data appears to be empty.")
            
        case .invalidStatusCode:
            return String(localized: "The server responded with an unsupported status code.")
            
        case .httpStatus(let code):
            return "The server responded with HTTP status \(code)."
            
        case .notFound:
            return String(localized: "The requested resource could not be found on AO3.")
            
        case .forbidden:
            return String(localized: "You do not have permission to access this resource.")
            
        case .rateLimited(let retryAfter):
            if let retryAfter, retryAfter > 0 {
                return "AO3 rate limit reached. Please retry after \(Int(retryAfter.rounded(.up))) seconds."
            }
            return String(localized: "AO3 rate limit reached. Please try again later.")
            
        case .invalidJSON:
            return String(localized: "Failed to parse the server response.")
            
        case .invalidURLResponse:
            return String(localized: "The URL response is invalid.")
            
        case .invalidURLQuery:
            return String(localized: "The URL query parameters are invalid.")
            
        case .invalidURLComponents:
            return String(localized: "The URL components are invalid.")
            
        case .invalidURLComponentsQuery:
            return String(localized: "The URL components query is invalid.")
            
        case .adultWarningBlocked:
            return String(localized: "This content is behind an adult content warning. Adjust your preferences to proceed.")
            
        case .invalidEndpoint:
            return String(localized: "The requested endpoint is not available.")
            
        case .requiresRegistration:
            return String(localized: "This work is only available to registered users of the Archive.")
            
        case .requiresGuestSession:
            return String(localized: "Guest comments cannot be posted while signed in to an AO3 account.")
            
        case .invalidCredentials:
            return String(localized: "Wrong username or password.")
            
        case .pseudNotFound:
            return String(localized: "Pseud could not be found.")
            
        case .noSubscription:
            return String(localized: "This target is not subscribed already.")
            
        case .unsupportedHost(let host):
            return "'\(host.rawValue)' cannot be used as an active AO3 host."
            
        case .systemOutage:
            return String(localized: "AO3 is experiencing issues, please try again later.")
            
        case .notImplemented:
            return String(localized: "This functionality is not implemented yet.")
        }
    }
}
