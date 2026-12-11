//
//  LoomStoreIncomingDedupTests.swift
//  LoomKit
//
//  Regression coverage for the "established-connection-wins" dedup of
//  incoming authenticated sessions.
//
//  A direct-connect dial races its transports (`racesLocalCandidates`) and a
//  churny peer can redial while its previous link is still working, so a
//  single working connection can be shadowed by additional incoming sessions.
//  Previously each new arrival called `replaceExistingConnection(for:)`, which
//  `disconnect()`s (goodbye-kills) the connection the peer was actually using
//  — producing an endless reconnect loop.
//
//  The fix keys dedup on session *liveness* rather than a fragile time window:
//  while an existing connection's session is still `.ready` the new arrival is
//  treated as a duplicate and dropped (its session cancelled), REGARDLESS of
//  how much time has passed. Only once the existing session is genuinely dead
//  does a new incoming session replace it (so a real reconnect still works).
//
//  These tests drive the real `LoomStore.acceptIncomingSession(_:)` path with
//  real loopback `LoomAuthenticatedSession` pairs. Test seams: the store's
//  `acceptIncomingSession` is `internal`, and its monotonic clock is injected
//  so the "outside the old window" case advances time instead of sleeping.
//
//  Every wait is bounded (see `LoomKitTestWaits.swift`): a missed network
//  signal fails the test within `loomKitTestStepTimeout` instead of hanging
//  the run, which `.timeLimit` alone cannot guarantee.
//
//  Identities are in memory and created before each handshake starts. Each
//  loopback pair used to make a new Keychain identity (a unique service per
//  call, never deleted) and create its key while signing its hello, inside
//  the session's 10 s pre-authentication deadline. On a loaded host, with
//  the Keychain growing by several items every run of a 200-run loop, one
//  receiver's key creation outlasted the deadline: it gave up and closed,
//  and the initiator, already waiting for its hello, failed with
//  `connectionFailed(closed, "Connection closed by peer.")` after about
//  10.5 s. These tests are about the store's dedup, not key storage.
//

@testable import Loom
@testable import LoomKit
import Foundation
import Network
import Testing

@Suite("LoomStore Incoming Dedup", .serialized, .timeLimit(.minutes(1)))
struct LoomStoreIncomingDedupTests {

