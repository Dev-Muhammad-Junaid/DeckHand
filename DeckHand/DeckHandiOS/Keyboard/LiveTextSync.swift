//
//  LiveTextSync.swift
//  DeckHandiOS – Keyboard
//
//  Live text sync, Phase 1 (protocol 17, `RD-live-sync-and-caret.md` §3):
//  the iPad's model between the Mac's `textState` / `textEditResult` and
//  the Type panel's Live field. The rules are Core's `TextSyncReconciler`
//  (local echo, one edit in flight, MAC WINS, composition hold, echo
//  suppression); this object runs its effects: it sends edits and
//  selections through the `TrackpadSender`, shows the Mac's text in the
//  field (`LiveTextDisplay`), plays the refused haptic and keeps the badge
//  current.
//
//  Everything for the Mac goes out through one ordered outbox (edits,
//  selections, keys), never as separate tasks that could overtake each
//  other (build 29 bug 9). Keys pressed in synced Live (Accept ⇥, the key
//  row, the joystick, hardware arrows) come here too (`sendRaw`), so they
//  wait behind the edit typed before them.
//
//  One per session (`ControlSessionModel.liveText`). It only has text
//  while the Live field is open and on screen: the panel asks with
//  `ControlSessionModel.setLiveTextWanted(_:)`, which sends
//  `watchFocus(on:wantsText:)`.
//
//  Protocol 18 (Phase 2, web and Electron text):
//  - `webAllow`: when the Mac says `webOff` for an app it can ask about,
//    the status's explanation offers **Allow** (`allowWebText()` sends
//    `system.allowTextReading`); the Mac's `textReadingAnswer` moves the
//    flow (Core's `WebTextAllowFlow`). Once allowed, the Mac's next
//    `textState` is readable and the field syncs like a native one.
//  - `engineFacts`: what the engine can't do (typing at the Mac's caret,
//    caret by arrows), for the status's explanation (`TextEngineLimits`).
//  - UI walks: `-qa.fakeWebText allow|deny` (the walk's `PH_QA_WEB_TEXT`)
//    fakes the Mac's side: an Electron app ("Claude") whose web text is
//    off, the Mac's confirmation answering after a moment, then a synced
//    field typed at the caret. Nothing reaches the real Mac meanwhile.
//

import Foundation
import Observation
import os

/// The field that shows synced text (`LiveTypingTextView`).
@MainActor
protocol LiveTextDisplay: AnyObject {
    /// Show the Mac's text with this caret or selection (relative to
    /// `text`). Not an edit: nothing goes back to the Mac.
    func showSynced(text: String, selection: TextRange)
    /// The field can't be read any more: back to the blind buffer.
    func becameBlind()
}

@MainActor
@Observable
final class LiveTextSync {
    /// What the badge says (dot-matrix, top-trailing in the field).
    private(set) var badge: SyncBadge = .blind
    /// The field shows the Mac's text.
    private(set) var isSynced = false
    /// Why it can't, in plain words (`nil` while synced or unknown). While
    /// sync is paused, why it waits.
    private(set) var reasonLine: String?
    /// What the Mac last said about its field: `.secure` and `.locked`
    /// put the field in secure entry (build 31 bug 1).
    private(set) var readability: TextReadability?
    /// Sync waits: the Mac's pointer is on another device, or system UI is
    /// in front (build 31, bug 3). The badge reads BLIND meanwhile and
    /// `reasonLine` says why; the field keeps its text and takes typing.
    private(set) var isPaused = false
    /// A short note under the field when an edit didn't land as typed
    /// ("The Mac couldn't move its caret there, so nothing was typed").
    private(set) var note: String?
    /// Protocol 18: "Web text is off for Claude" with Allow, waiting on the
    /// Mac, or its answer. `nil` unless the Mac says `webOff`.
    private(set) var webAllow: WebTextAllowFlow.Offer?
    /// Protocol 18: the synced field's engine and what it can do (`nil`
    /// while blind), for the status's explanation.
    private(set) var engineFacts: TextEngineLimits.Facts?
    @ObservationIgnored private var allowFlow = WebTextAllowFlow()
    /// b37 bug B: whether the field scrolls to the caret. A field the
    /// Mac's text was just shown in shows from the top until the caret is
    /// the person's (`TextSyncScrollFollow`).
    @ObservationIgnored private(set) var scrollFollow = TextSyncScrollFollow()
    @ObservationIgnored private var qaWeb: QAFakeWebMac? = QAFakeWebMac.fromLaunchArguments()

