//
//  FocusTextSync.swift
//  DeckHandMac
//
//  Live text sync, Phase 1 (protocol 17, `RD-live-sync-and-caret.md` §3):
//  the Mac's side of the iPad's synced Live field. Owned with the focus
//  tracker (Mac system control lane).
//
//  - Remotes ask with `system.watchFocus(on: true, wantsText: true)` while
//    their Live field is open. Nothing reads text otherwise.
//  - `FocusTextObserver` watches the front app's focused field
//    (`AXObserver`, 30 a second at most) and the geometry poll in
//    `FocusTracker` calls `pollTick` as a safety net. Each reading goes
//    through Core's `TextRevisionTracker` (field token, revision) and is
//    sent as `system.textState` when it changed.
//  - `input.textEdit`: one at a time. The Mac waits for keys it already
//    posted to reach the field (two equal reads in a row; build 38: one
//    read when nothing was posted since the field last settled, see
//    Core's `TextSyncReadPacing`), reads it fresh,
//    checks the edit's context (`TextEditCheck`: apply, rebase, conflict,
//    refuse), then puts the caret there and **confirms it with a read**
//    before typing (`TextSelectionPlacement`: Accessibility, else arrow
//    keys from the caret it read, else nothing is typed and the edit is
//    refused). Then it **types** the replacement through `TypingQueue`,
//    the path Live already uses, and waits until the field shows it
//    (`TextSelectionPlacement.landed`, polled quickly at first) before it
//    sends the new `textState` (the read that saw it land) and then
//    `textEditResult`. `AXValue` is never set. The
//    Mac is the source of truth: on a conflict it types nothing and sends
//    its own state ("MAC WINS" on the iPad). Build 29 bug 9: typing went
//    out before the selection had taken, at the old caret.
//  - `input.textSelect`: the same placement, nothing typed.
//  - `input.caretMove`, and keys and typed text while a remote watches
//    text (`inOrder`): behind any edit or selection still running, so
//    Accept ⇥ never lands inside the text typed before it.
//  - `input.caretMove`: arrow chords through `TypingQueue`, refused under
//    secure input.
//  - Locked (`LockPolicy.withholdsText`): one `.locked` state, nothing
//    read, edits dropped. Secure input: `.secure`, edits refused, keys
//    still go (they type the password).
//  - Universal Control or other transient system UI in front (build 31,
//    bug 3; Core `TransientSystemUI`): nothing is read or sent, the last
//    state stands, edits are refused (`fieldChanged`) and selections and
//    caret moves dropped, so nothing is typed while the pointer drives
//    another device. Remotes pause on the same front-app report. When a
//    real app is back (`frontAppChanged`), it reads again.
//  - Web and Electron text (protocol 18, Phase 2): read only for apps on
//    the allow list (`WebTextAccess`), handed to the observer with every
//    read. A change to the list reads again at once, so Remove (or a
//    Don't Allow) stops reading that app immediately. An allowed Electron
//    app gets `AXManualAccessibility` while Live is open; it's released
//    when the last remote stops wanting text (`ManualAccessibility`).
//  - Logs name revisions and offsets only (`TextSyncLog`), never text.
//

import Foundation
import LoomKit

@MainActor
final class FocusTextSync {
    static let shared = FocusTextSync()

    private var watchers: [UUID: LoomConnectionHandle] = [:]
    private var tracker = TextRevisionTracker()
    private var lastSent: FocusedTextState?
    private var windowStart: Int?
    private let observer = FocusTextObserver()
    private var reading = false
    private var readAgain = false
    /// Readings are numbered when asked for; one that comes back after a
    /// newer one was published is dropped, so a stale text never follows
    /// a fresh one (an observer read racing an edit's read).
    private var readSequence = 0
    private var publishedSequence = 0
    /// Edits, selections and caret moves run one at a time, in order.
    private var work: Task<Void, Never>?
    /// Jobs queued or running on `work`.
    private var pendingJobs = 0
    /// The last reading had the app's own selection (not a stand-in).
    private var lastSelectionKnown = false

    /// A fresh reading and whether its selection is the app's own.
    private struct Observed {
        var state: FocusedTextState
        var selectionKnown: Bool
    }

