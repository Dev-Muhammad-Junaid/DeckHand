//
//  SmartShortcutsTests.swift
//  PixelHandCoreTests
//
//  `08-Deck-Rethink.md` §1–§5: the shelves (Mac, Essential, More), the
//  usage ranking with its 14-day half-life, short labels with captions and
//  category glyphs, the filtered import, and the one-time cleanup of a
//  document shaped like the owner's (WhatsApp, Claude and Chrome pages full
//  of Apple › keys).
//

import Foundation
import PixelHandCore
import Testing

private let whatsApp = "net.whatsapp.WhatsApp"
private let claude = "com.anthropic.claudefordesktop"
private let chrome = "com.google.Chrome"
private let safari = "com.apple.Safari"

/// What the Mac's menu reader sends for an app: its own menus plus the
/// Apple menu and the app menu every app has.
private func menuImport(_ bundleID: String, app: String, own: [(String, String, [String])]) -> [AppShortcutBinding] {
    func binding(_ menu: String, _ title: String, _ keys: [String]) -> AppShortcutBinding {
        AppShortcutBinding(
            id: "imported.\(bundleID).\(menu.lowercased())>\(title.lowercased().replacingOccurrences(of: " ", with: "-"))",
            bundleID: bundleID,
            displayName: "\(menu) › \(title)",
            keys: keys,
            category: menu
        )
    }
    var out = [
        binding("Apple", "Force Quit", ["cmd", "option", "escape"]),
        binding("Apple", "Force Quit \(app)", ["cmd", "shift", "option", "escape"]),
        binding("Apple", "Lock Screen", ["cmd", "ctrl", "q"]),
        binding("Apple", "Log Out Junaid", ["cmd", "shift", "q"]),
        binding(app, "Settings", ["cmd", ","]),
        binding(app, "Hide \(app)", ["cmd", "h"]),
        binding(app, "Hide Others", ["cmd", "option", "h"]),
        binding(app, "Quit \(app)", ["cmd", "q"]),
        binding("Edit", "Copy", ["cmd", "c"]),
        binding("Edit", "Paste", ["cmd", "v"]),
        binding("Edit", "Undo", ["cmd", "z"]),
        binding("Window", "Minimize", ["cmd", "m"]),
        binding("File", "Close Window", ["cmd", "w"]),
    ]
    out += own.map { binding($0.0, $0.1, $0.2) }
    return out
}

private let whatsAppOwn: [(String, String, [String])] = [
    ("File", "New Chat", ["cmd", "n"]), ("File", "New Group", ["cmd", "shift", "n"]),
    ("Chat", "Archive Chat", ["cmd", "e"]), ("Chat", "Mute", ["cmd", "shift", "m"]),
    ("Chat", "Mark as Read", ["cmd", "shift", "u"]), ("Chat", "Search", ["cmd", "f"]),
    ("Chat", "Next Chat", ["ctrl", "tab"]), ("Chat", "Previous Chat", ["ctrl", "shift", "tab"]),
    ("Chat", "Pin Chat", ["cmd", "shift", "p"]), ("Chat", "Delete Chat", ["cmd", "shift", "d"]),
    ("View", "Zoom In", ["cmd", "+"]), ("View", "Zoom Out", ["cmd", "-"]),
    ("View", "Actual Size", ["cmd", "0"]), ("Chat", "Profile", ["cmd", "i"]),
    ("Chat", "Starred Messages", ["cmd", "shift", "s"]), ("Chat", "Send Message", ["cmd", "return"]),
]

private let claudeOwn: [(String, String, [String])] = [
    ("File", "New Chat", ["cmd", "n"]), ("View", "Toggle Sidebar", ["cmd", "shift", "s"]),
    ("Chat", "Search Chats", ["cmd", "k"]), ("View", "Zoom In", ["cmd", "+"]),
]

