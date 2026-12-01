//
//  WebTextAccess.swift
//  DeckHandMac
//
//  Live text sync, Phase 2 (protocol 18): web and Electron text, off by
//  default, allowed per app (`DECISIONS.md` 2026-11-27,
//  `RD-live-sync-and-caret.md` §1.3).
//
//  - The allow list (`WebTextAllowList`, Core) lives in `UserDefaults`.
//    Mac › Settings › Privacy, "Show text from web apps", lists it with
//    each app's icon and Remove (`WebTextSettingsView`).
//  - A remote's `system.allowTextReading(app:)` comes here. Core's
//    `WebTextPolicy.decide` says what to do: answer from memory, refuse
//    (locked, not the app in front, can't be allowed, already asking
//    about another app), or ask. Asking shows a one-time confirmation with
//    the app's icon, the way pairing does: a notification with Allow /
//    Don't Allow, and a row in the menu-bar panel (`WebTextPrompter`).
//    The decision is remembered either way; nobody answering in
//    `WebTextPolicy.promptTimeout` is not.
//  - Every remote that asked about the app hears the answer
//    (`system.textReadingAnswer`). Once allowed, text sync reads again at
//    once, so the next `textState` is `.yes`.
//  - Remove (or a Don't Allow) while Live is open stops reading that app
//    at once: text sync reads again (it reports `webOff`) and the app's
//    `AXManualAccessibility` claim is released.
//
//  Logs say what happened, never which app (`TextSyncLog`).
//

import Foundation
import LoomKit

@MainActor
final class WebTextAccess: ObservableObject {
    static let shared = WebTextAccess()

    /// A confirmation the Mac is showing.
    struct Prompt: Equatable, Identifiable {
        let bundleID: String
        /// The app's name as the Mac reported it.
        let appName: String
        /// Who asked (for the confirmation's words).
        var deviceNames: [String]
        let askedAt: Date

        var id: String { bundleID }
    }

    @Published private(set) var list: WebTextAllowList
    @Published private(set) var prompt: Prompt?

    /// Shows or clears the confirmation (notification, panel row). Set by
    /// `WebTextPrompter` at launch.
    var onPromptChanged: ((Prompt?) -> Void)?

    private var requesters: [UUID: LoomConnectionHandle] = [:]
    private var expiry: Task<Void, Never>?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        list = WebTextAllowList.decode(defaults.data(forKey: WebTextAllowList.storageKey))
    }

    // MARK: From a remote

    /// `system.allowTextReading(app:)` from `connection`.
    func request(_ bundleID: String, from connection: LoomConnectionHandle) {
        let current = FocusTextSync.shared.currentReadability
        let decision = WebTextPolicy.decide(
            bundleID: bundleID,
            current: current,
            list: list,
            lock: MacLockMonitor.shared.state,
            asking: prompt?.bundleID
        )
        switch decision {
        case let .answer(outcome):
            answer(TextReadingAnswer(app: bundleID, outcome: outcome), to: [connection])
            if outcome == .allowed { FocusTextSync.shared.webTextListChanged() }
        case .join:
            requesters[connection.id] = connection
            prompt?.deviceNames = deviceNames()
            onPromptChanged?(prompt)
            answer(TextReadingAnswer(app: bundleID, outcome: .asking), to: [connection])
        case .prompt:
            let name: String = if case let .webOff(app, _, _) = current { app } else { bundleID }
            requesters = [connection.id: connection]
            prompt = Prompt(bundleID: bundleID, appName: name, deviceNames: deviceNames(), askedAt: Date())
            DeckHandLog.trust.info("Web text: asking on the Mac")
            onPromptChanged?(prompt)
            answer(TextReadingAnswer(app: bundleID, outcome: .asking), to: [connection])
            scheduleExpiry()
        }
    }

    /// A remote went away: it no longer waits for an answer.
    func removeConnection(id: UUID) {
        requesters.removeValue(forKey: id)
    }

    // MARK: From the person at the Mac

    /// Allow or Don't Allow on the confirmation (notification or panel).
    /// `bundleID` guards against a stale notification for another prompt.
    func decide(allow: Bool, bundleID: String? = nil) {
        guard let prompt, bundleID == nil || bundleID == prompt.bundleID else { return }
        record(prompt.bundleID, name: prompt.appName, allowed: allow)
        finish(with: allow ? .allowed : .denied)
    }

    /// Settings: allow an app someone said no to before.
    func allow(_ entry: WebTextAllowList.Entry) {
        record(entry.bundleID, name: entry.name, allowed: true)
    }

    /// Settings › Remove: forget the app. Its web text is off again at
    /// once, and the next request asks again.
    func remove(_ bundleID: String) {
        guard list.remove(bundleID) else { return }
        save()
        DeckHandLog.trust.info("Web text: an app was removed from the list")
        stopReading(bundleID)
    }

    // MARK: Private

    private func record(_ bundleID: String, name: String, allowed: Bool) {
        list.record(bundleID: bundleID, name: name, allowed: allowed, at: Date())
        save()
        DeckHandLog.trust.info("Web text: \(allowed ? "allowed" : "not allowed", privacy: .public) on the Mac")
        if allowed {
            FocusTextSync.shared.webTextListChanged()
        } else {
            stopReading(bundleID)
        }
    }

    private func stopReading(_ bundleID: String) {
        ManualAccessibility.shared.release(.liveText, bundleID: bundleID)
        FocusTextSync.shared.webTextListChanged()
    }

    private func finish(with outcome: TextReadingOutcome) {
        guard let prompt else { return }
        expiry?.cancel()
        expiry = nil
        let handles = Array(requesters.values)
        requesters.removeAll()
        self.prompt = nil
        onPromptChanged?(nil)
        answer(TextReadingAnswer(app: prompt.bundleID, outcome: outcome), to: handles)
    }

    private func scheduleExpiry() {
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(WebTextPolicy.promptTimeout))
            guard !Task.isCancelled else { return }
            // Nobody answered: not remembered; the remote may ask again.
            self?.finish(with: .refused(reason: .timedOut))
        }
    }

    private func deviceNames() -> [String] {
        Array(Set(requesters.values.map { $0.peer.name })).sorted()
    }

    private func answer(_ answer: TextReadingAnswer, to handles: [LoomConnectionHandle]) {
        DeckHandLog.input.info("Web text: \(TextSyncLog.describe(answer), privacy: .public)")
        let message = ControlMessage.system(.textReadingAnswer(answer: answer))
        for handle in handles {
            Task { try? await handle.send(message) }
        }
    }

    private func save() {
        if let data = list.encoded() {
            defaults.set(data, forKey: WebTextAllowList.storageKey)
        }
    }
}
