//
//  ConcurrencyTests.swift
//  AO3KitTests
//

import Foundation
import Synchronization
import Testing
@testable import AO3Kit

private final class AtomicBox<Value: Sendable>: Sendable {
    private let mutex: Mutex<Value>

    init(_ initialValue: Value) {
        self.mutex = Mutex(initialValue)
    }

    func withLock<Result: Sendable>(_ body: (inout Value) -> Result) -> Result {
        mutex.withLock { value in
            body(&value)
        }
    }

    var value: Value {
        mutex.withLock { $0 }
    }
}

@Suite("Concurrency: Task Deduplication & Rate Limiter")
struct ConcurrencyTests {

    // MARK: - AO3TaskTracker

    @Test("Deduplicates concurrent callers on the same key")
    func deduplicatesConcurrentCallers() async throws {
        let tracker = AO3TaskTracker()
        let executionCount = AtomicBox(0)

        let results = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    try await tracker.track(key: "shared-key") {
                        executionCount.withLock { $0 += 1 }
                        try await Task.sleep(for: .milliseconds(40))
                        return 42
                    }
                }
            }
            var collected: [Int] = []
            for try await value in group {
                collected.append(value)
            }
            return collected
        }

        #expect(results == [42, 42, 42, 42, 42])
        #expect(executionCount.value == 1)
    }

    @Test("Cancelling one waiter throws promptly without cancelling remaining waiters")
    func singleWaiterCancellationPreservesOthers() async throws {
        let tracker = AO3TaskTracker()
        let started = AtomicBox(false)

        let sharedOp: @Sendable () async throws -> String = {
            started.withLock { $0 = true }
            try await Task.sleep(for: .milliseconds(250))
            return "ok"
        }

        let callerA = Task {
            try await tracker.track(key: "partial-cancel", operation: sharedOp)
        }
        let callerB = Task {
            try await tracker.track(key: "partial-cancel", operation: sharedOp)
        }

        for _ in 0..<50 where !started.value {
            try await Task.sleep(for: .milliseconds(5))
        }
        callerA.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await callerA.value
        }

        let resultB = try await callerB.value
        #expect(resultB == "ok")
    }

    @Test("Cancelling the last waiter cancels and evicts the underlying task")
    func lastWaiterCancellationCancelsUnderlyingTask() async throws {
        let tracker = AO3TaskTracker()
        let underlyingStarted = AtomicBox(false)
        let underlyingWasCancelled = AtomicBox(false)
        let executionCount = AtomicBox(0)

        let sharedOperation: @Sendable () async throws -> String = {
            executionCount.withLock { $0 += 1 }
            underlyingStarted.withLock { $0 = true }
            do {
                try await Task.sleep(for: .seconds(5))
                return "finished"
            } catch is CancellationError {
                underlyingWasCancelled.withLock { $0 = true }
                throw CancellationError()
            }
        }

        let callerA = Task {
            try await tracker.track(key: "full-cancel", operation: sharedOperation)
        }
        let callerB = Task {
            try await tracker.track(key: "full-cancel", operation: sharedOperation)
        }

        // Wait until the deduplicated underlying operation has actually started before cancelling.
        for _ in 0..<50 where !underlyingStarted.value {
            try await Task.sleep(for: .milliseconds(10))
        }
        callerA.cancel()
        callerB.cancel()

        await #expect(throws: CancellationError.self) { _ = try await callerA.value }
        await #expect(throws: CancellationError.self) { _ = try await callerB.value }

        // Give the cancelled child task up to 500 ms to observe cancellation on slower CI runners.
        for _ in 0..<50 where !underlyingWasCancelled.value {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(underlyingWasCancelled.value == true)

        // Subsequent call on the same key must start a fresh operation rather than joining the cancelled one.
        let fresh = try await tracker.track(key: "full-cancel") {
            executionCount.withLock { $0 += 1 }
            return "fresh-result"
        }
        #expect(fresh == "fresh-result")
        #expect(executionCount.value == 2)
    }

    // MARK: - AO3RateLimiter

    @Test("Enforces minimum delay spacing between consecutive slots")
    func enforcesMinimumDelaySpacing() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0.06)
        let clock = ContinuousClock()

        try await limiter.waitIfNeeded()
        let start = clock.now
        try await limiter.waitIfNeeded()
        let elapsed = start.duration(to: clock.now)

        #expect(elapsed >= .milliseconds(45))
    }

    @Test("Cancelling a waiting task does not leak a rate-limit slot")
    func cancellationDoesNotLeakSlot() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0.25)
        let clock = ContinuousClock()

        try await limiter.waitIfNeeded()
        let firstSlot = clock.now

        let cancelledWaiter = Task {
            try await limiter.waitIfNeeded()
        }
        try await Task.sleep(for: .milliseconds(20))
        cancelledWaiter.cancel()
        await #expect(throws: CancellationError.self) {
            try await cancelledWaiter.value
        }

        let remaining = .milliseconds(260) - firstSlot.duration(to: clock.now)
        if remaining > .zero {
            try await Task.sleep(for: remaining)
        }
        let beforeSecond = clock.now
        try await limiter.waitIfNeeded()
        let extraWait = beforeSecond.duration(to: clock.now)

        #expect(firstSlot.duration(to: clock.now) >= .milliseconds(250))
        // If the cancelled waiter had leaked a slot, the next caller would wait another ~250 ms.
        #expect(extraWait < .milliseconds(120))
    }

    @Test("Caps imposePenalty(seconds:) at maxPenalty")
    func capsPenaltyAtMaxPenalty() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0, maxPenalty: 0.06)
        let clock = ContinuousClock()

        await limiter.imposePenalty(seconds: 999)
        let start = clock.now
        try await limiter.waitIfNeeded()
        let elapsed = start.duration(to: clock.now)

        #expect(elapsed >= .milliseconds(45))
        #expect(elapsed < .milliseconds(300))
    }

    @Test("raiseMinimumDelay(to:) raises delay monotonically and never lowers it")
    func raiseMinimumDelayIsMonotonic() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0.02)
        await limiter.raiseMinimumDelay(to: 0.07)
        await limiter.raiseMinimumDelay(to: 0.005) // must be ignored

        let clock = ContinuousClock()
        try await limiter.waitIfNeeded()
        let start = clock.now
        try await limiter.waitIfNeeded()
        let elapsed = start.duration(to: clock.now)

        #expect(elapsed >= .milliseconds(55))
    }

    @Test("Doubles effective delay when operational status is degraded")
    func degradedStatusAppliesMultiplier() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0.04, degradedMultiplier: 2.0)
        await limiter.updateStatus(.degradedPerformance)

        let clock = ContinuousClock()
        try await limiter.waitIfNeeded()
        let start = clock.now
        try await limiter.waitIfNeeded()
        let elapsed = start.duration(to: clock.now)

        #expect(elapsed >= .milliseconds(65))
    }

    @Test("Allows concurrent AO3TaskTracker calls with the same key and different result types")
    func taskTrackerIsolatesDifferentResultTypesOnSameKey() async throws {
        let tracker = AO3TaskTracker()

        async let intResult: Int = tracker.track(key: "shared-endpoint") {
            try await Task.sleep(for: .milliseconds(30))
            return 7
        }
        async let stringResult: String = tracker.track(key: "shared-endpoint") {
            try await Task.sleep(for: .milliseconds(30))
            return "seven"
        }

        let (i, s) = try await (intResult, stringResult)
        #expect(i == 7)
        #expect(s == "seven")
    }

    @Test("waitIfNeeded(maxWait:) fails fast with .rateLimited when active penalty exceeds maxWait")
    func rateLimiterFailsFastOnLongPenalty() async throws {
        let limiter = AO3RateLimiter(minimumDelay: 0, maxPenalty: 300)
        await limiter.imposePenalty(seconds: 60)

        do {
            try await limiter.waitIfNeeded(maxWait: 1.0)
            Issue.record("Expected AO3ClientError.rateLimited to be thrown")
        } catch let error as AO3ClientError {
            if case .rateLimited(let retryAfter) = error {
                let remaining = try #require(retryAfter)
                #expect(remaining > 50)
            } else {
                Issue.record("Expected .rateLimited, got \(error)")
            }
        }
    }
}
