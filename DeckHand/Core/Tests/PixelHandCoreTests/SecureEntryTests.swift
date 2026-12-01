//
//  SecureEntryTests.swift
//  PixelHandCoreTests
//
//  Build 31 bug 1 (P1, security): the Mac's password typed from the iPad
//  showed in the Live field and the keyboard's suggestion bar. The Mac's
//  secure-field rules (`SecureFieldPolicy`, through
//  `TextSyncPolicy.readability`) and the iPad's secure entry
//  (`SecureEntryPolicy`, `SecureEntryTraits`, `SecureEntryBuffer`).
//

import Testing
@testable import PixelHandCore

/// `TextSyncPolicy.readability` with the facts the Mac gathers.
private func readability(
    lock: MacLockState = .unlocked,
    secureInput: Bool = false,
    hasFocus: Bool = true,
    role: String? = "AXTextField",
    subrole: String? = nil,
    inWeb: Bool = false,
    app: String? = "TextEdit",
    bundleID: String? = "com.apple.TextEdit",
    ownerBundleID: String? = nil,
    ownerName: String? = nil,
    roleDescription: String? = nil,
    labels: [String] = []
) -> TextReadability {
    TextSyncPolicy.readability(
        lock: lock, secureInput: secureInput, hasFocus: hasFocus,
        axRole: role, axSubrole: subrole, inWebContent: inWeb,
        appName: app, bundleID: bundleID,
        characterCount: 10, hasInsertionPointLine: true,
        ownerBundleID: ownerBundleID ?? bundleID, ownerName: ownerName,
        axRoleDescription: roleDescription, labels: labels
    )
}

@Suite("Secure fields on the Mac (build 31 bug 1)")
struct SecureFieldPolicyTests {
    @Test("The lock screen (loginwindow) is secure, by front app or by the field's owner")
    func loginwindow() {
        #expect(readability(app: "loginwindow", bundleID: "com.apple.loginwindow") == .secure)
        // The front app still says TextEdit; the field is loginwindow's.
        #expect(readability(ownerBundleID: "com.apple.loginwindow", ownerName: "loginwindow") == .secure)
        // By executable name alone.
        #expect(readability(ownerBundleID: "com.example.unknown", ownerName: "loginwindow") == .secure)
        // Even with no field focused, or an element of unknown type.
        #expect(readability(hasFocus: false, role: nil, app: "loginwindow", bundleID: "com.apple.loginwindow") == .secure)
        #expect(readability(role: "AXGroup", app: "loginwindow", bundleID: "com.apple.loginwindow") == .secure)
    }

    @Test("A locked Mac reads .locked, and every field then counts as secure")
    func lockedMac() {
        for lock in [MacLockState.screenLocked, .offConsole] {
            #expect(readability(lock: lock) == .locked)
            #expect(readability(lock: lock, role: "AXGroup") == .locked)
            #expect(SecureFieldPolicy.isSecure(SecureFieldFacts(lock: lock, hasFocus: false)))
            #expect(SecureFieldPolicy.isSecure(SecureFieldFacts(lock: lock, axRole: "AXTextArea")))
        }
    }

    @Test("SecurityAgent and auth prompts are secure, whatever app is in front")
    func securityAgent() {
        // "Installer wants to make changes": SecurityAgent's sheet over
        // the app in front.
        #expect(readability(app: "Installer", bundleID: "com.apple.installer", ownerBundleID: "com.apple.SecurityAgent", ownerName: "SecurityAgent") == .secure)
        // Touch ID / password sheet (LocalAuthentication).
        #expect(readability(ownerBundleID: "com.apple.coreautha", ownerName: "coreautha") == .secure)
        #expect(readability(ownerBundleID: nil, ownerName: "SecurityAgent") == .secure)
        #expect(SecureFieldPolicy.reason(SecureFieldFacts(ownerBundleID: "com.apple.SecurityAgent", axRole: "AXTextField")) == .authProcess)
    }

