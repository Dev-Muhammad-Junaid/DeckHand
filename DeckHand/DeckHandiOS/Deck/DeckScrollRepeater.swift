//
//  DeckScrollRepeater.swift
//  DeckHandiOS – Deck
//
//  Drives a held Scroll up / Scroll down key from Core's `DeckScrollStep`:
//  one press on touch-down, the first repeat after 0.4 s, then one every
//  0.12 s until the finger lifts. Each press is one short scroll gesture
//  (begin, changed…, end) of a third of the Mac's screen, always in the
//  labelled direction: the iPad's natural-scrolling switch is the
//  trackpad's and isn't read here.
//
//  No SwiftUI: Linux type-checks it (`Scripts/linux-typecheck`).
//  The key that owns it calls `begin` on touch-down and `end` on lift or
//  cancel (`DeckKeyButton`, for keys with `DeckKey.scroll`, build 33
//  fixes); `pressOnce` is VoiceOver's single press.
//

import Foundation

@MainActor
final class DeckScrollRepeater {
    typealias Send = @MainActor (ControlMessage) async -> Void

    private let send: Send
    private var task: Task<Void, Never>?

    init(send: @escaping Send) {
        self.send = send
    }

    var isRunning: Bool { task != nil }

    /// Starts scrolling `direction` and keeps going until `end()`.
    /// `visibleHeight` is the Mac screen's height in points, `nil` when
    /// unknown (the step falls back to 300 pt).
    func begin(_ direction: DeckScrollDirection, visibleHeight: Double?) {
        end()
        let chunks = DeckScrollStep.chunks(direction: direction, visibleHeight: visibleHeight)
        task = Task { [weak self] in
            var index = 0
            while !Task.isCancelled {
                await self?.press(chunks)
                let wait = DeckScrollStep.delayAfterPress(index: index) - (chunks.last?.delay ?? 0)
                index += 1
                if wait > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                }
            }
        }
    }

    /// One press and no repeat: VoiceOver's activate, which has no
    /// touch-down or lift (build 33 fixes).
    func pressOnce(_ direction: DeckScrollDirection, visibleHeight: Double?) {
        end()
        let chunks = DeckScrollStep.chunks(direction: direction, visibleHeight: visibleHeight)
        task = Task { [weak self] in
            await self?.press(chunks)
        }
    }

    /// Stops after the press in flight (its `.end` still goes out, so the
    /// Mac never holds an open scroll gesture).
    func end() {
        task?.cancel()
        task = nil
    }

    private func press(_ chunks: [DeckScrollChunk]) async {
        var last = 0.0
        for chunk in chunks {
            let gap = chunk.delay - last
            if gap > 0 {
                // On cancel the waits are skipped but every chunk still
                // goes out, so a press always finishes with `.end`.
                try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
            }
            last = chunk.delay
            await send(.input(.mouseScroll(dx: 0, dy: chunk.dy, phase: chunk.phase)))
        }
    }
}
