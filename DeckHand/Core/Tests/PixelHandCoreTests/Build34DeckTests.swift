//
//  Build34DeckTests.swift
//  PixelHandCoreTests
//
//  `LANE-b34-deck.md`: Return in Ask's vertical field (build 33 bug D),
//  the key inspector leading with an Action's steps (bug C), and the
//  layout rules behind the iPad pill and handle and the iPhone rail.
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("Return in Ask's field plans (build 33 bug D)")
struct AskFieldReturnTests {
    @Test("A Return typed at the end comes out of the text and submits")
    func returnAtEnd() {
        let outcome = AskFieldReturn.resolve(old: "open safari", new: "open safari\n")
        #expect(outcome == AskFieldReturn.Outcome(text: "open safari", submits: true))
    }

    @Test("A Return typed in the middle comes out where it was typed and submits")
    func returnInMiddle() {
        let outcome = AskFieldReturn.resolve(old: "open safari", new: "open\n safari")
        #expect(outcome.text == "open safari")
        #expect(outcome.submits)
    }

    @Test("A carriage return or CRLF counts as Return")
    func carriageReturn() {
        #expect(AskFieldReturn.resolve(old: "go", new: "go\r").submits)
        #expect(AskFieldReturn.resolve(old: "go", new: "go\r\n") == AskFieldReturn.Outcome(text: "go", submits: true))
    }

    @Test("Return in an empty field submits nothing to plan, and leaves it empty")
    func emptyField() {
        let outcome = AskFieldReturn.resolve(old: "", new: "\n")
        #expect(outcome.text == "")
        #expect(outcome.submits)
    }

    @Test("Ordinary typing passes through untouched")
    func ordinaryTyping() {
        let outcome = AskFieldReturn.resolve(old: "open saf", new: "open safa")
        #expect(outcome == AskFieldReturn.Outcome(text: "open safa", submits: false))
    }

    @Test("Pasted lines become one line and don't submit")
    func pastedLines() {
        let outcome = AskFieldReturn.resolve(old: "", new: "open safari\ngo to apple.com")
        #expect(outcome == AskFieldReturn.Outcome(text: "open safari go to apple.com", submits: false))
    }

    @Test("Deleting a character never submits")
    func deleting() {
        #expect(!AskFieldReturn.resolve(old: "abc", new: "ab").submits)
    }

    @Test("The cleaned text is stable: resolving it again changes nothing")
    func stable() {
        let first = AskFieldReturn.resolve(old: "new tab", new: "new tab\n")
        let second = AskFieldReturn.resolve(old: "new tab\n", new: first.text)
        #expect(second == AskFieldReturn.Outcome(text: first.text, submits: false))
    }
}

@Suite("The key inspector leads with an Action's steps (build 33 bug C)")
struct KeyInspectorLayoutTests {
    private let sequence = Action.sequence(steps: [
        .run(action: .launchApp(bundleID: "com.apple.Safari")),
        .run(action: .shortcut(keys: ["cmd", "t"])),
    ])

    @Test("An Action key opens on its steps, before the glyph and colours")
    func actionFirst() {
        let sections = KeyInspectorLayout.sections(for: sequence)
        #expect(KeyInspectorLayout.actionLeads(sequence))
        let action = try! #require(sections.firstIndex(of: .action))
        let glyph = try! #require(sections.firstIndex(of: .glyph))
        #expect(action < glyph)
        // Still under the label and "Ask before running" (OT-8).
        #expect(Array(sections.prefix(4)) == [.preview, .label, .asksFirst, .action])
    }

    @Test("Every other key keeps the build 28 order")
    func otherKeysUnchanged() {
        for action in [Action.shortcut(keys: ["cmd", "c"]), .launchApp(bundleID: "com.apple.Safari"), .typeText(text: "hi")] {
            #expect(!KeyInspectorLayout.actionLeads(action))
            #expect(KeyInspectorLayout.sections(for: action) == [.preview, .label, .asksFirst, .glyph, .colour, .action, .pin, .messages, .remove])
        }
    }

    @Test("Both orders list every section once")
    func everySectionOnce() {
        for action in [sequence, .shortcut(keys: ["cmd", "c"])] {
            let sections = KeyInspectorLayout.sections(for: action)
            #expect(Set(sections) == Set(KeyInspectorLayout.Section.allCases))
            #expect(sections.count == KeyInspectorLayout.Section.allCases.count)
        }
    }
}

@Suite("Layout A + C on the walk devices (build 33 test40, test41)")
struct Build34ShellRulesTests {
    /// iPad Pro 11" (M4) landscape, and the older 11" size.
    private let ipadLandscapes: [(Double, Double)] = [(1210, 834), (1194, 834)]

    @Test("iPad Pro 11\" landscape can show the sidebar; hidden, the pill and the handle open it")
    func ipadLandscape() {
        for (width, height) in ipadLandscapes {
            let hidden = CanvasPlan(width: width, height: height, sidebarCollapsed: true)
            #expect(hidden.form == .columns)
            #expect(hidden.canShowSidebar)
            #expect(!hidden.showsSidebar)
            #expect(MacPillTap.action(plan: hidden) == .showSidebar)
            let column = RightColumnPlan(plan: hidden, preset: .split, collapsed: false)
            #expect(EdgeHandlePlan.handles(plan: hidden, column: column).contains(.leading))

            let shown = CanvasPlan(width: width, height: height, sidebarCollapsed: false)
            #expect(shown.showsSidebar)
            #expect(EdgeHandlePlan.closes(.leading, plan: shown, column: column))
            #expect(!EdgeHandlePlan.handles(plan: shown, column: column).contains(.leading))
        }
    }

    @Test("iPhone landscape's rail column never collapses and has no handles (test40 on iPhone)")
    func iphoneRail() {
        let plan = CanvasPlan(width: 874, height: 402)
        #expect(plan.form == .rail)
        let column = RightColumnPlan(plan: plan, preset: nil, collapsed: true)
        #expect(!column.canCollapse)
        #expect(!column.isCollapsed)
        #expect(EdgeHandlePlan.handles(plan: plan, column: column).isEmpty)
        #expect(!EdgeHandlePlan.closes(.trailing, plan: plan, column: column))
    }
}