private let chromeOwn: [(String, String, [String])] = [
    ("File", "New Tab", ["cmd", "t"]), ("File", "New Window", ["cmd", "n"]),
    ("File", "Reopen Closed Tab", ["cmd", "shift", "t"]), ("View", "Reload This Page", ["cmd", "r"]),
    ("View", "Developer Tools", ["cmd", "option", "i"]), ("History", "Show Full History", ["cmd", "y"]),
    ("Bookmarks", "Bookmark This Tab", ["cmd", "d"]), ("Tab", "Select Next Tab", ["cmd", "option", "right"]),
    ("View", "Zoom In", ["cmd", "+"]),
]

/// The owner's deck before this build: imported keys straight from the
/// menus, labels with the menu path, Apple › keys on every app page.
private func ownersDeck() -> DeckDocument {
    var pages = [DeckPage(id: DeckPage.homeID, title: "Home", kind: .home, keys: [])]
    for (bundleID, app, own) in [(whatsApp, "WhatsApp", whatsAppOwn), (claude, "Claude", claudeOwn), (chrome, "Chrome", chromeOwn)] {
        let keys = menuImport(bundleID, app: app, own: own).map(DeckKey.init(binding:))
        pages.append(DeckPage(id: DeckPage.appPageID(for: bundleID), title: app, kind: .app(bundleID: bundleID), keys: keys))
    }
    return DeckDocument(pages: pages)
}

@Suite("Shortcut labels")
struct ShortcutLabelTests {
    @Test("Strips the menu path and the app's name")
    func stripping() {
        #expect(ShortcutLabel.title("WhatsApp › Quit WhatsApp", appName: "WhatsApp") == "Quit")
        #expect(ShortcutLabel.title("Apple › Force Quit Claude", appName: "Claude") == "Force Quit")
        #expect(ShortcutLabel.title("Google Chrome › Hide Google Chrome", appName: "Google Chrome") == "Hide")
        #expect(ShortcutLabel.title("File › New Tab", appName: "Chrome") == "New Tab")
        #expect(ShortcutLabel.title("Claude Help", appName: "Claude") == "Help")
        // Never empty: the app's own name stays when nothing else is left.
        #expect(ShortcutLabel.title("View › WhatsApp", appName: "WhatsApp") == "WhatsApp")
        // A word that only contains the name isn't stripped.
        #expect(ShortcutLabel.title("File › Export Notes", appName: "Note") == "Export Notes")
    }

    @Test("Adds the menu as a caption only when two keys read the same")
    func captions() {
        let labels = ShortcutLabel.labels(for: [
            (displayName: "File › New", menu: "File"),
            (displayName: "Chat › New", menu: "Chat"),
            (displayName: "View › Zoom In", menu: "View"),
        ], appName: nil)
        #expect(labels.map(\.title) == ["New", "New", "Zoom In"])
        #expect(labels.map(\.caption) == ["File", "Chat", nil])
    }

    @Test("A category glyph per kind of command, not one placeholder for all")
    func categories() {
        #expect(ShortcutLabel.category(title: "New Tab", menu: "File") == .tab)
        #expect(ShortcutLabel.category(title: "Find", menu: "Edit") == .find)
        #expect(ShortcutLabel.category(title: "Send Message", menu: "Chat") == .send)
        #expect(ShortcutLabel.category(title: "Build", menu: "Product") == .run)
        #expect(ShortcutLabel.category(title: "Next Chat", menu: "Chat") == .navigate)
        #expect(ShortcutLabel.category(title: "Toggle Sidebar", menu: "View") == .view)
        #expect(ShortcutLabel.category(title: "Export as PDF", menu: "File") == .share)
        #expect(ShortcutLabel.category(title: "Duplicate", menu: "Edit") == .edit)
        #expect(ShortcutLabel.category(title: "Minimize", menu: "Window") == .window)
        #expect(ShortcutLabel.category(title: "New Chat", menu: "File") == .new)
        let glyphs = Set(ShortcutCategory.allCases.map(\.glyph.name))
        #expect(glyphs.count >= 12)
        for category in ShortcutCategory.allCases {
            #expect(PixelGlyphs.named(category.glyphName) != nil, "\(category) has no glyph")
        }
    }

