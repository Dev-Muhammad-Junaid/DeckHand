//
//  ActionLibraryAskMe.swift
//  PixelHandCore
//
//  The "Ask me" step (08-Deck-Rethink §6): `SequenceStep.ask(prompt:)`
//  pops a small text field on the device ("Which chat?") and the answer is
//  typed into the Action. The device asks every question before anything
//  runs, then sends one ordinary `sequence` with the answers typed in, so
//  Cancel never leaves an Action half run and the Mac (and the protocol)
//  never see a question.
//
//  Where the answer goes: the next `typeText` step that holds
//  `answerToken` ("{answer}") before the next question gets the answer in
//  place of the token. When there is none, the answer is typed right after
//  the question, as its own `typeText` step.
//

import Foundation

public enum AskMeStep {
    /// Stands for the answer inside a `typeText` step's text.
    public static let answerToken = "{answer}"
    /// Longest question, in characters: it is a sheet title.
    public static let maxPromptLength = 80
    /// Longest answer, in characters.
    public static let maxAnswerLength = 500
    /// Most questions in one Action.
    public static let maxQuestions = 4

    /// A question: not blank, no control characters, at most
    /// `maxPromptLength` characters.
    public static func isPrompt(_ prompt: String) -> Bool {
        prompt.count <= maxPromptLength && ActionValidation.isPlainText(prompt, maxBytes: maxPromptLength * 4)
    }

    /// The answer as it will be typed: one line, trimmed, at most
    /// `maxAnswerLength` characters, in the form the Mac types.
    public static func cleanAnswer(_ answer: String) -> String {
        let oneLine = answer
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return TypingText.normalized(String(oneLine.prefix(maxAnswerLength)))
    }

    /// `steps` with each question replaced by what its answer types, or
    /// `nil` when `answers` doesn't have one answer per question. An empty
    /// answer types nothing (and a step left empty by it is dropped).
    public static func resolve(_ steps: [SequenceStep], answers: [String]) -> [SequenceStep]? {
        let questions = steps.indices.filter { steps[$0].askPrompt != nil }
        guard questions.count == answers.count else { return nil }

        // Which typeText step (if any) takes each question's answer.
        var target: [Int: Int] = [:]
        for (n, q) in questions.enumerated() {
            let end = n + 1 < questions.count ? questions[n + 1] : steps.count
            for i in (q + 1)..<end {
                if case let .run(.typeText(text)) = steps[i], text.contains(answerToken) {
                    target[i] = n
                    break
                }
            }
        }
        let claimed = Set(target.values)

        var out: [SequenceStep] = []
        var asked = 0
        for (i, step) in steps.enumerated() {
            if step.askPrompt != nil {
                let answer = cleanAnswer(answers[asked])
                if !claimed.contains(asked), !answer.isEmpty {
                    out.append(.run(action: .typeText(text: answer)))
                }
                asked += 1
                continue
            }
            if let n = target[i], case let .run(.typeText(text)) = step {
                let typed = text.replacingOccurrences(of: answerToken, with: cleanAnswer(answers[n]))
                if !typed.trimmingCharacters(in: .whitespaces).isEmpty { out.append(.run(action: .typeText(text: typed))) }
                continue
            }
            out.append(step)
        }
        return out
    }

    /// What the device sends for `action` once its questions are answered:
    /// the action itself when it asks nothing, else the resolved
    /// `sequence`. `nil` when the answers don't fit (count, or the typed
    /// text breaks a limit), so nothing is sent.
    public static func runnable(_ action: Action, answers: [String] = []) -> Action? {
        guard case let .sequence(steps) = action, action.asksQuestions else {
            return answers.isEmpty ? action : nil
        }
        guard let resolved = resolve(steps, answers: answers) else { return nil }
        let out = Action.sequence(steps: resolved)
        return ActionValidation.isValid(out, storable: false) ? out : nil
    }
}

// MARK: - Running an Action from the device

/// What the device does when an Action is run from a key, a chip or the
/// palette: ask its questions, confirm typing, or just send.
public enum ActionRunPlan: Equatable, Sendable {
    /// Send it now.
    case send(Action)
    /// Show "Run <title>?" first: it types on the Mac (OT-8).
    case confirm(Action)
    /// Show the "Ask me" sheet with these questions, then send
    /// `AskMeStep.runnable(action, answers:)`. The sheet is the
    /// confirmation: it names the app the answer is typed into.
    case ask(prompts: [String], action: Action)

    public static func make(for action: Action, confirm: Bool) -> ActionRunPlan {
        let prompts = action.askPrompts
        if !prompts.isEmpty { return .ask(prompts: prompts, action: action) }
        if confirm || action.typesText { return .confirm(action) }
        return .send(action)
    }
}

/// The "Ask me" sheet's copy and state.
public struct AskMeSheetState: Equatable, Sendable {
    public let title: String
    public let prompts: [String]
    public private(set) var answers: [String]
    public private(set) var index = 0

    public init(title: String, prompts: [String]) {
        self.title = title
        self.prompts = prompts
        self.answers = Array(repeating: "", count: prompts.count)
    }

    public var prompt: String { prompts.indices.contains(index) ? prompts[index] : "" }
    public var isLast: Bool { index >= prompts.count - 1 }
    /// "1 of 2", shown only when there is more than one question.
    public var progress: String? { prompts.count > 1 ? "\(index + 1) of \(prompts.count)" : nil }
    /// The button: "Next" between questions, "Run" on the last.
    public var primaryTitle: String { isLast ? "Run" : "Next" }

    public var answer: String {
        get { answers.indices.contains(index) ? answers[index] : "" }
        set { if answers.indices.contains(index) { answers[index] = String(newValue.prefix(AskMeStep.maxAnswerLength)) } }
    }

    /// Moves on; `true` when every question is answered (run now).
    public mutating func advance() -> Bool {
        if isLast { return true }
        index += 1
        return false
    }

    /// Back to the previous question; `false` on the first one.
    public mutating func back() -> Bool {
        guard index > 0 else { return false }
        index -= 1
        return true
    }

    /// The footnote: where the answer goes.
    public static func footnote(appName: String?) -> String {
        if let appName, !appName.isEmpty { return "Your answer is typed into \(appName). Cancel stops the Action." }
        return "Your answer is typed into the app in front. Cancel stops the Action."
    }
}
