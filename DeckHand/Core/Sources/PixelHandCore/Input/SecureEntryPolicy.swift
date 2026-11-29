//
//  SecureEntryPolicy.swift
//  PixelHandCore
//
//  Build 31 bug 1 (P1, security): the remote's **secure entry** mode. When
//  the Mac's target is secure (a password field, the lock screen, an auth
//  prompt, System Settings' password boxes), the Type panel's Live and
//  Compose field:
//
//  - shows dots only, one per character typed, and keeps no plain text in
//    Live (`SecureEntryBuffer` holds a count, nothing else);
//  - turns off everything that could learn, suggest, show or keep the
//    text (`SecureEntryTraits`);
//  - has no undo and no copy, and is cleared when it leaves secure entry;
//  - lets Return straight through while the lock banner is up
//    (`returnSkipsConfirmation`).
//
//  Pure, so it's tested here; `LiveTypingTextView` applies it.
//

import Foundation

public enum SecureEntryPolicy {
    /// What a dot is.
    public static let dot: Character = "•"

    /// Whether the field must be in secure entry. Any one signal is
    /// enough, so a late or missing `textState` never leaves a password in
    /// plain:
    /// - the Mac's field reads `.secure` or `.locked`;
    /// - the Mac reported itself locked or off console (the lock banner);
    /// - the app in front is the lock screen or an auth prompt
    ///   (`loginwindow`, `SecurityAgent`, …).
    public static func isSecure(
        readability: TextReadability?,
        lock: MacLockState,
        frontBundleID: String?,
        frontApp: String?
    ) -> Bool {
        switch readability {
        case .secure, .locked: return true
        default: break
        }
        if lock.isLocked { return true }
        return SecureFieldPolicy.isAuthProcess(bundleID: frontBundleID, name: frontApp)
    }

    /// Build 31 bugs 1 and 3: while the lock banner is up, or the lock
    /// screen is in front, Return goes straight through. There's no other
    /// app it could land in, and asking "Send Return to loginwindow?" in
    /// the middle of unlocking only gets in the way.
    public static func returnSkipsConfirmation(lock: MacLockState, frontBundleID: String?, frontApp: String?) -> Bool {
        if lock.isLocked { return true }
        return SecureFieldPolicy.isAuthProcess(bundleID: frontBundleID, name: frontApp)
    }

    /// The placeholder secure entry shows when the Mac gave no reason of
    /// its own.
    public static let placeholder = "Password: dots only, nothing is kept"

    /// What the field says to VoiceOver and UI tests in secure entry: how
    /// many characters, never which.
    public static func accessibilityValue(count: Int) -> String {
        count == 1 ? "Secure entry, 1 character" : "Secure entry, \(count) characters"
    }
}

/// The text input traits for the field. `secure` is the full lock-down;
/// `nil` from `SecureEntryTraits.forSecure(false)` means "leave the
/// field's ordinary settings".
///
/// Why each one (UIKit, iOS 17–26):
/// - `isSecureTextEntry`: the keyboard switches to its secure mode. It
///   stops learning words, shows no predictions, turns dictation off,
///   and a third-party keyboard is replaced by the system's for the field.
///   Screen recording and the app switcher snapshot see the field's dots.
/// - `autocorrectionType = .no`, `spellCheckingType = .no`,
///   `inlinePredictionType = .no`: no corrections, underline or inline
///   completion, so nothing typed is offered back in the suggestion bar.
/// - `smartQuotesType`, `smartDashesType`, `smartInsertDeleteType = .no`
///   and `autocapitalizationType = .none`: what's sent is exactly what was
///   typed (a password with a quote or a capital stays right).
/// - `textContentType = ""` (an empty content type, not `nil`): with
///   secure entry on, `nil` lets iOS guess "password" and offer AutoFill
///   with the iPad's own keychain passwords in the bar; an empty type
///   turns AutoFill's guess off. `.password` is never used: it would offer
///   to fill (and save) iPad credentials into the Mac.
/// - `writingToolsBehavior = .none`, `mathExpressionCompletionType = .no`
///   (iOS 18): Apple Intelligence's Writing Tools and math completion
///   never see the field.
/// - `allowsUndo = false`, `allowsCopy = false`: no undo history (it would
///   hold the typed text) and no copy or cut to the clipboard (Universal
///   Clipboard would carry it to other devices).
/// - `keepsPlainText = false`: Live holds a count of dots and nothing
///   else; Compose's draft is cleared after Send and when secure entry
///   ends.
public struct SecureEntryTraits: Equatable, Sendable {
    public enum Switch: Equatable, Sendable { case on, off }

    public var secureTextEntry: Bool
    public var autocorrection: Switch
    public var spellChecking: Switch
    public var inlinePrediction: Switch
    public var smartQuotes: Switch
    public var smartDashes: Switch
    public var smartInsertDelete: Switch
    public var autocapitalization: Switch
    /// `""` turns AutoFill's guess off; `nil` would leave it to iOS.
    public var textContentType: String?
    public var writingTools: Switch
    public var mathCompletion: Switch
    public var allowsUndo: Bool
    public var allowsCopy: Bool
    public var keepsPlainText: Bool

    /// The full lock-down.
    public static let secure = SecureEntryTraits(
        secureTextEntry: true,
        autocorrection: .off,
        spellChecking: .off,
        inlinePrediction: .off,
        smartQuotes: .off,
        smartDashes: .off,
        smartInsertDelete: .off,
        autocapitalization: .off,
        textContentType: "",
        writingTools: .off,
        mathCompletion: .off,
        allowsUndo: false,
        allowsCopy: false,
        keepsPlainText: false
    )

    /// `.secure` in secure entry; `nil` (the field's own settings)
    /// otherwise.
    public static func forSecure(_ secure: Bool) -> SecureEntryTraits? {
        secure ? .secure : nil
    }

    /// Whether these traits stop the keyboard from learning, suggesting or
    /// showing the text: every switch off, AutoFill's guess off.
    public var locksDownKeyboard: Bool {
        secureTextEntry
            && [autocorrection, spellChecking, inlinePrediction, smartQuotes, smartDashes, smartInsertDelete, writingTools, mathCompletion].allSatisfy { $0 == .off }
            && textContentType == ""
            && !allowsUndo && !allowsCopy && !keepsPlainText
    }
}

/// The secure field's contents: a count of dots. Live sends each change
/// at once as Backspaces plus text (`TypingEdit`) and keeps nothing;
/// Compose applies it to the draft it will send.
public struct SecureEntryBuffer: Equatable, Sendable {
    /// Characters the field shows as dots.
    public private(set) var count: Int

    public init(count: Int = 0) {
        self.count = max(0, count)
    }

    /// What the field shows.
    public var display: String {
        String(repeating: SecureEntryPolicy.dot, count: count)
    }

    /// The field asked to replace `rangeLength` dots at `rangeStart` (UTF-16
    /// in the dots: one unit a dot) with `replacement`. The caret is kept
    /// at the end, so Backspaces go from the end of the field back to the
    /// range's start, then the text is typed: the Mac's field and the dots
    /// always agree, even for a range that stops short of the end. A
    /// Return (any line break) ends the entry: the dots clear.
    public mutating func apply(rangeStart: Int, rangeLength: Int, replacement: String) -> TypingEdit {
        let start = min(max(0, rangeStart), count)
        let edit = TypingEdit(deletes: count - start, insert: replacement)
        count = replacement.contains(where: \.isNewline) ? 0 : start + replacement.count
        return edit
    }

    /// Empties the field (after Send, a Return, leaving secure entry).
    public mutating func clear() {
        count = 0
    }
}
