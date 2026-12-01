//
//  FocusTextObserver+Web.swift
//  DeckHandMac
//
//  Live text sync, Phase 2 (protocol 18): reading an allowed app's web or
//  Electron field. `look` comes here only after `TextSyncPolicy` said
//  `.yes`: the Mac is unlocked, secure input is off, the field isn't a
//  password box (by role, subrole, owner, labels) and the app is on the
//  allow list. Chromium browsers never get here.
//
//  Two paths, the simplest that's reliable first
//  (`RD-live-sync-and-caret.md` §1.1, "Text markers vs
//  `AXSelectedTextRange`"):
//
//  1. **Control** (`<input>`, `<textarea>`, and Chromium's text fields):
//     `AXValue` and `AXSelectedTextRange`, as for a native field, when the
//     element is a text role and its value, length and selection agree.
//     Accessibility sets the selection where it says it can.
//  2. **Text markers** (`contenteditable`: Gmail's or Mail's body, Claude's
//     and Slack's composers, Notion): `AXTextMarkerRangeForUIElement` for
//     the field, `AXStringForTextMarkerRange` for its text,
//     `AXSelectedTextMarkerRange` for the selection (on the element, else
//     its web area), and `AXTextMarkerRangeForUnorderedTextMarkers` from
//     the field's start to the selection's ends for UTF-16 offsets. These
//     are attribute names VoiceOver uses, read through the public AX
//     calls: no private symbol, no `dlsym`. Fields longer than 20 000 units
//     are windowed to the caret's paragraph
//     (`AXParagraphTextMarkerRangeForTextMarker`, its offset by
//     `AXLengthForTextMarkerRange`) and typed at the caret.
//
//  Writing (`WebTextPolicy.writeAccess`): WebKit `contenteditable` moves
//  its caret with arrow keys from the marker caret, each step confirmed by
//  a fresh read (`TextSelectionPlacement`). Electron `contenteditable`, or
//  any field whose caret couldn't be read, is mirrored read-only and the
//  iPad types at the Mac's caret. `AXValue` is never set; a text-marker
//  selection is never set either.
//
//  Nothing here logs text: only sizes, through `TextSyncLog`.
//

import ApplicationServices
import Foundation

extension FocusTextObserver {
    /// A web element that takes typing: a text role, or a
    /// `contenteditable` (it is its own `AXEditableAncestor`, or has one).
    static func isWebEditable(_ element: AXUIElement) -> Bool {
        switch stringValue(element, kAXRoleAttribute) {
        case "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField":
            return true
        default:
            return self.element(element, "AXEditableAncestor") != nil
                || self.element(element, "AXHighestEditableAncestor") != nil
        }
    }

    /// One reading of an allowed web field (on the observer's thread).
    func lookWeb(_ element: AXUIElement, key: UInt64?, role: String?, engine: TextEngine, previousStart: Int?) -> Reading {
        let enabled = Self.bool(element, kAXEnabledAttribute) ?? true
        if let reading = controlReading(element, key: key, role: role, engine: engine, enabled: enabled, previousStart: previousStart) {
            return reading
        }
        if let reading = markerReading(element, key: key, engine: engine, enabled: enabled, previousStart: previousStart) {
            return reading
        }
        lastWebText = nil
        DeckHandLog.context.debug("Focus text: web field without readable text (\(engine.rawValue, privacy: .public))")
        return Self.unreadable(.noField, key: key)
    }

    // MARK: Control path

