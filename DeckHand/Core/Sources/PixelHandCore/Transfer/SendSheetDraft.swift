//
//  SendSheetDraft.swift
//  PixelHandCore
//
//  The Send / Inbox sheet's state that must outlive its views (owner
//  testing build 31, bug 6): rotating the iPad re-lays the shell out, and
//  the header that opened the sheet is rebuilt in another arrangement. The
//  sheet used to be presented from the header's own state, so a rotation
//  closed it and lost the tab and the typed text. The presentation and
//  this draft now live in one presenter above the arrangements; the views
//  only read and write it.
//

import Foundation

public struct SendSheetDraft: Sendable, Hashable {
    public enum Tab: String, Sendable, Hashable, CaseIterable {
        case send, inbox
    }

    /// The sheet is up.
    public private(set) var isOpen = false
    /// The tab shown.
    public var tab: Tab = .send
    /// The Send field's text, not yet added.
    public var typedText = ""

    public init() {}

    /// Opens the sheet: on Inbox when something there is unseen, else on
    /// Send. Already open (a rebuilt header asking again): nothing changes.
    public mutating func open(unseenInbox: Int) {
        guard !isOpen else { return }
        isOpen = true
        tab = unseenInbox > 0 ? .inbox : .send
    }

    /// Closed: the next open starts afresh, as before.
    public mutating func close() {
        self = SendSheetDraft()
    }
}
