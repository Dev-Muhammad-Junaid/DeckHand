//
//  AskPlan.swift
//  PixelHandCore
//
//  What Ask (UX-022, backlog A1) turns a request into: a numbered plan of
//  typed steps the person reviews, edits, runs or saves as a deck key.
//  Every step is an existing `Action` (Deck 2 cases included), typed text,
//  or a pause. A plan never runs on its own: the remote shows it first,
//  and steps that are destructive or type on the Mac ask again
//  (`AskSafety`). The Mac never trusts a plan either: each step reaches it
//  as an ordinary message, through `RemoteInputValidation` and the
//  locked-Mac gate.
//

import Foundation

/// One step of an Ask plan.
public enum AskStep: Codable, Sendable, Equatable, Hashable {
    /// Run an action. Never a `sequence` (a plan is already one) and never
    /// a dialog press (`AskPlanValidation`).
    case action(Action)
    /// Type `text` into the front app (`input.typeText`).
    case typeText(String)
    /// Wait before the next step.
    case delay(milliseconds: Int)
    /// "Ask me" (08-Deck-Rethink §6): a question answered on the device
    /// before the plan runs; the answer is typed by the next typed text
    /// holding `AskMeStep.answerToken`, else right after the question.
    case ask(prompt: String)

    public var action: Action? {
        if case let .action(action) = self { return action }
        return nil
    }

    /// One line for the plan view, in plain words.
    public func summary(appName: (String) -> String? = { _ in nil }) -> String {
        switch self {
        case let .action(action):
            return action.summary(appName: appName)
        case let .typeText(text):
            // One line: a trailing Return reads "then Return" and inner line
            // breaks show as ↩, never a quote broken across lines (VQ-049).
            return TypedTextSummary.line(text)
        case let .delay(ms):
            let seconds = Double(ms) / 1000
            let text = seconds == seconds.rounded() ? String(Int(seconds)) : String(format: "%.1f", seconds)
            return "Wait \(text) s"
        case let .ask(prompt):
            return "Ask: \(prompt)"
        }
    }

    /// The chord the step presses, for the plan view's chord chip.
    public var chord: [String]? {
        switch self {
        case let .action(.shortcut(keys)), let .action(.appShortcut(_, keys)): keys
        default: nil
        }
    }
}

/// Who wrote a plan, for the plan view's subtitle.
public enum AskPlanSource: String, Codable, Sendable, Equatable {
    /// Apple's on-device Foundation Models.
    case onDevice
    /// The deterministic keyword parser (`AskCommandParser`).
    case parser
    /// The person edited it after it was planned.
    case edited
}

/// What the request asked for.
public enum AskPlanIntent: String, Codable, Sendable, Equatable {
    /// Do it now (the default).
    case run
    /// "Make a key that …": a draft Action to review and save.
    case makeKey
}

/// A plan: the steps, plus quiet notes about what wasn't understood or
/// can't be done.
public struct AskPlan: Codable, Sendable, Equatable {
    public var request: String
    public var steps: [AskStep]
    public var notes: [String]
    public var source: AskPlanSource
    /// `nil` (plans saved before this field) reads as `.run`.
    public var intent: AskPlanIntent?

    public init(request: String, steps: [AskStep], notes: [String] = [], source: AskPlanSource, intent: AskPlanIntent? = nil) {
        self.request = request
        self.steps = steps
        self.notes = notes
        self.source = source
        self.intent = intent
    }

    /// "Make a key that …": Save as key leads, and nothing runs on its own.
    public var isDraft: Bool { intent == .makeKey }

    /// The questions the plan asks before it runs, in order.
    public var askPrompts: [String] {
        steps.compactMap { if case let .ask(prompt) = $0 { prompt } else { nil } }
    }

    /// The plan with each question replaced by what its answer types
    /// (`AskMeStep.resolve`), or `nil` when the answers don't fit.
    public func answering(_ answers: [String]) -> AskPlan? {
        let sequence: [SequenceStep] = steps.map { step in
            switch step {
            case let .action(action): .run(action: action)
            case let .typeText(text): .run(action: .typeText(text: text))
            case let .delay(ms): .delay(milliseconds: ms)
            case let .ask(prompt): .ask(prompt: prompt)
            }
        }
        guard let resolved = AskMeStep.resolve(sequence, answers: answers) else { return nil }
        var copy = self
        copy.steps = resolved.map { step in
            switch step {
            case let .run(.typeText(text)): .typeText(text)
            case let .run(action): .action(action)
            case let .delay(ms): .delay(milliseconds: ms)
            case let .ask(prompt): .ask(prompt: prompt)
            }
        }
        return copy
    }

    public var isEmpty: Bool { steps.isEmpty }

    /// Problems that stop the plan running; empty when it can run.
    public var issues: [AskPlanValidation.Issue] { AskPlanValidation.issues(in: self) }
    public var canRun: Bool { issues.isEmpty }