    @Test("A shortcut key with the keyboard placeholder draws its category instead")
    func displayGlyph() {
        let key = DeckKey(binding: AppShortcutBinding(id: "k", bundleID: safari, displayName: "File › Export as PDF", keys: ["cmd", "e"], category: "File"))
        #expect(DeckGlyphs.resolve(key) == .pixel(PixelGlyphs.keyboard))
        #expect(DeckGlyphs.resolveForDisplay(key) == .pixel(ShortcutCategory.share.glyph))
        let launcher = DeckKey(id: "l", label: "Safari", action: .launchApp(bundleID: safari))
        #expect(DeckGlyphs.resolveForDisplay(launcher) == DeckGlyphs.resolve(launcher))
    }
}

@Suite("Shortcut shelves")
struct ShortcutShelvesTests {
    @Test("The Mac set goes to Mac, whatever the app")
    func macSet() {
        for title in ["Apple › Lock Screen", "Apple › Log Out Junaid", "Apple › Force Quit", "Apple › Force Quit Claude", "Claude › Settings", "Spotlight", "Mission Control", "Show Desktop"] {
            #expect(ShortcutShelves.shelf(title: title, menu: nil, keys: ["cmd", "x"], appName: "Claude") == .mac, "\(title)")
        }
        #expect(ShortcutShelves.macCommand(title: "Apple › Force Quit Claude", menu: "Apple") == .forceQuitApp)
        #expect(ShortcutShelves.macCommand(title: "Log Out Junaid…", menu: "Apple") == .logOut)
        // Anything else from the Apple menu is Mac too.
        #expect(ShortcutShelves.shelf(title: "Apple › Sleep", menu: "Apple", keys: ["cmd", "option", "power"], appName: nil) == .mac)
    }

    @Test("Quit, Hide and text editing go to More; the app's own commands are essential")
    func moreAndEssential() {
        #expect(ShortcutShelves.shelf(title: "WhatsApp › Quit WhatsApp", menu: "WhatsApp", keys: ["cmd", "q"], appName: "WhatsApp") == .more)
        #expect(ShortcutShelves.shelf(title: "WhatsApp › Hide WhatsApp", menu: "WhatsApp", keys: ["cmd", "h"], appName: "WhatsApp") == .more)
        #expect(ShortcutShelves.shelf(title: "Edit › Copy", menu: "Edit", keys: ["cmd", "c"], appName: nil) == .more)
        #expect(ShortcutShelves.shelf(title: "Window › Minimize", menu: "Window", keys: ["cmd", "m"], appName: nil) == .more)
        #expect(ShortcutShelves.shelf(title: "Chat › Archive Chat", menu: "Chat", keys: ["cmd", "e"], appName: "WhatsApp") == .essential)
        #expect(ShortcutShelves.shelf(title: "View › Hide Sidebar", menu: "View", keys: ["cmd", "s"], appName: nil) == .essential)
    }

    @Test("A title and chord 3+ apps share is generic, and goes to More")
    func generic() {
        let zoom = { (bundleID: String) in AppShortcutBinding(id: "z.\(bundleID)", bundleID: bundleID, displayName: "View › Zoom In", keys: ["cmd", "+"], category: "View") }
        let two = ShortcutShelves.genericFingerprints([whatsApp: ("WhatsApp", [zoom(whatsApp)]), claude: ("Claude", [zoom(claude)])])
        #expect(two.isEmpty)
        let three = ShortcutShelves.genericFingerprints([
            whatsApp: ("WhatsApp", [zoom(whatsApp)]), claude: ("Claude", [zoom(claude)]), chrome: ("Chrome", [zoom(chrome)]),
        ])
        #expect(three == [ShortcutShelves.fingerprint(title: "Zoom In", keys: ["cmd", "+"])])
        #expect(ShortcutShelves.shelf(zoom(chrome), appName: "Chrome", generic: three) == .more)
        // The app's name is stripped first: "Quit WhatsApp" and "Quit Claude" are the same command.
        let quits = ShortcutShelves.genericFingerprints([
            whatsApp: ("WhatsApp", [AppShortcutBinding(id: "a", bundleID: whatsApp, displayName: "WhatsApp › Help WhatsApp", keys: ["cmd", "?"])]),
            claude: ("Claude", [AppShortcutBinding(id: "b", bundleID: claude, displayName: "Claude › Help Claude", keys: ["cmd", "?"])]),
            chrome: ("Chrome", [AppShortcutBinding(id: "c", bundleID: chrome, displayName: "Chrome › Help Chrome", keys: ["cmd", "?"])]),
        ])
        #expect(quits.count == 1)
    }

