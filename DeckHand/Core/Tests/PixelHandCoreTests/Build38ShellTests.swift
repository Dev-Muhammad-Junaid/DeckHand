//
//  Build38ShellTests.swift
//  PixelHandCoreTests
//
//  `LANE-b38-shell.md`: build 37's visual guide and walks, shell and Deck.
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("The header's More menu keeps Settings on screen (build 37, VG-032)")
struct ShellMoreMenuPlanTests {
    @Test("Only the Huge band groups the folded circles into a submenu")
    func grouping() {
        #expect(!ShellMoreMenuPlan.groupsFoldedItems(band: .standard))
        #expect(!ShellMoreMenuPlan.groupsFoldedItems(band: .large))
        #expect(ShellMoreMenuPlan.groupsFoldedItems(band: .huge))
    }

    @Test("Settings leads and Disconnect ends, folded or not")
    func order() {
        #expect(ShellMoreMenuPlan.groups(hasFoldedItems: true) == [.settings, .folded, .disconnect])
        #expect(ShellMoreMenuPlan.groups(hasFoldedItems: false) == [.settings, .disconnect])
    }

    @Test("⋯ is its own glyph, not the Settings sliders (VG-021)")
    func moreGlyph() {
        #expect(ShellGlyphs.more != PixelGlyphs.settings)
        #expect(!PixelGlyphs.all.map(\.name).contains(ShellGlyphs.more.name))
        #expect(ShellGlyphs.more.label == "More")
    }
}

@Suite("The strip's editing chips are the ones the keyboard lacks (build 37, VG-057)")
struct StripEditingChipsTests {
    @Test("A text field keeps Copy, Paste and Undo; no Return, Delete or arrows")
    func text() {
        let ids = ContextStripPlan.editingActionIDs(for: .text)
        #expect(ids == ["copy", "paste", "undo"])
        for covered in ["return", "delete", "left", "right"] {
            #expect(!ids.contains(covered))
        }
    }

    @Test("App chips plus editing chips stay within the strip's six")
    func cap() {
        for kind in [TextFieldContext.Kind.text, .numeric, .secure] {
            let total = ContextStripPlan.maxChipsWithEditing + ContextStripPlan.editingActionIDs(for: kind).count
            #expect(total <= ContextStripPlan.maxChips)
        }
    }

    @Test("A password field offers Paste only")
    func secure() {
        #expect(ContextStripPlan.editingActionIDs(for: .secure) == ["paste"])
    }
}

@Suite("An Action key draws its kind of Action (build 37, VG-011)")
struct ActionKeyGlyphTests {
    private func actionKey(_ steps: [SequenceStep], glyph: KeyGlyph? = .pixel(id: "type")) -> DeckKey {
        DeckKey(id: "k", appearance: KeyAppearance(label: "Action", glyph: glyph), action: .sequence(steps: steps))
    }

    @Test("Opening an app first draws that app's icon")
    func opensApp() {
        let key = actionKey([.run(action: .launchApp(bundleID: "com.apple.Safari")), .run(action: .typeText(text: "youtube\n"))])
        #expect(DeckGlyphs.resolveForDisplay(key) == .appIcon(bundleID: "com.apple.Safari"))
    }

    @Test("A question first draws Ask; typing first draws Type; a Mac action its own")
    func kinds() {
        #expect(DeckGlyphs.resolveForDisplay(actionKey([.ask(prompt: "Which chat?")])) == .pixel(PixelGlyphs.ask))
        #expect(DeckGlyphs.resolveForDisplay(actionKey([.delay(milliseconds: 200), .run(action: .typeText(text: "hi"))])) == .pixel(PixelGlyphs.type))
        #expect(DeckGlyphs.resolveForDisplay(actionKey([.run(action: .system(action: .missionControl))])) == .pixel(PixelGlyphs.missionControl))
    }

    @Test("Different Actions no longer share one placeholder")
    func varied() {
        let a = DeckGlyphs.resolveForDisplay(actionKey([.run(action: .launchApp(bundleID: "com.apple.Safari"))]))
        let b = DeckGlyphs.resolveForDisplay(actionKey([.ask(prompt: "Who?")]))
        let c = DeckGlyphs.resolveForDisplay(actionKey([.run(action: .system(action: .showDesktop))]))
        #expect(Set([String(describing: a), String(describing: b), String(describing: c)]).count == 3)
    }

    @Test("A glyph the person chose, or drew, is kept")
    func chosenKept() {
        let chosen = actionKey([.ask(prompt: "Who?")], glyph: .pixel(id: "send"))
        #expect(DeckGlyphs.resolveForDisplay(chosen) == .pixel(PixelGlyphs.send))
        let plain = DeckKey(id: "p", appearance: KeyAppearance(label: "Type", glyph: .pixel(id: "type")), action: .typeText(text: "x"))
        #expect(DeckGlyphs.resolveForDisplay(plain) == .pixel(PixelGlyphs.type), "only Actions are re-drawn")
    }

    @Test("An Action with nothing but pauses draws Build")
    func empty() {
        #expect(ActionKeyGlyph.glyph(for: [.delay(milliseconds: 100)]) == .pixel(PixelGlyphs.build))
    }
}

