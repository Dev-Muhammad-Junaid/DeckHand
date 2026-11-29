//
//  TransferSheetPresenter.swift
//  DeckHandiOS – Transfer
//
//  Owner testing build 31, bug 6: rotating the iPad closed the Send / Inbox
//  sheet. `TransferHeaderButton` presented it from its own `@State`, and
//  the header shows that button in one of two places depending on its
//  width (inline, or hidden behind the More menu when the circles fold),
//  inside a header that each arrangement builds in its own place. A
//  rotation changes the arrangement and the header's fit, so SwiftUI tore
//  the presenting button down and the cover or sheet went with it, along
//  with the sheet's tab and typed text.
//
//  Now one presenter owns the presentation and the sheet's draft
//  (`SendSheetDraft` in Core: open, tab, typed text; here: staged items,
//  the last send for the beam). The cover and sheet hang off the shell's
//  root (`.transferSheetPresentation()`, one line in `PixelHandShell`),
//  which every arrangement shares, so they stay up and re-lay themselves
//  out when the iPad turns. The header buttons only call `open()`.
//

import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class TransferSheetPresenter {
    static let shared = TransferSheetPresenter()

    enum Style { case sheet, floating }

    /// Open, tab, typed text (Core).
    var draft = SendSheetDraft()
    /// iPhone: the system sheet; iPad: the card centred on the window
    /// (OT-15). Chosen when opened.
    private(set) var style: Style = .sheet

    // The Send tab's draft that isn't plain values.
    /// Items staged for the next send.
    var staged: [StagedTransferItem] = []
    /// The items of the last send, for the beam.
    var lastSent: [UUID] = []
    var lastTarget: MacListing?

    private init() {}

    var isOpen: Bool { draft.isOpen }

    /// Opens the sheet (on Inbox when something there is unseen). Already
    /// open: nothing changes.
    func open() {
        guard !draft.isOpen else { return }
        style = UIDevice.current.userInterfaceIdiom == .pad ? .floating : .sheet
        if style == .floating {
            // The cover appears without its slide; the host fades the scrim
            // and the card in itself.
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { draft.open(unseenInbox: TransferCenter.shared.inbox.unseenCount) }
        } else {
            draft.open(unseenInbox: TransferCenter.shared.inbox.unseenCount)
        }
    }

    /// Closes it; the next open starts afresh, as before.
    func close() {
        guard draft.isOpen else { return }
        var quiet = Transaction()
        quiet.disablesAnimations = style == .floating
        withTransaction(quiet) {
            draft.close()
            staged = []
            lastSent = []
            lastTarget = nil
        }
    }

    /// The tab, as the sheet's switch names it.
    var tab: TransferSheet.Tab {
        get { draft.tab == .inbox ? .inbox : .send }
        set { draft.tab = newValue == .inbox ? .inbox : .send }
    }

    fileprivate var isSheetShown: Bool {
        get { draft.isOpen && style == .sheet }
        set { if !newValue { close() } }
    }

    fileprivate var isFloatingShown: Bool {
        get { draft.isOpen && style == .floating }
        set { if !newValue { close() } }
    }
}

/// Presents the Send / Inbox sheet (iPhone) or card (iPad) for the shell,
/// and the incoming prompt and notices while it's closed. Put it on a view
/// every arrangement shares (the shell's root), never on a view whose
/// identity changes with the layout.
private struct TransferSheetPresentation: ViewModifier {
    @Bindable private var presenter = TransferSheetPresenter.shared

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $presenter.isSheetShown) {
                TransferSheet()
                    .controlBadgeScope()
            }
            .fullScreenCover(isPresented: $presenter.isFloatingShown) {
                TransferSheetHost { presenter.close() }
                    .controlBadgeScope()
            }
            .background {
                // The sheet shows these itself while it's up.
                Color.clear
                    .transferPromptAlert(enabled: !presenter.isOpen)
                    .transferNoticeAlert(enabled: !presenter.isOpen)
            }
            // The shell went away (a disconnect, another Mac): don't bring
            // the sheet back by itself with the next one. A rotation never
            // gets here; the shell stays.
            .onDisappear { presenter.close() }
    }
}

extension View {
    /// The Send / Inbox presentation (build 31, bug 6). Once, at the
    /// shell's root.
    func transferSheetPresentation() -> some View {
        modifier(TransferSheetPresentation())
    }
}
