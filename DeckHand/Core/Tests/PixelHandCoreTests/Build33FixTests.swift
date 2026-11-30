//
//  Build33FixTests.swift
//  PixelHandCoreTests
//
//  `LANE-build33-fixes.md`: Accept in the iPhone's docked Live panel
//  (`test22`), the "Mac may be in use" notice, and the Deck's Scroll up /
//  Scroll down keys.
//

import Foundation
import Testing
@testable import PixelHandCore

/// An iPhone 17 Pro window, as the walks run it.
private struct PhoneWindow {
    let name: String
    let width: Double
    let height: Double
    let safeTop: Double
    let safeBottom: Double
    let keyboard: Double

    var container: PanelRect {
        PanelRect(x: 0, y: safeTop, width: width, height: height - safeTop - safeBottom)
    }

    func geometry(keyboardUp: Bool) -> TypePanelGeometry {
        TypePanelGeometry(container: container, windowWidth: width, windowHeight: height, keyboardMinY: keyboardUp ? height - keyboard : nil)
    }

    static let portrait = PhoneWindow(name: "iPhone 17 Pro portrait", width: 402, height: 874, safeTop: 62, safeBottom: 34, keyboard: 336)
    static let landscape = PhoneWindow(name: "iPhone 17 Pro landscape", width: 874, height: 402, safeTop: 0, safeBottom: 21, keyboard: 209)
    static let iPadPortrait = PhoneWindow(name: "iPad Pro 11 portrait", width: 834, height: 1210, safeTop: 24, safeBottom: 20, keyboard: 380)
    static let iPadLandscape = PhoneWindow(name: "iPad Pro 11 landscape", width: 1210, height: 834, safeTop: 24, safeBottom: 20, keyboard: 398)
    static let stageManagerNarrow = PhoneWindow(name: "Stage Manager, iPhone width", width: 390, height: 700, safeTop: 0, safeBottom: 0, keyboard: 300)
}

@Suite("Live keeps Accept in the docked panel and every width class (build 33 fixes, test22)")
struct DockedLiveAcceptTests {
    static let places: [TypePanelPlacement] = [0.0, 0.5, 1.0].flatMap { x in
        [0.0, 1.0].map { y in TypePanelPlacement(x: x, y: y) }
    }

    @Test("Every window, keyboard, remembered place and height: Live lists Accept and gives it a real cell")
    func everyDockedLayout() {
        let windows: [PhoneWindow] = [.portrait, .landscape, .iPadPortrait, .iPadLandscape, .stageManagerNarrow]
        for window in windows {
            for keyboard in [KeyboardKind.software, .hardware, .none] {
                let geometry = window.geometry(keyboardUp: keyboard == .software)
                for place in Self.places {
                    let width = geometry.width(for: place)
                    let probe = TypePanelLayout(
                        width: window.width, height: window.height, keyboard: keyboard,
                        keyboardOverlap: keyboard == .software ? window.keyboard : 0,
                        panelWidth: width, roomHeight: geometry.room.height, mode: .live
                    )
                    for height in stride(from: probe.heightRange.lowerBound, through: probe.heightRange.upperBound, by: 12) {
                        let layout = TypePanelLayout(
                            width: window.width, height: window.height, keyboard: keyboard,
                            keyboardOverlap: keyboard == .software ? window.keyboard : 0,
                            panelWidth: width, panelHeight: height, roomHeight: geometry.room.height, mode: .live
                        )
                        let note = "\(window.name) \(keyboard) \(place) w\(width) h\(height) \(layout.arrangement)"
                        let accept = layout.actionCells.first { $0.action == .accept }
                        #expect(accept != nil, "\(note)")
                        let grid = layout.grid(.actions)
                        #expect((grid?.cellWidth ?? 0) >= 32, "\(note)")
                        #expect((grid?.cellHeight ?? 0) >= 32, "\(note)")
                        if let accept, let grid {
                            #expect(accept.column < grid.columns && accept.row + accept.rowSpan <= grid.rows, "\(note)")
                            // Inside the panel's body.
                            #expect(grid.rect.maxX <= layout.panelWidth - 2 * TypePanelLayout.padding + 0.5, "\(note)")
                        }
                    }
                }
            }
        }
    }

