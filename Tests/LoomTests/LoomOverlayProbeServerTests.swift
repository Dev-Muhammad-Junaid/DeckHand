//
//  LoomOverlayProbeServerTests.swift
//  Loom
//
//  Created by Ethan Lipnik on 3/11/26.
//

@testable import Loom
import Darwin
import Foundation
import Testing

@Suite("Loom Overlay Probe Server", .serialized, .timeLimit(.minutes(1)))
struct LoomOverlayProbeServerTests {
    /// Upper bound for one loopback probe round trip. The tests check what the
    /// probe returns, not how fast: the server answers after a main-actor hop
    /// for the published advertisement, which can wait behind other main-actor
    /// work when the whole package runs in parallel on a loaded machine. A
    /// healthy probe still returns in milliseconds; this only bounds a hang.
    static let probeTimeout: Duration = .seconds(20)

    @MainActor
    @Test("Overlay probe publishing works without Bonjour advertising")
    func overlayProbePublishingWorksWithoutBonjourAdvertising() async throws {
        let serviceName = "Overlay Direct Host"
        let probePort = try reserveAvailableTCPPort(excluding: [Loom.defaultOverlayProbePort])
        // In memory: the probe doesn't depend on Keychain storage, and Keychain
        // calls run on the main actor, which these tests share with the probe.
        let identityManager = LoomIdentityManager.inMemory()
        let node = LoomNode(
            configuration: LoomNetworkConfiguration(
                serviceType: uniqueTestServiceType(prefix: "lod"),
                overlayProbePort: probePort,
                enableBonjour: false,
                enablePeerToPeer: false,
                enabledDirectTransports: [.tcp, .udp, .quic]
            ),
            identityManager: identityManager
        )
        let deviceID = UUID(uuidString: "00000000-0000-0000-0000-000000000017")!

        do {
            let ports = try await node.startAuthenticatedAdvertising(
                serviceName: serviceName,
                helloProvider: {
                    LoomSessionHelloRequest(
                        deviceID: deviceID,
                        deviceName: serviceName,
                        deviceType: .mac,
                        advertisement: LoomPeerAdvertisement(
                            deviceID: deviceID,
                            deviceType: .mac
                        )
                    )
                },
                onSession: { _ in }
            )
            let response = try await LoomOverlayProbeClient.probe(
                seed: LoomOverlaySeed(host: "127.0.0.1", probePort: probePort),
                defaultPort: Loom.defaultOverlayProbePort,
                timeout: Self.probeTimeout
            )
            let tcpPort = try #require(ports[.tcp])

            #expect(response.name == serviceName)
            #expect(response.advertisement.deviceID == deviceID)
            #expect(response.advertisement.directTransports.contains(where: {
                $0.transportKind == .tcp && $0.port == tcpPort
            }))
            #expect(response.advertisement.directTransports.contains(where: { $0.transportKind == .udp }))
            #expect(!response.advertisement.directTransports.contains(where: { $0.transportKind == .quic }))
        } catch {
            await node.stopAdvertising()
            throw error
        }

        await node.stopAdvertising()
    }

    @MainActor
    @Test("Probe responses mirror the authenticated advertisement after listener ports are assigned")
    func probeResponseMirrorsAdvertisedPorts() async throws {
        let serviceName = "Overlay Probe Host"
        let probePort = try reserveAvailableTCPPort(excluding: [Loom.defaultOverlayProbePort])
        // In memory: the probe doesn't depend on Keychain storage, and Keychain
        // calls run on the main actor, which these tests share with the probe.
        let identityManager = LoomIdentityManager.inMemory()
        let node = LoomNode(
            configuration: LoomNetworkConfiguration(
                serviceType: uniqueTestServiceType(prefix: "lop"),
                overlayProbePort: probePort,
                enableBonjour: false,
                enablePeerToPeer: false,
                enabledDirectTransports: [.tcp]
            ),
            identityManager: identityManager
        )
        let deviceID = UUID(uuidString: "00000000-0000-0000-0000-000000000015")!

        do {
            let ports = try await node.startAuthenticatedAdvertising(
                serviceName: serviceName,
                helloProvider: {
                    LoomSessionHelloRequest(
                        deviceID: deviceID,
                        deviceName: serviceName,
                        deviceType: .mac,
                        advertisement: LoomPeerAdvertisement(
                            deviceID: deviceID,
                            deviceType: .mac
                        )
                    )
                },
                onSession: { _ in }
            )
            let response = try await LoomOverlayProbeClient.probe(
                seed: LoomOverlaySeed(host: "127.0.0.1", probePort: probePort),
                defaultPort: Loom.defaultOverlayProbePort,
                timeout: Self.probeTimeout
            )

            #expect(response.name == serviceName)
            #expect(response.advertisement.deviceID == deviceID)
            #expect(response.advertisement.directTransports == [
                LoomDirectTransportAdvertisement(
                    transportKind: .tcp,
                    port: try #require(ports[.tcp])
                ),
            ])
        } catch {
            await node.stopAdvertising()
            throw error
        }

        await node.stopAdvertising()
    }

    @MainActor
    @Test("Failed overlay probe startup tears down the TCP advertiser")
    func failedOverlayProbeStartupTearsDownAdvertising() async throws {
        let occupiedServer = LoomOverlayProbeServer(port: try reserveAvailableTCPPort()) {
            LoomOverlayProbeResponse(
                name: "Occupied Probe",
                deviceType: .mac,
                advertisement: LoomPeerAdvertisement(deviceType: .mac)
            )
        }
        let occupiedProbePort = try await occupiedServer.start()
        let controlPort = try reserveAvailableTCPPort(excluding: [occupiedProbePort])
        let deviceID = UUID(uuidString: "00000000-0000-0000-0000-000000000016")!
        let node = LoomNode(
            configuration: LoomNetworkConfiguration(
                serviceType: uniqueTestServiceType(prefix: "lop"),
                controlPort: controlPort,
                overlayProbePort: occupiedProbePort,
                enableBonjour: false,
                enablePeerToPeer: false,
                enabledDirectTransports: [.tcp]
            ),
            identityManager: LoomIdentityManager.inMemory()
        )

        do {
            do {
                _ = try await node.startAuthenticatedAdvertising(
                    serviceName: "Overlay Failure Host",
                    helloProvider: {
                        LoomSessionHelloRequest(
                            deviceID: deviceID,
                            deviceName: "Overlay Failure Host",
                            deviceType: .mac,
                            advertisement: LoomPeerAdvertisement(
                                deviceID: deviceID,
                                deviceType: .mac
                            )
                        )
                    },
                    onSession: { _ in }
                )
                Issue.record("Expected occupied overlay probe port to make advertising fail.")
            } catch {
                #expect(await waitUntilTCPPortCloses(controlPort))
            }
        }

        await node.stopAdvertising()
        await occupiedServer.stop()
    }
}

