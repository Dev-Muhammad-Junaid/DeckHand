//
//  FocusTextObserver.swift
//  DeckHandMac
//
//  Live text sync, Phase 1 (protocol 17, `RD-live-sync-and-caret.md` §1.1):
//  the Accessibility half. It watches the front app's focused text field
//  with an `AXObserver` and reads it as text for `FocusTextSync`.
//
//  - One `AXObserver` per front-app pid, re-created when another app
//    activates (`NSWorkspace.didActivateApplicationNotification`). On the
//    app element: `kAXFocusedUIElementChangedNotification`. On the focused
//    element: `kAXValueChangedNotification`,
//    `kAXSelectedTextChangedNotification`,
//    `kAXUIElementDestroyedNotification`; moved when the focus moves.
//  - Everything runs on one dedicated thread with its own run loop (the
//    observer's source is added there): never the main actor, never the
//    Swift concurrency pool, whose threads mustn't block on another
//    process. Every element gets a 0.1 s messaging timeout, so a hung app
//    costs this thread 0.1 s a call and nothing else.
//  - Callbacks only note the change; Core's `TextSyncPacer` turns a burst
//    into at most 30 reads a second (leading edge, one trailing) and
//    `onChange` asks `FocusTextSync` to read.
//  - The geometry poll in `FocusTracker` stays: nothing notifies when a
//    field's window moves, and it doubles as a safety net for missed
//    notifications (`FocusTextSync.pollTick`).
//
//  Privacy (`TextSyncPolicy.readability` and `SecureFieldPolicy`, checked
//  before any value is read): nothing while the Mac is locked, nothing
//  under secure event input (`IsSecureEventInputEnabled`, TN2150), never a
//  password field, the lock screen, an auth prompt (`SecurityAgent`,
//  Touch ID sheets) or a System Settings text input (build 31 bug 1), web
//  or Electron content (`AXWebArea` ancestors, Electron apps) only for
//  apps on the allow list (protocol 18, Phase 2; the web path is in
//  `FocusTextObserver+Web.swift`), never a terminal. Text is read as a
//  window of ≤ 1 000 UTF-16 units with `AXStringForRange`, never `AXValue`
//  of a long field.
//
//  Writing: only the selection (`kAXSelectedTextRangeAttribute`, where
//  settable). The replacement is **typed** by `TypingQueue`; `AXValue` is
//  never set.
//

import AppKit
import ApplicationServices
import Carbon
import Foundation

final class FocusTextObserver: @unchecked Sendable {
    /// The app in front.
    struct Front: Sendable, Equatable {
        let pid: pid_t
        let name: String?
        let bundleID: String?
        /// The app bundles Electron (or is a known Electron app).
        var isElectron = false
    }

    /// One reading of the focused field.
    struct Reading: Sendable {
        /// The process and element, hashed; `nil` without a field.
        let elementKey: UInt64?
        let reading: TextRevisionTracker.Reading
        /// The app reported its selection. When it didn't, `reading`'s
        /// selection is a stand-in (the end) for the iPad's caret, and the
        /// Mac never moves the caret with arrow keys from it (build 29
        /// bug 9: never type at a guessed position).
        var selectionKnown = true
    }

    static let messagingTimeout: Float = 0.1
    private static let maxAncestors = 40
    /// `AXValue` is read only for fields up to this long; longer ones by
    /// range (`RD` §5, huge fields).
    static let maxValueRead = 20_000

    /// Called on the observer's thread, paced to 30 a second.
    var onChange: (@Sendable () -> Void)?

    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private let ready = DispatchSemaphore(value: 0)

    // Confined to the thread.
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var observedElement: AXUIElement?
    private var pacer = TextSyncPacer()
    private var lastElement: AXUIElement?
    private var lastElementInWeb = false
    private var activationToken: NSObjectProtocol?
    /// b37: what start and stop do (Core's `TextSyncObserverPlan`). Build
    /// 36 added the activation observer back only with a new thread, so
    /// from the second Live session on it was gone. Main thread only.
    private var plan = TextSyncObserverPlan()
    /// The last web reading's whole text (markers path), keyed by element:
    /// `span` answers from it, since `AXStringForRange` doesn't work on a
    /// `contenteditable`. Forgotten on stop. Never logged.
    var lastWebText: (element: AXUIElement, start: Int, units: [UInt16])?

