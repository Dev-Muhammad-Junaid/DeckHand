//
//  SecureFieldPolicy.swift
//  PixelHandCore
//
//  Build 31 bug 1 (P1, security): which of the Mac's focused fields are
//  **secure**, so their text is never read, never sent and never shown in
//  plain on the remote. Kept pure so every rule is tested here; the Mac's
//  readers (`FocusTextObserver`, `FocusReader`) gather the facts and ask.
//
//  A field is secure when any of these holds (checked before any value is
//  read, never after):
//
//  1. Secure event input is on (`IsSecureEventInputEnabled()`, TN2150):
//     some process has a password field focused, whichever one.
//  2. The Mac is locked or off console (`MacLockState.isLocked`): the lock
//     screen's password box, whatever Accessibility says about it.
//  3. The focused element, or the app in front, belongs to a process that
//     only ever asks for credentials: `loginwindow` (the lock screen and
//     the login window), `SecurityAgent` (the "… wants to make changes"
//     sheet), the Touch ID / password sheets of LocalAuthentication
//     (`coreautha`), and the account / keychain prompts. Matched by
//     bundle ID and by executable name, so a renamed bundle still counts.
//  4. System Settings (and its pane extensions): every text input but its
//     search field. Users & Groups' password boxes live in an extension
//     process and don't always say `AXSecureTextField`; the owner saw one
//     typed in plain (build 31).
//  5. The element says so: `AXSecureTextField` as role or subrole, or a
//     role, subrole or role description naming "secure" or "password"
//     (macOS says "secure text field"), or a description, title,
//     placeholder or identifier naming a password, passcode or PIN.
//  6. **Unknown while guarded:** a field of unknown type (no focus, no
//     role, or a role that isn't text) while the Mac is locked or a secure
//     input session is active. (1) and (2) already cover it; it's stated
//     separately so a change to them can't drop it.
//
//  Everything here is about names and roles, never about a field's text.
//

import Foundation

/// What the Mac knows about the focused field before reading any of its
/// text.
public struct SecureFieldFacts: Equatable, Sendable {
    /// The Mac's lock state when the field was looked at.
    public var lock: MacLockState
    /// `IsSecureEventInputEnabled()`.
    public var secureInput: Bool
    /// The app in front (`NSWorkspace.frontmostApplication`).
    public var frontBundleID: String?
    public var frontName: String?
    /// The process that owns the focused element (`AXUIElementGetPid`),
    /// which may not be the app in front: a SecurityAgent sheet, a pane
    /// extension of System Settings.
    public var ownerBundleID: String?
    /// The owner's executable name (`loginwindow`, `SecurityAgent`).
    public var ownerName: String?
    /// Whether any element has focus.
    public var hasFocus: Bool
    public var axRole: String?
    public var axSubrole: String?
    /// `AXRoleDescription` ("secure text field").
    public var axRoleDescription: String?
    /// `AXDescription`, `AXTitle`, `AXPlaceholderValue`, `AXIdentifier`
    /// and the like: labels, never the value.
    public var labels: [String]

    public init(
        lock: MacLockState = .unlocked,
        secureInput: Bool = false,
        frontBundleID: String? = nil,
        frontName: String? = nil,
        ownerBundleID: String? = nil,
        ownerName: String? = nil,
        hasFocus: Bool = true,
        axRole: String? = nil,
        axSubrole: String? = nil,
        axRoleDescription: String? = nil,
        labels: [String] = []
    ) {
        self.lock = lock
        self.secureInput = secureInput
        self.frontBundleID = frontBundleID
        self.frontName = frontName
        self.ownerBundleID = ownerBundleID
        self.ownerName = ownerName
        self.hasFocus = hasFocus
        self.axRole = axRole
        self.axSubrole = axSubrole
        self.axRoleDescription = axRoleDescription
        self.labels = labels
    }
}

public enum SecureFieldPolicy {
    /// Why a field counts as secure (for tests and the Mac's log, which
    /// names the rule, never the field's text).
    public enum Reason: String, Equatable, Sendable {
        case secureInput
        case locked
        case authProcess
        case systemSettings
        case secureRole
        case passwordLabel
        case unknownWhileGuarded
    }

    /// Processes that only show credential prompts: the lock screen and
    /// login window, authorization sheets, LocalAuthentication's Touch ID /
    /// password sheet, account and keychain prompts.
    public static let authBundleIDs: Set<String> = [
        "com.apple.loginwindow",
        "com.apple.SecurityAgent",
        "com.apple.coreautha",
        "com.apple.CoreAuthUI",
        "com.apple.LocalAuthentication.UIAgent",
        "com.apple.LocalAuthenticationUIService",
        "com.apple.AccountAuthenticationDialog",
        "com.apple.authorizationhost",
        "com.apple.screensaver.engine",
        "com.apple.ScreenSaver.Engine",
        "com.apple.keychainaccess.KeychainAccessAgent",
        "com.apple.UserNotificationCenter",
    ]

