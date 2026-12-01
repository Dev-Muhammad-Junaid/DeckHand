//
//  TypeStatusChip.swift
//  PixelHandCore
//
//  The Type panel's status, in the header (owner testing, build 31).
//
//  Bug 2 (owner agreed): Live's SYNC / BLIND badge sat over the field, its
//  text and placeholder, and the blind reason ran under ACCEPT. The status
//  now lives in the header's app chip as a coloured dot and a short word,
//  "TextEdit · ● Sync", "Claude · ● Blind", and the field gets its whole
//  width. Why it's blind is a tap on the chip's status away (and the
//  pointer's tooltip), never over the field.
//
//  Bug 8: a paste's "Too long to send…" replaced the app's name in the
//  chip until the next app switch. Short notes are now a toast that times
//  out (`TypePanelToast`), and the chip always names the app.
//
//  Bug 7: a modifier tapped once (held for the next key) and one tapped
//  twice (locked) looked the same (`ModifierChipLook`).
//
//  Bug 11: shortcut hints show only with a hardware keyboard
//  (`ShortcutHints`).
//

import Foundation

/// Live's status in the header chip: a dot and a word (never colour
/// alone), and what a tap on it explains.
public struct TypeStatusChip: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        /// The field shows the Mac's text.
        case sync
        /// An edit is on its way.
        case sending
        /// The Mac's text replaced the iPad's, for a moment.
        case macWins
        /// The field can't show the Mac's text; keys still go.
        case blind
        /// A password field: dots only, nothing read or learned.
        case secure
    }

    /// The dot's colour role.
    public enum Tone: String, Sendable, Hashable {
        /// Mint: live.
        case live
        /// The phosphor glow: busy.
        case busy
        /// Amber.
        case warning
        /// Dim ink.
        case dim
        /// Accent ink, with the lock.
        case secure
    }

    public let kind: Kind
    /// The app the keys go to ("Mac" when unknown).
    public let app: String
    /// Why it's blind or secure, in the Mac's words (`TextReadability`).
    public let reason: String?
    /// Protocol 18: what a web engine can't do, for a synced web field
    /// (`TextEngineLimits.note`).
    public var engineNote: String? = nil

    public init(kind: Kind, app: String, reason: String?, engineNote: String? = nil) {
        self.kind = kind
        self.app = app
        self.reason = reason
        self.engineNote = engineNote
    }

    public var word: String {
        switch kind {
        case .sync: "Sync"
        case .sending: "Sending"
        case .macWins: "Mac wins"
        case .blind: "Blind"
        case .secure: "Secure"
        }
    }

    public var tone: Tone {
        switch kind {
        case .sync: .live
        case .sending: .busy
        case .macWins: .warning
        case .blind: .dim
        case .secure: .secure
        }
    }

    /// "TextEdit · ● Sync": how the chip reads (the walks and the large
    /// content viewer use it).
    public var caption: String { "\(app) · ● \(word)" }

    /// What VoiceOver and the walks read: the sync badge's words (the
    /// walks wait for "In sync with the Mac"), or the secure field's.
    public var spokenLabel: String {
        switch kind {
        case .sync: SyncBadge.sync.spokenLabel
        case .sending: SyncBadge.sending.spokenLabel
        case .macWins: SyncBadge.macWins.spokenLabel
        case .blind: SyncBadge.blind.spokenLabel
        case .secure: "Secure field: typing shows as dots"
        }
    }

    /// What a tap on the status explains.
    public var explanation: String {
        switch kind {
        case .sync:
            "The field shows \(app)'s text. Edits and caret moves go straight there." + Self.suffix(engineNote)
        case .sending:
            "Your edit is on its way to \(app)." + Self.suffix(engineNote)
        case .macWins:
            "\(app) changed the text at the same time, so the field now shows the Mac's."
        case .blind:
            "\(reason ?? "The Mac can't show this field's text"). Keys still go to \(app); the field shows only what you type here."
        case .secure:
            "\(reason ?? "Password field: the text stays on the Mac"). Typing shows as dots and isn't learned by the keyboard."
        }
    }

    private static func suffix(_ note: String?) -> String {
        note.map { " " + $0 } ?? ""
    }

    /// The status for the panel now: Live only (Compose doesn't sync), and
    /// only where the panel syncs at all (`hasSync`). `isSecure` comes from
    /// the field's secure classification (owned by the secure-entry rules,
    /// not decided here); `readability` gives the blind reason.
    public static func make(
        mode: TypeMode,
        hasSync: Bool,
        badge: SyncBadge,
        isSecure: Bool,
        readability: TextReadability?,
        frontApp: String?,
        engineNote: String? = nil
    ) -> TypeStatusChip? {
        guard mode == .live, hasSync else { return nil }
        let name = frontApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let app = name.isEmpty ? "Mac" : name
        let reason = readability?.reasonLine
        if isSecure { return TypeStatusChip(kind: .secure, app: app, reason: reason) }
        let kind: Kind = switch badge {
        case .sync: .sync
        case .sending: .sending
        case .macWins: .macWins
        case .blind: .blind
        }
        let note = kind == .blind ? nil : engineNote
        return TypeStatusChip(kind: kind, app: app, reason: kind == .blind ? reason : nil, engineNote: note)
    }
}