    /// Reads taken while waiting for posted keys to reach the field.
    private static let stableReads = TextSyncReadPacing.stableReads
    private static let stableInterval = TextSyncReadPacing.stableInterval
    /// `InputInjector.textInputPostSerial` when the field was last seen
    /// settled (a stable read, or typing seen landing). Build 38: with
    /// nothing posted since, one read is enough (`TextSyncReadPacing`).
    private var settledPostSerial: UInt64?

    private init() {
        observer.onChange = {
            Task { @MainActor in FocusTextSync.shared.refresh() }
        }
    }

    var isWatching: Bool { !watchers.isEmpty }

    /// What the Mac last reported about its focused field (protocol 18:
    /// `allowTextReading` may only name the app whose web text is off).
    var currentReadability: TextReadability? { lastSent?.readable }

    /// The allow list changed (`WebTextAccess`): read again now, so an
    /// allowed app's text shows and a removed one's stops.
    func webTextListChanged() {
        guard isWatching else { return }
        refresh()
    }

    // MARK: Watching

    /// `watchFocus(on:wantsText:)` from `connection`.
    func watch(_ wantsText: Bool, connection: LoomConnectionHandle) {
        if wantsText {
            let isNew = watchers[connection.id] == nil
            watchers[connection.id] = connection
            if watchers.count == 1, isNew {
                DeckHandLog.context.info("Focus text: sync started")
                observer.start(front: Self.front())
            }
            if isNew, let lastSent {
                send(.system(.textState(state: lastSent)), to: [connection])
            }
            refresh()
        } else {
            remove(connection.id)
        }
    }

    func removeConnection(id: UUID) {
        remove(id)
        WebTextAccess.shared.removeConnection(id: id)
    }

    /// The lock changed: send `.locked` at once, or read again.
    func lockStateChanged(_ state: MacLockState) {
        guard isWatching else { return }
        if LockPolicy.withholdsText(state) {
            publish(elementKey: nil, reading: .init(readable: .locked, window: nil, length: 0, selection: .caret(0), canSetSelection: false, canEdit: false))
        } else {
            observer.start(front: Self.front())
            refresh()
        }
    }

    /// An app came to the front. Back from transient system UI to the same
    /// app, the observer has nothing new to notice: read now.
    func frontAppChanged() {
        guard isWatching, FocusReader.frontTransient() == nil else { return }
        observer.start(front: Self.front())
        refresh()
    }

    /// The geometry poll looked (4–8 a second): catch anything the
    /// observer missed.
    func pollTick() {
        guard isWatching else { return }
        refresh()
    }

    private func remove(_ id: UUID) {
        guard watchers.removeValue(forKey: id) != nil else { return }
        if watchers.isEmpty {
            observer.stop()
            // Live closed everywhere: Electron's tree goes back off where
            // only text sync wanted it (protocol 18).
            ManualAccessibility.shared.releaseAll(.liveText)
            tracker.reset()
            lastSent = nil
            windowStart = nil
            publishedSequence = readSequence
            work?.cancel()
            work = nil
            DeckHandLog.context.info("Focus text: sync stopped")
        }
    }

    // MARK: Reading

    /// Reads the field (off the main actor) and sends it if it changed.
    /// Readings never overlap; one asked for during a read follows it.
    func refresh() {
        guard isWatching else { return }
        guard !reading else {
            readAgain = true
            return
        }
        reading = true
        Task {
            _ = await readNow()
            reading = false
            if readAgain {
                readAgain = false
                refresh()
            }
        }
    }

