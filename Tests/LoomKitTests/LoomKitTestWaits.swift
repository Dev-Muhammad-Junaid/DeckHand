//
//  LoomKitTestWaits.swift
//  LoomKit
//
//  Bounded, cancellation-aware waiting primitives for the LoomKit suites.
//
//  Swift Testing's `.timeLimit` cancels a test that overruns, but it still
//  waits for the test's task to return. So does a task-group timeout: leaving
//  the group awaits every child. A wait that ignores cancellation (a bare
//  `withCheckedContinuation`, for example) therefore turns a missed signal
//  into a hang of the whole run instead of a failure. Every wait in these
//  suites goes through the helpers below, which return on their own deadline
//  whether or not the work they wait on honours cancellation.
//

import Foundation
@testable import Loom
import Network
import Testing

/// Default bound for one network step (listener ready, accept, handshake,
/// teardown) in a LoomKit test. Generous for a loaded CI host; a healthy step
/// takes milliseconds.
let loomKitTestStepTimeout: Duration = .seconds(20)

/// Thrown when a bounded LoomKit test wait runs out of time.
struct LoomKitTestTimeout: Error, CustomStringConvertible {
    let operation: String
    let timeout: Duration

    var description: String {
        "Timed out after \(timeout) waiting for \(operation)"
    }
}

/// Thrown when a LoomKit test fixture cannot be set up.
struct LoomKitTestSetupError: Error, CustomStringConvertible {
    let description: String
}

/// Runs `body` and returns its result, or throws ``LoomKitTestTimeout`` once
/// `timeout` elapses. Returns on the deadline even when `body` ignores
/// cancellation; the abandoned work is cancelled and left to wind down.
func withLoomKitTestTimeout<T: Sendable>(
    _ timeout: Duration = loomKitTestStepTimeout,
    _ operation: String,
    _ body: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withLoomThrowingTimeout(
        timeout,
        timeoutError: { LoomKitTestTimeout(operation: operation, timeout: timeout) },
        operation: body
    )
}

/// ``withLoomKitTestTimeout(_:_:_:)`` with the default step timeout. Swift
/// can't skip a leading defaulted unlabeled argument, so callers that only
/// name the step use this overload.
func withLoomKitTestTimeout<T: Sendable>(
    _ operation: String,
    _ body: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withLoomKitTestTimeout(loomKitTestStepTimeout, operation, body)
}

/// A FIFO mailbox for handing values from callbacks to a waiting test.
///
/// `receive()` resumes with `nil` when the mailbox is closed or the waiting
/// task is cancelled, so it never strands its caller. Values sent before
/// anyone waits are buffered, which removes the subscribe-vs-signal race.
final class LoomKitTestMailbox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var buffered: [Value] = []
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Value?, Never>)] = []
    private var isClosed = false

    func send(_ value: Value) {
        lock.lock()
        if waiters.isEmpty {
            if !isClosed {
                buffered.append(value)
            }
            lock.unlock()
            return
        }
        let waiter = waiters.removeFirst()
        lock.unlock()
        waiter.continuation.resume(returning: value)
    }

    /// Wakes every waiter with `nil`; later receives return buffered values
    /// first, then `nil`.
    func close() {
        lock.lock()
        isClosed = true
        let pending = waiters
        waiters.removeAll()
        lock.unlock()
        for waiter in pending {
            waiter.continuation.resume(returning: nil)
        }
    }

    func receive() async -> Value? {
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if !buffered.isEmpty {
                    let value = buffered.removeFirst()
                    lock.unlock()
                    continuation.resume(returning: value)
                    return
                }
                if isClosed || Task.isCancelled {
                    lock.unlock()
                    continuation.resume(returning: nil)
                    return
                }
                waiters.append((id, continuation))
                lock.unlock()
            }
        } onCancel: {
            lock.lock()
            let index = waiters.firstIndex { $0.id == id }
            let waiter = index.map { waiters.remove(at: $0) }
            lock.unlock()
            waiter?.continuation.resume(returning: nil)
        }
    }

    /// Waits up to `timeout` for the next value.
    func next(
        _ operation: String,
        timeout: Duration = loomKitTestStepTimeout
    ) async throws -> Value {
        try await withLoomKitTestTimeout(timeout, operation) {
            guard let value = await self.receive() else {
                throw LoomKitTestSetupError(description: "No value for \(operation): the source closed.")
            }
            return value
        }
    }
}

/// A manually advanced monotonic clock, injected where production code reads
/// "now" so tests can move time forward without sleeping.
final class LoomKitTestManualClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: ContinuousClock.Instant

    init(start: ContinuousClock.Instant = .now) {
        current = start
    }

    var now: ContinuousClock.Instant {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(by duration: Duration) {
        lock.lock()
        current = current.advanced(by: duration)
        lock.unlock()
    }
}

/// A connected loopback TCP pair: `client` dialled `listener`, which accepted
/// it as `server`.
struct LoomKitLoopbackTCP: @unchecked Sendable {
    let listener: NWListener
    let client: NWConnection
    let server: NWConnection
}

/// Opens a loopback listener and connects a client to it, failing (rather than
/// hanging) if the listener fails or a step overruns `timeout`.
func makeLoomKitLoopbackTCP(
    timeout: Duration = loomKitTestStepTimeout
) async throws -> LoomKitLoopbackTCP {
    let listener = try NWListener(using: .tcp, on: .any)
    let acceptedConnections = LoomKitTestMailbox<NWConnection>()
    let readyPort = LoomKitTestMailbox<UInt16>()

    listener.newConnectionHandler = { connection in
        acceptedConnections.send(connection)
    }
    listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
            if let port = listener.port?.rawValue {
                readyPort.send(port)
            } else {
                readyPort.close()
            }
        case .failed, .cancelled:
            readyPort.close()
            acceptedConnections.close()
        default:
            break
        }
    }
    listener.start(queue: .global(qos: .userInitiated))

    var clientConnection: NWConnection?
    do {
        let port = try await readyPort.next("the loopback listener to become ready", timeout: timeout)
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            throw LoomKitTestSetupError(description: "Loopback listener reported invalid port \(port).")
        }
        let client = NWConnection(host: "127.0.0.1", port: endpointPort, using: .tcp)
        clientConnection = client
        client.start(queue: .global(qos: .userInitiated))
        let server = try await acceptedConnections.next("the loopback listener to accept", timeout: timeout)
        return LoomKitLoopbackTCP(listener: listener, client: client, server: server)
    } catch {
        clientConnection?.cancel()
        listener.cancel()
        throw error
    }
}