    @Test("Mac keys are canonical, valid and unique")
    func macKeys() {
        let keys = ShortcutShelves.defaultMacKeys
        #expect(Set(keys.map(\.id)).count == keys.count)
        for key in keys { #expect(DeckValidation.keyIssues(key).isEmpty, "\(key.id)") }
        #expect(keys.first { $0.id == "mac.lockScreen" }?.confirm == true)
        #expect(keys.first { $0.id == "mac.logOut" }?.confirm == true)
    }
}

@Suite("Shortcut usage")
struct ShortcutUsageTests {
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("A press halves every 14 days")
    func halfLife() {
        var usage = ShortcutUsage()
        usage.record(bundleID: safari, keyID: "k", at: start)
        #expect(usage.weight(bundleID: safari, keyID: "k", at: start) == 1)
        let later = start.addingTimeInterval(ShortcutUsage.halfLife)
        #expect(abs(usage.weight(bundleID: safari, keyID: "k", at: later) - 0.5) < 1e-9)
        usage.record(bundleID: safari, keyID: "k", at: later)
        #expect(abs(usage.weight(bundleID: safari, keyID: "k", at: later) - 1.5) < 1e-9)
        // A clock running backwards never grows a weight.
        #expect(usage.weight(bundleID: safari, keyID: "k", at: start) <= 1.5 + 1e-9)
    }

    @Test("Pruning drops faded weights; storage round-trips and is bounded")
    func storage() throws {
        var usage = ShortcutUsage()
        usage.record(bundleID: safari, keyID: "old", at: start)
        usage.record(bundleID: safari, keyID: "new", at: start.addingTimeInterval(ShortcutUsage.halfLife * 10))
        usage.prune(at: start.addingTimeInterval(ShortcutUsage.halfLife * 10))
        #expect(usage.weights(bundleID: safari, at: start.addingTimeInterval(ShortcutUsage.halfLife * 10)).keys.sorted() == ["new"])
        let data = try #require(usage.encoded())
        #expect(ShortcutUsage.decode(data) == usage)
        #expect(ShortcutUsage.decode(Data("nonsense".utf8)).isEmpty)
        #expect(ShortcutUsage.decode(nil).isEmpty)
        let hostile = Data(#"{"apps":{"a":{"k":{"weight":-5,"updated":0}},"":{"k":{"weight":1,"updated":0}}}}"#.utf8)
        #expect(ShortcutUsage.decode(hostile).isEmpty)
    }

    @Test("Descriptions never name an app or a key")
    func privacy() {
        var usage = ShortcutUsage()
        usage.record(bundleID: "com.secret.App", keyID: "imported.secret-key", at: start)
        for text in [usage.description, usage.debugDescription, String(describing: usage), String(reflecting: usage), "\(usage)"] {
            #expect(!text.contains("secret"))
        }
    }

    @Test("Keys per app are capped")
    func caps() {
        var usage = ShortcutUsage()
        for i in 0..<(ShortcutUsage.maxKeysPerApp + 20) {
            usage.record(bundleID: safari, keyID: "k\(i)", at: start)
        }
        #expect(usage.apps[safari]?.count == ShortcutUsage.maxKeysPerApp)
    }
}

@Suite("Shortcut ranking")
struct ShortcutRankingTests {
    private func deck(with keys: [DeckKey], for bundleID: String = whatsApp, title: String = "WhatsApp") -> DeckDocument {
        DeckDocument(pages: [
            DeckPage(id: DeckPage.homeID, title: "Home", kind: .home, keys: []),
            DeckPage(id: DeckPage.appPageID(for: bundleID), title: title, kind: .app(bundleID: bundleID), keys: keys),
        ])
    }

