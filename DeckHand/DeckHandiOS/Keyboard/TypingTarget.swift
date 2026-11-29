//
//  TypingTarget.swift
//  DeckHandiOS
//
//  The app in front on the Mac, for the keyboard bar's "Typing into …"
//  line and its Return check (VQ-036). The session writes it when the Mac
//  reports the front app; the keyboard bar reads it, wherever it is shown.
//

import Observation
import PixelHandCore

@MainActor
@Observable
final class TypingTarget {
    static let shared = TypingTarget()

    /// The Mac's front app, as it last reported it.
    var frontApp: String?
    /// Its bundle ID, when the Mac reported one.
    var frontBundleID: String?
    /// The Mac's lock state (`system.lockState`). While it's locked the
    /// Type panel's field is in secure entry and Return goes straight
    /// through (build 31 bug 1).
    var macLockState: MacLockState = .unlocked

    /// The last field Live heard about, and the app it was in. Compose
    /// stops the Mac's text reads, so it goes by this: a password field
    /// stays secure in Compose until another app is in front.
    struct FieldNote: Equatable {
        var app: String?
        var readability: TextReadability
    }
    private(set) var lastField: FieldNote?

    /// Live heard what the Mac's field is (`LiveTextSync`).
    func noteField(_ readability: TextReadability) {
        // The lock state itself covers `.locked`; kept, it would hold
        // Compose in secure entry after the unlock.
        guard readability != .locked else { return }
        let note = FieldNote(app: frontApp, readability: readability)
        if lastField != note { lastField = note }
    }

    /// Build 31 bug 1: the field must be in secure entry. `readability` is
    /// the Mac's current text state when Live syncs, else the last one
    /// heard in this app.
    func requiresSecureEntry(readability: TextReadability?) -> Bool {
        let known = readability ?? lastField.flatMap { $0.app == frontApp ? $0.readability : nil }
        return SecureEntryPolicy.isSecure(readability: known, lock: macLockState, frontBundleID: frontBundleID, frontApp: frontApp)
    }

    /// Return goes straight through while the lock banner is up or the
    /// lock screen is in front (build 31 bugs 1 and 3).
    var returnSkipsConfirmation: Bool {
        SecureEntryPolicy.returnSkipsConfirmation(lock: macLockState, frontBundleID: frontBundleID, frontApp: frontApp)
    }

    /// Why live sync waits while Universal Control or other transient
    /// system UI is in front ("Your Mac's pointer is on another device");
    /// `frontApp` stays the last real app meanwhile (build 31, bug 3).
    var pauseReason: String?

    /// ↑/↓ mean shell history there (the arrow joystick labels them).
    var isTerminal: Bool { TerminalApps.isTerminal(bundleID: frontBundleID, name: frontApp) }

    /// What the person typed into; Return to another app asks first.
    var guardrail = TypingTargetGuard()
}
