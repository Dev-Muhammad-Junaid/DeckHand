//
//  TextFieldAction.swift
//  DeckHandiOS
//
//  The edit keys the context strip offers while a text field is focused
//  on the Mac. (The classic layout's chip view was removed, DA-029.)
//

import SwiftUI
import UIKit

// MARK: - Text Field Actions

/// One chip in the text/numeric editing row.
struct TextFieldAction: Identifiable {
    let id: String
    let symbol: String
    let label: String
    let keys: [String]
    let isPrimary: Bool  // Return — accent-filled like the default dialog button

    static func actions(for kind: TextFieldContext.Kind) -> [TextFieldAction] {
        switch kind {
        case .text:
            return [
                .init(id: "cut",       symbol: "scissors",             label: "Cut",    keys: ["cmd", "x"],          isPrimary: false),
                .init(id: "copy",      symbol: "doc.on.doc",           label: "Copy",   keys: ["cmd", "c"],          isPrimary: false),
                .init(id: "paste",     symbol: "doc.on.clipboard",     label: "Paste",  keys: ["cmd", "v"],          isPrimary: false),
                .init(id: "undo",      symbol: "arrow.uturn.backward", label: "Undo",   keys: ["cmd", "z"],          isPrimary: false),
                .init(id: "redo",      symbol: "arrow.uturn.forward",  label: "Redo",   keys: ["cmd", "shift", "z"], isPrimary: false),
                .init(id: "selectAll", symbol: "selection.pin.in.out", label: "Select all", keys: ["cmd", "a"],          isPrimary: false),
                .init(id: "left",      symbol: "arrow.left",           label: "Left",   keys: ["left"],              isPrimary: false),
                .init(id: "right",     symbol: "arrow.right",          label: "Right",  keys: ["right"],             isPrimary: false),
                .init(id: "delete",    symbol: "delete.left",          label: "Delete", keys: ["delete"],            isPrimary: false),
                .init(id: "return",    symbol: "return",               label: "Return", keys: ["return"],            isPrimary: true),
            ]

        case .numeric:
            return [
                .init(id: "dec",    symbol: "minus",                label: "Decrease", keys: ["down"],     isPrimary: false),
                .init(id: "inc",    symbol: "plus",                 label: "Increase", keys: ["up"],       isPrimary: false),
                .init(id: "paste",  symbol: "doc.on.clipboard",     label: "Paste",  keys: ["cmd", "v"], isPrimary: false),
                .init(id: "undo",   symbol: "arrow.uturn.backward", label: "Undo",   keys: ["cmd", "z"], isPrimary: false),
                .init(id: "delete", symbol: "delete.left",          label: "Delete", keys: ["delete"],   isPrimary: false),
                .init(id: "return", symbol: "return",               label: "Enter",  keys: ["return"],   isPrimary: true),
            ]

        case .secure:
            // Password fields: macOS blocks cut/copy and many apps will
            // ignore paste too, so keep the row minimal and focused.
            return [
                .init(id: "paste",  symbol: "doc.on.clipboard", label: "Paste",  keys: ["cmd", "v"], isPrimary: false),
                .init(id: "delete", symbol: "delete.left",      label: "Delete", keys: ["delete"],   isPrimary: false),
                .init(id: "return", symbol: "return",           label: "Submit", keys: ["return"],   isPrimary: true),
            ]
        }
    }
}
