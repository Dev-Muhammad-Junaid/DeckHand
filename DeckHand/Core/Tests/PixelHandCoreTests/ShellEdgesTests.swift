//
//  ShellEdgesTests.swift
//  PixelHandCoreTests
//
//  Layout A + C (`08-Deck-Rethink.md` §8): edge handles replace the header's
//  sidebar and column buttons on iPad landscape; the Mac pill opens the
//  sidebar and, with two or more Macs, swipes between them; portrait keeps
//  its bottom-right column button.
//

import Foundation
import PixelHandCore
import Testing

private func mac(_ n: Int) -> UUID { UUID(uuidString: String(format: "CCCCCCCC-0000-0000-0000-%012d", n))! }

@Suite("Shell edge handles")
struct EdgeHandlePlanTests {
    private let landscape = CanvasPlan(width: 1180, height: 820)
    private let landscapeNoSidebar = CanvasPlan(width: 1180, height: 820, sidebarCollapsed: true)
    private let portrait = CanvasPlan(width: 820, height: 1180)

    private func column(_ plan: CanvasPlan, collapsed: Bool, preset: LayoutPreset = .split) -> RightColumnPlan {
        RightColumnPlan(plan: plan, preset: preset, collapsed: collapsed)
    }

    @Test("Handles only in the columns form")
    func formsWithHandles() {
        #expect(EdgeHandlePlan.usesHandles(.columns))
        for form in CanvasPlan.Form.allCases where form != .columns {
            #expect(!EdgeHandlePlan.usesHandles(form), "\(form)")
        }
    }

    @Test("Landscape: a handle on each side whose panel is closed")
    func landscapeHandles() {
        #expect(landscape.form == .columns)
        #expect(EdgeHandlePlan.handles(plan: landscape, column: column(landscape, collapsed: false)).isEmpty)
        #expect(EdgeHandlePlan.handles(plan: landscapeNoSidebar, column: column(landscapeNoSidebar, collapsed: false)) == [.leading])
        #expect(EdgeHandlePlan.handles(plan: landscape, column: column(landscape, collapsed: true)) == [.trailing])
        #expect(EdgeHandlePlan.handles(plan: landscapeNoSidebar, column: column(landscapeNoSidebar, collapsed: true)) == [.leading, .trailing])
    }

    @Test("Portrait, iPhone and narrow Stage Manager windows never get handles")
    func noHandlesElsewhere() {
        for (w, h) in [(820.0, 1180.0), (402, 874), (874, 402), (590, 820), (320, 1180), (375, 667)] {
            let plan = CanvasPlan(width: w, height: h, sidebarCollapsed: true)
            #expect(plan.form != .columns, "\(w) × \(h)")
            #expect(EdgeHandlePlan.handles(plan: plan, column: column(plan, collapsed: true)).isEmpty, "\(w) × \(h)")
            #expect(!EdgeHandlePlan.closes(.leading, plan: plan, column: column(plan, collapsed: false)))
            #expect(!EdgeHandlePlan.closes(.trailing, plan: plan, column: column(plan, collapsed: false)))
        }
    }

    @Test("Swipe in from a closed handle opens; swipe an open panel out closes")
    func swipes() {
        // Leading: right is inward.
        #expect(EdgeHandlePlan.action(side: .leading, translationX: 40, translationY: 4, isOpen: false) == .open)
        #expect(EdgeHandlePlan.action(side: .leading, translationX: -40, translationY: 4, isOpen: false) == nil)
        #expect(EdgeHandlePlan.action(side: .leading, translationX: -40, translationY: 4, isOpen: true) == .close)
        #expect(EdgeHandlePlan.action(side: .leading, translationX: 40, translationY: 4, isOpen: true) == nil)
        // Trailing: left is inward.
        #expect(EdgeHandlePlan.action(side: .trailing, translationX: -40, translationY: 0, isOpen: false) == .open)
        #expect(EdgeHandlePlan.action(side: .trailing, translationX: 40, translationY: 0, isOpen: true) == .close)
        #expect(EdgeHandlePlan.action(side: .trailing, translationX: -40, translationY: 0, isOpen: true) == nil)
        // Short or mostly vertical drags do nothing.
        #expect(EdgeHandlePlan.action(side: .leading, translationX: EdgeHandlePlan.swipeThreshold - 1, translationY: 0, isOpen: false) == nil)
        #expect(EdgeHandlePlan.action(side: .leading, translationX: 40, translationY: 60, isOpen: false) == nil)
        #expect(EdgeHandlePlan.action(side: .leading, translationX: EdgeHandlePlan.swipeThreshold, translationY: 0, isOpen: false) == .open)
    }

