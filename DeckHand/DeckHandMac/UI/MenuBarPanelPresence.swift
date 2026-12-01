//
//  MenuBarPanelPresence.swift
//  DeckHandMac – UI
//
//  Whether the menu-bar panel is on screen, and the panel's clocks
//  (perf lane, Mac idle CPU).
//
//  The panel is an `NSPopover` around one `NSHostingController` kept for
//  the app's life, so its SwiftUI views stay alive while it is closed. Its
//  `Timer.publish` clocks (the lock state every second, the permissions
//  every 2 s, the pairing code's countdown every second) kept firing with
//  the panel closed, each tick redrawing an off-screen panel, and the
//  views built a new timer on every redraw. These clocks tick only while
//  the panel is shown, start with an immediate tick when it opens, and
//  are one shared publisher per interval.
//

import AppKit
import Combine
import Foundation

@MainActor
final class MenuBarPanelPresence: ObservableObject {
    static let shared = MenuBarPanelPresence()

    @Published private(set) var isShown = false

    private var tickers: [TimeInterval: AnyPublisher<Date, Never>] = [:]

    private init() {}

    /// The popover opened or closed (`DeckHandAppDelegate`).
    func setShown(_ shown: Bool) {
        guard shown != isShown else { return }
        isShown = shown
    }

    /// Ticks every `interval` seconds while the panel is shown, and once
    /// as it opens. Nothing while it is closed.
    func ticks(every interval: TimeInterval) -> AnyPublisher<Date, Never> {
        if let ticker = tickers[interval] { return ticker }
        let ticker = $isShown
            .removeDuplicates()
            .map { shown -> AnyPublisher<Date, Never> in
                guard shown else { return Empty().eraseToAnyPublisher() }
                return Timer.publish(every: interval, on: .main, in: .common)
                    .autoconnect()
                    .prepend(Date())
                    .eraseToAnyPublisher()
            }
            .switchToLatest()
            .share()
            .eraseToAnyPublisher()
        tickers[interval] = ticker
        return ticker
    }
}
