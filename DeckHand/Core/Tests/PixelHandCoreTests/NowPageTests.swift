//
//  NowPageTests.swift
//  PixelHandCoreTests
//
//  `08-Deck-Rethink.md` §7: the Now page. The habit log (next app after a
//  front-app change, keys by hour of day, 14-day half-life, privacy), the
//  plan (essentials with Actions first, habits with reasons, 2–3 Mac keys,
//  pins that never move, learning off), and the Now · Pages · Ask tabs.
//

import Foundation
import PixelHandCore
import Testing

private let chrome = "com.google.Chrome"
private let slack = "com.tinyspeck.slackmacgap"
private let notes = "com.apple.Notes"
private let day: TimeInterval = 24 * 60 * 60

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// 2026-11-30 14:20 UTC.
private let afternoon: Date = {
    var components = DateComponents()
    components.year = 2026; components.month = 11; components.day = 30
    components.hour = 14; components.minute = 20
    return utc.date(from: components)!
}()

private func chromeKey(_ id: String, _ title: String, _ keys: [String], menu: String = "File") -> DeckKey {
    DeckKey(binding: AppShortcutBinding(id: "imported.\(chrome).\(id)", bundleID: chrome, displayName: "\(menu) › \(title)", keys: keys, category: menu))
}

private let chromeKeys: [DeckKey] = [
    chromeKey("new-tab", "New Tab", ["cmd", "t"]),
    chromeKey("reopen", "Reopen Closed Tab", ["cmd", "shift", "t"]),
    chromeKey("url", "Open Location", ["cmd", "l"]),
    chromeKey("incognito", "New Incognito Window", ["cmd", "shift", "n"]),
    chromeKey("downloads", "Downloads", ["cmd", "shift", "j"], menu: "View"),
    chromeKey("history", "History", ["cmd", "y"], menu: "View"),
    chromeKey("bookmark", "Bookmark This Tab", ["cmd", "d"], menu: "Bookmarks"),
    chromeKey("devtools", "Developer Tools", ["cmd", "option", "i"], menu: "View"),
]

private let copyLink = DeckKey(
    id: "user.copy-link",
    appearance: KeyAppearance(label: "Copy page link"),
    action: .sequence(steps: [
        .run(action: .appShortcut(bundleID: chrome, keys: ["cmd", "l"])),
        .run(action: .appShortcut(bundleID: chrome, keys: ["cmd", "c"])),
        .delay(milliseconds: 100),
        .run(action: .shortcut(keys: ["escape"])),
    ])
)

private func deck(chrome extra: [DeckKey] = [], withMacPage: Bool = true) -> DeckDocument {
    var doc = DeckDocument(pages: [
        DeckPage(id: DeckPage.homeID, title: "Home", kind: .home, keys: []),
        DeckPage(id: DeckPage.appPageID(for: chrome), title: "Chrome", kind: .app(bundleID: chrome), keys: chromeKeys + extra),
        DeckPage(id: DeckPage.appPageID(for: slack), title: "Slack", kind: .app(bundleID: slack), keys: [
            DeckKey(binding: AppShortcutBinding(id: "imported.\(slack).jump", bundleID: slack, displayName: "Go › Jump to", keys: ["cmd", "k"], category: "Go")),
        ]),
    ])
    if withMacPage { doc.ensureMacPage() }
    return doc
}

private let names = [chrome: "Chrome", slack: "Slack", notes: "Notes"]

@Suite("Habit log")
struct HabitLogTests {
    @Test("Learns the app opened after the front app, strongest first")
    func nextApp() {
        var log = HabitLog()
        for i in 0..<5 { log.recordSwitch(from: chrome, to: slack, at: afternoon.addingTimeInterval(Double(i) * 60)) }
        log.recordSwitch(from: chrome, to: notes, at: afternoon)
        log.recordSwitch(from: chrome, to: chrome, at: afternoon)
        log.recordSwitch(from: nil, to: chrome, at: afternoon)
        let next = log.nextApps(after: chrome, at: afternoon.addingTimeInterval(300))
        #expect(next.map(\.bundleID) == [slack, notes])
        #expect(abs(next[0].weight - 5) < 0.01)
        #expect(log.nextApps(after: slack, at: afternoon).isEmpty)
    }