    private func imported(_ count: Int) -> [DeckKey] {
        (0..<count).map { i in
            DeckKey(binding: AppShortcutBinding(id: "imported.\(whatsApp).chat>cmd-\(i)", bundleID: whatsApp, displayName: "Chat › Command \(i)", keys: ["cmd", "shift", "\(i % 10)", "option"], category: "Chat"))
        }
    }

    @Test("At most 12 on the page and 6 on the strip; the rest are in More")
    func limits() {
        let layout = deck(with: imported(30)).shortcutShelves(for: whatsApp)
        #expect(layout.page.count == ShortcutRanking.pageLimit)
        #expect(layout.strip.count == ShortcutRanking.stripLimit)
        #expect(layout.more.count == 30 - ShortcutRanking.pageLimit)
        #expect(layout.strip.map(\.id) == Array(layout.page.prefix(6)).map(\.id))
    }

    @Test("Usage is the biggest signal, and fades")
    func usageWins() {
        let keys = imported(20)
        let quiet = keys[19].id
        let doc = deck(with: keys)
        #expect(!doc.shortcutShelves(for: whatsApp).strip.contains { $0.id == quiet })
        let used = doc.shortcutShelves(for: whatsApp, usage: [quiet: 3])
        #expect(used.strip.first?.id == quiet)
        // Three presses six half-lives ago weigh about 0.05 now: one press
        // today beats them.
        let fresh = keys[18].id
        let faded = doc.shortcutShelves(for: whatsApp, usage: [quiet: 3 * pow(0.5, 6), fresh: 1])
        #expect(faded.strip.first?.id == fresh)
    }

    @Test("Pinned keys come first, and pinned or hand-made keys are never hidden")
    func protectedKeys() {
        var keys = imported(20)
        keys[18].pinnedToFirstRow = true
        let handMade = DeckKey(id: "mine", label: "My Macro", action: .appShortcut(bundleID: whatsApp, keys: ["cmd", "option", "y"]))
        keys.append(handMade)
        let layout = deck(with: keys).shortcutShelves(for: whatsApp, usage: [keys[0].id: 10])
        #expect(layout.page.first?.id == keys[18].id)
        #expect(layout.strip.first?.id == keys[18].id)
        #expect(layout.page.contains { $0.id == "mine" })
        #expect(layout.page.count == ShortcutRanking.pageLimit)
        #expect(!layout.more.contains { $0.isProtected })
    }

    @Test("The strip never shows Mac keys, even a hand-made one")
    func stripNoMac() {
        let lock = DeckKey(id: "mine.lock", label: "Lock Screen", action: .appShortcut(bundleID: whatsApp, keys: ["ctrl", "cmd", "q"]))
        let layout = deck(with: [lock] + imported(3)).shortcutShelves(for: whatsApp, usage: ["mine.lock": 50])
        #expect(layout.page.contains { $0.id == "mine.lock" })
        #expect(!layout.strip.contains { $0.id == "mine.lock" })
    }