    /// One reading, sent when it changed. Returns the state.
    @discardableResult
    private func readNow() async -> FocusedTextState {
        let lock = MacLockMonitor.shared.state
        if LockPolicy.withholdsText(lock) {
            return publish(elementKey: nil, reading: .init(readable: .locked, window: nil, length: 0, selection: .caret(0), canSetSelection: false, canEdit: false))
        }
        if FocusReader.frontTransient() != nil {
            // The pointer is on another device (or Spotlight…): hold.
            return lastSent ?? .unreadable(.noField)
        }
        readSequence += 1
        let sequence = readSequence
        let readPerf = PixelHandPerf.begin(.macLiveSyncRead, id: UInt64(sequence))
        let result = await observer.read(front: Self.front(), lock: lock, previousStart: windowStart, allowList: WebTextAccess.shared.list)
        PixelHandPerf.end(readPerf)
        // The Mac may have locked while the observer looked.
        if LockPolicy.withholdsText(MacLockMonitor.shared.state) {
            lastSelectionKnown = false
            return publish(elementKey: nil, reading: .init(readable: .locked, window: nil, length: 0, selection: .caret(0), canSetSelection: false, canEdit: false))
        }
        guard sequence > publishedSequence, isWatching else {
            return lastSent ?? .unreadable(.noField)
        }
        publishedSequence = sequence
        lastSelectionKnown = result.selectionKnown
        return publish(elementKey: result.elementKey, reading: result.reading)
    }

    @discardableResult
    private func publish(elementKey: UInt64?, reading: TextRevisionTracker.Reading) -> FocusedTextState {
        let (state, changed) = tracker.observe(elementKey: elementKey, reading: reading)
        windowStart = state.window?.start
        if changed || lastSent == nil {
            // b37 (`test28`): every state sent, so a walk's log shows
            // whether the Mac saw a change at all. No text, only the
            // revision, sizes, offsets and the reason.
            DeckHandLog.context.debug("Focus text: sent \(TextSyncLog.describe(state), privacy: .public)")
            lastSent = state
            send(.system(.textState(state: state)), to: Array(watchers.values))
        }
        return state
    }

    // MARK: Edits from a remote

    func edit(_ request: TextEditRequest, from connection: LoomConnectionHandle) {
        // Perf lane: received to applied and answered, waits included.
        let perf = PixelHandPerf.begin(.macLiveSyncApply, id: UInt64(request.request))
        enqueue { [weak self] in
            await self?.applyEdit(request, from: connection)
            PixelHandPerf.end(perf)
        }
    }

    func select(_ request: TextSelectRequest, from connection: LoomConnectionHandle) {
        enqueue { [weak self] in await self?.applySelect(request) }
    }

    func caretMove(_ move: CaretMove) {
        inOrder {
            guard FocusReader.frontTransient() == nil else {
                DeckHandLog.input.info("Focus text: caret move dropped (transient system UI in front)")
                return
            }
            guard TextSyncPolicy.allowsCaretMove(secureInput: FocusTextObserver.secureInputEnabled(), lock: MacLockMonitor.shared.state) else {
                DeckHandLog.input.info("Focus text: caret move refused (secure input or locked)")
                return
            }
            for chord in TextSyncPolicy.chords(for: move) {
                TypingQueue.shared.shortcut(chord)
            }
        }
    }

    /// Keys and typed text from a remote (`keyboardShortcut`, `typeText`,
    /// `caretMove`). While a remote watches text and an edit or selection
    /// is still running, they wait behind it (Accept ⇥ pressed after typed
    /// text lands after it); otherwise they go at once, as before.
    func inOrder(_ body: @escaping @MainActor () -> Void) {
        guard isWatching, pendingJobs > 0 else {
            body()
            return
        }
        enqueue {
            body()
            await TypingQueue.shared.idle()
        }
    }

    private func enqueue(_ job: @escaping @MainActor () async -> Void) {
        let previous = work
        pendingJobs += 1
        work = Task {
            await previous?.value
            defer { self.pendingJobs = max(0, self.pendingJobs - 1) }
            guard !Task.isCancelled else { return }
            await job()
        }
    }