    @Test("Weights halve every 14 days")
    func halfLife() {
        var log = HabitLog()
        for _ in 0..<4 { log.recordSwitch(from: chrome, to: slack, at: afternoon) }
        log.recordPress(keyID: "k", bundleID: chrome, at: afternoon, calendar: utc)
        let later = afternoon.addingTimeInterval(14 * day)
        #expect(abs(log.nextApps(after: chrome, at: later)[0].weight - 2) < 0.0001)
        #expect(abs(log.keys["k"]!.total(at: later.timeIntervalSinceReferenceDate) - 0.5) < 0.0001)
    }

    @Test("Counts presses by local hour, with half the neighbouring hours")
    func hours() {
        var log = HabitLog()
        let twoPM = afternoon
        let threePM = afternoon.addingTimeInterval(3600)
        log.recordPress(keyID: "k", bundleID: chrome, at: twoPM, calendar: utc)
        log.recordPress(keyID: "k", bundleID: chrome, at: twoPM.addingTimeInterval(60), calendar: utc)
        log.recordPress(keyID: "k", bundleID: chrome, at: threePM, calendar: utc)
        let habit = log.keys["k"]!
        let now = threePM.timeIntervalSinceReferenceDate
        #expect(abs(habit.around(hour: 14, at: now) - 2.5) < 0.01)
        #expect(abs(habit.around(hour: 15, at: now) - 2) < 0.01)
        #expect(habit.around(hour: 3, at: now) < 0.001)
        #expect(habit.bundleID == chrome)
    }

    @Test("Counts this week's presses")
    func week() {
        var log = HabitLog()
        log.recordPress(keyID: "k", bundleID: nil, at: afternoon.addingTimeInterval(-10 * day), calendar: utc)
        for i in 0..<9 { log.recordPress(keyID: "k", bundleID: nil, at: afternoon.addingTimeInterval(-Double(i) * day / 2), calendar: utc) }
        #expect(log.keys["k"]!.uses(inWeekBefore: afternoon.timeIntervalSinceReferenceDate) == 9)
    }

    @Test("Prunes faded weights and forgets everything on clear")
    func pruneAndClear() {
        var log = HabitLog()
        log.recordSwitch(from: chrome, to: slack, at: afternoon)
        log.recordPress(keyID: "k", bundleID: nil, at: afternoon, calendar: utc)
        log.prune(at: afternoon.addingTimeInterval(200 * day))
        #expect(log.isEmpty)
        log.recordSwitch(from: chrome, to: slack, at: afternoon)
        log.removeAll()
        #expect(log.isEmpty)
    }

    @Test("Round-trips; damaged or hostile data reads as empty or cleaned")
    func storage() throws {
        var log = HabitLog()
        log.recordSwitch(from: chrome, to: slack, at: afternoon)
        log.recordPress(keyID: "k", bundleID: chrome, at: afternoon, calendar: utc)
        #expect(HabitLog.decode(log.encoded()) == log)
        #expect(HabitLog.decode(nil).isEmpty)
        #expect(HabitLog.decode(Data("not json".utf8)).isEmpty)
        let hostile = """
        {"switches":{"a":{"b":{"weight":-1,"updated":0},"a":{"weight":1,"updated":0},"c":{"weight":2,"updated":0}}},
         "keys":{"x":{"hours":[1],"updated":0,"recent":[]},"y":{"hours":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1],"updated":0,"recent":[1,2]}}}
        """
        let cleaned = HabitLog.decode(Data(hostile.utf8))
        #expect(cleaned.switches["a"].map { Set($0.keys) } == ["c"])
        #expect(Set(cleaned.keys.keys) == ["y"])
    }