    @ObservationIgnored private var reconciler = TextSyncReconciler()
    @ObservationIgnored weak var display: LiveTextDisplay?
    @ObservationIgnored var sender: TrackpadSender?
    /// Asks before an edit that types Return goes out (the Type panel's
    /// Return guard, VQ-036); runs `send` now when not needed.
    @ObservationIgnored var confirmReturn: ((_ send: @escaping () -> Void) -> Void)?
    @ObservationIgnored private var badgeRefresh: Task<Void, Never>?
    /// One ordered queue to the Mac.
    private enum Outgoing {
        case edit(TextEditRequest)
        case select(TextSelectRequest)
        case raw(TextSyncRawInput)
    }
    @ObservationIgnored private var outbox: [Outgoing] = []
    @ObservationIgnored private var draining = false
    /// The session's pause, kept across `reset()`.
    @ObservationIgnored private var pauseReason: String?

    init() {}

    /// The reconciler's view of the field, for the text view.
    var text: String { reconciler.text }
    var selection: TextRange { reconciler.selection }

    // MARK: From the Mac

    func receive(_ state: FocusedTextState) {
        // UI walks: the fake Mac's state stands in for the real one.
        let state = qaWeb?.replace(state) ?? state
        if readability != state.readable { readability = state.readable }
        let ownedBefore = reconciler.ownsLocalSelection
        let selectionBefore = reconciler.selection
        let effects = reconciler.receive(state, now: Self.now())
        // b37 (`test28`): whether a state from the Mac reached the field,
        // and if not what held it. Revisions, sizes and reasons only.
        let outcome = effects.contains { if case .show = $0 { true } else { false } } ? "shown"
            : reconciler.holdingReason.map { "held: \($0)" } ?? "no change"
        DeckHandLog.input.debug("Live text: \(TextSyncLog.describe(state), privacy: .public) → \(outcome, privacy: .public)")
        // Build 39, bug B: how the Mac's selection met a caret placed here
        // (default level; offsets only).
        if ownedBefore || reconciler.selection != selectionBefore {
            let caret: String
            if !ownedBefore {
                caret = "field caret \(reconciler.selection.start)+\(reconciler.selection.length)"
            } else if reconciler.ownsLocalSelection {
                caret = "kept the local caret (not acknowledged yet)"
            } else if reconciler.selection == selectionBefore {
                caret = "acknowledged"
            } else {
                caret = "Mac moved it: field caret \(reconciler.selection.start)+\(reconciler.selection.length)"
            }
            DeckHandLog.input.notice("\(TextSyncCaretTrace.macState(state, outcome: caret), privacy: .public)")
        }
        run(effects)
    }

    /// Protocol 18: the Mac's answer about an app's web text.
    func receive(_ answer: TextReadingAnswer) {
        allowFlow.receive(answer, now: Self.now())
        refreshBadge()
    }

    /// The person tapped Allow: ask the Mac to show this app's web text.
    func allowWebText() {
        guard let bundleID = webAllow?.bundleID, allowFlow.request(bundleID, now: Self.now()) else { return }
        refreshBadge()
        if let qaWeb {
            qaWeb.ask(bundleID) { [weak self] answer, state in
                self?.receive(answer)
                if let state { self?.receive(state) }
            }
            return
        }
        Task { [sender] in await sender?.sendAllowTextReading(bundleID) }
    }

    func receive(_ result: TextEditResult) {
        run(reconciler.receive(result, now: Self.now()))
    }

    // MARK: From the field

    func localChange(text: String, selection: TextRange, composing: Bool) {
        if text != reconciler.text || selection != reconciler.selection { scrollFollow.personActed() }
        run(reconciler.localChange(text: text, selection: selection, composing: composing, now: Self.now()))
    }

    /// The caret moved in the field. `fieldText` is the field's text now:
    /// a caret that comes with a text change isn't a caret move.
    func localSelection(_ selection: TextRange, fieldText: String) {
        // A repeated callback with the caret it has isn't the person's.
        if selection != reconciler.selection || fieldText != reconciler.text { scrollFollow.personActed() }
        let moved = fieldText == reconciler.text && selection != reconciler.selection
        let effects = reconciler.localSelection(selection, fieldText: fieldText, now: Self.now())
        if moved {
            DeckHandLog.input.notice("\(TextSyncCaretTrace.local(selection, owned: self.reconciler.ownsLocalSelection), privacy: .public)")
        }
        run(effects)
    }

    /// Keys or text for the Mac's caret. Synced: behind the edits typed
    /// before them. Blind: at once, as before.
    func sendRaw(_ input: TextSyncRawInput) {
        scrollFollow.personActed()
        run(reconciler.localRaw(input, now: Self.now()))
    }

