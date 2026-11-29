//
//  FrontAppTargeting.swift
//  PixelHandCore
//
//  Which Mac app a remote targets (owner testing build 31, bug 3). The
//  Mac reports every app that comes to the front (`apps.activeAppUpdate`),
//  but some of those aren't apps a person works in. They are transient
//  system processes that take the front while their UI is up. When the
//  Mac's pointer moved onto the iPad, Universal Control became the front
//  app: live sync dropped, Live snapped back ("MAC WINS") and Return asked
//  "Send Return to Universal Control?".
//
//  The rule (`DECISIONS.md`, 2026-11-29): while one of these is in front,
//  **keep the last real app as the target, pause sync, and say why**. When
//  a real app comes back, resume. Nothing here blocks, delays or
//  re-activates anything on the Mac; it only decides what remotes show and
//  whether live sync waits. Universal Control keeps working untouched.
//
//  The list (`TransientSystemUI`), and why each is on it:
//  - **Universal Control** (`com.apple.universalcontrol`, process
//    `UniversalControl`): in front while the Mac's pointer and keyboard
//    drive another device. The Mac's own apps keep their state; nothing
//    typed reaches them.
//  - **Control Center** (`com.apple.controlcenter`): its menu-bar modules
//    and panels.
//  - **Notification Center** (`com.apple.notificationcenterui`): the
//    notification list and widgets panel.
//  - **Spotlight** (`com.apple.Spotlight`): the search panel.
//  - **The Dock** (`com.apple.dock`): it is also Mission Control, App
//    Exposé and Launchpad, which take the front while they show.
//  - **The screenshot UI** (`com.apple.screencaptureui`, and the
//    Screenshot app's launcher `com.apple.screenshot.launcher`): the
//    ⇧⌘5 toolbar and the floating thumbnail.
//
//  Deliberately **not** on it:
//  - `loginwindow` and the password prompts (`SecurityAgent`,
//    `coreautha`): the person types a password there, so they stay real
//    targets and the secure-entry rules apply to them.
//  - Finder, System Settings and every other regular app: people work in
//    them.
//  - Pixel Hand's own Mac app (`ContextStripPlan.hostBundleIDs`): its
//    menu-bar panel keeps the previous target too, but it is the user
//    driving Pixel Hand, so nothing pauses (`Decision.ignore`).
//
//  Matching: by bundle ID, case-insensitively. A report without a bundle
//  ID, or with an Apple one (`com.apple.…`) that isn't on the list, is
//  matched by its process or display name instead (letters only,
//  case-insensitive, so "UniversalControl" and "Universal Control" match),
//  so a renamed bundle ID in a later macOS is still caught. A third-party
//  bundle ID is a real app, even if its name happens to be "Dock". The Mac
//  checks the executable's name and the display name
//  (`identify(bundleID:names:)`); remotes only have the display name.
//

import Foundation

/// A system process that takes the front for a moment and must not become
/// the target (see the file comment for the list and why).
public enum TransientSystemUI: String, CaseIterable, Sendable, Hashable, Codable {
    case universalControl
    case controlCenter
    case notificationCenter
    case spotlight
    case dock
    case screenshot

    /// Bundle IDs, lowercased.
    public var bundleIDs: Set<String> {
        switch self {
        case .universalControl: ["com.apple.universalcontrol"]
        case .controlCenter: ["com.apple.controlcenter"]
        case .notificationCenter: ["com.apple.notificationcenterui"]
        case .spotlight: ["com.apple.spotlight"]
        case .dock: ["com.apple.dock"]
        case .screenshot: ["com.apple.screencaptureui", "com.apple.screenshot.launcher"]
        }
    }

    /// Process and display names, folded by `TransientSystemUI.fold`.
    public var names: Set<String> {
        switch self {
        case .universalControl: ["universalcontrol"]
        case .controlCenter: ["controlcenter", "controlcentre"]
        case .notificationCenter: ["notificationcenter", "notificationcentre"]
        case .spotlight: ["spotlight"]
        case .dock: ["dock"]
        case .screenshot: ["screencaptureui", "screenshot"]
        }
    }

