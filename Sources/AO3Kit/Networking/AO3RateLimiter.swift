//
//  AO3RateLimiter.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 2.08.2026.
//

import Foundation

public actor AO3RateLimiter {
    public static let shared = AO3RateLimiter()
    
    private let clock = ContinuousClock()
    private var lastScheduledTime: ContinuousClock.Instant? = nil
    private var penaltyUntil: ContinuousClock.Instant? = nil
    private let floorDelay: TimeInterval
    private var minimumDelay: TimeInterval
    private let degradedMultiplier: Double
    private let maxPenalty: TimeInterval
    private var currentStatus: AO3OperationalStatus = .operational
    
    public init(
        minimumDelay: TimeInterval = 0.5,
        degradedMultiplier: Double = 2.0,
        maxPenalty: TimeInterval = 300
    ) {
        let clampedFloor = max(0, minimumDelay)
        self.floorDelay = clampedFloor
        self.minimumDelay = clampedFloor
        self.degradedMultiplier = degradedMultiplier
        self.maxPenalty = max(0, maxPenalty)
    }
    
    public func updateStatus(_ status: AO3OperationalStatus) {
        self.currentStatus = status
    }
    
    /// Raises the minimum delay between requests without ever lowering it below the initial floor.
    public func raiseMinimumDelay(to seconds: TimeInterval) {
        guard seconds.isFinite else { return }
        self.minimumDelay = max(self.minimumDelay, self.floorDelay, seconds)
    }
    
    private var effectiveDelay: TimeInterval {
        switch currentStatus {
        case .degradedPerformance, .underMaintenance:
            return minimumDelay * degradedMultiplier
        case .operational, .notOperational, .unknown:
            return minimumDelay
        }
    }
    
    /// Suspends the current task if a server penalty is active,
    /// or if the effective delay hasn't passed since the last request.
    /// Claims a slot only when ready to run, avoiding slot leaks on cancellation
    /// and staggering queued waiters after a global penalty expires.
    ///
    /// - Parameter maxWait: Optional maximum active server-penalty duration (in seconds) this caller is
    ///   willing to wait. If a server-imposed penalty (`imposePenalty`) exceeds `maxWait`, throws
    ///   `AO3ClientError.rateLimited(retryAfter:)` immediately instead of suspending.
    public func waitIfNeeded(maxWait: TimeInterval? = nil) async throws {
        while true {
            try Task.checkCancellation()
            
            let now = clock.now
            var nextAllowed = now
            
            if let penaltyUntil, penaltyUntil > now {
                if let maxWait {
                    let remaining = now.duration(to: penaltyUntil)
                    let remainingSeconds = Double(remaining.components.seconds)
                        + Double(remaining.components.attoseconds) / 1_000_000_000_000_000_000.0
                    if remainingSeconds > maxWait {
                        throw AO3ClientError.rateLimited(retryAfter: remainingSeconds)
                    }
                }
                if penaltyUntil > nextAllowed {
                    nextAllowed = penaltyUntil
                }
            }
            if let lastScheduledTime {
                let spacedSlot = lastScheduledTime.advanced(by: .seconds(effectiveDelay))
                if spacedSlot > nextAllowed {
                    nextAllowed = spacedSlot
                }
            }
            
            if nextAllowed <= now {
                lastScheduledTime = now
                return
            }
            
            try await clock.sleep(until: nextAllowed)
        }
    }
    
    /// Extends the global network suspension until the specified duration passes (capped at `maxPenalty`).
    /// This is triggered when intercepting a 429/503 Retry-After header.
    public func imposePenalty(seconds: TimeInterval) {
        guard seconds.isFinite, seconds > 0 else { return }
        
        let clampedSeconds = min(seconds, maxPenalty)
        let newPenaltyTime = clock.now.advanced(by: .seconds(clampedSeconds))
        
        if let existing = penaltyUntil {
            if newPenaltyTime > existing {
                penaltyUntil = newPenaltyTime
            }
        } else {
            penaltyUntil = newPenaltyTime
        }
    }
}