    private func controlReading(_ element: AXUIElement, key: UInt64?, role: String?, engine: TextEngine, enabled: Bool, previousStart: Int?) -> Reading? {
        switch FocusReading.role(axRole: role, axSubrole: nil) {
        case .textField, .textArea, .comboBox: break
        case .webArea, .other: return nil
        }
        guard let value = Self.stringValue(element, kAXValueAttribute), value.utf16.count <= Self.maxValueRead,
              let selected = Self.range(element, kAXSelectedTextRangeAttribute) else { return nil }
        let all = Array(value.utf16)
        // A contenteditable can claim a text role and give a partial
        // value; a value that disagrees with its own length or selection
        // goes to the markers.
        if let count = Self.int(element, kAXNumberOfCharactersAttribute), count != all.count { return nil }
        guard selected.location + selected.length <= all.count else { return nil }
        let selection = PixelHandCore.TextRange(start: selected.location, length: selected.length)
        let access = WebTextPolicy.writeAccess(
            engine: engine, path: .control,
            axSelectionSettable: Self.isSettable(element, kAXSelectedTextRangeAttribute),
            caretKnown: true,
            editable: enabled && Self.isSettable(element, kAXValueAttribute)
        )
        lastWebText = (element, 0, all)
        return window(all, start: 0, fieldLength: all.count, selection: selection, caretKnown: true,
                      access: access, engine: engine, key: key, previousStart: previousStart)
    }

    // MARK: Text markers

    private func markerReading(_ element: AXUIElement, key: UInt64?, engine: TextEngine, enabled: Bool, previousStart: Int?) -> Reading? {
        guard let field = Self.parameter(element, "AXTextMarkerRangeForUIElement", element),
              let fieldStart = Self.parameter(element, "AXStartTextMarkerForTextMarkerRange", field) else { return nil }
        let length = Self.markerLength(element, field)
        if let length, length > Self.maxValueRead {
            return paragraphReading(element, key: key, engine: engine, enabled: enabled, fieldStart: fieldStart, fieldLength: length, previousStart: previousStart)
        }
        guard let text = Self.markerString(element, field) else { return nil }
        let all = Array(text.utf16)
        guard all.count <= Self.maxValueRead else { return nil }
        let selection = selectedRange(element, fieldStart: fieldStart, text: all)
        let access = WebTextPolicy.writeAccess(
            engine: engine, path: .markers, axSelectionSettable: false,
            caretKnown: selection != nil, editable: enabled
        )
        lastWebText = (element, 0, all)
        return window(all, start: 0, fieldLength: all.count, selection: selection ?? .caret(all.count), caretKnown: selection != nil,
                      access: access, engine: engine, key: key, previousStart: previousStart)
    }

    /// The selection as UTF-16 offsets in `text` (the field from
    /// `fieldStart`), or `nil` when it can't be read or isn't inside.
    private func selectedRange(_ element: AXUIElement, fieldStart: CFTypeRef, text: [UInt16]) -> PixelHandCore.TextRange? {
        guard let selected = Self.selectedMarkerRange(element),
              let selStart = Self.parameter(element, "AXStartTextMarkerForTextMarkerRange", selected),
              let before = Self.parameter(element, "AXTextMarkerRangeForUnorderedTextMarkers", [fieldStart, selStart] as CFArray),
              let beforeText = Self.markerString(element, before),
              let selectedText = Self.markerString(element, selected) else { return nil }
        let start = beforeText.utf16.count
        let length = selectedText.utf16.count
        // "Unordered": a selection before the field would also give a
        // range. It counts only when the field's text really has the text
        // before it and the selected text at those offsets.
        guard start + length <= text.count,
              text[0..<start].elementsEqual(beforeText.utf16),
              text[start..<(start + length)].elementsEqual(selectedText.utf16) else { return nil }
        return PixelHandCore.TextRange(start: start, length: length)
    }

