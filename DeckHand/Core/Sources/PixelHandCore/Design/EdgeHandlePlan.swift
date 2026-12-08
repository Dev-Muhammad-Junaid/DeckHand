//
//  EdgeHandlePlan.swift
//  PixelHandCore – Design
//
//  Layout A (`08-Deck-Rethink.md` §8): the header has no sidebar or column
//  buttons on iPad landscape. Each side gets one thin edge handle instead,
//  the same component on both sides: tap it, or swipe in from it, to open
//  the panel on that side; swipe the open panel back out to close it.
//
//    leading   the Macs sidebar, when the window has room for it and it is
//              hidden.
//    trailing  the right column (Deck | Ask), when it is collapsed.
//
//  Handles only exist in the `columns` form (iPad landscape and wide Stage
//  Manager windows). Portrait, iPhone and narrow Stage Manager windows
//  plan another form, so they never get handles: portrait keeps the
//  bottom-right button for the column (`PortraitColumnButton`).
//
//  The panels sit beside the canvas, never over it, so there is no "tap
//  outside to close": a tap outside lands on the pad and must stay a click.
//

import Foundation

/// The side of the window an edge handle sits on.
public enum EdgeSide: String, Sendable, Hashable, CaseIterable {
    case leading
    case trailing
}

public enum EdgeHandlePlan {
    /// The visible bar: thin, centred vertically on its edge.
    public static let barWidth = 6.0
    public static let barHeight = 64.0
    /// The touch target around the bar (the 44 pt minimum).
    public static let hitWidth = 44.0
    public static let hitHeight = 96.0
    /// How far a sideways swipe must travel to open or close a panel.
    public static let swipeThreshold = 24.0

    /// What a gesture on a handle or an open panel does.
    public enum Action: String, Sendable, Hashable {
        case open
        case close
    }

    /// Whether this form uses edge handles at all.
    public static func usesHandles(_ form: CanvasPlan.Form) -> Bool {
        form == .columns
    }

    /// The handles to show now. `column` is the right column for this
    /// arrangement (with its remembered collapsed state).
    public static func handles(plan: CanvasPlan, column: RightColumnPlan) -> Set<EdgeSide> {
        guard usesHandles(plan.form) else { return [] }
        var sides: Set<EdgeSide> = []
        if plan.canShowSidebar && !plan.showsSidebar { sides.insert(.leading) }
        if column.exists && column.isCollapsed { sides.insert(.trailing) }
        return sides
    }

    /// Whether the open panel on `side` can be closed by swiping it out
    /// (the sidebar can only close where it could also come back).
    public static func closes(_ side: EdgeSide, plan: CanvasPlan, column: RightColumnPlan) -> Bool {
        guard usesHandles(plan.form) else { return false }
        switch side {
        case .leading: return plan.showsSidebar
        case .trailing: return column.canCollapse && !column.isCollapsed
        }
    }

    /// The right column shows its collapse button wherever it can collapse.
    /// Build 38 (VG-029): in landscape the swipe alone left no visible way
    /// to close the column, so the button is back beside Now · Pages · Ask;
    /// the swipe and the trailing handle still work.
    public static func columnShowsCollapseButton(form: CanvasPlan.Form, column: RightColumnPlan) -> Bool {
        column.canCollapse
    }

    /// A sideways drag on `side`'s handle (panel closed) or on its open
    /// panel. Swiping in, toward the centre, opens; swiping out, toward the
    /// edge, closes. Mostly-vertical drags and short ones do nothing.
    public static func action(side: EdgeSide, translationX: Double, translationY: Double, isOpen: Bool) -> Action? {
        guard abs(translationX) > abs(translationY), abs(translationX) >= swipeThreshold else { return nil }
        // Positive is toward the centre for this side.
        let inward = side == .leading ? translationX : -translationX
        if isOpen {
            return inward < 0 ? .close : nil
        }
        return inward > 0 ? .open : nil
    }

    /// No overlay panels in this layout, so a tap outside never closes one.
    public static func closesOnTapOutside(_ form: CanvasPlan.Form) -> Bool {
        false
    }

    /// VoiceOver label for the handle.
    public static func label(_ side: EdgeSide) -> String {
        switch side {
        case .leading: "Show the Macs sidebar"
        case .trailing: "Show the column"
        }
    }

    /// VoiceOver's named action on the open panel that closes it.
    public static func closeActionName(_ side: EdgeSide) -> String {
        switch side {
        case .leading: "Hide the Macs sidebar"
        case .trailing: "Hide the column"
        }
    }

    /// The accessibility identifier.
    public static func identifier(_ side: EdgeSide) -> String {
        switch side {
        case .leading: "ph.edge.left"
        case .trailing: "ph.edge.right"
        }
    }
}

/// Portrait iPad (`sideBySide`): no edge handles. The bottom-right button
/// beside the dock is the column's button: while the column is collapsed it
/// brings the column back; otherwise it opens Ask (in the column where
/// there is one, else the sheet).
public enum PortraitColumnButton: String, Sendable, Hashable {
    case showColumn
    case ask

    public static func role(form: CanvasPlan.Form, column: RightColumnPlan) -> PortraitColumnButton {
        guard form == .sideBySide, column.exists, column.isCollapsed else { return .ask }
        return .showColumn
    }
}

/// Tapping the Mac pill (layout C): on windows with the Macs sidebar, it
/// shows the sidebar; elsewhere, or with the sidebar already showing, it
/// opens My Macs.
public enum MacPillTap: String, Sendable, Hashable {
    case showSidebar
    case myMacs

    public static func action(plan: CanvasPlan) -> MacPillTap {
        plan.canShowSidebar && !plan.showsSidebar ? .showSidebar : .myMacs
    }
}
