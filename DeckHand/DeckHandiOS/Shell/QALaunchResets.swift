//
//  QALaunchResets.swift
//  DeckHandiOS – Shell
//
//  Launch arguments the UI walks pass to start from a known state. Each one
//  is off unless a walk sets it, so a person never hits these.
//
//    -qa.resetTypePanelPlace YES   forget every remembered Type panel place
//                                  and size (`TypePanelPlacement`), so the
//                                  panel opens at its default width. `test20`
//                                  needs room to make it narrower (build 33:
//                                  it opened at the 360 pt minimum left by an
//                                  earlier walk).
//

import Foundation
import PixelHandCore

enum QALaunchResets {
    static let resetTypePanelPlaceKey = "qa.resetTypePanelPlace"

    /// Applies the resets the launch asked for. Call once, at launch,
    /// before any view reads the stored state.
    static func apply(defaults: UserDefaults = .standard) {
        guard defaults.bool(forKey: resetTypePanelPlaceKey) else { return }
        let prefix = TypePanelPlacement.storageKey(arrangement: "", orientation: .portrait)
            .components(separatedBy: ".").prefix(3).joined(separator: ".") + "."
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
