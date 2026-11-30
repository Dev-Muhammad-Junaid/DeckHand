//
//  LoupePointerGlue.swift
//  DeckHandMac
//
//  Live sync phase 3: the Accessibility and Core Graphics reads and the
//  pointer warp `LoupePointerService` needs (`LANE-live-sync-loupe.md`).
//  Public API only. Every Accessibility call has a 0.1 s timeout, so a
//  hung app costs a tap at most that.
//

import AppKit
import ApplicationServices
import CoreGraphics

@MainActor
enum LoupePointerGlue {
    private static let axTimeout: Float = 0.1

    /// The display's bounds in global top-left points (`CGDisplayBounds`),
    /// or `nil` when no active display has that id.
    static func displayBounds(_ displayID: UInt32) -> DisplayBounds? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        let capacity = count
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(capacity))
        guard CGGetActiveDisplayList(capacity, &ids, &count) == .success,
              ids.prefix(Int(count)).contains(displayID) else { return nil }
        let b = CGDisplayBounds(displayID)
        guard b.width > 0, b.height > 0 else { return nil }
        return DisplayBounds(x: Double(b.minX), y: Double(b.minY), width: Double(b.width), height: Double(b.height))
    }

    /// The front app's focused window (else its main window), in global
    /// top-left points: Accessibility's `AXPosition` / `AXSize` use the
    /// same space as `CGEvent` locations.
    static func focusedWindowFrame() -> DisplayBounds? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, axTimeout)
        let window = copyElement(element, kAXFocusedWindowAttribute) ?? copyElement(element, kAXMainWindowAttribute)
        guard let window else { return nil }
        AXUIElementSetMessagingTimeout(window, axTimeout)
        guard let origin = copyPoint(window, kAXPositionAttribute),
              let size = copySize(window, kAXSizeAttribute),
              size.width > 0, size.height > 0 else { return nil }
        return DisplayBounds(x: Double(origin.x), y: Double(origin.y), width: Double(size.width), height: Double(size.height))
    }

    /// The focused element is a password field (`AXSecureTextField`). Any
    /// failure to read it counts as not secure here; secure event input
    /// (checked separately) covers the password fields that hide from
    /// Accessibility.
    static func focusedFieldIsSecure() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, axTimeout)
        guard let focused = copyElement(system, kAXFocusedUIElementAttribute) else { return false }
        AXUIElementSetMessagingTimeout(focused, axTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSubroleAttribute as CFString, &value) == .success,
              let subrole = value as? String else { return false }
        return subrole == (kAXSecureTextFieldSubrole as String)
    }

    static func doubleClickInterval() -> TimeInterval {
        NSEvent.doubleClickInterval
    }

    /// Puts the pointer at `point` without an event (no hover, no drag),
    /// and keeps the mouse and the pointer associated so the next real
    /// movement starts from there.
    static func warpPointer(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // MARK: - Accessibility helpers

    private static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func copyPoint(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func copySize(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }
}
