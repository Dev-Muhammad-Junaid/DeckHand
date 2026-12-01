//
//  LiveSyncWebTests.swift
//  PixelHandCoreTests
//
//  Live text sync, Phase 2 (protocol 18): web and Electron text, off by
//  default and allowed per app. The allow-list rules, which apps can be
//  allowed, the Mac's answer to `allowTextReading`, readability inside an
//  allowed app (secure fields stay secure), how web fields are written,
//  `AXManualAccessibility` claims, the iPad's Allow flow and its words,
//  the reconciler typing at the Mac's caret, the protocol gates, and logs
//  that never carry text.
//

import Foundation
@testable import PixelHandCore
import Testing

private let claude = "com.anthropic.claudefordesktop"
private let slack = "com.tinyspeck.slackmacgap"
private let safari = "com.apple.Safari"
private let chrome = "com.google.Chrome"

// MARK: - Which apps

@Suite struct WebTextPolicyTests {
    @Test("Bundle IDs from a remote: reverse-DNS characters only, with a dot, not too long")
    func bundleIDs() {
        for good in [claude, slack, safari, "com.todesktop.230313mzl4w4u92", "notion.id", "a.b_c-d"] {
            #expect(WebTextPolicy.isValidBundleID(good), "\(good)")
        }
        for bad in ["", "claude", ".com.x", "com.x.", "com..x", "com.x y", "com.x/../y", "com.\u{0}x", "com.é", String(repeating: "a.", count: 200)] {
            #expect(!WebTextPolicy.isValidBundleID(bad), "\(bad)")
        }
    }

    @Test("Web apps can be allowed; Chromium browsers, terminals, auth prompts and System Settings can't")
    func canAllow() {
        for app in [claude, slack, safari, "com.microsoft.VSCode", "com.hnc.Discord", "notion.id", "com.apple.mail"] {
            #expect(WebTextPolicy.canAllow(bundleID: app), "\(app)")
        }
        for app in [chrome, "com.microsoft.edgemac", "company.thebrowser.Browser", "com.brave.Browser",
                    "com.apple.Terminal", "com.googlecode.iterm2",
                    "com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.systempreferences"] {
            #expect(!WebTextPolicy.canAllow(bundleID: app), "\(app)")
        }
        #expect(!WebTextPolicy.canAllow(bundleID: nil))
        #expect(!WebTextPolicy.canAllow(bundleID: "not a bundle"))
    }

    @Test("Electron: by the bundled framework, or a known bundle ID")
    func electron() {
        #expect(WebTextPolicy.isElectron(bundleID: "com.example.unknown", bundlesElectronFramework: true))
        #expect(WebTextPolicy.isElectron(bundleID: claude, bundlesElectronFramework: false))
        #expect(WebTextPolicy.isElectron(bundleID: slack, bundlesElectronFramework: false))
        #expect(!WebTextPolicy.isElectron(bundleID: safari, bundlesElectronFramework: false))
        #expect(!WebTextPolicy.isElectron(bundleID: nil, bundlesElectronFramework: false))
        #expect(WebTextPolicy.engine(isElectron: true) == .electron)
        #expect(WebTextPolicy.engine(isElectron: false) == .webKit)
    }

    @Test("Writing: select then type where the caret can be placed; else typing at the caret")
    func writeAccess() {
        func access(_ engine: TextEngine, _ path: WebTextPolicy.ReadPath, settable: Bool, caret: Bool = true, editable: Bool = true) -> [Bool] {
            let a = WebTextPolicy.writeAccess(engine: engine, path: path, axSelectionSettable: settable, caretKnown: caret, editable: editable)
            return [a.canSetSelection, a.canEdit]
        }
        // Native: as Phase 1.
        #expect(access(.native, .control, settable: true) == [true, true])
        #expect(access(.native, .control, settable: false) == [false, true])
        // Safari <input>/<textarea>: AX where settable, else arrows.
        #expect(access(.webKit, .control, settable: true) == [true, true])
        #expect(access(.webKit, .control, settable: false) == [false, true])
        // Safari contenteditable: arrows from the marker caret.
        #expect(access(.webKit, .markers, settable: true) == [false, true])
        // Electron: AX selection on a control, else typing at the caret.
        #expect(access(.electron, .control, settable: true) == [true, true])
        #expect(access(.electron, .control, settable: false) == [false, false])
        #expect(access(.electron, .markers, settable: true) == [false, false])
        // The caret unknown: mirror only.
        #expect(access(.webKit, .markers, settable: false, caret: false) == [false, false])
        #expect(access(.webKit, .control, settable: true, caret: false) == [false, false])
        // Not editable: nothing.
        #expect(access(.webKit, .control, settable: true, editable: false) == [false, false])
    }

