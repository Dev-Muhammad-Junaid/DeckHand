//
//  ControlSessionModel+MacSystem.swift
//  DeckHandiOS
//
//  The Mac system control lane's part of the session model: the Mac's lock
//  state and its displays / Spaces snapshot (`system.lockState`,
//  `system.displayState`, protocol 3), and the focused text field while
//  the Type panel's loupe watches it (`system.focusState`, protocol 16),
//  and its text while the Live field is open (`system.textState`,
//  `system.textEditResult`, protocol 17; `system.textReadingAnswer`,
//  protocol 18).
//

import SwiftUI

extension ControlSessionModel {
    func handleSystemMessage(_ message: SystemMessage) {
        switch message {
        case let .lockState(state):
            DeckHandLog.connection.info("Mac lock state: \(state.rawValue, privacy: .public)")
            withAnimation(.easeInOut(duration: 0.2)) {
                macLockState = state
            }
            // Build 31 bug 1: the Type panel goes to secure entry at once.
            TypingTarget.shared.macLockState = state
        case let .displayState(layout):
            displayLayout = layout
        case let .focusState(focus):
            focusedField = focus
        case let .textState(state):
            liveText.receive(state)
        case let .textEditResult(result):
            PixelHandPerf.endKeyed(.liveSyncRoundTrip, key: UInt64(result.request))
            liveText.receive(result)
        case let .textReadingAnswer(answer):
            // Protocol 18: the Mac's answer about an app's web text.
            liveText.receive(answer)
        case .run, .switchSpace, .watchFocus, .allowTextReading:
            break // remote → Mac only
        }
    }

    /// Why live sync waits (the Mac's pointer is on another device,
    /// Spotlight is open…), or `nil`. The Type panel's status shows it.
    var frontAppPauseReason: String? { frontAppTarget.pauseReason }

    /// A front-app report paused or resumed sync (build 31, bug 3): the
    /// Live field holds its edits, and the typing target says why.
    func frontAppPauseChanged() {
        let reason = frontAppTarget.pauseReason
        if TypingTarget.shared.pauseReason != reason {
            TypingTarget.shared.pauseReason = reason
        }
        liveText.setPaused(reason: reason)
    }

    /// The Type panel's Live field opened (`true`) or closed / left the
    /// screen: the Mac sends its focused field's text only while it's
    /// open (`watchFocus(wantsText:)`), so nothing is read otherwise.
    ///
    /// Build 38 (`test29`, iPhone): "not wanted" waits
    /// `LiveTextWatchGate.releaseDelay`; Live back within it keeps the
    /// Mac's watch and the field's synced state (nothing typed is lost,
    /// no BLIND flash).
    func setLiveTextWanted(_ wanted: Bool) {
        applyLiveTextWatch(liveTextGate.set(wanted, now: ProcessInfo.processInfo.systemUptime))
        liveTextReleaseTask?.cancel()
        liveTextReleaseTask = nil
        guard let releaseAt = liveTextGate.releaseAt else { return }
        let delay = max(0, releaseAt - ProcessInfo.processInfo.systemUptime) + 0.01
        liveTextReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.liveTextReleaseTask = nil
            self.applyLiveTextWatch(self.liveTextGate.tick(now: ProcessInfo.processInfo.systemUptime))
        }
    }

    private func applyLiveTextWatch(_ effects: [LiveTextWatchGate.Effect]) {
        for effect in effects {
            switch effect {
            case .reset:
                liveText.reset()
            case let .watch(on):
                guard liveTextWanted != on else { continue }
                liveTextWanted = on
                updateFocusWatch()
            }
        }
    }

    /// One `watchFocus` for the loupe (geometry) and the Live field
    /// (geometry and text). Build 38: sent in order, behind the one before
    /// (`focusWatchChain`).
    func updateFocusWatch() {
        liveText.sender = sender
        guard let sender else { return }
        let on = mirrorLoupeActive || liveTextWanted
        let wantsText = liveTextWanted
        let previous = focusWatchChain
        focusWatchChain = Task {
            await previous?.value
            await sender.watchFocus(on, wantsText: wantsText)
        }
    }
}
