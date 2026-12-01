//
//  QAFakeWebMac.swift
//  DeckHandiOS – Keyboard
//
//  UI walks only (protocol 18): a fake Mac side for web text, so the Allow
//  flow can be walked without changing the real Mac's allow list. Turned on
//  by the launch argument `-qa.fakeWebText allow` (or `deny`), which the
//  walk passes when `PH_QA_WEB_TEXT` is set; never on otherwise.
//
//  - The Mac's text states (except secure and locked ones, which always
//    stand) are replaced: "Claude" (an Electron app) whose web text is off.
//  - Allow: "asking" after 0.4 s, then the decision after 1.5 s; allowed
//    gives a synced field typed at the Mac's caret (`canEdit == false`,
//    engine `electron`) holding "Hello from Claude".
//  - What the synced field sends goes to this fake, not the real Mac: text
//    and Delete change the fake's text and a new state comes back.
//
//  Typing in the blind field before Allow still reaches the real Mac (it
//  doesn't go through live sync); the walk doesn't type before Allow.
//

import Foundation

@MainActor
final class QAFakeWebMac {
    enum Answer: String {
        case allow
        case deny
    }

    static let defaultsKey = "qa.fakeWebText"
    static let bundleID = "com.anthropic.claudefordesktop"
    static let appName = "Claude"
    static let initialText = "Hello from Claude"

    private let answer: Answer
    private let field = FieldToken(0x0E1E_C760)
    private var allowed = false
    private var denied = false
    private var text = QAFakeWebMac.initialText
    private var caret = QAFakeWebMac.initialText.utf16.count
    private var revision: UInt32 = 1

    init(answer: Answer) {
        self.answer = answer
    }

    /// The fake from the launch arguments, or `nil` (always, outside walks).
    static func fromLaunchArguments() -> QAFakeWebMac? {
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey), let answer = Answer(rawValue: raw) else { return nil }
        return QAFakeWebMac(answer: answer)
    }

    /// The synced field's sends go here once allowed.
    var isActive: Bool { allowed }

    /// The state to show instead of the Mac's.
    func replace(_ state: FocusedTextState) -> FocusedTextState {
        switch state.readable {
        case .secure, .locked: return state
        default: return current()
        }
    }

    /// Allow was tapped: the fake Mac asks, then decides.
    func ask(_ bundleID: String, deliver: @escaping @MainActor (TextReadingAnswer, FocusedTextState?) -> Void) {
        guard bundleID == Self.bundleID else {
            deliver(TextReadingAnswer(app: bundleID, outcome: .refused(reason: .notInFront)), nil)
            return
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            deliver(TextReadingAnswer(app: bundleID, outcome: .asking), nil)
            try? await Task.sleep(for: .milliseconds(1_500))
            guard let self else { return }
            switch self.answer {
            case .allow: self.allowed = true
            case .deny: self.denied = true
            }
            deliver(TextReadingAnswer(app: bundleID, outcome: self.allowed ? .allowed : .denied), self.current())
        }
    }

    /// Keys or text the synced field sent at the caret: the fake types
    /// them and answers with its new state.
    func type(_ input: TextSyncRawInput) -> FocusedTextState? {
        guard allowed else { return nil }
        var units = Array(text.utf16)
        switch input {
        case let .text(typed):
            units.insert(contentsOf: typed.utf16, at: min(caret, units.count))
            caret += typed.utf16.count
        case .keys(["delete"]):
            let before = String(decoding: units[..<caret], as: UTF16.self)
            guard let last = before.last else { return nil }
            let n = last.utf16.count
            units.removeSubrange((caret - n)..<caret)
            caret -= n
        case .keys(["tab"]):
            units.insert(0x09, at: caret)
            caret += 1
        default:
            return nil
        }
        text = String(decoding: units, as: UTF16.self)
        revision &+= 1
        return current()
    }

    /// Live closed: the fake's decision stays (the Mac remembers it), its
    /// text starts again.
    func reset() {
        text = Self.initialText
        caret = text.utf16.count
    }

    private func current() -> FocusedTextState {
        guard allowed else {
            return .unreadable(.webOff(app: Self.appName, bundleID: Self.bundleID, denied: denied), field: .none, revision: 1)
        }
        return FocusedTextState(
            field: field, revision: revision, readable: .yes,
            window: TextWindow(start: 0, value: text), length: text.utf16.count,
            selection: .caret(caret), canSetSelection: false, canEdit: false, engine: .electron
        )
    }
}
