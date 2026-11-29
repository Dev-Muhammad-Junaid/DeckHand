//
//  TransferHeaderButton.swift
//  DeckHandiOS – Transfer
//
//  S2: the shell header's Send button (one announced line in
//  `ShellHeader`). Opens Send and Inbox; a dot shows unseen Inbox items.
//  Sharing is Pixel Hand Pro, so the button is gated; the incoming prompt
//  and notices hang off it so they show on the main screen too, and the
//  App Group drops from the Share extension are taken in whenever the app
//  comes to the front.
//
//  Build 31, bug 6: the sheet, the cover and the alerts are presented by
//  `TransferSheetPresenter` at the shell's root, not here: this button is
//  rebuilt in another place when the iPad turns, and took the sheet down
//  with it.
//

import SwiftUI
import UIKit

struct TransferHeaderButton: View {
    /// Bumped by the header's More menu when this circle is folded into it
    /// (build 18 QA, VQ-032/VQ-081): opens the sheet as a tap would.
    var openRequest = 0
    @Environment(\.scenePhase) private var scenePhase
    private let center = TransferCenter.shared

    var body: some View {
        let unseen = center.inbox.unseenCount
        GlassCircleButton(
            glyph: PixelGlyphs.send,
            label: unseen > 0 ? "Send and Inbox, \(unseen) new" : "Send and Inbox",
            // The unseen dot on the circle's rim, drawn above the glass
            // (OT-14: as an overlay here it sat under the header's glass
            // group and was cut off).
            badge: unseen > 0 ? .dot : nil
        ) {
            open()
        }
        .accessibilityIdentifier("ph.transfer.send")
        .requiresPro(.sharing, badge: .circle(.bottomTrailing))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { center.refresh() }
        }
        .onAppear { center.refresh() }
        .onChange(of: openRequest) { _, _ in
            open()
        }
    }

    /// iPhone: the system sheet, sized to the content. iPad: a card
    /// centred on the window (OT-15), in a cover with no background of its
    /// own. Both from the shell's root (`TransferSheetPresenter`).
    private func open() {
        TransferSheetPresenter.shared.open()
    }
}