    /// Why the plan can't be saved as a key, or `nil` when it can.
    public var saveBlocker: AskPlanValidation.SaveBlocker? { AskPlanValidation.saveBlocker(for: self) }

    /// The one action a deck key stores for this plan: the single step's
    /// action, or a `sequence` of every step. Typed text is kept as a
    /// `typeText` action (OT-8), so any plan Ask can run can be saved.
    /// `nil` when `saveBlocker` isn't.
    public var savedAction: Action? {
        guard saveBlocker == nil else { return nil }
        if steps.count == 1, let only = steps.first?.storedAction { return only }
        let sequence: [SequenceStep] = steps.map { step in
            switch step {
            case let .action(action): .run(action: action)
            case .typeText: .run(action: step.storedAction ?? .typeText(text: ""))
            case let .delay(ms): .delay(milliseconds: ms)
            case let .ask(prompt): .ask(prompt: prompt)
            }
        }
        let action = Action.sequence(steps: sequence)
        return ActionValidation.isValid(action, storable: true) ? action : nil
    }

    /// A label for the saved key: the request, trimmed, or the single
    /// step's own name.
    public func keyLabel(appName: (String) -> String? = { _ in nil }) -> String {
        if steps.count == 1, let action = steps.first?.action {
            return DeckKey.draft(for: action, appName: appName).label
        }
        let trimmed = AskCommandParser.draftBody(request) ?? request.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = trimmed.prefix(1).uppercased() + trimmed.dropFirst()
        let label = String(first.prefix(DeckValidation.maxLabelLength))
        return label.isEmpty ? "Macro" : label
    }

    // MARK: Editing

    public mutating func remove(at index: Int) {
        guard steps.indices.contains(index) else { return }
        steps.remove(at: index)
        source = .edited
    }

    public mutating func move(from index: Int, by offset: Int) {
        let target = index + offset
        guard steps.indices.contains(index), steps.indices.contains(target) else { return }
        steps.swapAt(index, target)
        source = .edited
    }

    public mutating func replace(at index: Int, with step: AskStep) {
        guard steps.indices.contains(index) else { return }
        steps[index] = step
        source = .edited
    }

    public mutating func append(_ step: AskStep) {
        steps.append(step)
        source = .edited
    }
}

// MARK: - Validation

public enum AskPlanValidation {
    /// Most steps in a plan: what a saved `sequence` may hold.
    public static let maxSteps = ActionLimits.maxSequenceSteps
    /// Longest typed text in one step.
    public static let maxTextBytes = TypingPolicy.maxMessageBytes

    public enum Issue: Equatable, Sendable {
        case empty
        case tooManySteps
        case badAction(index: Int, ActionValidation.Issue)
        case nestedSequence(index: Int)
        case dialogPress(index: Int)
        case badText(index: Int)
        case badDelay(index: Int)
        case totalDelayTooLong
        /// An "Ask me" step with an empty or over-long question.
        case badQuestion(index: Int)
        /// More than `AskMeStep.maxQuestions` questions.
        case tooManyQuestions
    }

    public enum SaveBlocker: Equatable, Sendable {
        case cannotRun
        /// A step that runs but can't be kept on a key: says which step
        /// and why, in plain words, shown next to that step.
        case step(index: Int, reason: String)

        public var message: String {
            switch self {
            case .cannotRun: "Fix the plan before saving it."
            case let .step(index, reason): "Step \(index + 1) can’t be saved on a key: \(reason)"
            }
        }

        /// The step the blocker is about, if it's about one.
        public var stepIndex: Int? {
            if case let .step(index, _) = self { return index }
            return nil
        }
    }

    public static func issues(in plan: AskPlan) -> [Issue] {
        var issues: [Issue] = []
        if plan.steps.isEmpty { issues.append(.empty) }
        if plan.steps.count > maxSteps { issues.append(.tooManySteps) }
        var totalDelay = 0
        for (index, step) in plan.steps.enumerated() {
            switch step {
            case let .action(action):
                if case .sequence = action { issues.append(.nestedSequence(index: index)); continue }
                if case .contextAction = action { issues.append(.dialogPress(index: index)); continue }
                for issue in ActionValidation.issues(in: action, storable: true) {
                    issues.append(.badAction(index: index, issue))
                }
            case let .typeText(text):
                if text.isEmpty || text.utf8.count > maxTextBytes { issues.append(.badText(index: index)) }
            case let .delay(ms):
                if ms < 0 || ms > ActionLimits.maxDelayMilliseconds {
                    issues.append(.badDelay(index: index))
                } else {
                    totalDelay += ms
                }
            case let .ask(prompt):
                if !AskMeStep.isPrompt(prompt) { issues.append(.badQuestion(index: index)) }
            }
        }
        if totalDelay > ActionLimits.maxTotalDelayMilliseconds { issues.append(.totalDelayTooLong) }
        if plan.askPrompts.count > AskMeStep.maxQuestions { issues.append(.tooManyQuestions) }
        return issues
    }

