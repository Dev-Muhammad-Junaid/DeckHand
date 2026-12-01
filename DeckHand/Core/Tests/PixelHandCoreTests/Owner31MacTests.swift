//
//  Owner31MacTests.swift
//  PixelHandCoreTests
//
//  Owner testing, build 31 (`LANE-owner31-mac.md`): bug 3 (Universal
//  Control and other transient system UI keep the last real app as the
//  target and pause sync), bug 6 (the Send sheet's draft survives a
//  rotation) and the dock's app search (ranking and sections).
//

import Foundation
@testable import PixelHandCore
import Testing

// MARK: - Bug 3: transient system UI

@Suite("Transient system UI")
struct TransientSystemUITests {
    @Test("Universal Control is recognised by bundle ID, in any case")
    func universalControlByBundleID() {
        #expect(TransientSystemUI.identify(bundleID: "com.apple.universalcontrol", name: "Universal Control") == .universalControl)
        #expect(TransientSystemUI.identify(bundleID: "com.apple.UniversalControl", name: nil) == .universalControl)
    }

    @Test("Without a bundle ID, the process or display name decides")
    func byName() {
        #expect(TransientSystemUI.identify(bundleID: nil, name: "UniversalControl") == .universalControl)
        #expect(TransientSystemUI.identify(bundleID: nil, name: "Universal Control") == .universalControl)
        #expect(TransientSystemUI.identify(bundleID: "", name: "universal control") == .universalControl)
        #expect(TransientSystemUI.identify(bundleID: nil, name: "Control Centre") == .controlCenter)
        #expect(TransientSystemUI.identify(bundleID: nil, name: "screencaptureui") == .screenshot)
        #expect(TransientSystemUI.identify(bundleID: nil, name: "TextEdit") == nil)
        #expect(TransientSystemUI.identify(bundleID: nil, name: "  ") == nil)
        #expect(TransientSystemUI.identify(bundleID: nil, name: nil) == nil)
    }

    @Test("Every listed system process is recognised by its bundle ID")
    func listed() {
        let cases: [(String, TransientSystemUI)] = [
            ("com.apple.controlcenter", .controlCenter),
            ("com.apple.notificationcenterui", .notificationCenter),
            ("com.apple.Spotlight", .spotlight),
            ("com.apple.dock", .dock),
            ("com.apple.screencaptureui", .screenshot),
            ("com.apple.screenshot.launcher", .screenshot),
        ]
        for (id, expected) in cases {
            #expect(TransientSystemUI.identify(bundleID: id, name: "x") == expected, "\(id)")
        }
    }

    @Test("An unlisted Apple bundle ID falls back to the process name (a renamed bundle)")
    func appleFallback() {
        #expect(TransientSystemUI.identify(bundleID: "com.apple.UniversalControlAgent", names: ["UniversalControl", "Universal Control"]) == .universalControl)
        #expect(TransientSystemUI.identify(bundleID: "com.apple.TextEdit", names: ["TextEdit", "TextEdit"]) == nil)
        #expect(TransientSystemUI.identify(bundleID: nil, names: [nil, "Spotlight"]) == .spotlight)
    }

    @Test("A real app's bundle ID wins over a system-looking name")
    func bundleIDWins() {
        #expect(TransientSystemUI.identify(bundleID: "com.example.dock", name: "Dock") == nil)
        #expect(TransientSystemUI.identify(bundleID: "com.example.spotlight-notes", name: "Spotlight") == nil)
    }

    @Test("Password and lock screen processes are never transient (they stay targets)")
    func passwordsStayTargets() {
        for id in ["com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.coreautha", "com.apple.finder", "com.apple.systempreferences"] {
            #expect(TransientSystemUI.identify(bundleID: id, name: "x") == nil, "\(id)")
        }
        #expect(TransientSystemUI.identify(bundleID: nil, name: "loginwindow") == nil)
    }

