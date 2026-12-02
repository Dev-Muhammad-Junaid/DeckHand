//
//  TextSyncObserverPlan.swift
//  PixelHandCore
//
//  What the Mac's text observer (`FocusTextObserver`) does when live text
//  sync starts and stops (b37). Its thread and run loop live for the app's
//  life, but the app-activation observer that moves the `AXObserver` to
//  the new front app is removed on stop. Build 36's `start` added it back
//  only when it created the thread, so from the second Live session on
//  (every walk relaunches the remote) nothing moved the observer when the
//  front app changed: only the Mac's front-app report and the geometry
//  poll's safety net (4–8 reads a second) kept the text coming, and the
//  value notifications went on watching the old app.
//
//  The plan: start makes the thread if there is none, registers the
//  activation observer if it isn't registered (whatever became of the
//  thread), and follows the front app; stop unregisters it and forgets
//  what was observed. Starting twice registers once.
//

import Foundation

public struct TextSyncObserverPlan: Sendable, Hashable {
    /// What `start` or `stop` must do, in order.
    public enum Step: String, Sendable, Hashable, CaseIterable {
        /// Create the observer's thread and run loop.
        case startThread
        /// Add the app-activation observer.
        case registerActivation
        /// Remove the app-activation observer.
        case unregisterActivation
        /// Observe the front app (on the thread).
        case followFront
        /// Drop the `AXObserver`, the pacer and the cached element.
        case tearDown
    }

    public private(set) var threadRunning = false
    public private(set) var activationRegistered = false

    public init() {}

    /// Sync starts (the first remote wants text, the Mac unlocked, a real
    /// app came back to the front).
    public mutating func start() -> [Step] {
        var steps: [Step] = []
        if !threadRunning {
            threadRunning = true
            steps.append(.startThread)
        }
        if !activationRegistered {
            activationRegistered = true
            steps.append(.registerActivation)
        }
        steps.append(.followFront)
        return steps
    }

    /// The last remote stopped wanting text. The thread stays.
    public mutating func stop() -> [Step] {
        var steps: [Step] = []
        if activationRegistered {
            activationRegistered = false
            steps.append(.unregisterActivation)
        }
        steps.append(.tearDown)
        return steps
    }
}
