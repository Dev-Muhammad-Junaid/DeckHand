//
//  ControlView.swift
//  DeckHandiOS
//
//  The control screen for one connected Mac. Owns the session, the sheets
//  and the session's lifetime, and shows the Pixel Hand shell
//  (`Shell/PixelHandShell.swift`). The debug-only classic layout was
//  removed (DA-029), so a stale `pixelhand.usesPixelHandShell` value from
//  an old debug build no longer matters.
//  Connection state and the message loop live in `ControlSessionModel`
//  (Control/), captures in `CaptureCoordinator`.
//

import LoomKit
import SwiftUI

struct ControlView: View {
    let connection: LoomConnectionHandle
    let peerName: String
    /// The approval state the root view shows, after timeout mapping.
    let authStatus: String
    let onAuthStatusChanged: (String) -> Void
    let onDisconnect: () -> Void

    @EnvironmentObject private var settings: DeckHandSettings
    @State private var isSettingsPresented = false
    @State private var session: ControlSessionModel

    init(
        connection: LoomConnectionHandle,
        peerName: String,
        authStatus: String,
        onAuthStatusChanged: @escaping (String) -> Void,
        onDisconnect: @escaping () -> Void
    ) {
        self.connection = connection
        self.peerName = peerName
        self.authStatus = authStatus
        self.onAuthStatusChanged = onAuthStatusChanged
        self.onDisconnect = onDisconnect
        _session = State(initialValue: ControlSessionModel(
            connection: connection,
            onAuthStatusChanged: onAuthStatusChanged
        ))
    }

    var body: some View {
        PixelHandShell(
            session: session,
            peerName: peerName,
            authStatus: authStatus,
            onSettings: { isSettingsPresented = true },
            onDisconnect: onDisconnect
        )
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
        // Mirror settings only take effect on the next stream, so a change
        // made while the mirror is up has to restart it.
        .onChange(of: settings.mirrorSharpness) { session.renegotiateMirror(settings: settings) }
        .onChange(of: settings.mirrorFrameRate) { session.renegotiateMirror(settings: settings) }
        .onChange(of: settings.inputSendRate) { _, rate in
            Task { await session.sender?.setSendRate(hz: rate.rawValue) }
        }
        .modifier(ControlCaptureSheets(capture: session.capture, runningBundleIDs: session.runningBundleIDs))
        .macSessionGlance(session) // Multi-Mac lane: live glance for My Macs and the sidebar
        .task {
            await session.run(settings: settings)
        }
        .intentBridge(session: session, settings: settings, macID: connection.peer.deviceID, macName: peerName) // Intents lane
    }
}
