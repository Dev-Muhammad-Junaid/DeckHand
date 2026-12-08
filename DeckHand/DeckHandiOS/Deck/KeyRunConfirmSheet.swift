//
//  KeyRunConfirmSheet.swift
//  DeckHandiOS – Deck
//
//  "Run “Lock Screen”?" for a key that asks first (build 38, VG-015). It
//  was a system confirmation dialog: on iPad a translucent popover whose
//  Run read as a grey, disabled capsule, with no Cancel, the mirror's
//  colours under its text, and on iPhone an arrow pointing at the tab bar.
//  Now a small opaque sheet on the `raised` surface: the question, where
//  the text goes for a key that types (OT-8), then Cancel and the cobalt
//  Run. At accessibility sizes it opens large, so nothing is cut.
//

import PixelHandCore
import SwiftUI

struct KeyRunConfirmSheet: View {
    let title: String
    var message: String?
    let onRun: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.lg) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PixelHandTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let message, !message.isEmpty {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(PixelHandTheme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                buttons
            }
            .padding(PixelHandTheme.Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(PixelHandTheme.raised.ignoresSafeArea())
        .presentationBackground(PixelHandTheme.raised)
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("ph.deck.confirm")
    }

    /// Small at standard sizes; large at accessibility sizes, so nothing
    /// is cut.
    private var detents: Set<PresentationDetent> {
        typeSize.typeBand == .standard ? [.height(250), .medium] : [.large]
    }

    /// Cancel, then Run: side by side, or stacked when the words don't fit.
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PixelHandTheme.Space.md) {
                cancelButton
                runButton
            }
            VStack(spacing: PixelHandTheme.Space.sm) {
                runButton
                cancelButton
            }
        }
    }

    private var cancelButton: some View {
        Button("Cancel") { dismiss() }
            .buttonStyle(.ph(.secondary, size: .regular, fullWidth: true))
            .accessibilityIdentifier("ph.deck.confirm.cancel")
    }

    private var runButton: some View {
        Button("Run") {
            dismiss()
            onRun()
        }
        .buttonStyle(.ph(.primary, size: .regular, fullWidth: true))
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("ph.deck.confirm.run")
    }
}

#Preview("Confirm") {
    Color.clear.sheet(isPresented: .constant(true)) {
        KeyRunConfirmSheet(title: "Run “Lock Screen”?", message: "Locks the Mac's screen.") {}
    }
}