    @Test("The Mac's answer: locked, unsupported, remembered, not in front, busy, join, ask")
    func decide() {
        var list = WebTextAllowList()
        let webOff = TextReadability.webOff(app: "Claude", bundleID: claude, denied: false)
        func decide(_ app: String, current: TextReadability? = webOff, lock: MacLockState = .unlocked, asking: String? = nil) -> WebTextPolicy.Decision {
            WebTextPolicy.decide(bundleID: app, current: current, list: list, lock: lock, asking: asking)
        }
        #expect(decide(claude) == .prompt)
        #expect(decide(claude, lock: .screenLocked) == .answer(.refused(reason: .locked)))
        #expect(decide(claude, lock: .offConsole) == .answer(.refused(reason: .locked)))
        #expect(decide(chrome, current: .unsupported(app: "Chrome")) == .answer(.refused(reason: .unsupported)))
        #expect(decide("com.apple.Terminal") == .answer(.refused(reason: .unsupported)))
        // Only the app whose web text is off now.
        #expect(decide(slack) == .answer(.refused(reason: .notInFront)))
        #expect(decide(claude, current: .yes) == .answer(.refused(reason: .notInFront)))
        #expect(decide(claude, current: nil) == .answer(.refused(reason: .notInFront)))
        // One confirmation at a time.
        #expect(decide(claude, asking: claude) == .join)
        #expect(decide(claude, asking: slack) == .answer(.refused(reason: .busy)))
        // Remembered either way: nothing is shown again.
        list.record(bundleID: claude, name: "Claude", allowed: true, at: Date(timeIntervalSince1970: 1))
        #expect(decide(claude) == .answer(.allowed))
        list.record(bundleID: claude, name: "Claude", allowed: false, at: Date(timeIntervalSince1970: 2))
        #expect(decide(claude) == .answer(.denied))
        #expect(decide(claude, current: .yes) == .answer(.denied))
        // Removed: asked again.
        list.remove(claude)
        #expect(decide(claude) == .prompt)
    }
}

// MARK: - The allow list

@Suite struct WebTextAllowListTests {
    let day = Date(timeIntervalSince1970: 86_400)