    @Test("Universal Control's reason is the owner's words; others name the UI")
    func reasons() {
        #expect(TransientSystemUI.universalControl.pauseReason == "Your Mac's pointer is on another device")
        #expect(TransientSystemUI.spotlight.pauseReason == "Spotlight is open on the Mac")
        #expect(TransientSystemUI.dock.pauseReason == "Mission Control is open on the Mac")
        for ui in TransientSystemUI.allCases {
            #expect(!ui.pauseReason.isEmpty && !ui.bundleIDs.isEmpty && !ui.names.isEmpty)
            // Bundle IDs and names are stored folded, so matching is exact.
            #expect(ui.bundleIDs.allSatisfy { $0 == $0.lowercased() })
            #expect(ui.names.allSatisfy { TransientSystemUI.fold($0) == $0 })
        }
    }
}

@Suite("Front app target")
struct FrontAppTargetTests {
    @Test("Universal Control keeps the last real app and pauses; the app's return resumes")
    func universalControlRoundTrip() {
        var target = FrontAppTarget()
        target.frontAppChanged(name: "TextEdit", bundleID: "com.apple.TextEdit")
        #expect(target.app?.name == "TextEdit" && !target.isPaused)

        let decision = target.frontAppChanged(name: "Universal Control", bundleID: "com.apple.universalcontrol")
        #expect(decision == .pause(.universalControl))
        #expect(target.app?.name == "TextEdit")
        #expect(target.isPaused && target.pauseReason == "Your Mac's pointer is on another device")

        target.frontAppChanged(name: "TextEdit", bundleID: "com.apple.TextEdit")
        #expect(target.app?.bundleID == "com.apple.TextEdit" && !target.isPaused && target.pauseReason == nil)
    }

    @Test("Coming back to a different app adopts it")
    func backToAnotherApp() {
        var target = FrontAppTarget()
        target.frontAppChanged(name: "TextEdit", bundleID: "com.apple.TextEdit")
        target.frontAppChanged(name: "Universal Control", bundleID: "com.apple.universalcontrol")
        target.frontAppChanged(name: "Notes", bundleID: "com.apple.Notes")
        #expect(target.app?.name == "Notes" && !target.isPaused)
    }

    @Test("One transient UI after another keeps the target and updates the reason")
    func chained() {
        var target = FrontAppTarget()
        target.frontAppChanged(name: "Xcode", bundleID: "com.apple.dt.Xcode")
        target.frontAppChanged(name: "Spotlight", bundleID: "com.apple.Spotlight")
        target.frontAppChanged(name: "Universal Control", bundleID: "com.apple.universalcontrol")
        #expect(target.app?.name == "Xcode" && target.transient == .universalControl)
    }

    @Test("Pixel Hand's own menu-bar panel keeps the target and doesn't touch the pause")
    func hostIgnored() {
        var target = FrontAppTarget()
        target.frontAppChanged(name: "Safari", bundleID: "com.apple.Safari")
        #expect(target.frontAppChanged(name: "Pixel Hand", bundleID: "com.widgetsflow.pixelhand.mac") == .ignore)
        #expect(target.app?.name == "Safari" && !target.isPaused)
        target.frontAppChanged(name: "Universal Control", bundleID: "com.apple.universalcontrol")
        target.frontAppChanged(name: "Pixel Hand", bundleID: "com.widgetsflow.pixelhand.mac")
        #expect(target.isPaused)
    }

    @Test("Transient UI first, before any real app: no target, paused")
    func transientFirst() {
        var target = FrontAppTarget()
        target.frontAppChanged(name: "Universal Control", bundleID: "com.apple.universalcontrol")
        #expect(target.app == nil && target.isPaused)
        target.reset()
        #expect(target.app == nil && !target.isPaused)
    }

    @Test("An app without a bundle ID is adopted unless its name is a system process")
    func noBundleID() {
        var target = FrontAppTarget()
        #expect(target.frontAppChanged(name: "Some Tool", bundleID: nil) == .adopt(.init(name: "Some Tool", bundleID: nil)))
        #expect(target.frontAppChanged(name: "UniversalControl", bundleID: nil) == .pause(.universalControl))
        #expect(target.app?.name == "Some Tool")
    }
}

