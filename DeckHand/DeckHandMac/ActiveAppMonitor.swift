//
//  ActiveAppMonitor.swift
//  DeckHandMac
//
//  Tells remotes which app is frontmost. Withheld while the Mac is locked
//  (`LockPolicy.withholdsContext`) and sent again at the unlock.
//
//  `addConnection` / `removeConnection` are also where the Mac system
//  control lane's other monitors learn about connections
//  (`MacSystemSession`), so `ControlReceiver` registers each connection once.
//
//  Build 31, bug 3: Universal Control and other transient system UI are
//  still reported when they come to the front (remotes keep their target
//  and pause live sync on them, Core `FrontAppTarget`), but the monitor
//  remembers the last real app, so a remote that connects, or a Mac that
//  unlocks, while one is up still learns the target first. An activation
//  also tells live text sync to read again once a real app is back.

import AppKit
import Combine
import Foundation
import LoomKit

@MainActor
final class ActiveAppMonitor {
    static let shared = ActiveAppMonitor()

    private var cancellables = Set<AnyCancellable>()
    private var activeConnections: [UUID: LoomConnectionHandle] = [:]
    /// The last real (not transient system UI) app in front.
    private var lastRealApp: (name: String, bundleID: String?)?

    private init() {
        // Observe app activations
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] notification in
                if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   let name = app.localizedName {
                    let transient = app.transientSystemUI
                    let bundleID = app.bundleIdentifier
                    Task { @MainActor in
                        if transient == nil { self?.lastRealApp = (name, bundleID) }
                        FocusTextSync.shared.frontAppChanged()
                        await self?.broadcastActiveApp(name: name, bundleID: bundleID)
                    }
                }
            }
            .store(in: &cancellables)
    }

    /// Register a new connection to receive active app updates.
    /// Also sends the current active app immediately upon connection.
    func addConnection(_ handle: LoomConnectionHandle, id: UUID) {
        // Lock state, display wake and the Spaces snapshot first.
        MacSystemSession.connectionAdded(handle, id: id)
        activeConnections[id] = handle

        // Send current frontmost app immediately (the last real one first
        // when transient system UI is in front).
        guard !isWithheld else { return }
        let reports = currentReports()
        Task {
            for report in reports {
                try? await handle.send(.apps(.activeAppUpdate(name: report.name, bundleID: report.bundleID)))
            }
        }
    }

    func removeConnection(id: UUID) {
        activeConnections.removeValue(forKey: id)
        MacSystemSession.connectionRemoved(id: id)
    }

    /// The Mac locked or unlocked: at the unlock, send the frontmost app.
    func contextVisibilityChanged() {
        guard !isWithheld else { return }
        let reports = currentReports()
        Task {
            for report in reports {
                await broadcastActiveApp(name: report.name, bundleID: report.bundleID)
            }
        }
    }

    /// What a remote needs to know now: the front app, preceded by the
    /// last real app when the front one is transient system UI.
    private func currentReports() -> [(name: String, bundleID: String?)] {
        guard let currentApp = NSWorkspace.shared.frontmostApplication,
              let name = currentApp.localizedName else { return [] }
        if currentApp.transientSystemUI == nil {
            lastRealApp = (name, currentApp.bundleIdentifier)
            return [(name, currentApp.bundleIdentifier)]
        }
        return (lastRealApp.map { [$0] } ?? []) + [(name, currentApp.bundleIdentifier)]
    }

    private var isWithheld: Bool {
        LockPolicy.withholdsContext(MacLockMonitor.shared.state)
    }

    private func broadcastActiveApp(name: String, bundleID: String?) async {
        guard !isWithheld else { return }
        let msg = ControlMessage.apps(.activeAppUpdate(name: name, bundleID: bundleID))
        for handle in activeConnections.values {
            try? await handle.send(msg)
        }
    }
}
