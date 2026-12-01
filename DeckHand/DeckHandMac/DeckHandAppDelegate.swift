//
//  DeckHandAppDelegate.swift
//  DeckHandMac
//
//  Owns the menu-bar status item directly via NSStatusItem instead of
//  SwiftUI's MenuBarExtra.
//
//  MenuBarExtra works, but it gives us no handle on the underlying
//  NSStatusItem, so we can't set `behavior`, pin visibility, or size the
//  panel from AppKit. Owning the item keeps all of that explicit and lets
//  the popover derive its height from the SwiftUI content instead of a
//  hard-coded frame.
//
//  Note: if the icon is missing entirely, that is almost never this file.
//  See MenuBarStatusItems-macOS26.md — launching the executable directly
//  (Xcode's Run button) permanently breaks menu-bar registration for that
//  bundle identifier on macOS 26. Launch through LaunchServices instead.
//

import AppKit
import Combine
import Loom
import LoomKit
import SwiftUI

@MainActor
final class DeckHandAppDelegate: NSObject, NSApplicationDelegate {
    /// The Loom runtime + receiver. Created here so its lifetime matches the
    /// app process (previously a SwiftUI @StateObject on MacHostApp).
    private let daemon = MacDaemon()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var iconController: StatusItemIconController?
    private var pendingRequestsObserver: AnyCancellable?
    private var webTextPromptObserver: AnyCancellable?
    private var pendingRequests = 0
    private var webTextPrompts = 0
    private var liveConnections = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Perf lane: until the status item and panel are up and the run
        // loop turns (Points of Interest).
        let launchPerf = PixelHandPerf.begin(.launchToInteractive)
        defer { DispatchQueue.main.async { PixelHandPerf.end(launchPerf) } }
        // Accessory = menu-bar utility, no Dock icon, doesn't steal focus.
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Stable autosave key so the menu bar tracks this one item across
        // launches instead of inventing fresh "Item-0" indices.
        item.autosaveName = "DeckHandStatusItem"
        // Empty behavior: the user can't drag the icon out of the menu bar,
        // and removal can never terminate the app.
        item.behavior = []
        item.isVisible = true
        if let button = item.button {
            // The icon's dot hand, drawn as a template image so it adapts to
            // the transparent Tahoe menu bar. Being drawn rather than looked
            // up, it can't fail to resolve and collapse the item to zero width.
            iconController = StatusItemIconController(button: button)
            iconController?.readiness = { [daemon] in
                (running: daemon.container?.mainContext.isRunning ?? false, failed: daemon.fatalStartupError != nil)
            }
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item

        pendingRequestsObserver = DeviceAuthorizationManager.shared.$pendingConnections
            .receive(on: RunLoop.main)
            .sink { [weak self] pending in
                MainActor.assumeIsolated {
                    self?.pendingRequests = pending.count
                    self?.refreshIcon()
                }
            }
        // Protocol 18: an iPad asking to show an app's web text counts as a
        // waiting request, like a pairing request.
        webTextPromptObserver = WebTextAccess.shared.$prompt
            .receive(on: RunLoop.main)
            .sink { [weak self] prompt in
                MainActor.assumeIsolated {
                    self?.webTextPrompts = prompt == nil ? 0 : 1
                    self?.refreshIcon()
                }
            }
        WebTextPrompter.shared.start()
        // AXManualAccessibility a crashed run left on in Electron apps.
        ManualAccessibility.shared.resetLeftovers()
        daemon.receiver.onLiveConnectionsChanged = { [weak self] count in
            self?.liveConnections = count
            AppUpdater.shared.liveConnections = count
            self?.refreshIcon()
        }

        let popover = NSPopover()
        popover.behavior = .transient // closes when you click away, like a menu-bar panel
        // Perf lane: the panel's clocks run only while it is shown.
        popover.delegate = self
        // Size from the SwiftUI content. MacMenuBarView fixes its width but not
        // its height, so a hard-coded contentSize leaves Auto Layout with an
        // ambiguous vertical dimension.
        let hosting = NSHostingController(rootView: rootView())
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        self.popover = popover

        // Sparkle: scheduled update checks, plus the panel's "Check for Updates…".
        AppUpdater.shared.start()
    }

    private func refreshIcon() {
        iconController?.update(pendingRequests: pendingRequests + webTextPrompts, liveConnections: liveConnections)
    }

    /// Keep the process alive even with no visible windows — it's a resident
    /// menu-bar agent.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @ViewBuilder
    private func rootView() -> some View {
        if let container = daemon.container {
            MacMenuBarView(receiver: daemon.receiver)
                .loomContainer(container, autostart: false)
                .environmentObject(DeviceAuthorizationManager.shared)
                .environmentObject(daemon)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pixel Hand failed to start")
                    .font(.headline)
                Text(daemon.fatalStartupError ?? "Unknown error")
                    .font(.caption)
                    .foregroundStyle(PixelHandTheme.ink2)
                    .textSelection(.enabled)
            }
            .padding(16)
            .frame(width: 280)
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

// MARK: - Panel presence (perf lane)

extension DeckHandAppDelegate: NSPopoverDelegate {
    func popoverWillShow(_ notification: Notification) {
        MenuBarPanelPresence.shared.setShown(true)
    }

    func popoverDidClose(_ notification: Notification) {
        MenuBarPanelPresence.shared.setShown(false)
    }
}