    /// A field over 20 000 units: the caret's paragraph, capped to the
    /// window, typed at the caret (offsets from `AXLengthForTextMarkerRange`
    /// are trusted less than a full read).
    private func paragraphReading(_ element: AXUIElement, key: UInt64?, engine: TextEngine, enabled: Bool, fieldStart: CFTypeRef, fieldLength: Int, previousStart: Int?) -> Reading? {
        guard let selected = Self.selectedMarkerRange(element),
              let selStart = Self.parameter(element, "AXStartTextMarkerForTextMarkerRange", selected),
              let paragraph = Self.parameter(element, "AXParagraphTextMarkerRangeForTextMarker", selStart),
              let paragraphStart = Self.parameter(element, "AXStartTextMarkerForTextMarkerRange", paragraph),
              let toParagraph = Self.parameter(element, "AXTextMarkerRangeForUnorderedTextMarkers", [fieldStart, paragraphStart] as CFArray),
              let offset = Self.markerLength(element, toParagraph),
              let toCaret = Self.parameter(element, "AXTextMarkerRangeForUnorderedTextMarkers", [fieldStart, selStart] as CFArray),
              let caret = Self.markerLength(element, toCaret),
              let text = Self.markerString(element, paragraph) else { return nil }
        var units = Array(text.utf16)
        var start = offset
        guard caret >= start, caret <= start + units.count, start + units.count <= fieldLength else { return nil }
        if units.count > TextSyncPolicy.windowLength {
            let cut = FocusReading.textWindow(count: units.count, selectionStart: caret - start, limit: TextSyncPolicy.windowLength)
            units = Array(units[cut.location..<(cut.location + cut.length)])
            start += cut.location
        }
        let aligned = TextUnits.aligned(units, start: start)
        lastWebText = (element, aligned.start, aligned.units)
        let windowValue = TextWindow(start: aligned.start, value: String(decoding: aligned.units, as: UTF16.self))
        let selection = PixelHandCore.TextRange.caret(min(max(caret, windowValue.start), windowValue.end))
        return Reading(elementKey: key, reading: .init(
            readable: .yes, window: windowValue, length: fieldLength, selection: selection,
            canSetSelection: false, canEdit: false, engine: engine
        ), selectionKnown: true)
    }

    // MARK: Shared

    private func window(_ all: [UInt16], start: Int, fieldLength: Int, selection: PixelHandCore.TextRange, caretKnown: Bool,
                        access: (canSetSelection: Bool, canEdit: Bool), engine: TextEngine, key: UInt64?, previousStart: Int?) -> Reading {
        let range = TextSyncPolicy.window(fieldLength: fieldLength, selection: selection, previousStart: previousStart)
        let lower = min(max(0, range.start - start), all.count)
        let upper = min(max(lower, range.end - start), all.count)
        let aligned = TextUnits.aligned(Array(all[lower..<upper]), start: start + lower)
        let window = TextWindow(start: aligned.start, value: String(decoding: aligned.units, as: UTF16.self))
        return Reading(elementKey: key, reading: .init(
            readable: .yes, window: window, length: fieldLength, selection: selection,
            canSetSelection: access.canSetSelection, canEdit: access.canEdit, engine: engine
        ), selectionKnown: caretKnown)
    }

    /// `AXSelectedTextMarkerRange` on the element, else on the nearest
    /// `AXWebArea` above it (WebKit and Chromium answer there).
    static func selectedMarkerRange(_ element: AXUIElement) -> CFTypeRef? {
        var current: AXUIElement? = element
        for _ in 0..<40 {
            guard let node = current else { return nil }
            AXUIElementSetMessagingTimeout(node, messagingTimeout)
            if let range = attribute(node, "AXSelectedTextMarkerRange") { return range }
            if stringValue(node, kAXRoleAttribute) == "AXWebArea" { return nil }
            current = self.element(node, kAXParentAttribute)
        }
        return nil
    }

    static func markerString(_ element: AXUIElement, _ range: CFTypeRef) -> String? {
        parameter(element, "AXStringForTextMarkerRange", range) as? String
    }

    static func markerLength(_ element: AXUIElement, _ range: CFTypeRef) -> Int? {
        (parameter(element, "AXLengthForTextMarkerRange", range) as? NSNumber)?.intValue
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var out: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &out) == .success else { return nil }
        return out
    }

    static func parameter(_ element: AXUIElement, _ name: String, _ value: CFTypeRef) -> CFTypeRef? {
        var out: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, value, &out) == .success else { return nil }
        return out
    }
}