    private func applyEdit(_ request: TextEditRequest, from connection: LoomConnectionHandle) async {
        DeckHandLog.input.info("Focus text: \(TextSyncLog.describe(request), privacy: .public)")
        if FocusReader.frontTransient() != nil {
            // Never type while the pointer drives another device.
            let result = TextEditResult(field: request.field, request: request.request, outcome: .refused(reason: .fieldChanged), revision: lastSent?.revision ?? 0)
            DeckHandLog.input.info("Focus text: \(TextSyncLog.describe(result), privacy: .public) (transient system UI in front)")
            send(.system(.textEditResult(result: result)), to: [connection])
            return
        }
        // Earlier typing first, and until the field shows it, so the field
        // we check is the one we type in.
        await TypingQueue.shared.idle()
        let observed = await readStable()
        let state = observed.state
        let decision: TextEditCheck.Decision
        if FocusTextObserver.secureInputEnabled() {
            decision = .refused(.secure)
        } else {
            let span = TextEditCheck.span(for: request, fieldLength: state.length)
            let units = state.readable.isReadable ? await observer.span(span) : nil
            decision = TextEditCheck.decide(
                request,
                field: state.field,
                readable: state.readable,
                canEdit: state.canEdit,
                fieldLength: state.length,
                span: units ?? [],
                spanStart: span.start
            )
        }

        var outcome = decision.outcome
        var landed: FocusedTextState?
        switch decision {
        case let .apply(range), let .rebase(range):
            let placedRead = await placeSelection(range, from: observed)
            // Build 39, bug B: the selection the Mac set and read back
            // before typing (default level; offsets only).
            DeckHandLog.input.notice("\(TextSyncCaretTrace.applied(requested: range, read: placedRead?.state.selection, forEdit: request.request), privacy: .public)")
            if let placed = placedRead {
                type(request.replacement, replacing: range)
                await TypingQueue.shared.idle()
                landed = await waitUntilLanded(range, replacement: request.replacement, lengthBefore: placed.state.length)
            } else {
                // Never type at a guessed position: the iPad says so.
                outcome = .refused(reason: .notEditable)
            }
        case .conflict, .refused:
            break
        }
        // The state for this revision goes out first (from `publish`, to
        // every watcher, the requester among them), then the answer. The
        // read that saw the typing land already published it (build 38:
        // no second read); otherwise read now.
        let after: FocusedTextState
        if let landed {
            after = landed
        } else {
            after = await readNow()
        }
        let result = TextEditResult(field: request.field, request: request.request, outcome: outcome, revision: after.revision)
        DeckHandLog.input.info("Focus text: \(TextSyncLog.describe(result), privacy: .public)")
        send(.system(.textEditResult(result: result)), to: [connection])
    }

    private func applySelect(_ request: TextSelectRequest) async {
        guard FocusReader.frontTransient() == nil else {
            DeckHandLog.input.info("Focus text: \(TextSyncLog.describe(request), privacy: .public) dropped (transient system UI in front)")
            return
        }
        await TypingQueue.shared.idle()
        let observed = await readStable()
        let state = observed.state
        guard state.field == request.field, state.readable.isReadable, !FocusTextObserver.secureInputEnabled(),
              request.range.end <= state.length else {
            DeckHandLog.input.notice("Focus caret: \(TextSyncLog.describe(request), privacy: .public) dropped (field \(state.field.id, privacy: .public), readable \(state.readable.isReadable, privacy: .public), length \(state.length, privacy: .public))")
            return
        }
        let placed = await placeSelection(request.range, from: observed)
        if placed == nil {
            DeckHandLog.input.info("Focus text: \(TextSyncLog.describe(request), privacy: .public) not placed")
        }
        DeckHandLog.input.notice("\(TextSyncCaretTrace.applied(requested: request.range, read: placed?.state.selection, forEdit: nil), privacy: .public)")
        _ = await readNow()
    }

    /// Reads until two readings in a row agree (keys already posted have
    /// reached the field), at most `stableReads` times. Build 38: one read
    /// when nothing was posted since the field last settled, or long ago
    /// (`TextSyncReadPacing.needsStableRead`).
    private func readStable() async -> Observed {
        let injector = InputInjector.shared
        let serial = injector.textInputPostSerial
        let sinceLastPost = injector.lastTextInputPostAt.map { ContinuousClock.now - $0 }
        var previous = await readNow()
        guard TextSyncReadPacing.needsStableRead(postSerial: serial, settledSerial: settledPostSerial, sinceLastPost: sinceLastPost) else {
            if injector.textInputPostSerial == serial { settledPostSerial = serial }
            return Observed(state: previous, selectionKnown: lastSelectionKnown)
        }
        for _ in 1..<Self.stableReads {
            try? await Task.sleep(for: Self.stableInterval)
            let next = await readNow()
            if next.window == previous.window, next.length == previous.length, next.selection == previous.selection {
                if injector.textInputPostSerial == serial { settledPostSerial = serial }
                return Observed(state: next, selectionKnown: lastSelectionKnown)
            }
            previous = next
        }
        return Observed(state: previous, selectionKnown: lastSelectionKnown)
    }