    @Test("System Settings' text inputs are secure, its search field isn't")
    func systemSettings() {
        // Users & Groups' password box: a plain AXTextField in a pane
        // extension's process (build 31: shown in plain).
        #expect(readability(app: "System Settings", bundleID: "com.apple.systempreferences",
                            ownerBundleID: "com.apple.Users-Groups-Settings.extension", ownerName: "UsersGroupsSettings") == .secure)
        #expect(readability(app: "System Settings", bundleID: "com.apple.systempreferences") == .secure)
        #expect(readability(role: "AXGroup", app: "System Settings", bundleID: "com.apple.systempreferences") == .secure)
        #expect(SecureFieldPolicy.reason(SecureFieldFacts(frontBundleID: "com.apple.systempreferences", axRole: "AXTextField")) == .systemSettings)
        // Its sidebar search stays an ordinary field.
        #expect(readability(subrole: "AXSearchField", app: "System Settings", bundleID: "com.apple.systempreferences") == .yes)
    }

    @Test("AXSecureTextField and secure subroles or role descriptions are secure")
    func secureRoles() {
        #expect(readability(role: "AXSecureTextField") == .secure)
        #expect(readability(role: "AXTextField", subrole: "AXSecureTextField") == .secure)
        #expect(readability(role: "AXTextField", roleDescription: "secure text field") == .secure)
        #expect(readability(role: "AXTextField", subrole: "AXPasswordField") == .secure)
    }

    @Test("A field labelled as a password, passcode or PIN is secure; look-alike words aren't")
    func passwordLabels() {
        #expect(readability(labels: ["Password"]) == .secure)
        #expect(readability(labels: ["Enter your passcode"]) == .secure)
        #expect(readability(labels: ["PIN"]) == .secure)
        #expect(readability(labels: ["Mot de passe"]) == .secure)
        #expect(readability(labels: ["Spinner", "Pinned notes", "Shopping list"]) == .yes)
    }

    @Test("Secure event input on makes any field secure, a TextEdit document too")
    func secureEventInput() {
        #expect(readability(secureInput: true, role: "AXTextArea") == .secure)
        #expect(readability(secureInput: true, hasFocus: false, role: nil) == .secure)
        #expect(SecureFieldPolicy.reason(SecureFieldFacts(secureInput: true, axRole: "AXTextArea")) == .secureInput)
    }

    @Test("A field of unknown type is secure while locked or under secure input, not otherwise")
    func unknownWhileGuarded() {
        let unknown = SecureFieldFacts(hasFocus: true, axRole: "AXGroup")
        #expect(!SecureFieldPolicy.isSecure(unknown))
        var locked = unknown
        locked.lock = .screenLocked
        #expect(SecureFieldPolicy.isSecure(locked))
        var guarded = unknown
        guarded.secureInput = true
        #expect(SecureFieldPolicy.isSecure(guarded))
        var nothing = SecureFieldFacts(lock: .offConsole, hasFocus: false)
        #expect(SecureFieldPolicy.isSecure(nothing))
        nothing.lock = .unlocked
        #expect(!SecureFieldPolicy.isSecure(nothing))
        #expect(readability(role: "AXGroup") == .noField)
    }

    @Test("Safari's password field is secure before it's web content")
    func safariPassword() {
        #expect(readability(role: "AXTextField", subrole: "AXSecureTextField", inWeb: true, app: "Safari", bundleID: "com.apple.Safari") == .secure)
        #expect(readability(role: "AXTextField", inWeb: true, app: "Safari", bundleID: "com.apple.Safari", labels: ["Password"]) == .secure)
        // Its ordinary fields stay "web text is off".
        #expect(readability(role: "AXTextField", inWeb: true, app: "Safari", bundleID: "com.apple.Safari") == .webOff(app: "Safari", bundleID: "com.apple.Safari", denied: false))
    }

    @Test("A normal TextEdit field stays readable, not secure")
    func textEditStaysNormal() {
        #expect(readability(role: "AXTextArea") == .yes)
        #expect(readability(role: "AXTextField") == .yes)
        let facts = SecureFieldFacts(frontBundleID: "com.apple.TextEdit", frontName: "TextEdit", ownerBundleID: "com.apple.TextEdit", ownerName: "TextEdit", axRole: "AXTextArea", axRoleDescription: "text entry area", labels: ["Untitled"])
        #expect(SecureFieldPolicy.reason(facts) == nil)
        #expect(!SecureEntryPolicy.isSecure(readability: .yes, lock: .unlocked, frontBundleID: "com.apple.TextEdit", frontApp: "TextEdit"))
    }
}

