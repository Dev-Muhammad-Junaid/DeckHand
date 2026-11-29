//
//  DeckKeySpeechTests.swift
//  PixelHandCoreTests
//
//  Deck keys and context chips say which Mac they run on once 2+ Macs
//  are paired.
//

import Testing
@testable import PixelHandCore

@Suite("Deck key speech")
struct DeckKeySpeechTests {
    @Test("The Mac is named only with two or more paired Macs")
    func targetMac() {
        #expect(DeckKeySpeech.targetMacName(current: "Studio", pairedMacCount: 0) == nil)
        #expect(DeckKeySpeech.targetMacName(current: "Studio", pairedMacCount: 1) == nil)
        #expect(DeckKeySpeech.targetMacName(current: "Studio", pairedMacCount: 2) == "Studio")
        #expect(DeckKeySpeech.targetMacName(current: " Studio ", pairedMacCount: 3) == "Studio")
        #expect(DeckKeySpeech.targetMacName(current: nil, pairedMacCount: 2) == nil)
        #expect(DeckKeySpeech.targetMacName(current: "  ", pairedMacCount: 2) == nil)
    }

    @Test("The value reads the chord, then \"on <Mac>\"")
    func value() {
        #expect(DeckKeySpeech.value(chord: "⌘C", macName: "Studio") == "⌘C, on Studio")
        #expect(DeckKeySpeech.value(chord: nil, macName: "Studio") == "on Studio")
        #expect(DeckKeySpeech.value(chord: "", macName: "Studio") == "on Studio")
        #expect(DeckKeySpeech.value(chord: "⌘C", macName: nil) == "⌘C")
        #expect(DeckKeySpeech.value(chord: nil, macName: nil) == "")
        #expect(DeckKeySpeech.value(chord: "⌘C", macName: "") == "⌘C")
    }
}
