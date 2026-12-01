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
    func setLiveTextWanted(_ wanted: Bool) {
        guard liveTextWanted != wanted else { return }
        liveTextWanted = wanted
        if !wanted { liveText.reset() }
        updateFocusWatch()
    }

    /// One `watchFocus` for the loupe (geometry) and the Live field
    /// (geometry and text).
    func updateFocusWatch() {
        liveText.sender = sender
        guard let sender else { return }
        let on = mirrorLoupeActive || liveTextWanted
        let wantsText = liveTextWanted
        Task { await sender.watchFocus(on, wantsText: wantsText) }
    }
}