    /// Pause (`reason`) or resume (`nil`) sync. Resuming sends what was
    /// typed meanwhile, merged with the Mac's changes.
    func setPaused(reason: String?) {
        guard pauseReason != reason else { return }
        pauseReason = reason
        if let reason {
            reconciler.pause(reason: reason)
            refreshBadge()
        } else {
            run(reconciler.resume(now: Self.now()))
        }
    }

    /// Watching stopped (Live closed, the panel hidden, disconnected).
    func reset() {
        reconciler.reset()
        scrollFollow.reset()
        allowFlow.reset()
        qaWeb?.reset()
        if let pauseReason { reconciler.pause(reason: pauseReason) }
        readability = nil
        outbox.removeAll()
        display?.becameBlind()
        refreshBadge()
    }

    // MARK: Effects

    private func run(_ effects: [TextSyncReconciler.Effect]) {
        for effect in effects {
            switch effect {
            case let .sendEdit(edit):
                if edit.replacement.contains("\n"), let confirmReturn {
                    confirmReturn { [weak self] in self?.enqueue(.edit(edit)) }
                } else {
                    enqueue(.edit(edit))
                }
            case let .sendSelect(selection):
                DeckHandLog.input.notice("\(TextSyncCaretTrace.sent(selection), privacy: .public)")
                enqueue(.select(selection))
            case let .sendRaw(.text(text)) where text.contains("\n") && confirmReturn != nil:
                // Typing at the Mac's caret (protocol 18): a Return typed
                // in the field gets the panel's Return guard, like an edit.
                confirmReturn? { [weak self] in self?.enqueue(.raw(.text(text))) }
            case let .sendRaw(input):
                // The Type panel already guarded a Return key press.
                enqueue(.raw(input))
            case let .show(text, selection):
                scrollFollow.shown(field: reconciler.mac?.field, text: text)
                display?.showSynced(text: text, selection: selection)
            case .becameBlind:
                scrollFollow.reset()
                display?.becameBlind()
            case .conflict:
                GestureHaptic.double.trigger()
            }
        }
        refreshBadge()
    }

    /// Sends in order: each message waits for the one before it.
    private func enqueue(_ item: Outgoing) {
        outbox.append(item)
        guard !draining else { return }
        draining = true
        Task { [weak self] in await self?.drain() }
    }

    private func drain() async {
        while !outbox.isEmpty {
            let item = outbox.removeFirst()
            if let qaWeb, qaWeb.isActive {
                // UI walks: the fake Mac takes it; the real Mac never does.
                if case let .raw(input) = item, let state = qaWeb.type(input) {
                    receive(state)
                }
                continue
            }
            guard let sender else { continue }
            switch item {
            case let .edit(edit): await sender.sendTextEdit(edit)
            case let .select(selection): await sender.sendTextSelect(selection)
            case let .raw(.keys(chord)): await sender.sendShortcut(chord)
            case let .raw(.text(text)): await sender.typeText(text)
            }
        }
        draining = false
    }

    /// Badge, reason and note; and the next timeout (an unanswered edit,
    /// keys the Mac showed nothing for, the end of MAC WINS or a note)
    /// runs the reconciler's tick.
    private func refreshBadge() {
        let now = Self.now()
        let next = reconciler.badge(now: now)
        if badge != next { badge = next }
        if isSynced != reconciler.isSynced { isSynced = reconciler.isSynced }
        let reason = reconciler.statusReason
        if reasonLine != reason { reasonLine = reason }
        if readability != reconciler.readability { readability = reconciler.readability }
        if let readability { TypingTarget.shared.noteField(readability) }
        if isPaused != reconciler.isPaused { isPaused = reconciler.isPaused }
        let line = reconciler.note(now: now)?.line
        if note != line { note = line }
        allowFlow.tick(now: now)
        let offer = allowFlow.offer(for: reconciler.readability, now: now)
        if webAllow != offer { webAllow = offer }
        let facts = reconciler.isSynced ? reconciler.mac.map(TextEngineLimits.Facts.init) : nil
        if engineFacts != facts { engineFacts = facts }
        badgeRefresh?.cancel()
        if let deadline = [reconciler.nextDeadline(now: now), allowFlow.nextDeadline()].compactMap({ $0 }).min() {
            badgeRefresh = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0.01, deadline - now + 0.005)))
                guard !Task.isCancelled, let self else { return }
                self.run(self.reconciler.tick(now: Self.now()))
            }
        }
    }

    private static func now() -> Double {
        ProcessInfo.processInfo.systemUptime
    }
}