    @Test("What can close by swiping out, and where the column keeps its button")
    func closing() {
        #expect(EdgeHandlePlan.closes(.leading, plan: landscape, column: column(landscape, collapsed: false)))
        #expect(!EdgeHandlePlan.closes(.leading, plan: landscapeNoSidebar, column: column(landscapeNoSidebar, collapsed: false)))
        #expect(EdgeHandlePlan.closes(.trailing, plan: landscape, column: column(landscape, collapsed: false)))
        #expect(!EdgeHandlePlan.closes(.trailing, plan: landscape, column: column(landscape, collapsed: true)))
        // Build 38 (VG-029): landscape shows the column's collapse button
        // again, as portrait does.
        #expect(EdgeHandlePlan.columnShowsCollapseButton(form: .columns, column: column(landscape, collapsed: false)))
        #expect(EdgeHandlePlan.columnShowsCollapseButton(form: .sideBySide, column: column(portrait, collapsed: false)))
        #expect(!EdgeHandlePlan.columnShowsCollapseButton(form: .sideBySide, column: column(portrait, collapsed: false, preset: .screen)))
        #expect(!EdgeHandlePlan.closesOnTapOutside(.columns))
    }

    @Test("Touch target, IDs and labels")
    func metrics() {
        #expect(EdgeHandlePlan.hitWidth >= 44)
        #expect(EdgeHandlePlan.hitHeight >= 44)
        #expect(EdgeHandlePlan.barWidth < 10, "thin")
        #expect(EdgeHandlePlan.barWidth <= RightColumnPlan.handleWidth, "fits the collapsed column's slot")
        #expect(EdgeHandlePlan.identifier(.leading) == "ph.edge.left")
        #expect(EdgeHandlePlan.identifier(.trailing) == "ph.edge.right")
        #expect(EdgeHandlePlan.label(.leading) == "Show the Macs sidebar")
        #expect(EdgeHandlePlan.closeActionName(.trailing) == "Hide the column")
        for side in EdgeSide.allCases {
            #expect(!EdgeHandlePlan.label(side).hasSuffix("…"))
        }
    }

    @Test("Portrait's bottom-right button brings back a collapsed column, else opens Ask")
    func portraitButton() {
        #expect(PortraitColumnButton.role(form: .sideBySide, column: column(portrait, collapsed: true)) == .showColumn)
        #expect(PortraitColumnButton.role(form: .sideBySide, column: column(portrait, collapsed: false)) == .ask)
        #expect(PortraitColumnButton.role(form: .sideBySide, column: column(portrait, collapsed: true, preset: .screen)) == .ask)
        #expect(PortraitColumnButton.role(form: .columns, column: column(landscape, collapsed: true)) == .ask)
    }

    @Test("Tapping the Mac pill shows the sidebar where it can, else My Macs")
    func pillTap() {
        #expect(MacPillTap.action(plan: landscapeNoSidebar) == .showSidebar)
        #expect(MacPillTap.action(plan: landscape) == .myMacs, "sidebar already showing")
        #expect(MacPillTap.action(plan: portrait) == .myMacs)
        #expect(MacPillTap.action(plan: CanvasPlan(width: 402, height: 874)) == .myMacs)
    }

    @Test("The header Ask button reads Ask and stays compact")
    func askButton() {
        #expect(HeaderAskButton.title == "Ask")
        #expect(HeaderAskButton.width.truncatingRemainder(dividingBy: 4) == 0)
        #expect(HeaderAskButton.width < 120)
        #expect(HeaderAskButton.reservedWidth == HeaderAskButton.width + 8)
    }
}

@Suite("Mac pill switch")
struct MacPillSwitchPlanTests {
    private let a = mac(1), b = mac(2), c = mac(3), d = mac(4)