    @Test("Chips carry the short title")
    func chipTitles() {
        let key = DeckKey(binding: AppShortcutBinding(id: "imported.x", bundleID: whatsApp, displayName: "Chat › Archive Chat", keys: ["cmd", "e"], category: "Chat"))
        let chips = deck(with: [key]).stripBindings(for: whatsApp)
        #expect(chips.map(\.displayName) == ["Archive Chat"])
        #expect(chips.first?.category == "Chat")
    }
}

@Suite("Filtered import")
struct FilteredImportTests {
    @Test("Mac keys go to the Mac page once across apps; the rest land ranked")
    func importing() {
        var deck = DeckDocument.empty
        let first = deck.importShortcuts(menuImport(whatsApp, app: "WhatsApp", own: whatsAppOwn), for: whatsApp, appName: "WhatsApp")
        #expect(first.toMac == 0) // the Mac page was made with the Mac set already
        #expect(deck.macPage != nil)
        #expect(deck.orderedPages.last?.isMacPage == true)
        #expect(first.toApp == ShortcutRanking.pageLimit)
        #expect(first.toMore > 0)
        let page = deck.appPage(for: whatsApp)!
        #expect(!page.keys.contains { $0.label.contains("Lock Screen") || $0.label.contains("Force Quit") || $0.label.contains("Log Out") })
        #expect(!page.keys.contains { $0.label.contains(" › ") })
        #expect(page.keys.contains { $0.label == "Quit" && $0.category == "WhatsApp" })

        let macCount = deck.macPage!.keys.count
        _ = deck.importShortcuts(menuImport(claude, app: "Claude", own: claudeOwn), for: claude, appName: "Claude")
        #expect(deck.macPage!.keys.count == macCount)
        // Idempotent.
        let again = deck.importShortcuts(menuImport(claude, app: "Claude", own: claudeOwn), for: claude, appName: "Claude")
        #expect(again.total == 0)
    }

    @Test("The strip never shows Mac or More keys after an import")
    func stripAfterImport() {
        var deck = DeckDocument.empty
        deck.importShortcuts(menuImport(whatsApp, app: "WhatsApp", own: whatsAppOwn), for: whatsApp, appName: "WhatsApp")
        let layout = deck.shortcutShelves(for: whatsApp)
        #expect(layout.strip.allSatisfy { $0.shelf == .essential })
        let titles = layout.strip.map(\.label.title)
        for banned in ["Quit", "Hide", "Copy", "Paste", "Undo", "Minimize", "Settings"] {
            #expect(!titles.contains(banned))
        }
    }

    @Test("The banner says how many went where")
    func banner() {
        #expect(ShortcutImportCopy.banner(ShortcutImportResult(toApp: 12, toMore: 5), found: 30, appName: "WhatsApp") == "Added 12 to WhatsApp, 5 to More.")
        #expect(ShortcutImportCopy.banner(ShortcutImportResult(toApp: 2, toMore: 0, toMac: 1), found: 3, appName: "Notes") == "Added 2 to Notes, 1 to Mac.")
        #expect(ShortcutImportCopy.banner(ShortcutImportResult(), found: 4, appName: "Notes").hasPrefix("Already up to date"))
        #expect(ShortcutImportCopy.banner(ShortcutImportResult(), found: 0, appName: "Notes").hasPrefix("No shortcuts found"))
    }

    @Test("importChips counts everything it added")
    func importChipsTotal() {
        var deck = DeckDocument.empty
        let added = deck.importChips([
            AppShortcutBinding(id: "imported.s.export", bundleID: safari, displayName: "File › Export", keys: ["cmd", "e"], category: "File"),
            AppShortcutBinding(id: "imported.s.quit", bundleID: safari, displayName: "Safari › Quit Safari", keys: ["cmd", "q"], category: "Safari"),
        ], for: safari)
        #expect(added == 2)
    }
}

@Suite("Shortcut cleanup migration")
struct ShortcutCleanupTests {
    @Test("The owner's deck: Apple › keys move to one Mac page, labels shorten, the rest is ranked")
    func ownersDeckCleanup() throws {
        let before = ownersDeck()
        let beforeKeyCount = before.pages.reduce(0) { $0 + $1.keys.count }
        let (after, report) = DeckMigration.cleanUpShortcuts(before)

        #expect(after.shortcutCleanupVersion == DeckMigration.shortcutCleanupVersion)
        #expect(report.madeMacPage)
        let mac = try #require(after.macPage)
        #expect(after.orderedPages.last?.id == mac.id)
        // Each of the three apps had Force Quit, Force Quit <app>, Lock
        // Screen, Log Out and Settings: all moved, kept once.
        #expect(report.movedToMac == 15)
        #expect(Set(mac.keys.map(\.id)).count == mac.keys.count)
        #expect(mac.keys.filter { $0.id == "mac.lockScreen" }.count == 1)

        for bundleID in [whatsApp, claude, chrome] {
            let page = try #require(after.appPage(for: bundleID))
            #expect(!page.keys.contains { $0.category == "Apple" })
            #expect(!page.keys.contains { $0.label.contains(" › ") })
            let layout = after.shortcutShelves(for: bundleID)
            #expect(layout.page.count <= ShortcutRanking.pageLimit)
            #expect(layout.strip.count <= ShortcutRanking.stripLimit)
            #expect(!layout.strip.contains { ["Quit", "Hide", "Copy", "Paste", "Undo", "Lock Screen"].contains($0.label.title) })
        }
        // Nothing deleted: every key is still in the deck, or is now the
        // Mac page's one key for its command.
        let afterAppKeys = after.pages.filter { $0.appBundleID != nil }.reduce(0) { $0 + $1.keys.count }
        #expect(afterAppKeys + report.movedToMac == beforeKeyCount)
        #expect(report.inMore > 0)
        #expect(after.appPage(for: whatsApp)!.keys.contains { $0.label == "Quit" })
    }

