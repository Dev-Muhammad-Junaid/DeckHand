//
//  PerfBenchmarkTests.swift
//  PixelHandCoreTests
//
//  Micro-benchmarks for Core's hot paths (perf lane, Part A §3): the text
//  diff, the fuzzy app search, the ⌘K palette search, the shortcut
//  ranking and the protocol's encode and decode.
//
//  Each benchmark times many iterations a few times and keeps the best
//  run (the least disturbed by a busy machine), then compares the time
//  per iteration with a limit. The limits are lenient on purpose: tests
//  run as a debug build, on shared CI machines, on Linux and macOS, so a
//  limit is about 10× what a debug build on a laptop takes. They catch an
//  accidental O(n²) or a per-keystroke rebuild, not a 20 % drift. Set
//  `PH_PERF_STRICT=1` to divide every limit by 4 on a quiet machine.
//  Results print as `BENCH <name>: <µs>/op (limit <µs>)`.
//

import Foundation
import Testing
@testable import PixelHandCore

enum Bench {
    static let isStrict = ProcessInfo.processInfo.environment["PH_PERF_STRICT"] == "1"

    /// Microseconds per iteration: the best of `runs` runs.
    static func microseconds(iterations: Int, runs: Int = 5, _ body: () -> Void) -> Double {
        let clock = ContinuousClock()
        var best = Double.infinity
        for _ in 0..<runs {
            let elapsed = clock.measure {
                for _ in 0..<iterations { body() }
            }
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            best = min(best, seconds * 1e6 / Double(iterations))
        }
        return best
    }

    /// Times `body`, prints the result and checks it against `limit` µs.
    static func check(_ name: String, limit: Double, iterations: Int, _ body: () -> Void) {
        let effective = isStrict ? limit / 4 : limit
        let us = microseconds(iterations: iterations, body)
        print("BENCH \(name): \(String(format: "%.2f", us)) µs/op (limit \(String(format: "%.0f", effective)) µs)")
        #expect(us < effective, "\(name) took \(us) µs per op, over the \(effective) µs limit")
    }

    /// A busy Mac's app list: about 500 names, a few accented, a few long.
    static let apps: [InstalledAppInfo] = {
        let stems = ["Safari", "Notes", "Visual Studio Code", "Xcode", "System Settings", "Pixelmator Pro",
                     "Logic Pro", "Final Cut Pro", "FaceTime", "OneNote", "Microsoft Word", "Café Rouge",
                     "Google Chrome", "Firefox", "Terminal", "Activity Monitor", "Calendar", "Preview",
                     "Photos", "Music", "Podcasts", "Keynote", "Numbers", "Pages", "Slack"]
        return (0..<500).map { i in
            let stem = stems[i % stems.count]
            let name = i < stems.count ? stem : "\(stem) Helper \(i)"
            return InstalledAppInfo(bundleID: "com.example.app\(i)", displayName: name, iconData: nil)
        }
    }()

    /// The ⌘K palette's catalog on a full deck: about 300 rows.
    static let paletteItems: [PaletteItem] = (0..<300).map { i in
        let titles = ["Lock Screen", "Mission Control", "New Tab", "Close Window", "Show Sidebar",
                      "Find and Replace…", "Toggle Comment", "Go to Line", "Zoom In", "Export as PDF"]
        let kind = PaletteItem.Kind.allCases[i % PaletteItem.Kind.allCases.count]
        return PaletteItem(
            id: "key.\(i)",
            title: "\(titles[i % titles.count]) \(i / titles.count)",
            subtitle: "Chrome · Édition",
            kind: kind,
            action: .shortcut(keys: ["cmd", "\(i % 10)"]),
            keywords: ["Chrome", "View › Developer"],
            usage: Double(i % 7)
        )
    }

    /// A 1,000-unit field (the live-sync window's cap).
    static let fieldText: String = {
        let sentence = "The quick brown fox jumps over the lazy dog, naïvely — twice. "
        var text = ""
        while text.utf16.count < FocusReading.maxTextLength { text += sentence }
        return String(text.utf16.prefix(FocusReading.maxTextLength))!
    }()
}

@Suite("Perf: micro-benchmarks for Core's hot paths")
struct PerfBenchmarkTests {
    @Test("Text diff: one keystroke in a 1,000-unit field")
    func textDiff() {
        let old = Bench.fieldText
        var new = old
        new.insert("x", at: new.index(new.startIndex, offsetBy: 500))
        Bench.check("textDiff.keystroke", limit: 2_000, iterations: 50) {
            let edit = TextEdit.between(old, new)
            precondition(edit.replacement == "x")
        }
    }