    /// The same processes by executable name (lower-cased).
    public static let authProcessNames: Set<String> = [
        "loginwindow",
        "securityagent",
        "coreautha",
        "coreauthui",
        "localauthenticationuiservice",
        "authorizationhost",
        "accountauthenticationdialog",
        "screensaverengine",
        "lockscreen",
        "usernotificationcenter",
    ]

    /// System Settings / System Preferences.
    public static let settingsBundleIDs: Set<String> = [
        "com.apple.systempreferences",
        "com.apple.Settings",
    ]

    /// Words in a role, subrole or role description that mean a secure
    /// field.
    static let secureRoleWords = ["secure", "password"]
    /// Words in a field's labels that mean it takes a secret.
    static let secretLabelWords = ["password", "passcode", "passphrase", "pin code", "secure", "mot de passe", "passwort", "contraseña", "パスワード", "密码", "密碼", "암호"]

    /// Whether the field is secure.
    public static func isSecure(_ facts: SecureFieldFacts) -> Bool {
        reason(facts) != nil
    }

    /// The first rule that makes the field secure, `nil` when none does.
    public static func reason(_ facts: SecureFieldFacts) -> Reason? {
        if facts.secureInput { return .secureInput }
        if facts.lock.isLocked { return .locked }
        if isAuthProcess(bundleID: facts.ownerBundleID, name: facts.ownerName)
            || isAuthProcess(bundleID: facts.frontBundleID, name: facts.frontName) {
            return .authProcess
        }
        if hasSecureRole(facts) { return .secureRole }
        if hasSecretLabel(facts.labels) { return .passwordLabel }
        if isSystemSettings(facts), facts.hasFocus, !isSearchField(facts) {
            return .systemSettings
        }
        if (facts.lock.isLocked || facts.secureInput), !isKnownText(facts) {
            return .unknownWhileGuarded
        }
        return nil
    }

    /// `loginwindow`, `SecurityAgent`, LocalAuthentication's sheet, …
    public static func isAuthProcess(bundleID: String?, name: String?) -> Bool {
        if let bundleID {
            if authBundleIDs.contains(bundleID) { return true }
            let lower = bundleID.lowercased()
            if authBundleIDs.contains(where: { $0.lowercased() == lower }) { return true }
            if lower.hasPrefix("com.apple."), lower.contains("securityagent") || lower.contains("loginwindow") || lower.contains("coreauth") {
                return true
            }
        }
        if let name {
            let lower = name.lowercased().replacingOccurrences(of: " ", with: "")
            if authProcessNames.contains(lower) { return true }
        }
        return false
    }

    /// System Settings, or one of its pane extensions (Users & Groups runs
    /// in its own process, `com.apple.….settings.extension`-like IDs).
    static func isSystemSettings(_ facts: SecureFieldFacts) -> Bool {
        for id in [facts.ownerBundleID, facts.frontBundleID].compactMap({ $0 }) {
            if settingsBundleIDs.contains(id) { return true }
            let lower = id.lowercased()
            if lower.hasPrefix("com.apple.systempreferences") { return true }
            if lower.hasPrefix("com.apple."), lower.contains("settings.extension") || lower.contains("settingsextension") || lower.hasSuffix(".prefpane") {
                return true
            }
        }
        return false
    }

    static func hasSecureRole(_ facts: SecureFieldFacts) -> Bool {
        for name in [facts.axRole, facts.axSubrole, facts.axRoleDescription].compactMap({ $0 }) {
            let lower = name.lowercased()
            if secureRoleWords.contains(where: { lower.contains($0) }) { return true }
        }
        return false
    }

    static func hasSecretLabel(_ labels: [String]) -> Bool {
        for label in labels {
            let lower = label.lowercased()
            if secretLabelWords.contains(where: { lower.contains($0) }) { return true }
            // "PIN" as a word, not inside "spinner" or "Pinned".
            let words = lower.split(whereSeparator: { !$0.isLetter })
            if words.contains("pin") { return true }
        }
        return false
    }

    static func isSearchField(_ facts: SecureFieldFacts) -> Bool {
        facts.axSubrole == "AXSearchField" || facts.axRole == "AXSearchField"
    }

    /// A role Pixel Hand knows as text.
    static func isKnownText(_ facts: SecureFieldFacts) -> Bool {
        guard facts.hasFocus else { return false }
        switch FocusReading.role(axRole: facts.axRole, axSubrole: facts.axSubrole) {
        case .textField, .textArea, .comboBox: return true
        case .webArea, .other: return false
        }
    }
}