@Suite("Secure entry on the iPad (build 31 bug 1)")
struct SecureEntryPolicyTests {
    @Test("Secure and locked fields, a locked Mac and the lock screen in front all mean secure entry")
    func whenSecure() {
        #expect(SecureEntryPolicy.isSecure(readability: .secure, lock: .unlocked, frontBundleID: "com.apple.Safari", frontApp: "Safari"))
        #expect(SecureEntryPolicy.isSecure(readability: .locked, lock: .unlocked, frontBundleID: nil, frontApp: nil))
        // No text state yet (Compose, the classic layout): the lock banner
        // is enough.
        #expect(SecureEntryPolicy.isSecure(readability: nil, lock: .screenLocked, frontBundleID: "com.apple.TextEdit", frontApp: "TextEdit"))
        #expect(SecureEntryPolicy.isSecure(readability: nil, lock: .offConsole, frontBundleID: nil, frontApp: nil))
        // The lock screen or an auth prompt in front.
        #expect(SecureEntryPolicy.isSecure(readability: nil, lock: .unlocked, frontBundleID: "com.apple.loginwindow", frontApp: "loginwindow"))
        #expect(SecureEntryPolicy.isSecure(readability: .noField, lock: .unlocked, frontBundleID: nil, frontApp: "SecurityAgent"))
        // A stale "readable" never wins over the lock.
        #expect(SecureEntryPolicy.isSecure(readability: .yes, lock: .screenLocked, frontBundleID: "com.apple.TextEdit", frontApp: "TextEdit"))
    }

    @Test("Ordinary targets stay out of secure entry")
    func whenNotSecure() {
        for reason in [TextReadability.yes, .webOff(app: "Claude", bundleID: "com.anthropic.claudefordesktop", denied: false), .unsupported(app: "Chrome"), .terminal, .noField] {
            #expect(!SecureEntryPolicy.isSecure(readability: reason, lock: .unlocked, frontBundleID: "com.apple.TextEdit", frontApp: "TextEdit"))
        }
        #expect(!SecureEntryPolicy.isSecure(readability: nil, lock: .unlocked, frontBundleID: nil, frontApp: nil))
    }

    @Test("The traits lock the keyboard down: secure entry, nothing learned, suggested, kept or copied")
    func traits() {
        let traits = SecureEntryTraits.secure
        #expect(traits.locksDownKeyboard)
        #expect(traits.secureTextEntry)
        #expect(traits.autocorrection == .off)
        #expect(traits.spellChecking == .off)
        #expect(traits.inlinePrediction == .off)
        #expect(traits.smartQuotes == .off && traits.smartDashes == .off && traits.smartInsertDelete == .off)
        #expect(traits.autocapitalization == .off)
        #expect(traits.writingTools == .off && traits.mathCompletion == .off)
        // Never a password content type (it would offer and save the
        // iPad's own credentials), never left to iOS's guess.
        #expect(traits.textContentType == "")
        #expect(!traits.allowsUndo && !traits.allowsCopy && !traits.keepsPlainText)
        #expect(SecureEntryTraits.forSecure(true) == .secure)
        #expect(SecureEntryTraits.forSecure(false) == nil)
        var loose = traits
        loose.textContentType = nil
        #expect(!loose.locksDownKeyboard)
    }