    @Test("Never prints which apps or keys were used")
    func privacy() {
        var log = HabitLog()
        log.recordSwitch(from: chrome, to: slack, at: afternoon)
        log.recordPress(keyID: "imported.secret.key", bundleID: chrome, at: afternoon, calendar: utc)
        for text in [String(describing: log), String(reflecting: log), "\(log)", String(describing: Mirror(reflecting: log).children.map(\.value))] {
            #expect(!text.contains(chrome))
            #expect(!text.contains(slack))
            #expect(!text.contains("secret"))
        }
        #expect(String(describing: log) == "HabitLog(1 apps, 1 keys)")
    }

    @Test("Stays bounded")
    func bounded() {
        var log = HabitLog()
        for i in 0..<(HabitLog.maxNextApps + 10) { log.recordSwitch(from: chrome, to: "app.\(i)", at: afternoon) }
        #expect(log.switches[chrome]!.count == HabitLog.maxNextApps)
        for i in 0..<(HabitLog.maxKeys + 5) { log.recordPress(keyID: "k\(i)", bundleID: nil, at: afternoon, calendar: utc) }
        #expect(log.keys.count == HabitLog.maxKeys)
        for _ in 0..<(HabitLog.maxRecent + 5) { log.recordPress(keyID: "k0", bundleID: nil, at: afternoon, calendar: utc) }
        #expect(log.keys["k0"]!.recent.count == HabitLog.maxRecent)
        log.recordPress(keyID: "", bundleID: nil, at: afternoon, calendar: utc)
        log.recordPress(keyID: String(repeating: "x", count: 600), bundleID: nil, at: afternoon, calendar: utc)
        #expect(log.keys[""] == nil)
    }
}

@Suite("Now page plan")
struct NowPagePlanTests {
    private func plan(
        _ document: DeckDocument = deck(),
        front: String? = chrome,
        habits: HabitLog? = HabitLog(),
        pins: NowPins = NowPins(),
        usage: [String: Double] = [:]
    ) -> NowPagePlan {
        NowPagePlan(document: document, frontBundleID: front, appNames: names, usage: usage, habits: habits, pins: pins, at: afternoon, calendar: utc)
    }

    @Test("The top row is the front app's six essentials, short titles")
    func essentials() {
        let now = plan()
        #expect(now.appRow.count == NowPagePlan.rowLength)
        #expect(now.appRow.allSatisfy { $0 != nil })
        #expect(now.appRowTitle == "For Chrome")
        let titles = now.appRow.compactMap { $0?.key.label }
        #expect(!titles.contains { $0.contains("›") })
        #expect(now.appRow.allSatisfy { $0?.reason == .essential && $0?.caption == nil })
    }

    @Test("Follows the strip's ranking: a used key comes first")
    func ranking() {
        let usage = [chromeKeys[7].id: 20.0]
        let now = plan(usage: usage)
        #expect(now.appRow[0]?.key.id == chromeKeys[7].id)
    }

    @Test("Actions come first on the top row, with their step count")
    func actionsFirst() {
        let now = plan(deck(chrome: [copyLink]))
        #expect(now.appRow[0]?.key.id == copyLink.id)
        #expect(now.appRow[0]?.reason == .action(steps: 3))
        #expect(now.appRow[0]?.caption == "3 steps")
    }

    @Test("Never puts Mac keys on the top row")
    func noMacOnTop() {
        let lock = DeckKey(binding: AppShortcutBinding(id: "imported.\(chrome).apple>lock", bundleID: chrome, displayName: "Apple › Lock Screen", keys: ["cmd", "ctrl", "q"], category: "Apple"))
        let now = plan(deck(chrome: [lock]))
        #expect(!now.appRow.contains { $0?.key.label == "Lock Screen" })
    }

    @Test("No front app: an empty top row and Mac keys below")
    func noFrontApp() {
        let now = plan(front: nil)
        #expect(now.isAppRowEmpty)
        #expect(now.appName == nil)
        #expect(now.habitRow.compactMap { $0 }.allSatisfy { $0.reason == .mac })
        #expect(now.habitRow.compactMap { $0 }.count == NowPagePlan.maxMacKeys)
    }