// MARK: - Bug 3: the reconciler pauses

@Suite("Live sync pause")
struct LiveSyncPauseTests {
    let field = FieldToken(9)

    func state(_ value: String, rev: UInt32, field: FieldToken? = nil, readable: TextReadability = .yes) -> FocusedTextState {
        guard readable == .yes else { return .unreadable(readable, field: field ?? self.field, revision: rev) }
        return FocusedTextState(
            field: field ?? self.field,
            revision: rev,
            readable: .yes,
            window: TextWindow(start: 0, value: value),
            length: value.utf16.count,
            selection: .caret(value.utf16.count),
            canSetSelection: true,
            canEdit: true
        )
    }

    func synced(_ value: String) -> TextSyncReconciler {
        var r = TextSyncReconciler()
        _ = r.receive(state(value, rev: 1), now: 0)
        return r
    }

    func edits(_ effects: [TextSyncReconciler.Effect]) -> [TextEditRequest] {
        effects.compactMap { if case let .sendEdit(edit) = $0 { edit } else { nil } }
    }

    let reason = TransientSystemUI.universalControl.pauseReason

    @Test("Paused: the Mac's states are held, nothing goes out, the reason shows")
    func holds() {
        var r = synced("Hello")
        r.pause(reason: reason)
        #expect(r.isPaused && r.statusReason == reason && r.badge(now: 1) == .blind)
        // Universal Control in front: the Mac reports no field. Held.
        #expect(r.receive(state("", rev: 2, readable: .noField), now: 1).isEmpty)
        #expect(r.isSynced && r.text == "Hello")
        // Typing in the field (the Mac's keyboard drives the iPad): kept, not sent.
        #expect(r.localChange(text: "Hello there", selection: .caret(11), composing: false, now: 2).isEmpty)
        #expect(r.localSelection(.caret(3), now: 2.1).isEmpty)
        #expect(r.localRaw(.keys(["tab"]), now: 2.2).isEmpty)
        #expect(r.text == "Hello there")
    }

    @Test("Resume with nothing changed on the Mac: what was typed goes out as one edit")
    func resumeSendsTyping() {
        var r = synced("Hello")
        r.pause(reason: reason)
        _ = r.localChange(text: "Hello there", selection: .caret(11), composing: false, now: 1)
        let out = r.resume(now: 2)
        let sent = edits(out)
        #expect(sent.count == 1)
        #expect(sent.first?.range == .caret(5) && sent.first?.replacement == " there")
        #expect(!r.isPaused && r.statusReason == nil && r.badge(now: 2) == .sending)
    }

    @Test("Resume after the Mac changed elsewhere: both changes kept")
    func resumeMerges() {
        var r = synced("Hello world")
        r.pause(reason: reason)
        _ = r.localChange(text: "Hello world!", selection: .caret(12), composing: false, now: 1)
        _ = r.receive(state("Hi world", rev: 2), now: 1.5)
        let out = r.resume(now: 2)
        #expect(r.text == "Hi world!")
        #expect(edits(out).first?.replacement == "!")
    }

    @Test("Resume when both touched the same text: the Mac wins")
    func resumeConflict() {
        var r = synced("Hello")
        r.pause(reason: reason)
        _ = r.localChange(text: "Help", selection: .caret(4), composing: false, now: 1)
        _ = r.receive(state("Hellish", rev: 2), now: 1.5)
        let out = r.resume(now: 2)
        #expect(out.contains(.conflict))
        #expect(r.text == "Hellish" && edits(out).isEmpty && r.badge(now: 2) == .macWins)
    }