    init() {}

    // MARK: Life

    /// Starts the thread (once), watches app activations (again after
    /// every stop, b37) and follows the front app.
    func start(front: Front?) {
        for step in plan.start() {
            switch step {
            case .startThread:
                let thread = Thread { [weak self] in
                    guard let self else { return }
                    self.runLoop = CFRunLoopGetCurrent()
                    // A source keeps the run loop alive with nothing observed.
                    var context = CFRunLoopSourceContext()
                    let keepAlive = CFRunLoopSourceCreate(nil, 0, &context)
                    CFRunLoopAddSource(CFRunLoopGetCurrent(), keepAlive, .defaultMode)
                    self.ready.signal()
                    CFRunLoopRun()
                }
                thread.name = "com.widgetsflow.pixelhand.focus-text"
                thread.qualityOfService = .userInitiated
                self.thread = thread
                thread.start()
                ready.wait()
            case .registerActivation:
                activationToken = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didActivateApplicationNotification,
                    object: nil,
                    queue: nil
                ) { [weak self] note in
                    guard let self else { return }
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    // Universal Control, Spotlight…: keep observing the last
                    // real app (build 31, bug 3).
                    guard app?.transientSystemUI == nil else { return }
                    let front = app.map {
                        Front(pid: $0.processIdentifier, name: $0.localizedName, bundleID: $0.bundleIdentifier,
                              isElectron: WebTextPolicy.isElectron(bundleID: $0.bundleIdentifier, bundlesElectronFramework: ManualAccessibility.bundlesElectron(bundlePath: $0.bundleURL?.path)))
                    }
                    self.perform { self.follow(front) }
                }
            case .followFront:
                perform { [weak self] in self?.follow(front) }
            case .unregisterActivation, .tearDown:
                break
            }
        }
    }

    /// Stops observing (the last remote stopped wanting text). The thread
    /// stays for the next start.
    func stop() {
        for step in plan.stop() {
            switch step {
            case .unregisterActivation:
                if let activationToken {
                    NSWorkspace.shared.notificationCenter.removeObserver(activationToken)
                    self.activationToken = nil
                }
            case .tearDown:
                perform { [weak self] in
                    self?.tearDown()
                    self?.pacer.reset()
                    self?.lastElement = nil
                    self?.lastWebText = nil
                }
            case .startThread, .registerActivation, .followFront:
                break
            }
        }
    }

    // MARK: Work on the thread

    /// Runs `block` on the observer's thread.
    func perform(_ block: @escaping @Sendable () -> Void) {
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue, block)
        CFRunLoopWakeUp(runLoop)
    }

    private func onThread<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { (continuation: CheckedContinuation<T, Never>) in
            guard runLoop != nil else {
                continuation.resume(returning: work())
                return
            }
            perform { continuation.resume(returning: work()) }
        }
    }

    /// One reading of the focused field. `previousStart` keeps the window
    /// still while the caret stays clear of its edges.
    /// `allowList` (protocol 18): web and Electron text is read only for
    /// the apps it allows.
    func read(front: Front?, lock: MacLockState, previousStart: Int?, allowList: WebTextAllowList) async -> Reading {
        await onThread { [self] in self.look(front: front, lock: lock, previousStart: previousStart, allowList: allowList) }
    }

    /// `length` units of the field from `start`, as UTF-16.
    func span(_ range: PixelHandCore.TextRange) async -> [UInt16]? {
        await onThread { [self] in
            guard let element = self.focusedElement() else { return nil }
            if let web = self.lastWebText, CFEqual(web.element, element) {
                // A web field read by text markers: from that reading.
                let lower = range.start - web.start
                let upper = range.end - web.start
                guard lower >= 0, upper <= web.units.count, lower <= upper else { return nil }
                return Array(web.units[lower..<upper])
            }
            return Self.string(element, range: range).map { Array($0.utf16) }
        }
    }

    /// Sets the field's selection through Accessibility. Returns whether
    /// it took, by reading it back; no read-back is not a yes. The caller
    /// confirms with a fresh `read` either way (`TextSelectionPlacement`).
    func select(_ range: PixelHandCore.TextRange) async -> Bool {
        await onThread { [self] in
            guard let element = self.focusedElement() else { return false }
            var cfRange = CFRange(location: range.start, length: range.length)
            guard let value = AXValueCreate(.cfRange, &cfRange) else { return false }
            guard AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success else { return false }
            guard let now = Self.range(element, kAXSelectedTextRangeAttribute) else { return false }
            return now.location == range.start && now.length == range.length
        }
    }

    /// Whether any app has secure event input on (a password prompt,
    /// `sudo` in Terminal): nothing is read and edits are refused.
    static func secureInputEnabled() -> Bool {
        IsSecureEventInputEnabled()
    }

    /// The process that owns `element`: its bundle ID and executable name
    /// (`SecurityAgent`, `loginwindow`, a Settings pane extension).
    /// `NSRunningApplication` may be used from any thread.
    static func owner(of element: AXUIElement) -> (bundleID: String?, name: String?)? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else { return nil }
        let app = NSRunningApplication(processIdentifier: pid)
        return (app?.bundleIdentifier, app?.executableURL?.lastPathComponent)
    }

    /// A field's labels for `SecureFieldPolicy` (description, title,
    /// placeholder, identifier, help). Never `AXValue`.
    static func labels(of element: AXUIElement) -> [String] {
        ["AXDescription", "AXTitle", "AXPlaceholderValue", "AXIdentifier", "AXHelp"]
            .compactMap { stringValue(element, $0) }
            .filter { !$0.isEmpty }
    }

    // MARK: Observer

    private func follow(_ front: Front?) {
        // No front app known (or transient system UI in front, build 31
        // bug 3): keep what is observed.
        guard let front, front.pid != observedPID else { return }
        tearDown()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let me = Unmanaged<FocusTextObserver>.fromOpaque(refcon).takeUnretainedValue()
            me.noted(notification as String)
        }
        guard AXObserverCreate(front.pid, callback, &created) == .success, let created else {
            DeckHandLog.context.info("Focus text: no observer for pid \(front.pid, privacy: .public)")
            return
        }
        observer = created
        observedPID = front.pid
        let app = AXUIElementCreateApplication(front.pid)
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(created, app, kAXFocusedUIElementChangedNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(created), .defaultMode)
        watchFocusedElement()
        noted(kAXFocusedUIElementChangedNotification)
    }

    private func tearDown() {
        if let observer {
            if let observedElement { removeElementNotifications(observer, observedElement) }
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        observedPID = nil
        observedElement = nil
    }

    /// Moves the element notifications to the element that has focus now.
    private func watchFocusedElement() {
        guard let observer else { return }
        let focused = focusedElement()
        if let observedElement, let focused, CFEqual(observedElement, focused) { return }
        if let observedElement { removeElementNotifications(observer, observedElement) }
        observedElement = focused
        guard let focused else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXValueChangedNotification, kAXSelectedTextChangedNotification, kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(observer, focused, name as CFString, refcon)
        }
    }

    private func removeElementNotifications(_ observer: AXObserver, _ element: AXUIElement) {
        for name in [kAXValueChangedNotification, kAXSelectedTextChangedNotification, kAXUIElementDestroyedNotification] {
            AXObserverRemoveNotification(observer, element, name as CFString)
        }
    }

    /// A notification (on the thread): only note it; the pacer decides
    /// when to read.
    private func noted(_ name: String) {
        if name == kAXFocusedUIElementChangedNotification || name == kAXUIElementDestroyedNotification {
            if name == kAXUIElementDestroyedNotification { observedElement = nil }
            watchFocusedElement()
        }
        let now = CFAbsoluteTimeGetCurrent()
        switch pacer.note(now: now) {
        case .sendNow:
            onChange?()
        case let .sendAt(at):
            let timer = CFRunLoopTimerCreateWithHandler(nil, at, 0, 0, 0) { [weak self] _ in
                guard let self, self.pacer.fire(now: CFAbsoluteTimeGetCurrent()) else { return }
                self.onChange?()
            }
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .defaultMode)
        case .wait:
            break
        }
    }

    // MARK: One look

    private func look(front: Front?, lock: MacLockState, previousStart: Int?, allowList: WebTextAllowList) -> Reading {
        func unreadable(_ reason: TextReadability, key: UInt64? = nil) -> Reading {
            Self.unreadable(reason, key: key)
        }
        // Locked or secure input: no Accessibility at all.
        if lock.isLocked { return unreadable(.locked) }
        if Self.secureInputEnabled() { return unreadable(.secure) }

        // Protocol 18: is this app's web text allowed? An allowed Electron
        // app needs its tree built (while Live is open; released when
        // text sync stops or the app is removed from the list).
        let webText = allowList.permission(for: front?.bundleID)
        let isElectron = front?.isElectron ?? false
        if isElectron, webText == .allowed, let front {
            ManualAccessibility.shared.claim(.liveText, pid: front.pid, bundleID: front.bundleID)
        }

        let element = focusedElement()
        let role = element.flatMap { Self.stringValue($0, kAXRoleAttribute) }
        let subrole = element.flatMap { Self.stringValue($0, kAXSubroleAttribute) }
        let key = element.map { Self.key($0, pid: front?.pid ?? 0) }
        // Build 31 bug 1: who owns the field (a SecurityAgent sheet, a
        // System Settings pane extension, `loginwindow`), its role
        // description and labels. Names only, never the value.
        let owner = element.flatMap { Self.owner(of: $0) }
        let roleDescription = element.flatMap { Self.stringValue($0, "AXRoleDescription") }
        let labels = element.map { Self.labels(of: $0) } ?? []
        // Secure input may have come on since the check above.
        let secureNow = Self.secureInputEnabled()
        // Role, subrole, owner, labels and web ancestry first: a password
        // or web field's value is never asked for, nor a web field's of an
        // app that isn't allowed.
        let inWeb = element.map(isInWebContent) ?? false
        let webEditable = (inWeb || isElectron) && webText == .allowed && (element.map(Self.isWebEditable) ?? false)
        let preliminary = TextSyncPolicy.readability(
            lock: lock, secureInput: secureNow, hasFocus: element != nil, axRole: role, axSubrole: subrole,
            inWebContent: inWeb, appName: front?.name, bundleID: front?.bundleID,
            characterCount: nil, hasInsertionPointLine: true,
            ownerBundleID: owner?.bundleID, ownerName: owner?.name, axRoleDescription: roleDescription, labels: labels,
            webText: webText, isElectron: isElectron, isEditable: webEditable
        )
        guard preliminary == .yes, let element else { return unreadable(preliminary, key: key) }
        if inWeb || isElectron || FocusReading.role(axRole: role, axSubrole: subrole) == .webArea {
            // Allowed web or Electron text (`FocusTextObserver+Web.swift`).
            let reading = lookWeb(element, key: key, role: role, engine: WebTextPolicy.engine(isElectron: isElectron), previousStart: previousStart)
            // Secure input may have come on while it read: drop it all.
            return Self.secureInputEnabled() ? unreadable(.secure, key: key) : reading
        }
        lastWebText = nil

        let count = Self.int(element, kAXNumberOfCharactersAttribute)
        let hasLine = Self.int(element, kAXInsertionPointLineNumberAttribute) != nil
        let readable = TextSyncPolicy.readability(
            lock: lock, secureInput: Self.secureInputEnabled(), hasFocus: true, axRole: role, axSubrole: subrole,
            inWebContent: false, appName: front?.name, bundleID: front?.bundleID,
            characterCount: count, hasInsertionPointLine: hasLine,
            ownerBundleID: owner?.bundleID, ownerName: owner?.name, axRoleDescription: roleDescription, labels: labels
        )
        guard readable == .yes else { return unreadable(readable, key: key) }

        let selected = Self.range(element, kAXSelectedTextRangeAttribute)
        let canSetSelection = Self.isSettable(element, kAXSelectedTextRangeAttribute)
        let canEdit = Self.isSettable(element, kAXValueAttribute)
            && (Self.bool(element, kAXEnabledAttribute) ?? true)

        // The field's length, and its value only when that's short.
        var length = count
        var shortValue: String?
        if length == nil || (length ?? 0) <= Self.maxValueRead {
            if let value = Self.stringValue(element, kAXValueAttribute), value.utf16.count <= Self.maxValueRead {
                shortValue = value
                length = value.utf16.count
            }
        }
        guard let length else { return unreadable(.noField, key: key) }
        let selection = selected.map { PixelHandCore.TextRange(start: $0.location, length: $0.length) } ?? .caret(length)
        let windowRange = TextSyncPolicy.window(fieldLength: length, selection: selection, previousStart: previousStart)
        let units: [UInt16]
        if let shortValue {
            let all = Array(shortValue.utf16)
            units = Array(all[min(windowRange.start, all.count)..<min(windowRange.end, all.count)])
        } else if let text = Self.string(element, range: windowRange) {
            units = Array(text.utf16)
        } else {
            return unreadable(.noField, key: key)
        }
        let aligned = TextUnits.aligned(units, start: windowRange.start)
        let window = TextWindow(start: aligned.start, value: String(decoding: aligned.units, as: UTF16.self))
        return Reading(elementKey: key, reading: .init(
            readable: .yes,
            window: window,
            length: length,
            selection: selection,
            canSetSelection: canSetSelection,
            canEdit: canEdit
        ), selectionKnown: selected != nil)
    }

    static func unreadable(_ reason: TextReadability, key: UInt64? = nil) -> Reading {
        Reading(elementKey: key, reading: .init(readable: reason, window: nil, length: 0, selection: .caret(0), canSetSelection: false, canEdit: false), selectionKnown: false)
    }

    private func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, Self.messagingTimeout)
        var element = Self.element(systemWide, kAXFocusedUIElementAttribute)
        if element == nil, let pid = observedPID {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
            element = Self.element(app, kAXFocusedUIElementAttribute)
        }
        if let element { AXUIElementSetMessagingTimeout(element, Self.messagingTimeout) }
        return element
    }

    /// Whether `element` sits inside an `AXWebArea` (cached per element).
    private func isInWebContent(_ element: AXUIElement) -> Bool {
        if let lastElement, CFEqual(lastElement, element) { return lastElementInWeb }
        var current: AXUIElement? = element
        var inWeb = false
        for _ in 0..<Self.maxAncestors {
            guard let node = current else { break }
            AXUIElementSetMessagingTimeout(node, Self.messagingTimeout)
            if Self.stringValue(node, kAXRoleAttribute) == "AXWebArea" {
                inWeb = true
                break
            }
            current = Self.element(node, kAXParentAttribute)
        }
        lastElement = element
        lastElementInWeb = inWeb
        return inWeb
    }

    static func key(_ element: AXUIElement, pid: pid_t) -> UInt64 {
        (UInt64(UInt32(bitPattern: pid)) << 32) ^ UInt64(CFHash(element))
    }


    // MARK: AX helpers

    static func string(_ element: AXUIElement, range: PixelHandCore.TextRange) -> String? {
        var cfRange = CFRange(location: range.start, length: range.length)
        guard let value = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var out: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, value, &out) == .success else { return nil }
        return out as? String
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }

    static func stringValue(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }

    static func int(_ element: AXUIElement, _ attribute: String) -> Int? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return (ref as? NSNumber)?.intValue
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return (ref as? NSNumber)?.boolValue
    }

    static func isSettable(_ element: AXUIElement, _ attribute: String) -> Bool {
        var settable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success else { return false }
        return settable.boolValue
    }

    static func range(_ element: AXUIElement, _ attribute: String) -> CFRange? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return nil }
        let value = ref as! AXValue
        guard AXValueGetType(value) == .cfRange else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value, .cfRange, &range), range.location >= 0, range.length >= 0 else { return nil }
        return range
    }
}
