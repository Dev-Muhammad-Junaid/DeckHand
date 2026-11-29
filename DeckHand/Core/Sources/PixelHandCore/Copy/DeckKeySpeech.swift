//
//  DeckKeySpeech.swift
//  PixelHandCore – Copy
//
//  What VoiceOver reads as a deck key's or a context chip's value
//  (LANE-ux-polish follow-ups, approved 2026-11-30): the chord, then
//  "on <Mac>" once two or more Macs are paired, so it's clear which Mac
//  the key runs on. With one Mac the Mac's name is noise and is left out.
//

import Foundation

public enum DeckKeySpeech {
    /// The Mac to name in key values: the current Mac's name when two or
    /// more Macs are paired, else `nil`.
    public static func targetMacName(current: String?, pairedMacCount: Int) -> String? {
        guard pairedMacCount >= 2 else { return nil }
        guard let name = current?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    /// The spoken value: "⌘C, on Studio", "on Studio", "⌘C" or "".
    public static func value(chord: String?, macName: String?) -> String {
        var parts: [String] = []
        if let chord = chord?.trimmingCharacters(in: .whitespaces), !chord.isEmpty { parts.append(chord) }
        if let macName = macName?.trimmingCharacters(in: .whitespacesAndNewlines), !macName.isEmpty {
            parts.append("on \(macName)")
        }
        return parts.joined(separator: ", ")
    }
}