    @MainActor
    @Test("Duplicate incoming session from the same peer is dropped and the established connection is kept")
    func duplicateIncomingFromSamePeerIsDropped() async throws {
        let store = makeStore()
        let peerDeviceID = UUID()
        let clientIdentity = makeIdentityManager(label: "dedup-same-client")

        let first = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await first.stop() } }

        try await accept(first.incoming, into: store)

        let afterFirst = try await currentConnections(store)
        #expect(afterFirst.count == 1)
        let establishedConnectionID = try #require(afterFirst.first?.id)
        #expect(afterFirst.first?.peerID.deviceID == peerDeviceID)

        // Second, near-simultaneous incoming session from the SAME peer while
        // the first is still live and recently registered.
        let second = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await second.stop() } }

        try await accept(second.incoming, into: store)

        let afterSecond = try await currentConnections(store)
        // The established connection is retained (same id), the duplicate did
        // not replace it.
        #expect(afterSecond.count == 1)
        #expect(afterSecond.first?.id == establishedConnectionID)

        // The duplicate session was cancelled; the established session is
        // untouched (NOT disconnected).
        #expect(await second.incoming.state == .cancelled)
        #expect(await first.incoming.state == .ready)

        try await stop(store)
    }

    @MainActor
    @Test("Incoming session from a different peer is accepted alongside an existing connection")
    func incomingFromDifferentPeerIsAccepted() async throws {
        let store = makeStore()

        let first = try await makeStartedIncomingSession(
            peerDeviceID: UUID(),
            clientIdentityManager: makeIdentityManager(label: "dedup-diff-a")
        )
        defer { Task { await first.stop() } }
        try await accept(first.incoming, into: store)
        #expect(try await currentConnections(store).count == 1)

        // A different peer (different device id + identity) within the same
        // window must NOT be treated as a duplicate.
        let second = try await makeStartedIncomingSession(
            peerDeviceID: UUID(),
            clientIdentityManager: makeIdentityManager(label: "dedup-diff-b")
        )
        defer { Task { await second.stop() } }
        try await accept(second.incoming, into: store)

        let connections = try await currentConnections(store)
        #expect(connections.count == 2)
        #expect(await first.incoming.state == .ready)
        #expect(await second.incoming.state == .ready)

        try await stop(store)
    }

    @MainActor
    @Test("A live connection is kept and the duplicate dropped even well outside any 3s window (fragile-window regression)")
    func liveSamePeerConnectionOutsideWindowIsDropped() async throws {
        let clock = LoomKitTestManualClock()
        let store = makeStore(clock: clock)
        let peerDeviceID = UUID()
        let clientIdentity = makeIdentityManager(label: "dedup-live-window-client")

        let first = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await first.stop() } }
        try await accept(first.incoming, into: store)

        let afterFirst = try await currentConnections(store)
        #expect(afterFirst.count == 1)
        let establishedConnectionID = try #require(afterFirst.first?.id)

        // Move the store's clock WELL PAST the old fragile 3s window. Under
        // the previous time-window dedup this arrival would have been
        // (wrongly) treated as a reconnect and replaced the still-live link,
        // kicking off the churn loop. Liveness-based dedup must still drop it
        // because the first session is alive. The injected clock makes this
        // deterministic: no wall-clock sleep, so no scheduling jitter.
        clock.advance(by: formerDuplicateWindow + .seconds(1))

        // Sanity: the first session is genuinely still live.
        #expect(await first.incoming.state == .ready)

        let second = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await second.stop() } }
        try await accept(second.incoming, into: store)

        let afterSecond = try await currentConnections(store)
        // The established connection is retained (same id); the duplicate did
        // not replace it.
        #expect(afterSecond.count == 1)
        #expect(afterSecond.first?.id == establishedConnectionID)

        // The duplicate was cancelled; the established session is untouched.
        #expect(await second.incoming.state == .cancelled)
        #expect(await first.incoming.state == .ready)

        try await stop(store)
    }

    @MainActor
    @Test("Simultaneous reconnect sessions from the same peer replace a dead connection with exactly one live one")
    func simultaneousReconnectSessionsRegisterOneConnection() async throws {
        let store = makeStore()
        let peerDeviceID = UUID()
        let clientIdentity = makeIdentityManager(label: "dedup-simultaneous-client")

        // The peer's previous link dropped but is still registered.
        let old = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await old.stop() } }
        try await accept(old.incoming, into: store)
        let oldConnectionID = try #require(try await currentConnections(store).first?.id)
        await old.incoming.cancel()

        let first = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await first.stop() } }
        let second = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await second.stop() } }

        // The reconnect arrives twice at once, as when a dial races its
        // transports. Replacing the dead connection awaits its teardown, and
        // before admissions were serialized the second arrival ran in that
        // gap: it also saw no live connection, so both registered, or the
        // later one tore down the connection the earlier one had just
        // registered. Admitted one at a time, exactly one replaces the dead
        // link and the other is dropped as a duplicate.
        let firstIncoming = first.incoming
        let secondIncoming = second.incoming
        try await withLoomKitTestTimeout("the store to admit two simultaneous sessions") {
            async let admitFirst: Void = store.acceptIncomingSession(firstIncoming)
            async let admitSecond: Void = store.acceptIncomingSession(secondIncoming)
            _ = await (admitFirst, admitSecond)
        }

        let connections = try await currentConnections(store)
        #expect(connections.count == 1)
        #expect(connections.first?.id != oldConnectionID)
        #expect(connections.first?.peerID.deviceID == peerDeviceID)

        let states = [await first.incoming.state, await second.incoming.state]
        #expect(states.filter { $0 == .ready }.count == 1)
        #expect(states.filter { $0 == .cancelled }.count == 1)

        try await stop(store)
    }

    @MainActor
    @Test("A new incoming session replaces a genuinely-dead existing connection (legitimate reconnect)")
    func deadSamePeerConnectionIsReplaced() async throws {
        let store = makeStore()
        let peerDeviceID = UUID()
        let clientIdentity = makeIdentityManager(label: "dedup-reconnect-client")

        let first = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await first.stop() } }
        try await accept(first.incoming, into: store)

        let afterFirst = try await currentConnections(store)
        #expect(afterFirst.count == 1)
        let oldConnectionID = try #require(afterFirst.first?.id)

        // Kill the first session so it is genuinely dead. Timing no longer
        // matters — the new incoming session must replace it because the old
        // one is no longer `.ready`.
        await first.incoming.cancel()
        #expect(await first.incoming.state == .cancelled)

        let second = try await makeStartedIncomingSession(
            peerDeviceID: peerDeviceID,
            clientIdentityManager: clientIdentity
        )
        defer { Task { await second.stop() } }
        try await accept(second.incoming, into: store)

        let afterSecond = try await currentConnections(store)
        // Still a single connection for the peer, but it is a fresh one — the
        // dead connection was replaced.
        #expect(afterSecond.count == 1)
        #expect(afterSecond.first?.id != oldConnectionID)
        #expect(afterSecond.first?.peerID.deviceID == peerDeviceID)

        // The new session stays live.
        #expect(await second.incoming.state == .ready)

        try await stop(store)
    }

    // MARK: - Test Constants

    /// The width of the dedup time window that the previous (fragile)
    /// implementation used. Liveness-based dedup no longer keys on a window;
    /// the `liveSamePeerConnectionOutsideWindowIsDropped` test advances the
    /// store's clock past this to prove that a live connection is kept
    /// regardless of elapsed time.
    private let formerDuplicateWindow: Duration = .seconds(3)

    // MARK: - Store Helpers

    @MainActor
    private func makeStore(clock: LoomKitTestManualClock = LoomKitTestManualClock()) -> LoomStore {
        let serviceType = "_dedup\(UUID().uuidString.prefix(6).lowercased())._tcp"
        let configuration = LoomContainerConfiguration(
            serviceType: serviceType,
            serviceName: "Dedup Store Host",
            deviceIDSuiteName: "com.ethanlipnik.loom.tests.dedup-store.\(UUID().uuidString)",
            enablePeerToPeer: false
        )
        let node = LoomNode(
            configuration: LoomNetworkConfiguration(
                serviceType: serviceType,
                enablePeerToPeer: false,
                enabledDirectTransports: [.tcp]
            ),
            identityManager: makeIdentityManager(label: "dedup-node")
        )
        return LoomStore(
            configuration: configuration,
            deviceID: UUID(),
            node: node,
            trustStore: LoomTrustStore(
                suiteName: "com.ethanlipnik.loom.tests.dedup-trust.\(UUID().uuidString)"
            ),
            cloudKitManager: nil,
            peerProvider: nil,
            peerManager: nil,
            signalingClient: nil,
            connectionCoordinator: LoomConnectionCoordinator(node: node),
            now: { clock.now }
        )
    }

    /// An in-memory identity whose key already exists, so neither the
    /// Keychain nor key creation runs inside a handshake's deadline.
    @MainActor
    private func makeIdentityManager(label _: String) -> LoomIdentityManager {
        let manager = LoomIdentityManager.inMemory()
        _ = try? manager.currentIdentity()
        return manager
    }

    private func accept(_ session: LoomAuthenticatedSession, into store: LoomStore) async throws {
        try await withLoomKitTestTimeout("the store to admit an incoming session") {
            await store.acceptIncomingSession(session)
        }
    }

    private func stop(_ store: LoomStore) async throws {
        try await withLoomKitTestTimeout("the store to stop") {
            await store.stop()
        }
    }

    /// Reads the current connection snapshots. `makeSnapshotStream()` yields the
    /// current snapshot as its initial value, so the first element reflects the
    /// store's settled state after an awaited `acceptIncomingSession`.
    private func currentConnections(_ store: LoomStore) async throws -> [LoomConnectionSnapshot] {
        try await withLoomKitTestTimeout("the store's connection snapshot") {
            let stream = await store.makeSnapshotStream()
            for await snapshot in stream {
                return snapshot.connections
            }
            return []
        }
    }

    // MARK: - Loopback Incoming Session

    /// A started loopback session pair where `incoming` is the receiver side
    /// (the session the store accepts as an incoming connection) authenticated
    /// against a client whose hello carries `peerDeviceID`.
    private struct StartedIncomingSession {
        let listener: NWListener
        let client: LoomAuthenticatedSession
        let incoming: LoomAuthenticatedSession

        func stop() async {
            listener.cancel()
            await client.cancel()
            await incoming.cancel()
        }
    }

    @MainActor
    private func makeStartedIncomingSession(
        peerDeviceID: UUID,
        clientIdentityManager: LoomIdentityManager
    ) async throws -> StartedIncomingSession {
        let loopback = try await makeLoomKitLoopbackTCP()

        let client = LoomAuthenticatedSession(
            connection: .tcp(loopback.client),
            role: .initiator
        )
        let incoming = LoomAuthenticatedSession(
            connection: .tcp(loopback.server),
            role: .receiver
        )

        // The client's hello device id becomes the resolved peer id on the
        // receiver, so reusing `peerDeviceID` makes two sessions look like the
        // same peer.
        let clientHello = LoomSessionHelloRequest(
            deviceID: peerDeviceID,
            deviceName: "Dedup Peer",
            deviceType: .iPad,
            advertisement: LoomPeerAdvertisement(deviceID: peerDeviceID, deviceType: .iPad)
        )
        let serverHello = LoomSessionHelloRequest(
            deviceID: UUID(),
            deviceName: "Dedup Store Host",
            deviceType: .mac,
            advertisement: LoomPeerAdvertisement(deviceType: .mac)
        )
        let serverIdentityManager = makeIdentityManager(label: "dedup-incoming-server")
        let trustProvider = LoomKitTestAlwaysTrustProvider()

        do {
            try await withLoomKitTestTimeout("the loopback session handshake") {
                async let clientContext = client.start(
                    localHello: clientHello,
                    identityManager: clientIdentityManager
                )
                async let serverContext = incoming.start(
                    localHello: serverHello,
                    identityManager: serverIdentityManager,
                    trustProvider: trustProvider
                )
                _ = try await (clientContext, serverContext)
            }
        } catch {
            loopback.listener.cancel()
            await client.cancel()
            await incoming.cancel()
            throw error
        }

        return StartedIncomingSession(
            listener: loopback.listener,
            client: client,
            incoming: incoming
        )
    }
}