    @Test("Compose has no Accept, and the panel reopens in the mode it was left in: a walk must pick Live first")
    func composeIsRemembered() {
        let compose = TypePanelLayout(width: 402, height: 874, keyboard: .software, keyboardOverlap: 336, mode: .compose)
        #expect(!compose.actionCells.contains { $0.action == .accept })
        #expect(TypeMode.restored("compose") == .compose)
        #expect(TypeMode.restored(nil) == .live)
        #expect(TypePanelPresence(mode: .compose).mode == .compose)
    }
}

@Suite("A Mac in use by another device (build 33 fixes, P3)")
struct MacInUseNoticeTests {
    @Test("Shows after the stall limit while the Mac is still nearby, for a dial or a reconnect")
    func shows() {
        #expect(!MacInUseNotice.shows(wait: .dialing, seconds: 3, isNearby: true))
        #expect(!MacInUseNotice.shows(wait: .dialing, seconds: MacInUseNotice.stallLimit - 0.1, isNearby: true))
        #expect(MacInUseNotice.shows(wait: .dialing, seconds: MacInUseNotice.stallLimit, isNearby: true))
        #expect(MacInUseNotice.shows(wait: .reconnecting, seconds: 120, isNearby: true))
        // Gone from the network: not in use, gone.
        #expect(!MacInUseNotice.shows(wait: .dialing, seconds: 120, isNearby: false))
        // Still waiting for this device's own network to start.
        #expect(!MacInUseNotice.shows(wait: .waitingForNetwork, seconds: 120, isNearby: true))
        #expect(!MacInUseNotice.shows(wait: .dialing, seconds: .nan, isNearby: true))
        #expect(MacInUseNotice.stallLimit >= 10 && MacInUseNotice.stallLimit <= 20)
    }

    @Test("Names the device when known, says “may” when it's a guess")
    func line() {
        #expect(MacInUseNotice.line(macName: "Studio", holderName: "Muhammad’s iPad") == "Studio is in use by Muhammad’s iPad")
        #expect(MacInUseNotice.line(macName: "Studio") == "Studio may be in use by another device")
        #expect(MacInUseNotice.line(macName: "Studio", holderName: "  ") == "Studio may be in use by another device")
        #expect(MacInUseNotice.line(macName: " ") == "The Mac may be in use by another device")
        #expect(MacInUseNotice.retryTitle == "Try again")
        // Sentence case, no trailing ellipsis (the owner's copy rule).
        #expect(!MacInUseNotice.line(macName: "Studio").hasSuffix("…"))
    }
}

@Suite("Scroll up / Scroll down Deck keys (build 33 fixes)")
struct DeckScrollKeyTests {
    @Test("A scroll key holds; any other key, or edit mode, taps")
    func press() {
        let up = DeckScrollKeys.key(.up, id: "k.up")
        let down = DeckScrollKeys.key(.down, id: "k.down")
        #expect(DeckScrollKeys.press(for: up) == .hold(.up))
        #expect(DeckScrollKeys.press(for: down) == .hold(.down))
        #expect(DeckScrollKeys.press(for: up, editing: true) == .tap)
        let copy = DeckKey(id: "k.copy", label: "Copy", action: .shortcut(keys: ["cmd", "c"]))
        #expect(DeckScrollKeys.press(for: copy) == .tap)
        // The inspector changed its action: it's an ordinary key now.
        var changed = up
        changed.action = .shortcut(keys: ["cmd", "c"])
        #expect(DeckScrollKeys.press(for: changed) == .tap)
        #expect(DeckScrollKeys.scrollDirection(of: changed) == nil)
    }

