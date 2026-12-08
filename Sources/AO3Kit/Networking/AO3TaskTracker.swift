//
//  AO3TaskTracker.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 29.09.2026.
//

import Foundation

public actor AO3TaskTracker {
    
    private struct TaskKey: Hashable {
        let key: String
        let type: ObjectIdentifier
    }
    
    private final class InFlightBox<T: Sendable> {
        let id: UUID
        var task: Task<Void, Never>?
        var waiters: [UUID: CheckedContinuation<T, Error>] = [:]
        
        init(id: UUID) {
            self.id = id
        }
    }
    
    private var inFlightTasks: [TaskKey: AnyObject] = [:]
    
    public init() {}
    
    /// Executes an async operation, or awaits an identical in-flight operation for the same key and result type.
    ///
    /// Cancelling one caller immediately throws `CancellationError` for that caller while allowing
    /// other callers awaiting the same key to continue. When the last waiter cancels, the underlying
    /// operation is cancelled and evicted.
    public func track<T: Sendable>(
        key: String,
        operation: @Sendable @escaping () async throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        
        let taskKey = TaskKey(key: key, type: ObjectIdentifier(T.self))
        let box: InFlightBox<T>
        if let existing = inFlightTasks[taskKey] as? InFlightBox<T> {
            box = existing
        } else {
            let created = InFlightBox<T>(id: UUID())
            inFlightTasks[taskKey] = created
            box = created
        }
        
        let entryID = box.id
        let waiterID = UUID()
        
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    self.evictIfEmpty(taskKey: taskKey, entryID: entryID, as: T.self)
                    return
                }
                
                guard let current = self.inFlightTasks[taskKey] as? InFlightBox<T>, current.id == entryID else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                
                current.waiters[waiterID] = continuation
                
                if current.task == nil {
                    current.task = Task { [weak self] in
                        let result: Result<T, Error>
                        do {
                            result = .success(try await operation())
                        } catch {
                            result = .failure(error)
                        }
                        await self?.finish(taskKey: taskKey, entryID: entryID, result: result)
                    }
                }
            }
        } onCancel: {
            Task {
                await self.cancelWaiter(taskKey: taskKey, entryID: entryID, waiterID: waiterID, as: T.self)
            }
        }
    }
    
    private func cancelWaiter<T: Sendable>(
        taskKey: TaskKey,
        entryID: UUID,
        waiterID: UUID,
        as type: T.Type
    ) {
        guard let box = inFlightTasks[taskKey] as? InFlightBox<T>, box.id == entryID else { return }
        
        if let continuation = box.waiters.removeValue(forKey: waiterID) {
            continuation.resume(throwing: CancellationError())
        }
        
        if box.waiters.isEmpty {
            inFlightTasks.removeValue(forKey: taskKey)
            box.task?.cancel()
            box.task = nil
        }
    }
    
    private func evictIfEmpty<T: Sendable>(taskKey: TaskKey, entryID: UUID, as type: T.Type) {
        guard let box = inFlightTasks[taskKey] as? InFlightBox<T>, box.id == entryID else { return }
        if box.waiters.isEmpty {
            inFlightTasks.removeValue(forKey: taskKey)
            box.task?.cancel()
            box.task = nil
        }
    }
    
    private func finish<T: Sendable>(
        taskKey: TaskKey,
        entryID: UUID,
        result: Result<T, Error>
    ) {
        guard let box = inFlightTasks[taskKey] as? InFlightBox<T>, box.id == entryID else { return }
        inFlightTasks.removeValue(forKey: taskKey)
        let waiters = box.waiters
        box.waiters.removeAll()
        box.task = nil
        
        for continuation in waiters.values {
            continuation.resume(with: result)
        }
    }
}
