//
//  AskPlanPresentation.swift
//  PixelHandCore
//
//  How Ask's plan card reads (build 37 visual guide):
//  - VG-007: "Asks first" sits only on the step that stops to ask. In a
//    plan with Ask me questions the question sheet is the confirmation, so
//    the question step reads "Asks you first" and the typing steps carry no
//    caption; elsewhere only the first step that needs a confirmation says
//    "Asks first" (one dialog covers the whole plan).
//  - VG-008: a note that part of the request was dropped is a warning,
//    shown above the steps; other notes stay quiet under them. A plan that
//    dropped part of the request makes Edit the primary (`AskFlow`).
//  - VG-006: the result line after a run names what ran.
//

import Foundation

public extension AskPlan {
    /// The prefix the parser gives a note about words it couldn't use.
    static let droppedNotePrefix = "Didn’t understand"

    /// Part of the request wasn't understood and isn't in the steps.
    var droppedPart: Bool { !warningNotes.isEmpty }

    /// Notes shown above the steps, in the warning style.
    var warningNotes: [String] { notes.filter { $0.hasPrefix(Self.droppedNotePrefix) } }

    /// Notes shown quietly under the steps.
    var infoNotes: [String] { notes.filter { !$0.hasPrefix(Self.droppedNotePrefix) } }
}

public enum AskStepCaption {
    /// The small caption under step `index`, or `nil` for none.
    public static func caption(at index: Int, in plan: AskPlan) -> String? {
        guard plan.steps.indices.contains(index) else { return nil }
        let step = plan.steps[index]
        if !plan.askPrompts.isEmpty {
            if case .ask = step { return "Asks you first" }
            // Typing is confirmed by the question sheet; other risky steps
            // still get the one dialog, captioned on the first of them.
            let firstOther = plan.steps.firstIndex { other in
                if case .ask = other { return false }
                guard let reason = AskSafety.reason(for: other) else { return false }
                return reason != .typesText
            }
            return firstOther == index ? "Asks first" : nil
        }
        let first = plan.steps.firstIndex { AskSafety.reason(for: $0) != nil }
        return first == index ? "Asks first" : nil
    }
}

public enum AskRunSummary {
    /// The result line after every step ran (VG-006): "Done on Studio:
    /// Open Safari." for one step, "Done on Studio: 3 steps, ending with
    /// Press Return." for more.
    public static func done(plan: AskPlan, macName: String, appName: (String) -> String? = { _ in nil }) -> String {
        guard let last = plan.steps.last else { return "Done on \(macName)." }
        let lastLine = last.summary(appName: appName)
        if plan.steps.count == 1 { return "Done on \(macName): \(lastLine)." }
        return "Done on \(macName): \(plan.steps.count) steps, ending with \(lastLine)."
    }
}
