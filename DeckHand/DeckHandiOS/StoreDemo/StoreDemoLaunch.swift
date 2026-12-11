//
//  StoreDemoLaunch.swift
//  DeckHandiOS – StoreDemo
//
//  The App Store screenshot demo's switch (`AppStore/Screenshots.md`).
//  With `PH_DEMO_STORE=1` in the launch environment of a **Debug** build
//  (an Xcode run or a UI test), the app shows the sample Mac "Studio" from
//  `StoreDemo` (Core) instead of looking for Macs: no Loom start, no
//  Bonjour, no Mac needed, and nothing private on screen.
//
//  Release builds compile only the `#else` branch: `isActive` is the
//  constant `false`, and every other demo file is `#if DEBUG` as a whole
//  (`StoreDemoTests` checks both). The storage below keeps the demo's deck
//  and Now habits apart from the real ones, so a demo run neither shows
//  nor changes them.
//
//  Launch arguments the capture tests add (Debug only, ignored otherwise):
//    -storeDemo.paywall YES   open the paywall at launch, on the free plan
//                             (the subscription review screenshot).
//    -storeDemo.screenTile NO hide the floating Screen tile (the mirror is
//                             off), for iPhone shots where it would cover
//                             the Deck's keys.
//

import Foundation
import PixelHandCore

enum StoreDemoLaunch {
    #if DEBUG
    static let isActive = StoreDemo.isEnabled(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)

    /// The paywall shot: the free plan, with the paywall open at launch.
    static var opensPaywall: Bool {
        isActive && UserDefaults.standard.bool(forKey: "storeDemo.paywall")
    }

    /// Whether the floating Screen tile shows (the mirror is on). On unless
    /// a shot passes `-storeDemo.screenTile NO`.
    static var showsScreenTile: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "storeDemo.screenTile") == nil || defaults.bool(forKey: "storeDemo.screenTile")
    }

    /// Pro is unlocked in the demo, except for the paywall shot.
    static var forcesPro: Bool {
        isActive && !opensPaywall
    }

    /// The demo's own defaults (Now habits, pins, the Deck's press counts).
    static let defaultsSuiteName = "pixelhand.storeDemo"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: defaultsSuiteName) ?? .standard
    }

    /// The demo's deck file, beside the real one's folder, never it.
    static var deckFileURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("StoreDemo", isDirectory: true)
            .appendingPathComponent("deck.json")
    }

    /// Writes the sample deck and a fresh week of habits. Call once at
    /// launch, before any store reads its data.
    @MainActor
    static func prepareStorage(now: Date = Date()) {
        guard isActive else { return }
        if let url = deckFileURL, let data = try? DeckMigration.encode(StoreDemo.deck) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        let store = defaults
        store.removePersistentDomain(forName: defaultsSuiteName)
        store.set(StoreDemo.habits(now: now).encoded(), forKey: NowHabitStore.habitsKey)
        store.set(StoreDemo.usage(now: now).encoded(), forKey: ShortcutUsageStore.defaultsKey)
    }
    #else
    static let isActive = false
    #endif
}
