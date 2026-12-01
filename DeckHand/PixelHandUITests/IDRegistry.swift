//
//  IDRegistry.swift
//  PixelHandUITests
//
//  The accessibility ID areas (DA-045). Every identifier is
//  `ph.<area>.<name>`, with one area per surface. Some older areas drifted
//  (`ph.mac` vs `ph.macs`, `ph.action` vs `ph.actions`, `ph.apps` vs
//  `ph.appSearch`, `ph.inspector` vs `ph.deck.keyInspector`); they stay as
//  they are, because the tests query them. New IDs use the area listed for
//  their surface here, and never a new area for a surface that has one.
//

import Foundation

enum IDRegistry {
    /// Area → the surface it belongs to. New controls take the area of the
    /// surface they're on.
    static let areas: [String: String] = [
        "ph.header": "the shell header (Screen, capture, More)",
        "ph.tab": "the surface tabs and the iPhone rail's Ask",
        "ph.rail": "the iPhone rail's other circles",
        "ph.column": "the iPad's right column (collapse, Deck/Ask)",
        "ph.edge": "the canvas edge handles",
        "ph.sidebar": "the Macs sidebar",
        "ph.strip": "the context strip",
        "ph.dock": "the app dock and its menu",
        "ph.appSearch": "the dock's app search (`ph.apps` is the shortcuts sheet's, kept)",
        "ph.apps": "the app shortcuts sheet",
        "ph.trackpad": "the Pointer surface and its menu (`ph.trackpad.menu.*`)",
        "ph.type": "the Type panel, the loupe and web text",
        "ph.mirror": "the Screen surface and its picker",
        "ph.capture": "capture: chrome, dock, annotate",
        "ph.deck": "the Deck: Now, pages (`ph.deck.page.*`), keys (`ph.deck.key.*`)",
        "ph.inspector": "the key inspector (kept; `ph.deck.keyInspector` is the sheet)",
        "ph.action": "the Action editor (kept)",
        "ph.actions": "the Action library and suggestions",
        "ph.askme": "Ask-me prompts while an Action runs",
        "ph.ask": "Ask: field, plan, steps",
        "ph.palette": "the ⌘K palette",
        "ph.send": "Send",
        "ph.inbox": "the Inbox",
        "ph.transfer": "the Send header button",
        "ph.macs": "My Macs (iOS)",
        "ph.connect": "the connect screen",
        "ph.pairing": "pairing (code, QR)",
        "ph.authorization": "the approval overlay",
        "ph.onboarding": "onboarding",
        "ph.settings": "Settings",
        "ph.paywall": "the paywall",
        "ph.share": "the share extension",
        "ph.mac": "the Mac app's menu bar panel and windows",
    ]

    /// Whether `identifier` is in a registered area.
    static func isRegistered(_ identifier: String) -> Bool {
        areas.keys.contains { identifier == $0 || identifier.hasPrefix($0 + ".") }
    }
}