    /// Why the plan can't be saved as a key, or `nil` when it can. Every
    /// step a plan can run is storable since OT-8 (typed text included);
    /// this still checks each stored step against the deck's own rules,
    /// so a future step kind that can't be kept says which and why
    /// instead of failing silently.
    public static func saveBlocker(for plan: AskPlan) -> SaveBlocker? {
        guard issues(in: plan).isEmpty else { return .cannotRun }
        for (index, step) in plan.steps.enumerated() {
            if let reason = saveReason(for: step) { return .step(index: index, reason: reason) }
        }
        return nil
    }

    /// Why one step can't be kept on a key, in plain words, or `nil`.
    public static func saveReason(for step: AskStep) -> String? {
        guard let action = step.storedAction else { return nil }
        guard let issue = ActionValidation.issues(in: action, storable: true).first else { return nil }
        return issue.message
    }
}

// MARK: - Safety

/// Which steps ask again before running (`04-Interaction-Model.md`:
/// "destructive or multi-Mac always asks"; remote typing too).
public enum AskSafety {
    public enum Reason: String, Sendable, Equatable, CaseIterable {
        case typesText
        case quits
        case closes
        case deletes
        case locks
        case logsOut
        case forceQuit
        case runsShortcut

        /// One line in the confirmation.
        public var message: String {
            switch self {
            case .typesText: "types on the Mac"
            case .quits: "quits an app"
            case .closes: "closes a window or tab"
            case .deletes: "deletes something"
            case .locks: "locks the Mac"
            case .logsOut: "logs out"
            case .forceQuit: "opens Force Quit"
            case .runsShortcut: "runs a Mac shortcut"
            }
        }
    }

    /// Why `step` must be confirmed, or `nil` when tapping Run is enough.
    public static func reason(for step: AskStep) -> Reason? {
        switch step {
        case .typeText, .ask: return .typesText
        case .delay: return nil
        case let .action(action): return reason(for: action)
        }
    }

    public static func reason(for action: Action) -> Reason? {
        switch action {
        case let .shortcut(keys), let .appShortcut(_, keys):
            return reason(forChord: keys)
        case let .menuCommand(_, path):
            return reason(forMenuTitle: path.last ?? "")
        case .macShortcut:
            return .runsShortcut
        case .typeText:
            return .typesText
        case let .sequence(steps):
            return steps.lazy.compactMap { $0.action.flatMap(reason(for:)) }.first
        case .launchApp, .system, .media, .contextAction:
            return nil
        }
    }

    /// Every distinct reason in the plan, in step order.
    public static func reasons(in plan: AskPlan) -> [Reason] {
        var seen: [Reason] = []
        for step in plan.steps {
            if let reason = reason(for: step), !seen.contains(reason) { seen.append(reason) }
        }
        return seen
    }

    /// The confirmation's message: "This plan quits an app and types on
    /// the Mac."
    public static func confirmationMessage(for reasons: [Reason], macName: String) -> String {
        let parts = reasons.map { $0.message.replacingOccurrences(of: "the Mac", with: macName) }
        let list: String
        switch parts.count {
        case 0: return ""
        case 1: list = parts[0]
        case 2: list = parts[0] + " and " + parts[1]
        default: list = parts.dropLast().joined(separator: ", ") + " and " + parts.last!
        }
        return "This plan \(list)."
    }

    static func reason(forChord keys: [String]) -> Reason? {
        let names = Set(keys.map { ChordParser.canonical($0) })
        let cmd = names.contains("cmd")
        let ctrl = names.contains("ctrl")
        let shift = names.contains("shift")
        let option = names.contains("option")
        if cmd && ctrl && names.contains("q") { return .locks }
        if cmd && shift && names.contains("q") { return .logsOut }
        if cmd && option && names.contains("escape") { return .forceQuit }
        if cmd && names.contains("q") { return .quits }
        if cmd && names.contains("w") { return .closes }
        if cmd && names.contains("delete") { return .deletes }
        return nil
    }

    static func reason(forMenuTitle title: String) -> Reason? {
        let t = title.lowercased()
        if t.hasPrefix("quit") || t.hasPrefix("force quit") { return .quits }
        if t.hasPrefix("close") { return .closes }
        if t.hasPrefix("log out") || t.hasPrefix("shut down") || t.hasPrefix("restart") { return .logsOut }
        if t.hasPrefix("lock") { return .locks }
        for word in ["delete", "trash", "erase", "discard", "revert", "remove"] where t.contains(word) {
            return .deletes
        }
        return nil
    }
}

extension AskStep {
    /// What a saved key stores for this step: its action, typed text as
    /// `typeText` (OT-8) in the form the Mac types it (line endings made
    /// `\n`, stray control characters dropped, as `input.typeText` does),
    /// `nil` for a pause (a `sequence` delay).
    public var storedAction: Action? {
        switch self {
        case let .action(action): action
        case let .typeText(text): .typeText(text: TypingText.normalized(text))
        case .delay, .ask: nil
        }
    }
}