    @Test("Resume in another field: the Mac's field shows, typing during the pause is dropped")
    func resumeNewField() {
        var r = synced("Hello")
        r.pause(reason: reason)
        _ = r.localChange(text: "Hello!", selection: .caret(6), composing: false, now: 1)
        _ = r.receive(state("Other note", rev: 1, field: FieldToken(10)), now: 1.5)
        let out = r.resume(now: 2)
        #expect(out == [.show(text: "Other note", selection: .caret(10))])
        #expect(edits(out).isEmpty)
    }

    @Test("Resume with no new state and nothing typed changes nothing")
    func resumeQuiet() {
        var r = synced("Hello")
        r.pause(reason: reason)
        #expect(r.resume(now: 1).isEmpty)
        #expect(r.badge(now: 1) == .sync)
        // Resuming twice is harmless.
        #expect(r.resume(now: 1.1).isEmpty)
    }

    @Test("Keys pressed during the pause go out after resume, behind the typing")
    func resumeSendsQueuedKeys() {
        var r = synced("Dear Sam")
        r.pause(reason: reason)
        _ = r.localRaw(.keys(["tab"]), now: 1)
        let out = r.resume(now: 2)
        #expect(out.contains(.sendRaw(.keys(["tab"]))))
    }

    @Test("A pause while blind keeps keys going at once (the Mac decides)")
    func blindPause() {
        var r = TextSyncReconciler()
        _ = r.receive(state("", rev: 1, readable: .webOff(app: "Claude", bundleID: "com.anthropic.claudefordesktop", denied: false)), now: 0)
        r.pause(reason: reason)
        #expect(r.statusReason == reason)
        #expect(r.localRaw(.keys(["return"]), now: 1) == [.sendRaw(.keys(["return"]))])
        _ = r.resume(now: 2)
        #expect(r.statusReason == "Web text is off for Claude")
    }

    @Test("Pausing again only updates the reason")
    func repause() {
        var r = synced("Hello")
        r.pause(reason: reason)
        _ = r.localChange(text: "Hello!", selection: .caret(6), composing: false, now: 1)
        r.pause(reason: TransientSystemUI.spotlight.pauseReason)
        #expect(r.statusReason == "Spotlight is open on the Mac")
        // The base is still the text from before the first pause.
        #expect(edits(r.resume(now: 2)).first?.replacement == "!")
    }
}

// MARK: - Item 3: app search

@Suite("App search")
struct AppSearchTests {
    static func app(_ name: String, _ id: String? = nil) -> InstalledAppInfo {
        InstalledAppInfo(bundleID: id ?? "com.test." + name.lowercased().filter { $0.isLetter || $0.isNumber }, displayName: name, iconData: nil)
    }

    static let apps: [InstalledAppInfo] = [
        app("Safari", "com.apple.Safari"),
        app("Notes", "com.apple.Notes"),
        app("OneNote", "com.microsoft.onenote.mac"),
        app("Visual Studio Code", "com.microsoft.VSCode"),
        app("System Settings", "com.apple.systempreferences"),
        app("Xcode", "com.apple.dt.Xcode"),
        app("FaceTime", "com.apple.FaceTime"),
        app("Logic Pro", "com.apple.logic10"),
        app("Pixelmator Pro", "com.pixelmatorteam.pixelmator.x"),
        app("iMovie", "com.apple.iMovieApp"),
        app("1Password", "com.1password.1password"),
        app("Café Racer"),
        app("TextEdit", "com.apple.TextEdit"),
        app("Terminal", "com.apple.Terminal"),
        app("Slack", "com.tinyspeck.slackmacgap"),
        app("Screen Sharing", "com.apple.ScreenSharing"),
    ]

    let index = AppSearchIndex(apps: AppSearchTests.apps)

    func names(_ query: String, recency: [String: Int] = [:]) -> [String] {
        index.search(query, recency: recency).map(\.app.displayName)
    }