    @Test("Runs once: a cleaned deck is left as it is")
    func once() {
        let (cleaned, _) = DeckMigration.cleanUpShortcuts(ownersDeck())
        #expect(!DeckMigration.needsShortcutCleanup(cleaned))
        let (again, report) = DeckMigration.cleanUpShortcuts(cleaned)
        #expect(again == cleaned)
        #expect(report == DeckMigration.ShortcutCleanupReport())
    }

    @Test("Pinned and hand-made keys never move, and keep their labels")
    func protectedKeys() {
        var deck = ownersDeck()
        let index = deck.pageIndex(id: DeckPage.appPageID(for: whatsApp))!
        let lockIndex = deck.pages[index].keys.firstIndex { $0.label == "Apple › Lock Screen" }!
        deck.pages[index].keys[lockIndex].pinnedToFirstRow = true
        deck.pages[index].keys.append(DeckKey(id: "mine", label: "Force Quit WhatsApp", action: .appShortcut(bundleID: whatsApp, keys: ["option", "cmd", "escape"])))
        let (after, _) = DeckMigration.cleanUpShortcuts(deck)
        let page = after.appPage(for: whatsApp)!
        #expect(page.keys.contains { $0.label == "Apple › Lock Screen" && $0.pinnedToFirstRow })
        #expect(page.keys.contains { $0.id == "mine" && $0.label == "Force Quit WhatsApp" })
    }

    @Test("A full deck keeps Mac keys where they are")
    func fullDeck() {
        var deck = ownersDeck()
        while deck.pages.count < DeckValidation.maxPages {
            deck.pages.append(DeckPage(id: "p\(deck.pages.count)", title: "P", kind: .custom, keys: []))
        }
        let (after, report) = DeckMigration.cleanUpShortcuts(deck)
        #expect(after.macPage == nil)
        #expect(report.movedToMac == 0)
        #expect(after.appPage(for: whatsApp)!.keys.contains { $0.category == "Apple" })
        #expect(after.shortcutCleanupVersion == DeckMigration.shortcutCleanupVersion)
    }

    @Test("The cleanup version survives storage and repair; old documents decode without it")
    func storage() throws {
        let (cleaned, _) = DeckMigration.cleanUpShortcuts(ownersDeck())
        let data = try DeckMigration.encode(cleaned)
        #expect(try DeckMigration.decode(data).shortcutCleanupVersion == DeckMigration.shortcutCleanupVersion)
        let old = try DeckMigration.encode(DeckDocument.empty)
        #expect(!String(decoding: old, as: UTF8.self).contains("shortcutCleanupVersion"))
        #expect(DeckMigration.needsShortcutCleanup(try DeckMigration.decode(old)))
    }
}
