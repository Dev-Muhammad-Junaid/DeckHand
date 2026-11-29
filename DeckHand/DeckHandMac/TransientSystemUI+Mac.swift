//
//  TransientSystemUI+Mac.swift
//  DeckHandMac
//
//  Owner testing build 31, bug 3: Universal Control, Control Center,
//  Notification Center, Spotlight, the Dock (Mission Control, Launchpad)
//  and the screenshot UI take the front for a moment. They never become
//  the target: the Mac keeps reporting them (remotes pause live sync on
//  them, Core `FrontAppTarget`), but its own text sync, focus loupe and
//  dialog chips keep the last real app and hold until it is back.
//
//  Identified by bundle ID, and by the executable's name and the display
//  name (Core `TransientSystemUI.identify`). Nothing here activates,
//  blocks or delays any process: Universal Control keeps working.
//

import AppKit

extension NSRunningApplication {
    /// The transient system UI this process is, if any.
    var transientSystemUI: TransientSystemUI? {
        TransientSystemUI.identify(
            bundleID: bundleIdentifier,
            names: [executableURL?.lastPathComponent, localizedName]
        )
    }
}
