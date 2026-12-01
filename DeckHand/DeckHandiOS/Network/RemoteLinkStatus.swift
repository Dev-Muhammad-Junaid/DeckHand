//
//  RemoteLinkStatus.swift
//  DeckHandiOS
//
//  The live session's link, for views that don't hold the session model
//  (Settings › Connection and Diagnostics). `ControlSessionModel+Network`
//  writes it; `nil` when no session is running.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class RemoteLinkStatus {
    static let shared = RemoteLinkStatus()
    var current: LinkKind?
    /// S15: the mirror runs at "away" quality (VPN or a slow link).
    var isAway = false
}