    /// Puts the field's selection at `range` and confirms it with a fresh
    /// read (`TextSelectionPlacement`): Accessibility where it's settable,
    /// else arrow keys from the caret the Mac read. Returns the confirming
    /// reading, or `nil` when it couldn't (then nothing may be typed).
    private func placeSelection(_ range: PixelHandCore.TextRange, from start: Observed) async -> Observed? {
        var current = start
        var attempts = TextSelectionPlacement.Attempts()
        while true {
            let step = TextSelectionPlacement.next(
                target: range,
                current: current.selectionKnown ? current.state.selection : nil,
                canSetSelection: current.state.canSetSelection,
                window: current.state.window,
                attempts: attempts
            )
            switch step {
            case .done:
                return current
            case .fail:
                DeckHandLog.input.info("Focus text: caret not placed at \(range.start, privacy: .public)+\(range.length, privacy: .public) (settable \(current.state.canSetSelection, privacy: .public), caret known \(current.selectionKnown, privacy: .public))")
                return nil
            case .accessibility:
                attempts.accessibility += 1
                _ = await observer.select(range)
                current = await readStable()
            case let .arrows(chords):
                attempts.arrows += 1
                for chord in chords { TypingQueue.shared.shortcut(chord) }
                await TypingQueue.shared.idle()
                current = await readStable()
            }
        }
    }

    /// Waits (briefly) until the field shows the typed replacement, so the
    /// answer and the next edit never race keys still in the app's queue.
    /// The Mac's own autocorrect may change it: then it stops waiting.
    /// Returns the published state that shows it, or `nil` if it never
    /// showed. Build 38: reads come quickly at first, when typing usually
    /// lands, then every 25 ms (`TextSyncReadPacing.landedDelays`).
    private func waitUntilLanded(_ range: PixelHandCore.TextRange, replacement: String, lengthBefore: Int) async -> FocusedTextState? {
        let serial = InputInjector.shared.textInputPostSerial
        var index = 0
        while true {
            let state = await readNow()
            if TextSelectionPlacement.landed(range: range, replacement: replacement, lengthBefore: lengthBefore, after: state) {
                if InputInjector.shared.textInputPostSerial == serial { settledPostSerial = serial }
                // A read racing this one may have published a newer state
                // (`readNow` returns `lastSent` then): answer with that.
                return lastSent?.revision == state.revision ? state : nil
            }
            guard let delay = TextSyncReadPacing.landedDelay(after: index) else { break }
            index += 1
            try? await Task.sleep(for: delay)
        }
        DeckHandLog.input.info("Focus text: typing not seen at \(range.start, privacy: .public) after \(TextSyncReadPacing.landedReads, privacy: .public) reads")
        return nil
    }

    /// Types `replacement` over the selection: a deletion is one Delete
    /// (the selection goes), text replaces it as typed.
    private func type(_ replacement: String, replacing range: PixelHandCore.TextRange) {
        if replacement.isEmpty {
            if range.length > 0 { TypingQueue.shared.shortcut(["delete"]) }
            return
        }
        TypingQueue.shared.type(replacement, preferKeys: replacement.count <= TextSyncPolicy.fastTypingThreshold)
    }

    // MARK: Sending

    private func send(_ message: ControlMessage, to handles: [LoomConnectionHandle]) {
        for handle in handles {
            Task { try? await handle.send(message) }
        }
    }

    /// The app to observe: `nil` while transient system UI is in front,
    /// so the observer keeps the last real app.
    private static func front() -> FocusTextObserver.Front? {
        guard FocusReader.frontTransient() == nil, let front = FocusReader.frontmost() else { return nil }
        return FocusTextObserver.Front(
            pid: front.pid, name: front.name, bundleID: front.bundleID,
            isElectron: WebTextPolicy.isElectron(bundleID: front.bundleID, bundlesElectronFramework: ManualAccessibility.bundlesElectron(bundlePath: front.bundlePath))
        )
    }
}