    @Test("Second row: the usual next app, with its reason")
    func nextApp() {
        var log = HabitLog()
        for _ in 0..<4 { log.recordSwitch(from: chrome, to: slack, at: afternoon.addingTimeInterval(-day)) }
        let now = plan(habits: log)
        let first = now.habitRow[0]
        #expect(first?.key.action == .launchApp(bundleID: slack))
        #expect(first?.key.label == "Slack")
        #expect(first?.key.appearance.glyph == .appIcon(bundleID: slack))
        #expect(first?.reason == .nextApp(app: "Slack", after: "Chrome"))
        #expect(first?.caption == "After Chrome")
        #expect(first?.reason.sentence == "You open Slack after Chrome")
    }

    @Test("A single switch isn't a habit yet")
    func weakNextApp() {
        var log = HabitLog()
        log.recordSwitch(from: chrome, to: slack, at: afternoon)
        let now = plan(habits: log)
        #expect(!now.keys.contains { $0.key.action == .launchApp(bundleID: slack) })
    }

    @Test("Keys used around this hour, with 'Used 9× this week'")
    func hourKeys() {
        var log = HabitLog()
        let devTools = chromeKeys[7]
        for i in 0..<9 { log.recordPress(keyID: devTools.id, bundleID: chrome, at: afternoon.addingTimeInterval(-Double(i) * day / 2 - 600), calendar: utc) }
        // Pressed often, but always at 3 AM: not suggested at 14:20.
        for i in 0..<9 { log.recordPress(keyID: chromeKeys[6].id, bundleID: chrome, at: afternoon.addingTimeInterval(-Double(i) * day - 11 * 3600), calendar: utc) }
        // Keep the dev tools key off the top row so it can be a habit.
        let now = plan(habits: log, pins: pinsFillingTopRow())
        let habit = now.habitRow.compactMap { $0 }.first { $0.key.id == devTools.id }
        #expect(habit != nil)
        #expect(habit?.reason == .usedThisWeek(9))
        #expect(!now.habitRow.contains { $0?.key.id == chromeKeys[6].id })
    }

    @Test("'Used N× this week' counts the last 7 days")
    func weekCaption() {
        var log = HabitLog()
        let key = copyLink
        for i in 0..<9 { log.recordPress(keyID: key.id, bundleID: nil, at: afternoon.addingTimeInterval(-Double(i) * 3600 * 18 - 300), calendar: utc) }
        var document = deck()
        document.pages[0].keys = [key]
        let now = plan(document, habits: log)
        let habit = now.habitRow.compactMap { $0 }.first { $0.key.id == key.id }
        #expect(habit?.reason == .usedThisWeek(9))
        #expect(habit?.caption == "Used 9× this week")
    }

    @Test("An app's own key is only suggested while that app is in front")
    func otherAppsKeys() {
        var log = HabitLog()
        let jump = "imported.\(slack).jump"
        for _ in 0..<6 { log.recordPress(keyID: jump, bundleID: slack, at: afternoon.addingTimeInterval(-300), calendar: utc) }
        #expect(!plan(habits: log).keys.contains { $0.key.id == jump })
        let inSlack = plan(front: slack, habits: log)
        #expect(inSlack.keys.contains { $0.key.id == jump })
    }

    @Test("Two or three Mac keys: Lock Screen and Mission Control first")
    func macKeys() {
        let now = plan()
        let mac = now.habitRow.compactMap { $0 }.filter { $0.reason == .mac }
        #expect(mac.count >= NowPagePlan.minMacKeys && mac.count <= NowPagePlan.maxMacKeys)
        #expect(mac.first?.key.id == ShortcutShelves.MacCommand.lockScreen.keyID)
        #expect(mac.dropFirst().first?.key.id == ShortcutShelves.MacCommand.missionControl.keyID)
        #expect(mac.allSatisfy { $0.caption == "Mac" })
        // Log Out asks first and is never offered unasked.
        #expect(!mac.contains { $0.key.id == ShortcutShelves.MacCommand.logOut.keyID })
        // Without a Mac page, the Mac set stands in.
        #expect(plan(deck(withMacPage: false)).habitRow.compactMap { $0 }.contains { $0.reason == .mac })
    }

