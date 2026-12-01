//
//  ShellKeyCommands.swift
//  PixelHandCore – Design
//
//  The iPad's hardware-keyboard commands for the shell (DA-047): switch
//  Pointer, Screen and Deck, open Settings, Send and capture, and show or
//  hide the Type panel. They show in the ⌘ overlay. The table is here so a
//  test keeps them clear of the app's other shortcuts (⌘1–⌘9 and ⌘` switch
//  Macs, ⌘K opens Ask, ⌘Z and ⌘⇧Z undo in the Deck) and of iPadOS's own.
//

import Foundation

public struct ShellChord: Hashable, Sendable, CustomStringConvertible {
    public enum Modifier: String, CaseIterable, Hashable, Sendable {
        case control, option, shift, command

        var glyph: String {
            switch self {
            case .control: "⌃"
            case .option: "⌥"
            case .shift: "⇧"
            case .command: "⌘"
            }
        }
    }

    /// The key, lower-case: "1", ",", "t".
    public let key: String
    public let modifiers: Set<Modifier>

    public init(_ key: String, _ modifiers: Set<Modifier>) {
        self.key = key.lowercased()
        self.modifiers = modifiers
    }

    /// "⌃⌘1", in the Mac's modifier order.
    public var description: String {
        Modifier.allCases.filter(modifiers.contains).map(\.glyph).joined() + key.uppercased()
    }
}

public enum ShellKeyCommand: String, CaseIterable, Sendable {
    case pointer, screen, deck, settings, send, capture, keyboard

    public var chord: ShellChord {
        switch self {
        case .pointer: ShellChord("1", [.control, .command])
        case .screen: ShellChord("2", [.control, .command])
        case .deck: ShellChord("3", [.control, .command])
        case .settings: ShellChord(",", [.command])
        case .send: ShellChord("s", [.shift, .command])
        case .capture: ShellChord("c", [.option, .command])
        case .keyboard: ShellChord("t", [.command])
        }
    }

    /// The title in the ⌘ overlay. `keyboard` reads "Show keyboard" or
    /// "Hide keyboard" (`title(keyboardShown:)`).
    public func title(keyboardShown: Bool = false) -> String {
        switch self {
        case .pointer: "Pointer"
        case .screen: "Screen"
        case .deck: "Deck"
        case .settings: "Settings"
        case .send: "Send"
        case .capture: "Capture"
        case .keyboard: keyboardShown ? "Hide keyboard" : "Show keyboard"
        }
    }

    /// The shortcuts the app already uses elsewhere.
    public static let appReserved: [ShellChord] =
        (1...9).map { ShellChord(String($0), [.command]) } + [
            ShellChord("`", [.command]),
            ShellChord("k", [.command]),
            ShellChord("z", [.command]),
            ShellChord("z", [.shift, .command]),
        ]

    /// iPadOS's own: screenshots, the Home Screen, Spotlight, the app
    /// switcher, the shortcut overlay's own Hide.
    public static let systemReserved: [ShellChord] = [
        ShellChord("3", [.shift, .command]),
        ShellChord("4", [.shift, .command]),
        ShellChord("h", [.command]),
        ShellChord(" ", [.command]),
        ShellChord("\t", [.command]),
        ShellChord("q", [.command]),
    ]
}