    @Test("Off by default; allowed and denied are both remembered; Remove forgets")
    func remembers() {
        var list = WebTextAllowList()
        #expect(list.permission(for: claude) == .off)
        #expect(list.permission(for: nil) == .off)
        list.record(bundleID: claude, name: "Claude", allowed: true, at: day)
        list.record(bundleID: slack, name: "Slack", allowed: false, at: day)
        #expect(list.permission(for: claude) == .allowed)
        #expect(list.permission(for: slack) == .denied)
        #expect(list.allowed.map(\.bundleID) == [claude])
        #expect(list.denied.map(\.bundleID) == [slack])
        // A new decision replaces the old.
        list.record(bundleID: slack, name: "Slack", allowed: true, at: day)
        #expect(list.permission(for: slack) == .allowed)
        #expect(list.entries.count == 2)
        do { let result = list.remove(claude); #expect(result) }
        do { let result = list.remove(claude); #expect(!result) }
        #expect(list.permission(for: claude) == .off)
    }

    @Test("Apps that can't be allowed are never recorded")
    func refusesUnallowable() {
        var list = WebTextAllowList()
        list.record(bundleID: chrome, name: "Chrome", allowed: true, at: day)
        list.record(bundleID: "com.apple.Terminal", name: "Terminal", allowed: true, at: day)
        list.record(bundleID: "bad id", name: "Bad", allowed: true, at: day)
        #expect(list.entries.isEmpty)
        #expect(list.permission(for: chrome) == .off)
    }

    @Test("Sorted by name for the Settings list; names are trimmed and capped")
    func sortedAndClean() {
        var list = WebTextAllowList()
        list.record(bundleID: slack, name: "Slack", allowed: true, at: day)
        list.record(bundleID: claude, name: "  claude ", allowed: true, at: day)
        list.record(bundleID: "com.example.blank", name: "   ", allowed: true, at: day)
        list.record(bundleID: "com.example.long", name: String(repeating: "x", count: 300), allowed: true, at: day)
        #expect(list.allowed.first?.name == "claude")
        let blank = list.entries.first(where: { $0.bundleID == "com.example.blank" })
        let long = list.entries.first(where: { $0.bundleID == "com.example.long" })
        #expect(blank?.name == "com.example.blank")
        #expect(long?.name.count == 80)
    }

    @Test("Storage round-trips; garbage or unallowable stored entries are dropped")
    func storage() {
        var list = WebTextAllowList()
        list.record(bundleID: claude, name: "Claude", allowed: true, at: day)
        list.record(bundleID: slack, name: "Slack", allowed: false, at: day)
        let back = WebTextAllowList.decode(list.encoded())
        #expect(back == list)
        #expect(WebTextAllowList.decode(nil).entries.isEmpty)
        #expect(WebTextAllowList.decode(Data("{not json".utf8)).entries.isEmpty)
        let tampered = #"[{"bundleID":"com.google.Chrome","name":"Chrome","allowed":true,"decidedAt":0},{"bundleID":"com.anthropic.claudefordesktop","name":"Claude","allowed":true,"decidedAt":0}]"#
        let read = WebTextAllowList.decode(Data(tampered.utf8))
        #expect(read.entries.map(\.bundleID) == [claude])
    }

    @Test("At most 200 apps; the oldest decisions go first")
    func capped() {
        var list = WebTextAllowList()
        for i in 0..<(WebTextAllowList.maxEntries + 5) {
            list.record(bundleID: "com.example.app\(i)", name: "App \(i)", allowed: true, at: Date(timeIntervalSince1970: Double(i)))
        }
        #expect(list.entries.count == WebTextAllowList.maxEntries)
        #expect(list.permission(for: "com.example.app0") == .off)
        #expect(list.permission(for: "com.example.app204") == .allowed)
    }
}

// MARK: - Readability with the list

@Suite struct WebReadabilityTests {
    func readability(
        lock: MacLockState = .unlocked, secureInput: Bool = false, hasFocus: Bool = true,
        role: String? = "AXTextArea", subrole: String? = nil, web: Bool = true,
        app: String = "Claude", bundleID: String? = claude,
        webText: WebTextPermission = .allowed, electron: Bool = false, editable: Bool = false,
        labels: [String] = [], roleDescription: String? = nil
    ) -> TextReadability {
        TextSyncPolicy.readability(
            lock: lock, secureInput: secureInput, hasFocus: hasFocus, axRole: role, axSubrole: subrole,
            inWebContent: web, appName: app, bundleID: bundleID, characterCount: 10, hasInsertionPointLine: true,
            axRoleDescription: roleDescription, labels: labels,
            webText: webText, isElectron: electron, isEditable: editable
        )
    }

    @Test("Off by default: webOff names the app and its bundle ID")
    func offByDefault() {
        #expect(readability(webText: .off) == .webOff(app: "Claude", bundleID: claude, denied: false))
        #expect(readability(app: "Safari", bundleID: safari, webText: .off) == .webOff(app: "Safari", bundleID: safari, denied: false))
        #expect(readability(webText: .denied) == .webOff(app: "Claude", bundleID: claude, denied: true))
        // No bundle ID to ask about: nothing can be allowed.
        #expect(readability(bundleID: nil, webText: .off) == .webOff(app: "Claude", bundleID: nil, denied: false))
    }

    @Test("An Electron app that isn't allowed reads webOff even with no focused element")
    func electronNoTree() {
        #expect(readability(hasFocus: false, role: nil, web: false, webText: .off, electron: true) == .webOff(app: "Claude", bundleID: claude, denied: false))
        #expect(readability(hasFocus: false, role: nil, web: false, webText: .allowed, electron: true) == .noField)
    }

    @Test("Allowed: text roles and contenteditable read; other web elements don't")
    func allowed() {
        #expect(readability(role: "AXTextField") == .yes)
        #expect(readability(role: "AXTextArea") == .yes)
        #expect(readability(role: "AXComboBox") == .yes)
        #expect(readability(role: "AXGroup", editable: true) == .yes)
        #expect(readability(role: "AXWebArea", editable: true) == .yes)
        #expect(readability(role: "AXGroup") == .noField)
        #expect(readability(role: "AXButton") == .noField)
        #expect(readability(role: "AXTextArea", web: false, electron: true) == .yes)
    }

    @Test("Chrome stays unsupported whatever the list says")
    func chromeUnsupported() {
        #expect(readability(app: "Google Chrome", bundleID: chrome, webText: .allowed) == .unsupported(app: "Google Chrome"))
        #expect(readability(app: "Google Chrome", bundleID: chrome, webText: .off) == .unsupported(app: "Google Chrome"))
        #expect(readability(app: "Arc", bundleID: "company.thebrowser.Browser", webText: .allowed, electron: true) == .unsupported(app: "Arc"))
    }

    @Test("Secure inside an allowed app: password fields, secure input, labels, lock")
    func secureStillWins() {
        #expect(readability(role: "AXTextField", subrole: "AXSecureTextField", app: "Safari", bundleID: safari) == .secure)
        #expect(readability(role: "AXSecureTextField", app: "Safari", bundleID: safari) == .secure)
        #expect(readability(secureInput: true) == .secure)
        #expect(readability(role: "AXTextField", labels: ["Password"]) == .secure)
        #expect(readability(role: "AXTextField", roleDescription: "secure text field") == .secure)
        #expect(readability(lock: .screenLocked) == .locked)
        #expect(readability(lock: .offConsole, electron: true) == .locked)
        // An Electron app's password box, allowed or not.
        #expect(readability(role: "AXTextField", subrole: "AXSecureTextField", webText: .off, electron: true) == .secure)
    }

    @Test("Native fields are unchanged by the list")
    func nativeUnchanged() {
        #expect(readability(web: false, app: "TextEdit", bundleID: "com.apple.TextEdit", webText: .off) == .yes)
        #expect(readability(web: false, app: "Terminal", bundleID: "com.apple.Terminal", webText: .allowed) == .terminal)
    }

    @Test("The remote can ask only about an allowable webOff that isn't denied")
    func allowableApp() {
        #expect(TextReadability.webOff(app: "Claude", bundleID: claude, denied: false).allowableApp?.bundleID == claude)
        #expect(TextReadability.webOff(app: "Claude", bundleID: claude, denied: true).allowableApp == nil)
        #expect(TextReadability.webOff(app: "Claude", bundleID: nil, denied: false).allowableApp == nil)
        #expect(TextReadability.webOff(app: "Claude", bundleID: "", denied: false).allowableApp == nil)
        #expect(TextReadability.yes.allowableApp == nil)
        #expect(TextReadability.webOff(app: "Claude", bundleID: claude, denied: true).reasonLine == "Web text is off for Claude")
    }
}

// MARK: - AXManualAccessibility

@Suite struct ManualAccessibilityClaimsTests {
    @Test("On for the first holder, off after the last, only where Pixel Hand turned it on")
    func claims() {
        var c = ManualAccessibilityClaims()
        do { let result = c.claim(.liveText, pid: 42, alreadyOn: false); #expect(result == .turnOn) }
        c.didTurnOn(pid: 42)
        do { let result = c.claim(.focusGeometry, pid: 42, alreadyOn: true); #expect(result == .none) }
        do { let result = c.release(.liveText, pid: 42); #expect(result == .none) } // the loupe still needs it
        do { let result = c.release(.focusGeometry, pid: 42); #expect(result == .turnOff) }
        #expect(c.holders(of: 42).isEmpty)
        #expect(c.turnedOn.isEmpty)
    }

    @Test("Another assistive tool's setting is left alone")
    func someoneElses() {
        var c = ManualAccessibilityClaims()
        do { let result = c.claim(.liveText, pid: 7, alreadyOn: true); #expect(result == .none) }
        do { let result = c.release(.liveText, pid: 7); #expect(result == .none) }
    }

    @Test("Releasing twice or without a claim does nothing; releaseAll turns off only ours")
    func releaseAll() {
        var c = ManualAccessibilityClaims()
        do { let result = c.release(.liveText, pid: 1); #expect(result == .none) }
        do { let result = c.claim(.liveText, pid: 1, alreadyOn: false); #expect(result == .turnOn) }
        c.didTurnOn(pid: 1)
        do { let result = c.claim(.liveText, pid: 2, alreadyOn: true); #expect(result == .none) }
        do { let result = c.claim(.liveText, pid: 3, alreadyOn: false); #expect(result == .turnOn) }
        c.didTurnOn(pid: 3)
        do { let result = c.claim(.focusGeometry, pid: 3, alreadyOn: true); #expect(result == .none) }
        do { let result = c.releaseAll(.liveText); #expect(result == [1]) }
        do { let result = c.release(.liveText, pid: 1); #expect(result == .none) }
        do { let result = c.releaseAll(.focusGeometry); #expect(result == [3]) }
        c.forget(pid: 3)
        #expect(c.turnedOn.isEmpty)
    }
}

// MARK: - The iPad's Allow flow

@Suite struct WebTextAllowFlowTests {
    let off = TextReadability.webOff(app: "Claude", bundleID: claude, denied: false)

    @Test("webOff offers Allow with the reason line; anything else offers nothing")
    func offer() {
        let flow = WebTextAllowFlow()
        let offer = flow.offer(for: off, now: 0)
        #expect(offer?.line == "Web text is off for Claude")
        #expect(offer?.button == "Allow")
        #expect(offer?.bundleID == claude)
        #expect(offer?.isWaiting == false)
        #expect(flow.offer(for: .yes, now: 0) == nil)
        #expect(flow.offer(for: .unsupported(app: "Google Chrome"), now: 0) == nil)
        #expect(flow.offer(for: nil, now: 0) == nil)
        // No bundle ID: the reason, no button.
        let bare = flow.offer(for: .webOff(app: "Claude", bundleID: nil, denied: false), now: 0)
        #expect(bare?.button == nil && bare?.line == "Web text is off for Claude")
    }

    @Test("A remembered Don't Allow: no button, and how to change it on the Mac")
    func denied() {
        let offer = WebTextAllowFlow().offer(for: .webOff(app: "Slack", bundleID: slack, denied: true), now: 0)
        #expect(offer?.button == nil)
        #expect(offer?.detail?.contains("Settings › Privacy") == true)
    }

    @Test("Allow → waiting on the Mac → allowed; no double request while waiting")
    func allowed() {
        var flow = WebTextAllowFlow()
        do { let result = flow.request(claude, now: 1); #expect(result) }
        do { let result = flow.request(claude, now: 1.2); #expect(!result) }
        #expect(flow.offer(for: off, now: 1.2)?.isWaiting == true)
        #expect(flow.offer(for: off, now: 1.2)?.button == nil)
        flow.receive(TextReadingAnswer(app: claude, outcome: .asking), now: 1.5)
        do { let result = flow.request(claude, now: 2); #expect(!result) }
        #expect(flow.offer(for: off, now: 2)?.detail == "Check your Mac to allow Claude.")
        flow.receive(TextReadingAnswer(app: claude, outcome: .allowed), now: 5)
        #expect(flow.offer(for: off, now: 5)?.detail == "Allowed. Claude's text shows in a moment.")
        #expect(flow.offer(for: off, now: 5)?.button == nil)
        // The answer fades.
        flow.tick(now: 5 + WebTextAllowFlow.answerShown)
        #expect(flow.phase == .idle)
    }

    @Test("Denied, refused and timed out: the words, and Allow again where it can help")
    func outcomes() {
        func after(_ outcome: TextReadingOutcome) -> WebTextAllowFlow.Offer? {
            var flow = WebTextAllowFlow()
            _ = flow.request(claude, now: 0)
            flow.receive(TextReadingAnswer(app: claude, outcome: outcome), now: 1)
            return flow.offer(for: off, now: 1)
        }
        #expect(after(.denied)?.button == nil)
        #expect(after(.denied)?.detail?.contains("Not allowed on your Mac") == true)
        #expect(after(.refused(reason: .locked))?.detail == "Unlock your Mac first.")
        #expect(after(.refused(reason: .locked))?.button == "Allow")
        #expect(after(.refused(reason: .busy))?.button == "Allow")
        #expect(after(.refused(reason: .timedOut))?.button == "Allow")
        #expect(after(.refused(reason: .notInFront))?.detail == "Claude isn't in front on your Mac any more.")
        #expect(after(.refused(reason: .unsupported))?.button == nil)
    }

    @Test("No answer from the Mac: waits run out, Allow comes back")
    func noAnswer() {
        var flow = WebTextAllowFlow()
        _ = flow.request(claude, now: 0)
        #expect(flow.nextDeadline() == WebTextAllowFlow.sendTimeout)
        flow.tick(now: WebTextAllowFlow.sendTimeout)
        #expect(flow.offer(for: off, now: WebTextAllowFlow.sendTimeout)?.detail == "Your Mac didn't answer. Try again.")
        do { let result = flow.request(claude, now: WebTextAllowFlow.sendTimeout + 1); #expect(result) }
        flow.receive(TextReadingAnswer(app: claude, outcome: .asking), now: 10)
        flow.tick(now: 10 + WebTextAllowFlow.askTimeout)
        #expect(flow.offer(for: off, now: 10 + WebTextAllowFlow.askTimeout)?.button == "Allow")
    }

    @Test("Another app's answer doesn't change this app's offer")
    func otherApp() {
        var flow = WebTextAllowFlow()
        _ = flow.request(slack, now: 0)
        #expect(flow.offer(for: off, now: 0.5)?.button == "Allow")
        #expect(flow.offer(for: off, now: 0.5)?.isWaiting == false)
    }
}

// MARK: - Typing at the Mac's caret

@Suite struct TextSyncAtCaretTests {
    func plan(_ old: String, _ new: String, caret: PixelHandCore.TextRange) -> [TextSyncRawInput]? {
        TextSyncAtCaret.plan(TextEdit.between(old, new), caret: caret, in: old)
    }

    static func isText(_ input: TextSyncRawInput) -> Bool {
        if case .text = input { return true }
        return false
    }

    @Test("Text typed at the caret, Backspaces before it, forward deletes after it")
    func atCaret() {
        #expect(plan("Hello", "Hello!", caret: .caret(5)) == [.text("!")])
        #expect(plan("Hello", "He!llo", caret: .caret(2)) == [.text("!")])
        #expect(plan("Hello", "Hell", caret: .caret(5)) == [.keys(["delete"])])
        #expect(plan("Hello", "He", caret: .caret(5)) == Array(repeating: .keys(["delete"]), count: 3))
        #expect(plan("Hello", "Hllo", caret: .caret(1)) == [.keys(["forwarddelete"])])
        // Autocorrect just before the caret: the word goes and comes back.
        #expect(plan("I saw teh", "I saw the", caret: .caret(9)) == [.keys(["delete"]), .keys(["delete"]), .text("he")])
    }

    @Test("Typing over the Mac's selection replaces all of it")
    func overSelection() {
        #expect(plan("say hello", "say help", caret: PixelHandCore.TextRange(start: 4, length: 5)) == [.text("help")])
        #expect(plan("say hello", "say ", caret: PixelHandCore.TextRange(start: 4, length: 5)) == [.keys(["delete"])])
        #expect(plan("say hello", "say X", caret: PixelHandCore.TextRange(start: 4, length: 5)) == [.text("X")])
        // An edit outside the selection can't be done there.
        #expect(plan("say hello", "Xsay hello", caret: PixelHandCore.TextRange(start: 4, length: 5)) == nil)
    }

    @Test("An edit elsewhere can't be done at the caret")
    func elsewhere() {
        #expect(plan("Hello world", "XHello world", caret: .caret(11)) == nil)
        #expect(plan("Hello world", "Hello wrld", caret: .caret(2)) == nil)
    }

    @Test("Emoji count as one Backspace; long text goes in pieces")
    func unitsAndPieces() {
        #expect(plan("hi 👨‍👩‍👧", "hi ", caret: .caret("hi 👨‍👩‍👧".utf16.count)) == [.keys(["delete"])])
        let long = String(repeating: "a", count: 3_000)
        let pieces = plan("", long, caret: .caret(0))
        #expect(pieces?.count == 3)
        let allText = pieces?.allSatisfy(Self.isText) ?? false
        #expect(allText)
    }
}

// MARK: - The reconciler with web fields

@Suite struct WebReconcilerTests {
    let field = FieldToken(31)

    static func isRaw(_ effect: TextSyncReconciler.Effect) -> Bool {
        if case .sendRaw = effect { return true }
        return false
    }

    static func edit(_ effects: [TextSyncReconciler.Effect]) -> TextEditRequest? {
        for case let .sendEdit(edit) in effects { return edit }
        return nil
    }

    /// An Electron contenteditable: mirrored, typing at the caret.
    func electron(_ value: String, rev: UInt32, sel: PixelHandCore.TextRange? = nil) -> FocusedTextState {
        FocusedTextState(field: field, revision: rev, readable: .yes, window: TextWindow(start: 0, value: value),
                         length: value.utf16.count, selection: sel ?? .caret(value.utf16.count),
                         canSetSelection: false, canEdit: false, engine: .electron)
    }

    /// A Safari contenteditable: editable, caret by arrows.
    func webKit(_ value: String, rev: UInt32, sel: Int? = nil) -> FocusedTextState {
        FocusedTextState(field: field, revision: rev, readable: .yes, window: TextWindow(start: 0, value: value),
                         length: value.utf16.count, selection: .caret(sel ?? value.utf16.count),
                         canSetSelection: false, canEdit: true, engine: .webKit)
    }

    @Test("An allowed web field syncs like a native one: the Mac's text, SYNC")
    func syncs() {
        var r = TextSyncReconciler()
        do { let result = r.receive(electron("Draft a reply", rev: 1), now: 0); #expect(result == [.show(text: "Draft a reply", selection: .caret(13))]) }
        #expect(r.isSynced && r.badge(now: 0) == .sync)
        #expect(electron("x", rev: 1).typesAtCaret)
        #expect(!webKit("x", rev: 1).typesAtCaret)
    }

    @Test("At the caret: typing goes as text, the echo stays while the Mac types, SYNC when it shows")
    func typesAtCaret() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("Hello", rev: 1), now: 0)
        let out = r.localChange(text: "Hello!", selection: .caret(6), composing: false, now: 1)
        #expect(out == [.sendRaw(.text("!"))])
        #expect(r.badge(now: 1) == .sending)
        // A state from before the keys landed doesn't take the echo away.
        do { let result = r.receive(electron("Hello", rev: 2, sel: .caret(5)), now: 1.05); #expect(result == []) }
        #expect(r.text == "Hello!")
        // The Mac shows it: settled, nothing more to send.
        do { let result = r.receive(electron("Hello!", rev: 3), now: 1.1); #expect(result == []) }
        #expect(r.badge(now: 1.1) == .sync)
        #expect(r.text == "Hello!" && r.selection == .caret(6))
    }

    @Test("At the caret: Backspace goes as Delete")
    func backspace() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("Hello", rev: 1), now: 0)
        do { let result = r.localChange(text: "Hell", selection: .caret(4), composing: false, now: 1); #expect(result == [.sendRaw(.keys(["delete"]))]) }
    }

    @Test("At the caret: an edit elsewhere isn't sent; the Mac's text comes back with a note")
    func elsewhere() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("Hello", rev: 1), now: 0)
        let out = r.localChange(text: "XHello", selection: .caret(1), composing: false, now: 1)
        #expect(out == [.show(text: "Hello", selection: .caret(5))])
        #expect(r.note(now: 1) == .typeAtCaret)
        #expect(TextSyncNote.typeAtCaret.line.contains("Mac's caret"))
    }

    @Test("At the caret: a tap doesn't move the Mac's caret; the field's goes back to it")
    func tapSnapsBack() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("Hello world", rev: 1), now: 0)
        let out = r.localSelection(.caret(2), fieldText: "Hello world", now: 1)
        #expect(out == [.show(text: "Hello world", selection: .caret(11))])
    }

    @Test("At the caret: keys (Accept ⇥, the joystick) go without a textSelect, after the text typed before")
    func keys() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("Hi", rev: 1), now: 0)
        do { let result = r.localRaw(.keys(["tab"]), now: 1); #expect(result == [.sendRaw(.keys(["tab"]))]) }
        var s = TextSyncReconciler()
        _ = s.receive(electron("Hi", rev: 1), now: 0)
        _ = s.localChange(text: "Hi!", selection: .caret(3), composing: false, now: 1)
        // The "!" already went as keys at the caret: the Tab follows it in
        // the same ordered outbox, no textSelect between.
        do { let result = s.localRaw(.keys(["tab"]), now: 1.01); #expect(result == [.sendRaw(.keys(["tab"]))]) }
        // The Mac shows both: the field follows.
        _ = s.receive(electron("Hi!", rev: 2), now: 1.1)
        let after = s.receive(electron("Hi!\t", rev: 3), now: 1.2)
        #expect(after == [.show(text: "Hi!\t", selection: .caret(4))])
        #expect(s.badge(now: 1.2) == .sync)
    }

    @Test("At the caret: the Mac's autocorrect shows, never typed back")
    func macAutocorrect() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("teh", rev: 1), now: 0)
        _ = r.localChange(text: "teh ", selection: .caret(4), composing: false, now: 1)
        // The Mac shows something else for longer than the raw timeout.
        let after = r.receive(electron("the ", rev: 2), now: 1.05)
        #expect(after == [])
        let settled = r.tick(now: 1 + TextSyncReconciler.rawTimeout)
        #expect(settled.contains(.show(text: "the ", selection: .caret(4))))
        let sentRaw = settled.contains(where: Self.isRaw)
        #expect(!sentRaw)
    }

    @Test("Safari contenteditable: anchored edits as Phase 1 (the Mac places the caret by arrows)")
    func webKitAnchored() {
        var r = TextSyncReconciler()
        _ = r.receive(webKit("Hello world", rev: 1, sel: 11), now: 0)
        _ = r.localSelection(.caret(5), fieldText: "Hello world", now: 0.5)
        let out = r.localChange(text: "Hello, world", selection: .caret(6), composing: false, now: 1)
        let edit = Self.edit(out)
        #expect(edit?.range == .caret(5))
        #expect(edit?.replacement == ",")
    }

    @Test("Safari contenteditable: the Mac typed elsewhere at the same place → MAC WINS")
    func webKitConflict() {
        var r = TextSyncReconciler()
        _ = r.receive(webKit("Hello", rev: 1), now: 0)
        let out = r.localChange(text: "Hello!", selection: .caret(6), composing: false, now: 1)
        let edit = Self.edit(out)!
        _ = r.receive(webKit("Hello?", rev: 2), now: 1.1)
        let answer = r.receive(TextEditResult(field: field, request: edit.request, outcome: .conflict, revision: 2), now: 1.2)
        #expect(answer.contains(.conflict))
        #expect(r.text == "Hello?")
        #expect(r.badge(now: 1.3) == .macWins)
    }

    @Test("Turning the app off on the Mac goes blind at once")
    func turnedOff() {
        var r = TextSyncReconciler()
        _ = r.receive(electron("secret draft", rev: 1), now: 0)
        let out = r.receive(.unreadable(.webOff(app: "Claude", bundleID: claude, denied: false), field: .none, revision: 1), now: 1)
        #expect(out == [.becameBlind])
        #expect(r.text.isEmpty)
        #expect(!r.isSynced)
    }
}

// MARK: - The status chip's engine note

@Suite struct TextEngineLimitsTests {
    func state(_ engine: TextEngine, canSet: Bool, canEdit: Bool) -> FocusedTextState {
        FocusedTextState(field: FieldToken(1), revision: 1, readable: .yes, window: TextWindow(start: 0, value: "x"),
                         length: 1, selection: .caret(1), canSetSelection: canSet, canEdit: canEdit, engine: engine)
    }

    @Test("Native fields need no note; web fields say where the text came from and what they can't do")
    func notes() {
        #expect(TextEngineLimits.note(for: state(.native, canSet: true, canEdit: true), app: "TextEdit") == nil)
        #expect(TextEngineLimits.note(for: state(.webKit, canSet: true, canEdit: true), app: "Safari") == "Web text from Safari, allowed on your Mac.")
        #expect(TextEngineLimits.note(for: state(.webKit, canSet: false, canEdit: true), app: "Safari")?.contains("arrow keys") == true)
        let atCaret = TextEngineLimits.note(for: state(.electron, canSet: false, canEdit: false), app: "Slack")
        #expect(atCaret?.hasPrefix("Slack's text, allowed on your Mac.") == true)
        #expect(atCaret?.contains("typing goes in at the Mac's caret") == true)
        #expect(TextEngineLimits.note(for: .unreadable(.noField), app: "Slack") == nil)
        #expect(TextEngineLimits.note(for: nil, app: "Slack") == nil)
    }

    @Test("The chip's explanation carries the note when synced, not when blind")
    func chip() {
        let note = "Slack's text, allowed on your Mac."
        let sync = TypeStatusChip.make(mode: .live, hasSync: true, badge: .sync, isSecure: false, readability: .yes, frontApp: "Slack", engineNote: note)
        #expect(sync?.explanation.hasSuffix(note) == true)
        let blind = TypeStatusChip.make(mode: .live, hasSync: true, badge: .blind, isSecure: false,
                                        readability: .webOff(app: "Slack", bundleID: slack, denied: false), frontApp: "Slack", engineNote: note)
        #expect(blind?.explanation.contains(note) == false)
        #expect(blind?.explanation.hasPrefix("Web text is off for Slack") == true)
    }
}

// MARK: - Protocol gates

@Suite struct WebTextGateTests {
    @Test("allowTextReading passes the lock gate (the handler answers locked); answers are Mac → remote")
    func lock() {
        for lock in [MacLockState.screenLocked, .offConsole] {
            #expect(LockPolicy.decide(.system(.allowTextReading(app: claude)), state: lock) == .allow)
        }
        #expect(LockPolicy.decide(.system(.textReadingAnswer(answer: TextReadingAnswer(app: claude, outcome: .allowed))), state: .unlocked) == .allow)
    }

    @Test("A remote's bundle ID is checked; a textReadingAnswer from a remote is dropped")
    func validation() {
        #expect(RemoteInputValidation.sanitize(.system(.allowTextReading(app: claude))) == .system(.allowTextReading(app: claude)))
        #expect(RemoteInputValidation.sanitize(.system(.allowTextReading(app: "claude"))) == nil)
        #expect(RemoteInputValidation.sanitize(.system(.allowTextReading(app: String(repeating: "a.", count: 300)))) == nil)
        #expect(RemoteInputValidation.sanitize(.system(.allowTextReading(app: "com.x\u{202E}y"))) == nil)
        #expect(RemoteInputValidation.sanitize(.system(.textReadingAnswer(answer: TextReadingAnswer(app: claude, outcome: .allowed)))) == nil)
    }

    @Test("A tap on Allow is a person action (the Mac's confirmation needs a lit screen)")
    func wake() {
        #expect(DisplayWakePolicy.isPersonAction(.system(.allowTextReading(app: claude))))
        #expect(!DisplayWakePolicy.isPersonAction(.system(.textReadingAnswer(answer: TextReadingAnswer(app: claude, outcome: .asking)))))
    }

    @Test("Protocol 18 or later (web text arrived in 18)")
    func version() {
        #expect(PixelHandProtocol.version >= 18)
        #expect(PeerCompatibility(peerLoomVersion: 1, peerAppVersion: 17, localLoomVersion: 1) == .updatePeer)
        #expect(PeerCompatibility(peerLoomVersion: 1, peerAppVersion: 17, localLoomVersion: 1).updateMessage(thisDevice: "iPad", peer: "Mac") == "Please update Pixel Hand on your Mac")
    }
}

// MARK: - Logs and diagnostics never carry web text

@Suite struct WebTextLogTests {
    @Test("Web states, answers and reads log sizes and outcomes only: no text, app or bundle ID")
    func noText() {
        let secret = "my bank PIN is 4321"
        let state = FocusedTextState(field: FieldToken(5), revision: 2, readable: .yes, window: TextWindow(start: 0, value: secret),
                                     length: secret.utf16.count, selection: .caret(3), canSetSelection: false, canEdit: false, engine: .electron)
        let off = FocusedTextState.unreadable(.webOff(app: "SecretApp", bundleID: "com.secret.app", denied: true))
        let lines = [
            TextSyncLog.describe(state),
            TextSyncLog.describe(off),
            TextSyncLog.describe(TextReadingAnswer(app: "com.secret.app", outcome: .allowed)),
            TextSyncLog.describe(TextReadingAnswer(app: "com.secret.app", outcome: .refused(reason: .notInFront))),
            TextSyncLog.describeWebRead(engine: .webKit, path: .markers, length: 19, window: PixelHandCore.TextRange(start: 0, length: 19), caretKnown: true),
        ]
        for line in lines {
            #expect(!line.contains("bank"))
            #expect(!line.contains("4321"))
            #expect(!line.contains("SecretApp"))
            #expect(!line.contains("com.secret"))
        }
        #expect(lines[0].contains("electron atCaret"))
        #expect(lines[2] == "textReadingAnswer allowed")
        #expect(lines[4].contains("markers len 19"))
    }

    @Test("The allow list stores names and bundle IDs only, never field text")
    func allowListHoldsNoText() throws {
        var list = WebTextAllowList()
        list.record(bundleID: claude, name: "Claude", allowed: true, at: Date(timeIntervalSince1970: 0))
        let json = String(decoding: try #require(list.encoded()), as: UTF8.self)
        let keys = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]]).first?.keys.sorted()
        #expect(keys == ["allowed", "bundleID", "decidedAt", "name"])
    }
}

// MARK: - The Mac's words

@Suite struct WebTextPromptCopyTests {
    @Test("The confirmation names the app, who asks, that passwords stay hidden, and where to change it")
    func copy() {
        #expect(WebTextPromptCopy.title(app: "Claude") == "Show Claude's text on your iPad?")
        #expect(WebTextPromptCopy.title(app: "Claude", device: "Studio iPad") == "Show Claude's text on “Studio iPad”?")
        let body = WebTextPromptCopy.body(app: "Claude", devices: ["iPad Air"])
        #expect(body.hasPrefix("iPad Air asks to show the text of Claude's fields"))
        #expect(body.contains("Password fields stay hidden"))
        #expect(body.contains("Settings › Privacy"))
        #expect(WebTextPromptCopy.body(app: "Slack", devices: []).hasPrefix("A device asks"))
        #expect(WebTextPromptCopy.body(app: "Slack", devices: ["A", "B", "C"]).hasPrefix("A, B and C ask to show"))
    }
}
