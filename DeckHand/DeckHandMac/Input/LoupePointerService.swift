//
//  LoupePointerService.swift
//  DeckHandMac
//
//  Live sync phase 3 (protocol 18, `LANE-live-sync-loupe.md`): the Mac's
//  side of a tap or a hold-then-drag in the Type panel's loupe
//  (`input.pointAt`).
//
//  Core's `LoupePointerHost` decides everything (the guards, where the
//  point lands, click counts, which press is held, when to restore); this
//  file gathers what it needs to know and posts what it says:
//
//  - The guards, read fresh for every request: the lock
//    (`MacLockMonitor`), secure event input and a secure focused field,
//    Universal Control or other transient system UI in front
//    (`FocusReader.frontTransient`). `up` and `cancel` always release.
//  - The display's global bounds (`CGDisplayBounds`, top-left points,
//    multi-display safe) and the focused window's global frame
//    (Accessibility, `LoupePointerGlue`): the point is clamped inside the
//    window's part on that display.
//  - Posting: a move, then left down/up (with the click count, so taps in
//    a row double- and triple-click) or left drags, then the pointer goes
//    back with `CGWarpMouseCursorPosition` (no event), a beat after the
//    up so the app has taken the click at its own point first.
//  - A held press is released on `up` or `cancel`, when its remote
//    disconnects (`InteractionSession.connectionRemoved`), or after
//    `DragPolicy.hostReleaseAfter` without a `move` (the loupe re-sends
//    its point every second while a finger holds still).
//
//  Logs say the phase and the refusal, never a point (it's where someone
//  is typing).
//

import Foundation
import LoomKit

@MainActor
final class LoupePointerService {
    static let shared = LoupePointerService()

    private var host = LoupePointerHost()
    private var sweepTask: Task<Void, Never>?
    /// The restore that waits for the up to land; a newer press cancels it.
    private var restoreTask: Task<Void, Never>?

    /// The beat between the up and putting the pointer back, so the app
    /// reads the click at the clicked point (events carry their location,
    /// but some apps also read the pointer while handling the up).
    static let restoreDelay: Duration = .milliseconds(40)

    private init() {}

    func handle(_ request: PointAtRequest, from connection: LoomConnectionHandle) {
        handle(request, from: connection.id)
    }

    func handle(_ request: PointAtRequest, from owner: UUID) {
        guard InputInjector.shared.isAccessibilityGranted else {
            DeckHandLog.input.info("Loupe pointer: \(request.phase.rawValue, privacy: .public) skipped, no Accessibility")
            return
        }
        if request.phase == .click || request.phase == .down {
            restoreTask?.cancel()
            restoreTask = nil
        }
        let context = currentContext(for: request)
        let actions = host.handle(request, from: owner, context: context, now: Self.now)
        perform(actions, phase: request.phase)
        if host.isHolding { startSweepIfNeeded() }
    }

    /// The remote left: release what it held.
    func connectionRemoved(id: UUID) {
        perform(host.connectionRemoved(id), phase: .cancel)
    }

    // MARK: - Context

    private func currentContext(for request: PointAtRequest) -> LoupePointerHost.Context {
        let glue = LoupePointerGlue.self
        let pointer = InputInjector.shared.cursorPosition()
        return LoupePointerHost.Context(
            lock: MacLockMonitor.shared.state,
            secureInput: FocusTextObserver.secureInputEnabled(),
            secureField: glue.focusedFieldIsSecure(),
            pointerElsewhere: FocusReader.frontTransient() != nil,
            display: glue.displayBounds(request.displayID),
            window: glue.focusedWindowFrame(),
            pointer: DisplayPoint(x: Double(pointer.x), y: Double(pointer.y)),
            doubleClickInterval: glue.doubleClickInterval()
        )
    }

    // MARK: - Posting

    private func perform(_ actions: [LoupePointerHost.Action], phase: PointAtRequest.Phase) {
        let injector = InputInjector.shared
        for action in actions {
            switch action {
            case let .move(p):
                injector.moveCursor(to: Self.cg(p))
            case let .down(p, count):
                injector.loupeButton(down: true, at: Self.cg(p), clickCount: count)
            case let .drag(p):
                injector.loupeDrag(to: Self.cg(p))
            case let .up(p, count):
                injector.loupeButton(down: false, at: Self.cg(p), clickCount: count)
            case let .restore(p):
                let point = Self.cg(p)
                restoreTask?.cancel()
                restoreTask = Task { @MainActor in
                    try? await Task.sleep(for: Self.restoreDelay)
                    guard !Task.isCancelled else { return }
                    LoupePointerGlue.warpPointer(to: point)
                }
            case let .refused(reason):
                DeckHandLog.input.info("Loupe pointer: \(phase.rawValue, privacy: .public) refused (\(reason.rawValue, privacy: .public))")
            }
        }
    }

    private func startSweepIfNeeded() {
        guard sweepTask == nil else { return }
        sweepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                let released = self.host.expire(now: Self.now)
                if !released.isEmpty {
                    DeckHandLog.input.info("Loupe pointer: released a drag its remote stopped refreshing")
                    self.perform(released, phase: .cancel)
                }
                if !self.host.isHolding {
                    self.sweepTask = nil
                    return
                }
            }
        }
    }

    private static func cg(_ p: DisplayPoint) -> CGPoint { CGPoint(x: p.x, y: p.y) }
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
