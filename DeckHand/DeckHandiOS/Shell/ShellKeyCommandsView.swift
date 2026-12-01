//
//  ShellKeyCommandsView.swift
//  DeckHandiOS – Shell
//
//  The shell's hardware-keyboard commands (DA-047), as zero-size buttons
//  like `MacSwitchCommands`, so they work on every surface and show in the
//  iPad's ⌘ overlay. The chords and titles are Core's `ShellKeyCommand`.
//  Send and capture are Pixel Hand Pro, so their commands only exist when
//  the plan allows them.
//

import SwiftUI

struct ShellKeyCommandsView: View {
    let isKeyboardShown: Bool
    let onSurface: (ControlSurface) -> Void
    let onSettings: () -> Void
    let onSend: () -> Void
    let onCapture: () -> Void
    let onKeyboard: () -> Void

    @Environment(\.entitlements) private var entitlements

    var body: some View {
        ZStack {
            command(.pointer) { onSurface(.pointer) }
            command(.screen) { onSurface(.screen) }
            command(.deck) { onSurface(.deck) }
            command(.settings, action: onSettings)
            if entitlements.allows(.sharing) {
                command(.send, action: onSend)
            }
            if entitlements.allows(.capture) {
                command(.capture, action: onCapture)
            }
            command(.keyboard, action: onKeyboard)
        }
        .buttonStyle(.plain)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func command(_ command: ShellKeyCommand, action: @escaping () -> Void) -> some View {
        Button(command.title(keyboardShown: isKeyboardShown), action: action)
            .keyboardShortcut(
                KeyEquivalent(Character(command.chord.key)),
                modifiers: Self.modifiers(command.chord.modifiers)
            )
    }

    private static func modifiers(_ set: Set<ShellChord.Modifier>) -> EventModifiers {
        var result: EventModifiers = []
        if set.contains(.command) { result.insert(.command) }
        if set.contains(.shift) { result.insert(.shift) }
        if set.contains(.option) { result.insert(.option) }
        if set.contains(.control) { result.insert(.control) }
        return result
    }
}