// MARK: - Toast

/// A short note over the Type panel that goes by itself (build 31 bug 8):
/// the last paste's outcome, or the sync's "nothing was typed" note. It
/// never takes the header chip.
public struct TypePanelToast: Sendable, Hashable {
    /// How long a toast shows.
    public static let duration = 3.5

    public let text: String
    public let shownAt: Double

    public init(text: String, shownAt: Double) {
        self.text = text
        self.shownAt = shownAt
    }

    public var hidesAt: Double { shownAt + Self.duration }

    public func isVisible(now: Double) -> Bool {
        now >= shownAt && now < hidesAt
    }

    /// The toast to show now: the newest of the paste note (stamped when
    /// it was made) and the sync note (the reconciler times that one out
    /// itself), if still in time.
    public static func current(paste: TypePanelToast?, syncNote: String?, now: Double) -> String? {
        if let paste, paste.isVisible(now: now) { return paste.text }
        return syncNote
    }
}

// MARK: - Modifier chips

/// How a ⌘ ⌥ ⌃ ⇧ chip looks (build 31 bug 7): off, held for the next key
/// (tinted, outlined), or locked (filled, with a small lock).
public enum ModifierChipLook: String, Sendable, Hashable {
    case off
    case once
    case locked

    public init(_ state: ModifierLatch.State) {
        switch state {
        case .off: self = .off
        case .once: self = .once
        case .locked: self = .locked
        }
    }

    /// Filled with the accent.
    public var isFilled: Bool { self == .locked }
    /// The small lock in the cap's corner.
    public var showsLock: Bool { self == .locked }
    /// The accent tint and outline of a once-modifier.
    public var isTinted: Bool { self == .once }
}

// MARK: - Shortcut hints

/// Shortcut hints (the header's ⌘K, the chips' ⌘X / ⌘C) show only when a
/// hardware keyboard can press them (build 31 bug 11): one attached to
/// the iPad, or the Mac's keyboard driving the iPad (Universal Control
/// makes it the iPad's hardware keyboard). The shortcuts themselves stay
/// registered either way, so they're in the iPad's ⌘ menu.
public enum ShortcutHints {
    public static func shows(hardwareKeyboard: Bool) -> Bool { hardwareKeyboard }

    /// A chip's chord, or `nil` when hints are hidden.
    public static func chord(_ chord: String?, hardwareKeyboard: Bool) -> String? {
        guard shows(hardwareKeyboard: hardwareKeyboard), let chord, !chord.isEmpty else { return nil }
        return chord
    }
}