    @Test("App search: a query over 500 apps, fuzzy included")
    func appSearch() {
        let index = AppSearchIndex(apps: Bench.apps)
        let queries = ["s", "sa", "saf", "vsc", "code", "sfri", "pxm", "notes", "cafe", "helper 49"]
        Bench.check("appSearch.query", limit: 100_000, iterations: 20) {
            for query in queries { _ = index.search(query, limit: 40) }
        }
    }

    @Test("App search: building the index for 500 apps")
    func appSearchIndex() {
        Bench.check("appSearch.index", limit: 100_000, iterations: 5) {
            _ = AppSearchIndex(apps: Bench.apps)
        }
    }

    @Test("Palette: a query over 300 items")
    func paletteSearch() {
        let items = Bench.paletteItems
        let queries = ["l", "lo", "lock", "new t", "fnd", "zoom 2", "chrome", "édition"]
        Bench.check("palette.query.cold", limit: 600_000, iterations: 5) {
            for query in queries { _ = PaletteSearch.results(query: query, items: items) }
        }
    }

    @Test("Palette: a query over a prepared index of 300 items")
    func paletteSearchIndexed() {
        let index = PaletteSearch.Index(items: Bench.paletteItems)
        let queries = ["l", "lo", "lock", "new t", "fnd", "zoom 2", "chrome", "édition"]
        Bench.check("palette.query.indexed", limit: 100_000, iterations: 10) {
            for query in queries { _ = PaletteSearch.results(query: query, index: index) }
        }
    }

    @Test("Palette: the prepared index is much cheaper per query than normalising every row again")
    func paletteIndexPaysOff() {
        let items = Bench.paletteItems
        let index = PaletteSearch.Index(items: items)
        let queries = ["lo", "fnd", "chrome"]
        let cold = Bench.microseconds(iterations: 3, runs: 3) {
            for query in queries { _ = PaletteSearch.results(query: query, items: items) }
        }
        let indexed = Bench.microseconds(iterations: 3, runs: 3) {
            for query in queries { _ = PaletteSearch.results(query: query, index: index) }
        }
        print("BENCH palette.indexVsCold: \(String(format: "%.1f", cold / max(indexed, 0.001)))× faster")
        #expect(indexed * 2 < cold)
    }

    @Test("Palette: the index gives the same rows as searching the items")
    func paletteIndexMatchesItems() {
        let items = Bench.paletteItems
        let index = PaletteSearch.Index(items: items)
        for query in ["", "l", "lock", "new t", "fnd", "chrome", "édition", "zzz"] {
            #expect(PaletteSearch.results(query: query, items: items, recents: ["key.3"])
                == PaletteSearch.results(query: query, index: index, recents: ["key.3"]))
        }
    }

    @Test("Shortcut ranking: 200 menu commands for one app")
    func shortcutRanking() {
        let discovered = (0..<200).map { i in
            AppShortcutBinding(
                id: "b\(i)", bundleID: "com.example.editor",
                displayName: "Menu \(i % 9) › Command \(i)",
                keys: i % 3 == 0 ? ["cmd", "shift", "\(i % 10)"] : ["cmd", "\(i % 10)"],
                category: "Menu \(i % 9)"
            )
        }
        Bench.check("shortcuts.rank", limit: 40_000, iterations: 10) {
            _ = DeckSuggestionRanker.rank(discovered, bundleID: "com.example.editor", existing: [])
        }
    }

    @Test("Protocol: a pointer delta encoded and decoded")
    func pointerRoundTrip() throws {
        let message = ControlMessage.input(.mouseDelta(dx: 3.5, dy: -1.25))
        Bench.check("protocol.mouseDelta", limit: 300, iterations: 500) {
            let data = try! ControlMessageCoding.encode(message)
            _ = try! ControlMessageCoding.decode(data)
        }
    }

    @Test("Protocol: a full live-sync text state encoded and decoded")
    func textStateRoundTrip() throws {
        let state = FocusedTextState(
            field: FieldToken(7),
            revision: 42,
            readable: .yes,
            window: TextWindow(start: 0, value: Bench.fieldText),
            length: Bench.fieldText.utf16.count,
            selection: TextRange(start: 500, length: 0),
            canSetSelection: true,
            canEdit: true
        )
        let message = ControlMessage.system(.textState(state: state))
        Bench.check("protocol.textState", limit: 2_000, iterations: 100) {
            let data = try! ControlMessageCoding.encode(message)
            _ = try! ControlMessageCoding.decode(data)
        }
    }
}