    @Test("Words split at spaces, punctuation and case changes")
    func words() {
        #expect(AppSearchIndex.words(in: "Visual Studio Code") == ["visual", "studio", "code"])
        #expect(AppSearchIndex.words(in: "FaceTime") == ["face", "time"])
        #expect(AppSearchIndex.words(in: "iMovie") == ["i", "movie"])
        #expect(AppSearchIndex.words(in: "1Password") == ["1", "password"])
        #expect(AppSearchIndex.words(in: "Microsoft-Word 2024") == ["microsoft", "word", "2024"])
        #expect(AppSearchIndex.words(in: "Café Racer") == ["cafe", "racer"])
    }

    @Test("An exact name beats a prefix, a prefix beats a word start, a word start beats contains")
    func kinds() {
        #expect(names("notes").first == "Notes")
        #expect(names("note") == ["Notes", "OneNote"])
        // "OneNote" splits at its case change: "note" starts a word there.
        #expect(index.search("note").map(\.kind) == [.prefix, .wordStart])
        #expect(names("afar").first == "Safari" && index.search("afar").first?.kind == .contains)
        #expect(names("sa").first == "Safari")
        #expect(names("code").first == "Visual Studio Code")
        #expect(index.search("code").first?.kind == .wordStart)
        #expect(names("time").first == "FaceTime")
        #expect(names("pass").first == "1Password")
    }

    @Test("Initials find multi-word names")
    func initials() {
        #expect(names("vsc").first == "Visual Studio Code")
        #expect(names("ss").first == "System Settings" || names("ss").first == "Screen Sharing")
        #expect(index.search("vsc").first?.kind == .initials)
    }

    @Test("Fuzzy finds letters in order, ranked by closeness")
    func fuzzy() {
        #expect(names("sfri") == ["Safari"])
        #expect(index.search("sfri").first?.kind == .fuzzy)
        #expect(names("xcd").first == "Xcode")
        #expect(names("zzq").isEmpty)
        // Closer letters rank higher: "tedit" is TextEdit, not Terminal.
        #expect(names("txed").first == "TextEdit")
    }

    @Test("Case, accents and extra spaces don't matter")
    func folding() {
        #expect(names("SAFARI") == ["Safari"])
        #expect(names("cafe").first == "Café Racer")
        #expect(names("  notes ").first == "Notes")
        #expect(names("logic pro").first == "Logic Pro")
    }

    @Test("A bundle ID finds an app, below any name match")
    func bundleID() {
        #expect(names("dt.xcode") == ["Xcode"])
        #expect(index.search("dt.xcode").first?.kind == .bundleID)
        #expect(names("slackmac") == ["Slack"])
    }

    @Test("Ties go to recent apps, then shorter names")
    func ties() {
        // "pro": Logic Pro and Pixelmator Pro both match at a word start.
        #expect(names("pro") == ["Logic Pro", "Pixelmator Pro"])
        let recent = AppSearchPlan.recencyRanks(recent: ["com.pixelmatorteam.pixelmator.x"], running: [])
        #expect(names("pro", recency: recent) == ["Pixelmator Pro", "Logic Pro"])
    }

    @Test("An empty query matches nothing; a limit caps the results")
    func emptyAndLimit() {
        #expect(names("").isEmpty && names("   ").isEmpty)
        #expect(index.search("e", limit: 3).count == 3)
    }

    @Test("Duplicates, empty names and empty bundle IDs are left out")
    func cleanIndex() {
        let index = AppSearchIndex(apps: [
            Self.app("Safari", "com.apple.Safari"),
            Self.app("Safari copy", "com.apple.Safari"),
            Self.app("  ", "com.test.blank"),
            InstalledAppInfo(bundleID: "", displayName: "Nameless", iconData: nil),
        ])
        #expect(index.count == 1)
    }