@Suite("Key faces: navy is a choice, Asks first in words (build 37, VG-010, VG-012)")
struct DeckKeyFacePlanTests {
    @Test("Only the Navy colour gives the navy face")
    func navy() {
        #expect(DeckKeyFacePlan.usesSystemFace(tint: "navy"))
        #expect(!DeckKeyFacePlan.usesSystemFace(tint: nil), "a Mac action with no colour stays white")
        #expect(!DeckKeyFacePlan.usesSystemFace(tint: "mint"))
    }

    @Test("Wide keys spell out Asks first")
    func asksFirst() {
        #expect(DeckKeyFacePlan.asksFirstLabel == "Asks first")
        #expect(!DeckKeyFacePlan.showsAsksFirstWords(keySize: 83))
        #expect(DeckKeyFacePlan.showsAsksFirstWords(keySize: 96))
        #expect(DeckKeyFacePlan.asksFirstExplanation.contains("Asks first"))
    }

    @Test("Labels get two lines; the chord gives way first")
    func labelBeforeChord() {
        #expect(DeckKeyFacePlan.labelLines == 2)
        #expect(DeckKeyFacePlan.chordMinimumScale < 1)
    }
}

@Suite("Now's empty state and the Action editor's rows (build 37, VG-014, VG-016)")
struct NowAndStepCopyTests {
    @Test("The empty state's button names the app")
    func addKeys() {
        #expect(NowEmptyStateCopy.addKeysTitle(appName: "Safari") == "Add keys for Safari")
        #expect(NowEmptyStateCopy.addKeysTitle(appName: nil) == "Add keys")
        #expect(NowEmptyStateCopy.addKeysTitle(appName: "") == "Add keys")
    }

    @Test("Steps read in words and sentence case")
    func rows() {
        let names: (String) -> String? = { $0 == "com.apple.Safari" ? "Safari" : nil }
        #expect(ActionStepText.rowTitle(.run(action: .launchApp(bundleID: "com.apple.Safari")), appName: names) == "Open Safari")
        #expect(ActionStepText.rowTitle(.run(action: .shortcut(keys: ["return"]))) == "Press Return")
        #expect(ActionStepText.rowTitle(.run(action: .shortcut(keys: ["esc"]))) == "Press Escape")
        #expect(ActionStepText.rowTitle(.run(action: .typeText(text: "youtube"))) == "Type “youtube”")
        #expect(ActionStepText.rowTitle(.delay(milliseconds: 2000)) == "Wait 2 s")
        #expect(ActionStepText.rowTitle(.ask(prompt: "Which chat?")) == "Ask: Which chat?")
    }

    @Test("No row title starts lower case or shows the emoji arrow")
    func noEmoji() {
        let steps: [SequenceStep] = [
            .run(action: .launchApp(bundleID: "com.apple.Safari")),
            .run(action: .shortcut(keys: ["return"])),
            .run(action: .shortcut(keys: ["cmd", "l"])),
            .run(action: .typeText(text: "\n")),
            .delay(milliseconds: 300),
        ]
        for step in steps {
            let title = ActionStepText.rowTitle(step)
            #expect(!title.contains("↩"), "\(title)")
            #expect(title.first?.isUppercase == true, "\(title)")
        }
    }
}

@Suite("The landscape column has a visible collapse control (build 37, VG-029)")
struct ColumnCollapseButtonTests {
    @Test("Wherever the column can collapse, its button shows")
    func everywhere() {
        let landscape = CanvasPlan(width: 1210, height: 834)
        let column = RightColumnPlan(plan: landscape, preset: .split, collapsed: false)
        #expect(column.canCollapse)
        #expect(EdgeHandlePlan.columnShowsCollapseButton(form: .columns, column: column))
    }
}

@Suite("The screen tile and the pad's click strip (build 37, VG-031, VG-028)")
struct Build38SurfaceChromeTests {
    @Test("The tile's home is under the Deck's Now | Pages switch, which it keeps clear of")
    func tileUnderTabs() {
        let bounds = MirrorRect(x: 0, y: 0, width: 402, height: 600)
        let tabs = MirrorRect(x: 16, y: 0, width: 370, height: 44)
        let plan = MirrorTilePlacement.surfacePlan(bounds: bounds, deckTabs: tabs)
        #expect(plan.keepOut.contains(tabs))
        #expect(plan.anchor?.y == 44)
    }

    @Test("Under the lower of the switch and the page header")
    func tileUnderLowest() {
        let bounds = MirrorRect(x: 0, y: 0, width: 402, height: 600)
        let tabs = MirrorRect(x: 16, y: 0, width: 370, height: 44)
        let header = MirrorRect(x: 16, y: 52, width: 370, height: 44)
        let plan = MirrorTilePlacement.surfacePlan(bounds: bounds, deckHeader: header, deckTabs: tabs)
        #expect(plan.anchor?.y == 96)
    }

    @Test("A pane Split sized for the strip keeps it, inset included")
    func stripInLandscape() {
        // iPad landscape: Split gives the pad 240 pt; the surface measured
        // 232 inside its 8 pt inset and dropped the strip.
        #expect(!PointerSurfaceLayout.showsClickStrip(enabled: true, padHeight: 232))
        #expect(PointerSurfaceLayout.showsClickStrip(enabled: true, paneHeight: 232, bottomInset: 8))
        #expect(PaneSplit.minimumPadHeight <= 232 + 8)
        #expect(!PointerSurfaceLayout.showsClickStrip(enabled: false, paneHeight: 600, bottomInset: 8))
    }
}