    @Test("Habits leave room for two Mac keys")
    func macReserve() {
        var log = HabitLog()
        for _ in 0..<4 { log.recordSwitch(from: chrome, to: slack, at: afternoon) }
        var document = deck()
        var keys: [DeckKey] = []
        for i in 0..<8 {
            let key = DeckKey(id: "user.k\(i)", appearance: KeyAppearance(label: "Key \(i)"), action: .typeText(text: "hello \(i)"))
            keys.append(key)
            for _ in 0..<(10 - i) { log.recordPress(keyID: key.id, bundleID: nil, at: afternoon.addingTimeInterval(-60), calendar: utc) }
        }
        document.pages[0].keys = keys
        let row = plan(document, habits: log).habitRow.compactMap { $0 }
        #expect(row.count == NowPagePlan.rowLength)
        #expect(row.filter { $0.reason == .mac }.count == NowPagePlan.minMacKeys)
        #expect(row.filter { $0.reason.isLearned }.count == NowPagePlan.rowLength - NowPagePlan.minMacKeys)
        #expect(row[0].reason == .nextApp(app: "Slack", after: "Chrome"))
    }

    @Test("A much-used Mac key moves ahead of the defaults")
    func macUsage() {
        var log = HabitLog()
        let spotlight = ShortcutShelves.MacCommand.spotlight.keyID
        for _ in 0..<5 { log.recordPress(keyID: spotlight, bundleID: nil, at: afternoon.addingTimeInterval(-3 * 3600 * 5), calendar: utc) }
        let mac = plan(habits: log).habitRow.compactMap { $0 }.filter { $0.reason == .mac }
        #expect(mac.first?.key.id == spotlight)
    }

    @Test("Learning off: no learned keys, essentials and Mac keys stay")
    func learningOff() {
        var log = HabitLog()
        for _ in 0..<4 { log.recordSwitch(from: chrome, to: slack, at: afternoon) }
        let now = plan(habits: nil)
        #expect(!now.keys.contains { $0.reason.isLearned })
        #expect(!now.isAppRowEmpty)
        #expect(now.habitRow.compactMap { $0 }.allSatisfy { $0.reason == .mac })
    }

    private func pinsFillingTopRow() -> NowPins {
        var pins = NowPins()
        for i in 0..<NowPagePlan.rowLength {
            pins.pin(DeckKey(id: "user.pin\(i)", appearance: KeyAppearance(label: "Pin \(i)"), action: .typeText(text: "\(i)")), at: NowSlot(row: .app, index: i))
        }
        return pins
    }

    @Test("A pinned key keeps its slot whatever the front app does")
    func pinsStay() {
        var pins = NowPins()
        let pinned = chromeKeys[5]
        pins.pin(pinned, at: NowSlot(row: .app, index: 3))
        for front in [chrome, slack, notes, nil] as [String?] {
            let now = plan(front: front, pins: pins)
            #expect(now.appRow[3]?.key.id == pinned.id)
            #expect(now.appRow[3]?.isPinned == true)
            #expect(now.appRow[3]?.reason == .pinned)
            // Never shown twice.
            #expect(now.keys.filter { $0.key.id == pinned.id }.count == 1)
        }
    }

    @Test("A pinned key in the habit row stays put, and suggestions fill around it")
    func pinsInHabits() {
        var pins = NowPins()
        let mission = ShortcutShelves.MacCommand.missionControl.key
        pins.pin(mission, at: NowSlot(row: .habits, index: 5))
        let now = plan(pins: pins)
        #expect(now.habitRow[5]?.key.id == mission.id)
        #expect(now.habitRow[5]?.isPinned == true)
        let mac = now.habitRow.prefix(5).compactMap { $0 }.filter { $0.reason == .mac }
        // A pinned Mac key counts toward the three.
        #expect(mac.count == NowPagePlan.maxMacKeys - 1)
    }

