//
//  NowHabitStore.swift
//  DeckHandiOS – Deck
//
//  What the Now page learns and keeps (`08-Deck-Rethink.md` §7): the habit
//  log (`HabitLog`: the app opened after each front app, keys by hour of
//  day), the keys pinned to Now (`NowPins`), and the "Learn from what I
//  use" switch (Settings › Deck).
//
//  Privacy: all of it lives in this device's own defaults. Never in the
//  deck document (the share extension and widgets read it), never synced
//  to the Mac, never logged or put in diagnostics; `HabitLog` prints sizes
//  only. With learning off nothing is recorded, here or in the Deck's
//  usage ranking (`ShortcutStore.recordPress`).
//

import Combine
import Foundation
import PixelHandCore

@MainActor
final class NowHabitStore: ObservableObject {
    static let shared: NowHabitStore = {
        #if DEBUG
        // The store screenshot demo keeps its own habits (StoreDemoLaunch).
        if StoreDemoLaunch.isActive { return NowHabitStore(defaults: StoreDemoLaunch.defaults) }
        #endif
        return NowHabitStore()
    }()

    static let habitsKey = "nowHabits.v1"
    private static let pinsKey = "nowPins.v1"
    private static let learnsKey = "nowLearnsHabits"

    /// "Learn from what I use" (on by default).
    @Published var learns: Bool {
        didSet {
            guard learns != oldValue else { return }
            defaults.set(learns, forKey: Self.learnsKey)
        }
    }

    /// The keys pinned to Now, each in its slot.
    @Published private(set) var pins: NowPins

    /// Bumped when the log is cleared, so the Now page re-plans.
    @Published private(set) var generation = 0

    private let defaults: UserDefaults
    private var habits: HabitLog
    private var saveTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        learns = defaults.object(forKey: Self.learnsKey) as? Bool ?? true
        pins = NowPins.decode(defaults.data(forKey: Self.pinsKey))
        var loaded = HabitLog.decode(defaults.data(forKey: Self.habitsKey))
        loaded.prune(at: Date())
        habits = loaded
    }

    /// What the plan reads: the log, or `nil` while learning is off.
    var learnedHabits: HabitLog? {
        learns ? habits : nil
    }

    // MARK: - Record

    /// The Mac's front app changed.
    func frontAppChanged(from: String?, to: String?, at date: Date = Date()) {
        guard learns else { return }
        habits.recordSwitch(from: from, to: to, at: date)
        scheduleSave()
    }

    /// A key was pressed (on Now, a Deck page or the strip). `bundleID` is
    /// the app it works in, `nil` for keys that work anywhere.
    func recordPress(keyID: String, bundleID: String?, at date: Date = Date()) {
        guard learns else { return }
        habits.recordPress(keyID: keyID, bundleID: bundleID, at: date)
        scheduleSave()
    }

    // MARK: - Pins

    func pin(_ key: PixelHandCore.DeckKey, at slot: NowSlot) {
        var next = pins
        guard next.pin(key, at: slot) else { return }
        pins = next
        defaults.set(pins.encoded(), forKey: Self.pinsKey)
    }

    func unpin(at slot: NowSlot) {
        var next = pins
        next.unpin(at: slot)
        pins = next
        defaults.set(pins.encoded(), forKey: Self.pinsKey)
    }

    // MARK: - Clear

    /// "Clear what Pixel Hand learned": the habit log and the Deck's usage
    /// counts. Pins stay (the user chose them).
    func clearLearned() {
        saveTask?.cancel()
        habits.removeAll()
        defaults.removeObject(forKey: Self.habitsKey)
        ShortcutUsageStore.shared.removeAll()
        generation += 1
    }

    /// Presses come in bursts: write once they settle.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.defaults.set(self.habits.encoded(), forKey: Self.habitsKey)
        }
    }
}