    @Test("Five hundred apps: every query is answered, and quickly")
    func manyApps() {
        var apps = Self.apps
        for i in 0..<500 {
            apps.append(Self.app("Utility \(i) Helper", "com.test.utility\(i)"))
        }
        let index = AppSearchIndex(apps: apps)
        #expect(index.count == 516)
        #expect(index.search("safari").first?.app.displayName == "Safari")
        #expect(index.search("utility 42").first?.app.displayName == "Utility 42 Helper")
        let queries = ["s", "sa", "saf", "u", "ut", "uti", "help", "vsc", "xcd", "zz", "utility 4", "pro"]
        let start = Date()
        for _ in 0..<10 {
            for query in queries { _ = index.search(query) }
        }
        // 120 searches over 516 apps: well under a second even in a debug
        // build on a slow runner (about a millisecond each in practice).
        #expect(Date().timeIntervalSince(start) < 2)
    }
}

@Suite("App search sections")
struct AppSearchPlanTests {
    let index = AppSearchIndex(apps: AppSearchTests.apps)

    @Test("No query: Recent, Suggested (running, not front, not recent), All apps")
    func sections() {
        let sections = AppSearchPlan.sections(
            index: index,
            query: "",
            recent: ["com.apple.Notes", "com.gone.app", "com.apple.Safari"],
            running: ["com.apple.TextEdit", "com.apple.Safari", "com.apple.Terminal"],
            front: "com.apple.TextEdit"
        )
        #expect(sections.map(\.kind) == [.recent, .suggested, .all])
        // Recent: newest first, apps no longer installed left out.
        #expect(sections[0].apps.map(\.displayName) == ["Notes", "Safari"])
        // Suggested: running, not the front app, not already recent.
        #expect(sections[1].apps.map(\.displayName) == ["Terminal"])
        // All apps by name, every one.
        #expect(sections[2].apps.count == AppSearchTests.apps.count)
        #expect(sections[2].apps.first?.displayName == "1Password")
        #expect(sections[2].title == "All apps")
    }

    @Test("Empty sections are left out")
    func emptySections() {
        let sections = AppSearchPlan.sections(index: index, query: "", recent: [], running: [], front: nil)
        #expect(sections.map(\.kind) == [.all])
        let none = AppSearchPlan.sections(index: AppSearchIndex(apps: []), query: "", recent: [], running: [], front: nil)
        #expect(none.isEmpty)
    }

    @Test("A query gives one Results section, possibly empty")
    func results() {
        let found = AppSearchPlan.sections(index: index, query: "saf", recent: [], running: [], front: nil)
        #expect(found.map(\.kind) == [.results] && found[0].apps.map(\.displayName) == ["Safari"])
        let nothing = AppSearchPlan.sections(index: index, query: "qqq", recent: [], running: [], front: nil)
        #expect(nothing.map(\.kind) == [.results] && nothing[0].apps.isEmpty)
    }

    @Test("Opening an app puts it first in Recent, once, keeping at most eight")
    func recording() {
        var recent: [String] = []
        for i in 0..<10 { recent = AppSearchPlan.recording("app\(i)", in: recent) }
        #expect(recent.count == AppSearchPlan.recentLimit && recent.first == "app9")
        recent = AppSearchPlan.recording("app5", in: recent)
        #expect(recent.first == "app5" && recent.filter { $0 == "app5" }.count == 1)
        #expect(AppSearchPlan.recording("", in: recent) == recent)
    }
}

// MARK: - Bug 6: the Send sheet's draft

@Suite("Send sheet draft")
struct SendSheetDraftTests {
    @Test("Opening picks Inbox when something is unseen, else Send; the draft survives re-layout until closed")
    func lifecycle() {
        var draft = SendSheetDraft()
        draft.open(unseenInbox: 2)
        #expect(draft.isOpen && draft.tab == .inbox)
        draft.tab = .send
        draft.typedText = "https://example.com"
        // A rotation re-lays the sheet out: nothing here changes, and a
        // second open (the header re-built) keeps the draft.
        draft.open(unseenInbox: 5)
        #expect(draft.tab == .send && draft.typedText == "https://example.com")
        draft.close()
        #expect(!draft.isOpen && draft.typedText.isEmpty && draft.tab == .send)
        draft.open(unseenInbox: 0)
        #expect(draft.tab == .send)
    }
}