    @Test("Label, glyph and the Page Up / Page Down fallback that goes on the wire")
    func key() {
        let up = DeckScrollKeys.key(.up)
        #expect(up.label == "Scroll up")
        #expect(up.scroll == .up)
        #expect(up.action == .shortcut(keys: ["pageup"]))
        #expect(up.id.hasPrefix("key."))
        #expect(DeckScrollKeys.key(.down).action == .shortcut(keys: ["pagedown"]))
        #expect(DeckScrollKeys.key(.down).label == "Scroll down")
        // The fallback is a valid storable action and a valid wire action.
        #expect(DeckValidation.keyIssues(up).isEmpty)
        // It draws its arrow, never the generic keyboard.
        #expect(DeckGlyphs.resolveForDisplay(up) == .pixel(DeckScrollKeys.glyph(.up)))
        #expect(DeckGlyphs.resolveForDisplay(DeckScrollKeys.key(.down)) == .pixel(DeckScrollKeys.glyph(.down)))
        #expect(DeckScrollKeys.glyph(.up) != DeckScrollKeys.glyph(.down))
        #expect(DeckScrollKeys.glyph(.up).accent != nil)
        // Not part of the 40-glyph board set.
        #expect(PixelGlyphs.named("scroll.up") == nil)
    }

    @Test("Stored decks: the field round-trips, and a key without it encodes exactly as before")
    func storage() throws {
        let up = DeckScrollKeys.key(.up, id: "k.up")
        let data = try JSONEncoder().encode(up)
        #expect(try JSONDecoder().decode(DeckKey.self, from: data) == up)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"scroll\":\"up\""))
        let plain = DeckKey(id: "k.copy", label: "Copy", action: .shortcut(keys: ["cmd", "c"]))
        let plainJSON = String(decoding: try JSONEncoder().encode(plain), as: UTF8.self)
        #expect(!plainJSON.contains("scroll"))
        // A deck written before this build decodes with no scroll.
        let old = #"{"id":"k.old","appearance":{"label":"Old"},"action":{"shortcut":{"keys":["cmd","c"]}},"confirm":false,"pinnedToFirstRow":false}"#
        let decoded = try JSONDecoder().decode(DeckKey.self, from: Data(old.utf8))
        #expect(decoded.scroll == nil)
        #expect(DeckScrollKeys.press(for: decoded) == .tap)
    }

    @Test("The library offers both, and its presets make scroll keys")
    func library() {
        let sections = ActionLibrary.sections(frontBundleID: nil, frontAppName: nil)
        let scroll = try! #require(sections.first { $0.id == "scroll" })
        #expect(scroll.presets.map(\.title) == ["Scroll up", "Scroll down"])
        #expect(scroll.presets.map { DeckScrollKeys.direction(presetID: $0.id) } == [.up, .down])
        #expect(DeckScrollKeys.direction(presetID: "system.missionControl") == nil)
        #expect(ActionLibrary.filter(sections, query: "scroll").map(\.id) == ["scroll"])
        #expect(scroll.presets.first?.glyph == DeckScrollKeys.glyph(.up))
    }

    @Test("A press is a third of the mirrored, else main, display; always in the labelled direction")
    func height() {
        let main = DisplayInfo(displayID: 1, name: "Built-in", isMain: true, width: 1512, height: 982)
        let side = DisplayInfo(displayID: 2, name: "Studio Display", isMain: false, width: 2560, height: 1440)
        #expect(DeckScrollKeys.visibleHeight(displays: [side, main]) == 982)
        #expect(DeckScrollKeys.visibleHeight(displays: [side, main], selectedID: 2) == 1440)
        #expect(DeckScrollKeys.visibleHeight(displays: [side, main], selectedID: 9) == 982)
        #expect(DeckScrollKeys.visibleHeight(displays: []) == nil)
        #expect(DeckScrollKeys.visibleHeight(displays: [DisplayInfo(displayID: 3, name: "X", isMain: true, width: 0, height: 0)]) == nil)
        // Up sends negative dy, down positive, whatever the height.
        for height in [nil, 982.0, 1440] {
            let up = DeckScrollStep.chunks(direction: .up, visibleHeight: height)
            let down = DeckScrollStep.chunks(direction: .down, visibleHeight: height)
            #expect(up.filter { $0.phase != .end }.allSatisfy { $0.dy < 0 })
            #expect(down.filter { $0.phase != .end }.allSatisfy { $0.dy > 0 })
            #expect(up.first?.phase == .begin && up.last?.phase == .end)
        }
        // 982 / 3 ≈ 327 pt per press.
        #expect(DeckScrollStep.distance(visibleHeight: 982) == 327)
    }
}
