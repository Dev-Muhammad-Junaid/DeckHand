//
//  ActionLibraryEditing.swift
//  PixelHandCore
//
//  The Action editor's model (08-Deck-Rethink §6): the step kinds it can
//  add (keys, type text, wait, open app, ask me, run a Shortcuts
//  shortcut), reorder and delete, per-step problems in plain words, and
//  what "Test" sends for one step.
//

import Foundation

/// A kind of step the editor can add.
public enum ActionStepKind: String, CaseIterable, Sendable, Identifiable {
    case keys
    case typeText
    case wait
    case openApp
    case askMe
    case macShortcut

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .keys: "Keys"
        case .typeText: "Type text"
        case .wait: "Wait"
        case .openApp: "Open app"
        case .askMe: "Ask me"
        case .macShortcut: "Run a shortcut"
        }
    }

    /// One line in the Add step menu.
    public var help: String {
        switch self {
        case .keys: "Presses a key combination."
        case .typeText: "Types text. Use {answer} for an Ask me answer."
        case .wait: "Pauses before the next step."
        case .openApp: "Opens an app, or brings it forward."
        case .askMe: "Asks you a question on this device first."
        case .macShortcut: "Runs a shortcut from the Shortcuts app."
        }
    }

    public var glyphName: String {
        switch self {
        case .keys: "keyboard"
        case .typeText: "type"
        case .wait: "pause"
        case .openApp: "laptop"
        case .askMe: "ask"
        case .macShortcut: "run"
        }
    }

    /// The kind `step` is.
    public init(_ step: SequenceStep) {
        switch step {
        case .delay: self = .wait
        case .ask: self = .askMe
        case let .run(action):
            switch action {
            case .typeText: self = .typeText
            case .launchApp: self = .openApp
            case .macShortcut: self = .macShortcut
            default: self = .keys
            }
        }
    }

    /// A new step of this kind. A "Type text" step after a question types
    /// its answer.
    public func template(frontBundleID: String?, after steps: [SequenceStep] = []) -> SequenceStep {
        switch self {
        case .keys:
            if let frontBundleID { return .run(action: .appShortcut(bundleID: frontBundleID, keys: ["cmd", "n"])) }
            return .run(action: .shortcut(keys: ["cmd", "n"]))
        case .typeText:
            let afterQuestion = steps.last?.askPrompt != nil
            return .run(action: .typeText(text: afterQuestion ? AskMeStep.answerToken : "Hello"))
        case .wait: return .delay(milliseconds: 500)
        case .openApp: return .run(action: .launchApp(bundleID: frontBundleID ?? "com.apple.finder"))
        case .askMe: return .ask(prompt: "Which one?")
        case .macShortcut: return .run(action: .macShortcut(name: ""))
        }
    }
}

public enum ActionEditing {
    /// Steps with `index` moved by `offset` (−1 up, +1 down); unchanged
    /// when it would leave the list.
    public static func move(_ steps: [SequenceStep], from index: Int, by offset: Int) -> [SequenceStep] {
        let target = index + offset
        guard steps.indices.contains(index), steps.indices.contains(target) else { return steps }
        var out = steps
        out.swapAt(index, target)
        return out
    }

    /// Steps with a new `kind` step after `index` (or at the end).
    public static func insert(_ kind: ActionStepKind, into steps: [SequenceStep], after index: Int? = nil, frontBundleID: String?) -> [SequenceStep] {
        guard steps.count < ActionLimits.maxSequenceSteps else { return steps }
        let at = index.map { min(max($0 + 1, 0), steps.count) } ?? steps.count
        var out = steps
        out.insert(kind.template(frontBundleID: frontBundleID, after: Array(steps.prefix(at))), at: at)
        return out
    }

    public static func remove(_ steps: [SequenceStep], at index: Int) -> [SequenceStep] {
        guard steps.indices.contains(index) else { return steps }
        var out = steps
        out.remove(at: index)
        return out
    }

    public static func canAdd(_ steps: [SequenceStep]) -> Bool {
        steps.count < ActionLimits.maxSequenceSteps
    }

    /// What one step's problem is, in plain words, or `nil`.
    public static func issue(in step: SequenceStep) -> String? {
        switch step {
        case let .delay(ms):
            return ms < 0 || ms > ActionLimits.maxDelayMilliseconds ? ActionValidation.Issue.badDelay.message : nil
        case let .ask(prompt):
            return AskMeStep.isPrompt(prompt) ? nil : ActionValidation.Issue.badPrompt.message
        case let .run(action):
            if case .sequence = action { return ActionValidation.Issue.nestedSequence.message }
            return ActionValidation.issues(in: action, storable: true).first?.message
        }
    }

    /// A quiet note under a step that is fine but worth knowing about:
    /// where a question's answer goes, or a `{answer}` no question fills.
    public static func note(for index: Int, in steps: [SequenceStep]) -> String? {
        guard steps.indices.contains(index) else { return nil }
        switch steps[index] {
        case .ask:
            var i = index + 1
            while i < steps.count, steps[i].askPrompt == nil {
                if case let .run(.typeText(text)) = steps[i], text.contains(AskMeStep.answerToken) {
                    return "Your answer is typed at step \(i + 1)."
                }
                i += 1
            }
            return "Your answer is typed right after this step."
        case let .run(.typeText(text)) where text.contains(AskMeStep.answerToken):
            let asked = steps[..<index].contains { $0.askPrompt != nil }
            return asked ? nil : "No question comes before this step, so {answer} is typed as it is."
        default:
            return nil
        }
    }

    /// Whole-Action problems, in plain words (empty when it can be saved).
    public static func issues(in steps: [SequenceStep]) -> [String] {
        var seen: [String] = []
        for issue in ActionValidation.issues(in: .sequence(steps: steps), storable: true) where !seen.contains(issue.message) {
            seen.append(issue.message)
        }
        return seen
    }

    /// What "Test" on step `index` sends: the step's action, with
    /// `answer` typed for `{answer}` (or for a question step). `nil` for a
    /// pause, or when there's nothing valid to send.
    public static func testAction(for step: SequenceStep, answer: String = "") -> Action? {
        let action: Action
        switch step {
        case .delay:
            return nil
        case .ask:
            let typed = AskMeStep.cleanAnswer(answer)
            guard !typed.isEmpty else { return nil }
            action = .typeText(text: typed)
        case let .run(.typeText(text)):
            let typed = text.replacingOccurrences(of: AskMeStep.answerToken, with: AskMeStep.cleanAnswer(answer))
            guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            action = .typeText(text: typed)
        case let .run(inner):
            action = inner
        }
        return ActionValidation.isValid(action, storable: false) ? action : nil
    }

    /// Whether testing `step` needs an answer first (a question, or text
    /// holding `{answer}`).
    public static func testNeedsAnswer(_ step: SequenceStep) -> Bool {
        switch step {
        case .ask: true
        case let .run(.typeText(text)): text.contains(AskMeStep.answerToken)
        default: false
        }
    }

    /// The question to show when testing `step` at `index`: its own, or
    /// the nearest one before it.
    public static func testPrompt(for index: Int, in steps: [SequenceStep]) -> String {
        guard steps.indices.contains(index) else { return "Answer" }
        if let prompt = steps[index].askPrompt { return prompt }
        return steps[..<index].last { $0.askPrompt != nil }?.askPrompt ?? "Answer"
    }
}