    @Test("The buffer shows dots only and sends each keystroke as it's typed")
    func bufferTyping() {
        var buffer = SecureEntryBuffer()
        var sent: [TypingEdit] = []
        for (index, character) in "hunter2".enumerated() {
            sent.append(buffer.apply(rangeStart: index, rangeLength: 0, replacement: String(character)))
        }
        #expect(sent.map(\.insert).joined() == "hunter2")
        #expect(sent.allSatisfy { $0.deletes == 0 })
        #expect(buffer.count == 7)
        #expect(buffer.display == "•••••••")
        #expect(buffer.display.allSatisfy { $0 == SecureEntryPolicy.dot })
        // Backspace: one dot, one Backspace on the Mac.
        #expect(buffer.apply(rangeStart: 6, rangeLength: 1, replacement: "") == TypingEdit(deletes: 1, insert: ""))
        #expect(buffer.count == 6)
    }

    @Test("Return ends the entry and clears the dots; a short range deletes to the end")
    func bufferReturnAndRanges() {
        var buffer = SecureEntryBuffer(count: 5)
        #expect(buffer.apply(rangeStart: 5, rangeLength: 0, replacement: "\n") == TypingEdit(deletes: 0, insert: "\n"))
        #expect(buffer.count == 0)
        #expect(buffer.display.isEmpty)
        // A replacement short of the end: Backspaces from the end, so the
        // Mac and the dots agree.
        buffer = SecureEntryBuffer(count: 5)
        #expect(buffer.apply(rangeStart: 2, rangeLength: 1, replacement: "x") == TypingEdit(deletes: 3, insert: "x"))
        #expect(buffer.count == 3)
        // Out of range is clamped.
        #expect(buffer.apply(rangeStart: 99, rangeLength: 4, replacement: "") == TypingEdit(deletes: 0, insert: ""))
        // An emoji is one dot.
        buffer = SecureEntryBuffer()
        _ = buffer.apply(rangeStart: 0, rangeLength: 0, replacement: "👩‍👩‍👧")
        #expect(buffer.display == "•")
        buffer.clear()
        #expect(buffer.count == 0)
    }

    @Test("The buffer keeps a count and nothing else")
    func bufferKeepsNoText() {
        var buffer = SecureEntryBuffer()
        _ = buffer.apply(rangeStart: 0, rangeLength: 0, replacement: "s3cret")
        let stored = Mirror(reflecting: buffer).children.map { $0.value }
        #expect(stored.count == 1)
        #expect(stored.allSatisfy { $0 is Int })
        #expect(!String(describing: buffer).contains("s3cret"))
        #expect(!SecureEntryPolicy.accessibilityValue(count: buffer.count).contains("s3cret"))
        #expect(SecureEntryPolicy.accessibilityValue(count: 6) == "Secure entry, 6 characters")
        #expect(SecureEntryPolicy.accessibilityValue(count: 1) == "Secure entry, 1 character")
    }

    @Test("Return goes straight through while locked or at the lock screen, and still asks elsewhere")
    func returnWhileUnlocking() {
        var guardrail = TypingTargetGuard()
        guardrail.typed(into: "TextEdit")
        // Unlocking: the guard alone would ask "Send Return to loginwindow?".
        #expect(guardrail.shouldConfirmReturn(frontApp: "loginwindow"))
        #expect(SecureEntryPolicy.returnSkipsConfirmation(lock: .unlocked, frontBundleID: "com.apple.loginwindow", frontApp: "loginwindow"))
        #expect(SecureEntryPolicy.returnSkipsConfirmation(lock: .screenLocked, frontBundleID: "com.apple.TextEdit", frontApp: "TextEdit"))
        // An ordinary app switch still asks.
        #expect(guardrail.shouldConfirmReturn(frontApp: "Messages"))
        #expect(!SecureEntryPolicy.returnSkipsConfirmation(lock: .unlocked, frontBundleID: "com.apple.MobileSMS", frontApp: "Messages"))
    }
}
