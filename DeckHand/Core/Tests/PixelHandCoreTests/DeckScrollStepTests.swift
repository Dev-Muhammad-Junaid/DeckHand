//
//  DeckScrollStepTests.swift
//  PixelHandCoreTests
//
//  The Deck's Scroll up / Scroll down keys: a third of the screen per
//  press, repeats while held, always in the labelled direction.
//

import Testing
@testable import PixelHandCore

@Suite("Deck scroll step")
struct DeckScrollStepTests {
    @Test("One press moves a third of the visible screen")
    func thirdOfScreen() {
        #expect(DeckScrollStep.distance(visibleHeight: 900) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: 1117) == 372)
        #expect(DeckScrollStep.distance(visibleHeight: 1440) == 480)
    }

    @Test("Unknown or odd heights fall back, and steps stay within 120–600 pt")
    func fallbackAndClamp() {
        #expect(DeckScrollStep.distance(visibleHeight: nil) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: 0) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: -50) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: .nan) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: .infinity) == 300)
        #expect(DeckScrollStep.distance(visibleHeight: 200) == 120)
        #expect(DeckScrollStep.distance(visibleHeight: 5000) == 600)
    }

    @Test("Scroll up sends a negative wire delta, Scroll down a positive one")
    func labelledDirection() {
        // The Mac posts wheel1 = -dy × 3; a positive wheel reveals content above.
        let up = DeckScrollStep.wireDelta(direction: .up, distance: 300)
        let down = DeckScrollStep.wireDelta(direction: .down, distance: 300)
        #expect(up == -100)
        #expect(down == 100)
        #expect(RemoteInputValidation.wheelUnits(forScrollDelta: up) == 300)
        #expect(RemoteInputValidation.wheelUnits(forScrollDelta: down) == -300)
    }

    @Test("A press is begin, changed…, end and adds up to the full step")
    func pressChunks() {
        for direction in DeckScrollDirection.allCases {
            let chunks = DeckScrollStep.chunks(direction: direction, visibleHeight: 900)
            #expect(chunks.count == DeckScrollStep.chunkCount + 1)
            #expect(chunks.first?.phase == .begin)
            #expect(chunks.last?.phase == .end)
            #expect(chunks.last?.dy == 0)
            #expect(chunks.dropFirst().dropLast().allSatisfy { $0.phase == .changed })
            let total = chunks.reduce(Float(0)) { $0 + $1.dy }
            let expected = DeckScrollStep.wireDelta(direction: direction, distance: 300)
            #expect(abs(total - expected) < 0.001)
            // Every movement points the labelled way.
            #expect(chunks.dropLast().allSatisfy { direction == .up ? $0.dy < 0 : $0.dy > 0 })
            // Delays climb and the press ends before the next repeat.
            #expect(zip(chunks, chunks.dropFirst()).allSatisfy { $0.delay < $1.delay })
            #expect((chunks.last?.delay ?? 1) < DeckScrollStep.repeatInterval)
        }
    }

    @Test("Holding repeats: first after 0.4 s, then every 0.12 s")
    func repeatSchedule() {
        #expect(DeckScrollStep.pressTime(index: 0) == 0)
        #expect(DeckScrollStep.pressTime(index: 1) == 0.4)
        #expect(abs(DeckScrollStep.pressTime(index: 2) - 0.52) < 1e-9)
        #expect(abs(DeckScrollStep.pressTime(index: 5) - 0.88) < 1e-9)
        #expect(DeckScrollStep.delayAfterPress(index: 0) == 0.4)
        #expect(abs(DeckScrollStep.delayAfterPress(index: 1) - 0.12) < 1e-9)
        #expect(abs(DeckScrollStep.delayAfterPress(index: 7) - 0.12) < 1e-9)
    }

    @Test("Presses fired so far while held")
    func pressCount() {
        #expect(DeckScrollStep.pressCount(heldFor: 0) == 1)
        #expect(DeckScrollStep.pressCount(heldFor: 0.39) == 1)
        #expect(DeckScrollStep.pressCount(heldFor: 0.4) == 2)
        #expect(DeckScrollStep.pressCount(heldFor: 0.51) == 2)
        #expect(DeckScrollStep.pressCount(heldFor: 0.52) == 3)
        #expect(DeckScrollStep.pressCount(heldFor: 1.0) == 7)
        #expect(DeckScrollStep.pressCount(heldFor: .nan) == 1)
        for index in 0..<20 {
            #expect(DeckScrollStep.pressCount(heldFor: DeckScrollStep.pressTime(index: index)) == index + 1)
        }
    }
}
