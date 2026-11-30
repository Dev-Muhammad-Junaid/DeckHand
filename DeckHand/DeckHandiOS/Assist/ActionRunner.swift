//
//  ActionRunner.swift
//  DeckHandiOS – Assist
//
//  Runs an Action from a Deck key, a suggestion, the ⌘K palette or the
//  Action editor (08-Deck-Rethink §6). Core's `ActionRunPlan` decides:
//  an Action with "Ask me" steps shows the Ask me sheet first and sends
//  the answers typed in (`AskMeStep.runnable`); one that types, or has
//  "Ask before running", confirms first; anything else is sent at once.
//  Cancel sends nothing. Questions never reach the Mac, so the protocol
//  is unchanged.
//
//  No SwiftUI here: Linux type-checks it. The sheet is behind
//  `ActionQuestionAsking` (`AskMePresenter` in the app).
//

import Foundation
import PixelHandCore

/// Shows the Ask me sheet and the "Run …?" confirmation.
@MainActor
protocol ActionQuestionAsking: AnyObject {
    /// One answer per prompt, or `nil` when the person cancels.
    func answers(title: String, prompts: [String], footnote: String) async -> [String]?
    /// Whether the person chose Run.
    func confirm(title: String, message: String) async -> Bool
}

@MainActor
enum ActionRunner {
    enum Outcome: Equatable {
        /// Sent; the delivery as `TrackpadSender.sendConfirmed` reported it.
        case sent(CommandDelivery)
        /// The person cancelled; nothing was sent.
        case cancelled
        /// The answers made something the Mac wouldn't accept; nothing sent.
        case invalid
    }

    /// Runs `action`, asking or confirming first where it must.
    /// `appName` names a bundle ID; `frontApp` is the Mac's front app's
    /// name, for where typed text goes.
    static func run(
        _ action: Action,
        title: String,
        confirm: Bool,
        asker: ActionQuestionAsking,
        sender: TrackpadSender,
        appName: (String) -> String? = { _ in nil },
        frontApp: String? = nil
    ) async -> Outcome {
        switch ActionRunPlan.make(for: action, confirm: confirm) {
        case let .send(action):
            return .sent(await sender.sendConfirmed(action))
        case let .confirm(action):
            let message = KeyRunConfirmation.message(for: action, appName: appName, frontApp: frontApp)
            guard await asker.confirm(title: "Run “\(title)”?", message: message) else { return .cancelled }
            return .sent(await sender.sendConfirmed(action))
        case let .ask(prompts, action):
            let target = KeyRunConfirmation.typingApp(for: action).map { appName($0) ?? $0 } ?? frontApp
            guard let answers = await asker.answers(title: title, prompts: prompts, footnote: AskMeSheetState.footnote(appName: target)) else {
                return .cancelled
            }
            guard let runnable = AskMeStep.runnable(action, answers: answers) else { return .invalid }
            return .sent(await sender.sendConfirmed(runnable))
        }
    }

    /// The app to count a press under, for the essentials ranking: the
    /// one app the Action works in.
    static func usageBundleID(for action: Action) -> String? {
        ActionRanking.bundleID(of: action)
    }
}
