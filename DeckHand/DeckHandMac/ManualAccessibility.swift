//
//  ManualAccessibility.swift
//  DeckHandMac
//
//  `AXManualAccessibility` for Electron apps, shared by the focus tracker
//  (the loupe's geometry, OT-12) and live text sync (an allowed app's text
//  while Live is open, protocol 18). Electron builds its Accessibility
//  tree only for assistive tools and documents this attribute for them;
//  it does nothing in other apps. Core's `ManualAccessibilityClaims` keeps
//  the rules: on for the first holder, off after the last, and only where
//  Pixel Hand turned it on (another tool's setting is left alone).
//  `AXEnhancedUserInterface` is never set: it slows window animations and
//  confuses window managers (`RD-live-sync-and-caret.md` §1.1).
//
//  Thread-safe: the focus reader's queue and the text observer's thread
//  both call in. Every AX call has a 0.1 s messaging timeout.
//
//  Crash safety (`RD` §5): the bundle IDs Pixel Hand turned it on for are
//  kept in `UserDefaults` until it's turned off again; at the next launch
//  `resetLeftovers()` turns it off for any of them still running.
//

import AppKit
import ApplicationServices
import Foundation
import PixelHandCore

final class ManualAccessibility: @unchecked Sendable {
    static let shared = ManualAccessibility()

    private static let attribute = "AXManualAccessibility"
    private static let messagingTimeout: Float = 0.1
    private static let leftoversKey = "focus.manualAccessibilityLeftovers"

    private let lock = NSLock()
    private var claims = ManualAccessibilityClaims()
    /// The bundle IDs behind `claims.turnedOn`, for crash recovery.
    private var bundleIDs: [pid_t: String] = [:]

    private init() {}

    /// Whether the app at `bundlePath` bundles Electron.
    static func bundlesElectron(bundlePath: String?) -> Bool {
        guard let bundlePath else { return false }
        return FileManager.default.fileExists(atPath: bundlePath + "/Contents/Frameworks/Electron Framework.framework")
    }

    /// `holder` wants the tree for `pid`. Turns the attribute on if it's
    /// the first claim and it isn't on already.
    func claim(_ holder: ManualAccessibilityClaims.Holder, pid: pid_t, bundleID: String?) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        lock.lock()
        defer { lock.unlock() }
        let alreadyOn = claims.holders(of: pid).isEmpty && !claims.turnedOn.contains(pid) ? Self.isOn(app) : false
        guard claims.claim(holder, pid: pid, alreadyOn: alreadyOn) == .turnOn else { return }
        let result = AXUIElementSetAttributeValue(app, Self.attribute as CFString, kCFBooleanTrue)
        DeckHandLog.context.info("Focus: AXManualAccessibility on for pid \(pid, privacy: .public) (\(holder.rawValue, privacy: .public)): \(result.rawValue, privacy: .public)")
        guard result == .success else { return }
        claims.didTurnOn(pid: pid)
        if let bundleID {
            bundleIDs[pid] = bundleID
            saveLeftovers()
        }
    }

    /// `holder` is done with `pid` (an app removed from the allow list).
    func release(_ holder: ManualAccessibilityClaims.Holder, pid: pid_t) {
        lock.lock()
        defer { lock.unlock() }
        if claims.release(holder, pid: pid) == .turnOff { turnOff(pid) }
    }

    /// `holder` is done with every process (Live closed, the loupe stopped).
    func releaseAll(_ holder: ManualAccessibilityClaims.Holder) {
        lock.lock()
        defer { lock.unlock() }
        for pid in claims.releaseAll(holder) { turnOff(pid) }
    }

    /// `holder` is done with every process of `bundleID` (Remove in
    /// Settings while Live is open).
    func release(_ holder: ManualAccessibilityClaims.Holder, bundleID: String) {
        let pids = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(\.processIdentifier)
        for pid in pids { release(holder, pid: pid) }
    }

    /// At launch: turn it off where an earlier run left it on (a crash).
    func resetLeftovers() {
        let leftovers = UserDefaults.standard.stringArray(forKey: Self.leftoversKey) ?? []
        guard !leftovers.isEmpty else { return }
        for bundleID in Set(leftovers) {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
                let element = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
                let result = AXUIElementSetAttributeValue(element, Self.attribute as CFString, kCFBooleanFalse)
                DeckHandLog.context.info("Focus: AXManualAccessibility left on by an earlier run, off for pid \(app.processIdentifier, privacy: .public): \(result.rawValue, privacy: .public)")
            }
        }
        UserDefaults.standard.removeObject(forKey: Self.leftoversKey)
    }

    // MARK: Private (under `lock`)

    private func turnOff(_ pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let result = AXUIElementSetAttributeValue(app, Self.attribute as CFString, kCFBooleanFalse)
        DeckHandLog.context.info("Focus: AXManualAccessibility off for pid \(pid, privacy: .public): \(result.rawValue, privacy: .public)")
        bundleIDs[pid] = nil
        saveLeftovers()
    }

    private func saveLeftovers() {
        let ids = Array(Set(bundleIDs.values)).sorted()
        if ids.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.leftoversKey)
        } else {
            UserDefaults.standard.set(ids, forKey: Self.leftoversKey)
        }
    }

    private static func isOn(_ app: AXUIElement) -> Bool {
        var current: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, attribute as CFString, &current) == .success else { return false }
        return (current as? NSNumber)?.boolValue == true
    }
}