    private var three: [MacListing] {
        [
            MacListing(deviceID: a, name: "Studio", slot: 1, isActive: true, isReachable: true),
            MacListing(deviceID: b, name: "Laptop", slot: 2, isReachable: true),
            MacListing(deviceID: d, name: "Office", slot: 3, isReachable: false),
            MacListing(deviceID: c, name: "Mini", slot: 4, isReachable: true),
        ]
    }

    @Test("One Mac in reach: no swipe")
    func oneMac() {
        let one = [MacListing(deviceID: a, name: "Studio", isActive: true, isReachable: true)]
        #expect(!MacPillSwitchPlan.canSwitch(one))
        #expect(MacPillSwitchPlan.target(from: a, step: 1, in: one) == nil)
        // A second paired Mac that is offline doesn't count.
        let offline = one + [MacListing(deviceID: b, name: "Laptop", isPaired: true)]
        #expect(!MacPillSwitchPlan.canSwitch(offline))
        #expect(MacPillSwitchPlan.followOffset(translationX: 80, translationY: 0, canSwitch: false, reduceMotion: false) == 0)
    }

    @Test("List order, skipping Macs out of reach, wrapping at both ends")
    func orderAndWrap() {
        #expect(MacPillSwitchPlan.canSwitch(three))
        #expect(MacPillSwitchPlan.target(from: a, step: 1, in: three)?.deviceID == b)
        #expect(MacPillSwitchPlan.target(from: b, step: 1, in: three)?.deviceID == c, "skips Office, out of reach")
        #expect(MacPillSwitchPlan.target(from: c, step: 1, in: three)?.deviceID == a, "wraps forward")
        #expect(MacPillSwitchPlan.target(from: a, step: -1, in: three)?.deviceID == c, "wraps back")
        #expect(MacPillSwitchPlan.target(from: nil, step: 1, in: three)?.deviceID == a)
        #expect(MacPillSwitchPlan.target(from: nil, step: -1, in: three)?.deviceID == c)
        #expect(MacPillSwitchPlan.target(from: a, step: 0, in: three) == nil)
        // Two Macs: both directions land on the other one.
        let two = Array(three.prefix(2))
        #expect(MacPillSwitchPlan.target(from: a, step: 1, in: two)?.deviceID == b)
        #expect(MacPillSwitchPlan.target(from: a, step: -1, in: two)?.deviceID == b)
    }

    @Test("Swipe threshold and direction: left is next, right is previous")
    func steps() {
        #expect(MacPillSwitchPlan.step(translationX: -MacPillSwitchPlan.threshold, translationY: 0) == 1)
        #expect(MacPillSwitchPlan.step(translationX: 60, translationY: 10) == -1)
        #expect(MacPillSwitchPlan.step(translationX: -(MacPillSwitchPlan.threshold - 1), translationY: 0) == nil)
        #expect(MacPillSwitchPlan.step(translationX: -60, translationY: 80) == nil, "mostly vertical")
        #expect(MacPillSwitchPlan.slide(step: 1) == .towardLeading)
        #expect(MacPillSwitchPlan.slide(step: -1) == .towardTrailing)
    }

    @Test("The pill follows the finger a little, never under Reduce Motion")
    func follow() {
        #expect(MacPillSwitchPlan.followOffset(translationX: 40, translationY: 0, canSwitch: true, reduceMotion: false) == 10)
        #expect(MacPillSwitchPlan.followOffset(translationX: -400, translationY: 0, canSwitch: true, reduceMotion: false) == -MacPillSwitchPlan.followLimit)
        #expect(MacPillSwitchPlan.followOffset(translationX: 40, translationY: 0, canSwitch: true, reduceMotion: true) == 0)
        #expect(MacPillSwitchPlan.followOffset(translationX: 10, translationY: 40, canSwitch: true, reduceMotion: false) == 0)
    }

    @Test("Accessibility copy")
    func copy() {
        #expect(MacPillSwitchPlan.nextActionName == "Next Mac")
        #expect(MacPillSwitchPlan.previousActionName == "Previous Mac")
        #expect(MacPillSwitchPlan.hint(canSwitch: false, opensSidebar: true) == "Shows the Macs sidebar.")
        #expect(MacPillSwitchPlan.hint(canSwitch: true, opensSidebar: false) == "Shows My Macs. Swipe left or right to switch Macs.")
    }
}