    /// What it's called in the reason line.
    public var displayName: String {
        switch self {
        case .universalControl: "Universal Control"
        case .controlCenter: "Control Center"
        case .notificationCenter: "Notification Center"
        case .spotlight: "Spotlight"
        case .dock: "Mission Control"
        case .screenshot: "The screenshot tool"
        }
    }

    /// Why sync waits, in plain words, for the Type panel's status.
    public var pauseReason: String {
        switch self {
        case .universalControl: "Your Mac's pointer is on another device"
        case .dock: "Mission Control is open on the Mac"
        default: "\(displayName) is open on the Mac"
        }
    }

    /// The transient process a front-app report names, if any. A bundle ID
    /// decides when there is one; otherwise the process or display name.
    public static func identify(bundleID: String?, name: String?) -> TransientSystemUI? {
        identify(bundleID: bundleID, names: [name])
    }

    /// The same, trying each name (the Mac: the executable's name, then the
    /// display name).
    public static func identify(bundleID: String?, names: [String?]) -> TransientSystemUI? {
        if let bundleID, !bundleID.isEmpty {
            let id = bundleID.lowercased()
            if let listed = allCases.first(where: { $0.bundleIDs.contains(id) }) { return listed }
            // A third-party app is always a real app.
            guard id.hasPrefix("com.apple.") else { return nil }
        }
        for name in names {
            guard let name else { continue }
            let folded = fold(name)
            guard !folded.isEmpty else { continue }
            if let match = allCases.first(where: { $0.names.contains(folded) }) { return match }
        }
        return nil
    }

    /// Letters and digits only, lowercased: "Universal Control" →
    /// "universalcontrol".
    static func fold(_ name: String) -> String {
        String(name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
}

/// The app a remote targets, kept across transient system UI.
public struct FrontAppTarget: Sendable, Hashable {
    /// A real app the Mac reported in front.
    public struct App: Sendable, Hashable {
        public var name: String
        public var bundleID: String?

        public init(name: String, bundleID: String?) {
            self.name = name
            self.bundleID = bundleID
        }
    }

    /// What one front-app report does.
    public enum Decision: Sendable, Hashable {
        /// A real app: it becomes the target; any pause ends.
        case adopt(App)
        /// A transient system process: keep the target, pause sync.
        case pause(TransientSystemUI)
        /// Pixel Hand's own Mac app: keep the target and the sync state.
        case ignore
    }

    /// The last real app in front (`nil` until one was reported).
    public private(set) var app: App?
    /// The transient process in front now, while sync waits.
    public private(set) var transient: TransientSystemUI?

    public init() {}

    /// Sync waits while a transient process is in front.
    public var isPaused: Bool { transient != nil }

    /// Why sync waits, or `nil`.
    public var pauseReason: String? { transient?.pauseReason }

    /// The decision for a report, without applying it.
    public static func decide(name: String, bundleID: String?) -> Decision {
        if let bundleID, ContextStripPlan.hostBundleIDs.contains(bundleID) {
            return .ignore
        }
        if let transient = TransientSystemUI.identify(bundleID: bundleID, name: name) {
            return .pause(transient)
        }
        return .adopt(App(name: name, bundleID: bundleID))
    }

    /// Applies an `activeAppUpdate`. Returns the decision taken.
    @discardableResult
    public mutating func frontAppChanged(name: String, bundleID: String?) -> Decision {
        let decision = Self.decide(name: name, bundleID: bundleID)
        switch decision {
        case let .adopt(app):
            self.app = app
            transient = nil
        case let .pause(which):
            transient = which
        case .ignore:
            break
        }
        return decision
    }

    /// A new connection: nothing known yet.
    public mutating func reset() {
        self = FrontAppTarget()
    }
}