    @Test("Pins: one per slot, one slot per key, bad slots refused, round-trip")
    func pinsModel() {
        var pins = NowPins()
        let a = chromeKeys[0], b = chromeKeys[1]
        let pinnedA = pins.pin(a, at: NowSlot(row: .app, index: 0))
        let pinnedB = pins.pin(b, at: NowSlot(row: .app, index: 0))
        #expect(pinnedA && pinnedB)
        #expect(pins.pins.count == 1)
        #expect(pins.pin(at: NowSlot(row: .app, index: 0))?.key.id == b.id)
        let moved = pins.pin(b, at: NowSlot(row: .habits, index: 2))
        #expect(moved)
        #expect(pins.pins.count == 1)
        #expect(pins.isPinned(keyID: b.id))
        let outOfRange = pins.pin(a, at: NowSlot(row: .app, index: 6))
        let negative = pins.pin(a, at: NowSlot(row: .app, index: -1))
        #expect(!outOfRange && !negative)
        pins.pin(a, at: NowSlot(row: .app, index: 1))
        #expect(NowPins.decode(pins.encoded()) == pins)
        pins.unpin(at: NowSlot(row: .app, index: 1))
        pins.unpin(keyID: b.id)
        #expect(pins.isEmpty)
        #expect(NowPins.decode(Data("{}".utf8)).isEmpty)
        let hostile = #"{"pins":[{"slot":{"row":"app","index":99},"key":{"id":"x","appearance":{"label":"X"},"action":{"typeText":{"text":"x"}},"confirm":false,"pinnedToFirstRow":false}}]}"#
        #expect(NowPins.decode(Data(hostile.utf8)).isEmpty)
    }

    @Test("Every key on the page runs with the front app in front")
    func everythingRuns() {
        var log = HabitLog()
        for _ in 0..<5 { log.recordPress(keyID: "imported.\(slack).jump", bundleID: slack, at: afternoon, calendar: utc) }
        for _ in 0..<5 { log.recordSwitch(from: chrome, to: slack, at: afternoon) }
        let now = plan(habits: log)
        #expect(now.keys.filter { !$0.isPinned }.allSatisfy { NowPagePlan.runs($0.key, front: chrome) })
        #expect(Set(now.keys.map(\.key.id)).count == now.keys.count)
    }
}

@Suite("Deck tabs")
struct DeckTabTests {
    @Test("Now is the default, and unknown values read as Now")
    func defaults() {
        #expect(DeckTab.default == .now)
        #expect(DeckTab(stored: nil) == .now)
        #expect(DeckTab(stored: "garbage") == .now)
        #expect(DeckTab(stored: "pages") == .pages)
    }

    @Test("The column reads Now · Pages · Ask, and Ask keeps its ID")
    func columnTabs() {
        #expect(DeckColumnTab.allCases.map(\.title) == ["Now", "Pages", "Ask"])
        #expect(DeckColumnTab.allCases.map(\.identifier) == ["ph.deck.tab.now", "ph.deck.tab.pages", "ph.column.ask"])
        #expect(DeckColumnTab(mode: .deck, deckTab: .now) == .now)
        #expect(DeckColumnTab(mode: .deck, deckTab: .pages) == .pages)
        #expect(DeckColumnTab(mode: .ask, deckTab: .now) == .ask)
        #expect(DeckColumnTab.pages.mode == .deck)
        #expect(DeckColumnTab.ask.deckTab == nil)
    }

    @Test("Settings copy: buttons carry no trailing dots")
    func copy() {
        #expect(NowPageCopy.learnTitle == "Learn from what I use")
        #expect(NowPageCopy.clearTitle == "Clear what Pixel Hand learned")
        for text in [NowPageCopy.learnTitle, NowPageCopy.clearTitle, NowPageCopy.clearButton, NowPageCopy.pin, NowPageCopy.unpin] {
            #expect(!text.hasSuffix("…") && !text.hasSuffix("..."))
        }
    }
}