private func uniqueTestServiceType(prefix: String) -> String {
    "_\(prefix)\(UUID().uuidString.prefix(6).lowercased())._tcp"
}

private func reserveAvailableTCPPort(
    excluding excludedPorts: Set<UInt16> = []
) throws -> UInt16 {
    for _ in 0..<32 {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            continue
        }
        defer {
            close(descriptor)
        }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { reboundPointer in
                bind(descriptor, reboundPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            continue
        }

        var boundAddress = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &boundAddress) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { reboundPointer in
                getsockname(descriptor, reboundPointer, &length)
            }
        }
        guard nameResult == 0 else {
            continue
        }

        let port = UInt16(bigEndian: boundAddress.sin_port)
        if port > 0,
           excludedPorts.contains(port) == false {
            return port
        }
    }

    throw LoomError.protocolError("Unable to reserve an available TCP port.")
}

private func canEstablishTCPConnection(to port: UInt16) -> Bool {
    let descriptor = socket(AF_INET, SOCK_STREAM, 0)
    guard descriptor >= 0 else {
        return false
    }
    defer {
        close(descriptor)
    }

    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    return withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { reboundPointer in
            connect(descriptor, reboundPointer, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
        }
    }
}

private func waitUntilTCPPortCloses(
    _ port: UInt16,
    // Polls until the port closes, so a healthy teardown still returns at once.
    // The bound is wide because the listener's cancellation is delivered on a
    // global queue that can lag on a loaded machine.
    timeout: Duration = .seconds(10)
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if canEstablishTCPConnection(to: port) == false {
            return true
        }
        try? await Task.sleep(for: .milliseconds(25))
    }
    return false
}
