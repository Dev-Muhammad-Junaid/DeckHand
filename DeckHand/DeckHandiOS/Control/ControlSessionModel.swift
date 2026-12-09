//
//  ControlSessionModel.swift
//  DeckHandiOS
//
//  Everything about one connection to a Mac that `ControlView` used to keep
//  in `@State`: the sender, the single inbound message loop, the liveness
//  heartbeat, the approval resync poll, what the Mac reports (permissions,
//  apps, frontmost app, dialog context) and the live mirror. Captures are
//  in `CaptureCoordinator`.
//
//  `ControlView` owns one in `@State` and runs it from `.task`, so the loop
//  and the heartbeat end when the view goes away, exactly as before.
//

import LoomKit
import Observation
import SwiftUI

extension Notification.Name {
    /// Broadcast when the Mac replies to a menu-shortcut import request.
    /// userInfo keys: `bundleID` (String), `added` (Int), `total` (Int).
    static let appMenuShortcutsImported = Notification.Name("DeckHand.appMenuShortcutsImported")
}

@MainActor
@Observable
final class ControlSessionModel {
    /// The Mac's connection. `nil` only in the App Store screenshot demo
    /// (Debug builds, `StoreDemoLaunch`), which never calls
    /// `run(settings:)`; the few paths a person can reach from the UI
    /// without a message from the Mac use this and skip the send.
    @ObservationIgnored let loomConnection: LoomConnectionHandle?
    /// The connection, for the paths that only run inside
    /// `run(settings:)` or after a message from the Mac.
    var connection: LoomConnectionHandle { loomConnection! }
    @ObservationIgnored let onAuthStatusChanged: (String) -> Void

    private(set) var sender: TrackpadSender?
    let capture = CaptureCoordinator()

    // Bidirectional state
    private(set) var activeAppName: String?
    private(set) var activeBundleID: String?
    private(set) var installedApps: [InstalledAppInfo] = []
    /// Bundle IDs of apps currently running on the Mac, in Cmd+Tab order
    /// (most-recently-activated first). Pushed by `RunningAppMonitor`.
    private(set) var runningBundleIDs: [String] = []
    /// Latest accessibility-derived context snapshot from the Mac. When a
    /// modal dialog is visible on the frontmost app this carries its
    /// buttons; the Quick Actions bar swaps its contextual segment to
    /// surface them.
    private(set) var uiContext: UIContextSnapshot = .none

    // MARK: Mirror
    // Live mirror (WID-403), binary stream, local cursor (S3), display
    // picker and stats (S6). Logic in ControlSessionModel+Mirror.swift;
    // frames arrive on the mirror's own stream (MirrorStreamReceiver), not
    // through the message loop below. Setters are internal so that
    // extension can write them.

    /// Stream width the mirror's current on-screen size asks for, before the
    /// sharpness preference gets a say. Kept so a settings change can
    /// re-derive the effective width without waiting for another pinch.
    var mirrorNaturalWidth = 640
    /// Whether the user has the floating mirror thumbnail enabled. Drives
    /// start/stop on the wire and the overlay's visibility.
    var isMirrorActive = false
    /// Latest decoded mirror frame. Replaced wholesale per frame; only one
    /// is ever retained.
    var mirrorImage: UIImage?
    /// Display the current stream is pointed at. `nil` until the host says.
    var selectedMirrorDisplayID: UInt32?
    /// Displays the Mac can mirror, from `mirror.displayList`.
    var mirrorDisplays: [DisplayInfo] = []
    /// Where the Mac's pointer is (S3). Only the cursor layer reads it, so
    /// 60 updates a second don't redraw the rest of the mirror.
    var mirrorCursor: MirrorCursorState?
    /// The display the pointer is on. Changes rarely, so the badge reads
    /// this instead of `mirrorCursor`.
    var mirrorCursorDisplayID: UInt32?
    /// The image for `mirrorCursor.shapeID`, once it has arrived.
    var mirrorCursorSprite: MirrorCursorSprite?
    @ObservationIgnored var mirrorCursorShapes = MirrorCursorShapeCache<UIImage>()
    /// Follow-cursor timing (MirrorDisplayFollower).
    @ObservationIgnored var mirrorFollower = MirrorDisplayFollower()
    /// The latest stats from each end (S6), for the HUD.
    var mirrorHostStats: MirrorHostStats?
    var mirrorClientStats: MirrorClientStats?
    @ObservationIgnored let mirrorStatsBox = MirrorClientStatsBox()
    /// The settings the mirror was started with (frame rate, sharpness,
    /// Follow cursor). Set by `run(settings:)`.
    @ObservationIgnored weak var mirrorSettings: DeckHandSettings?
    /// HEVC video (S5): the layer frames are decoded into, whether it (not
    /// `mirrorImage`) is showing, and the picture size from the parameter
    /// sets.
    @ObservationIgnored let mirrorVideoRenderer = MirrorVideoRenderer()
    /// The Type panel's loupe (OT-12): a second layer fed the same HEVC
    /// frames while it shows, cropped by its view to the Mac's focused
    /// field. A display layer can only be in one place, so the loupe can't
    /// share the mirror pane's.
    @ObservationIgnored let mirrorLoupeRenderer = MirrorVideoRenderer()
    /// The loupe is on screen: feed `mirrorLoupeRenderer`.
    @ObservationIgnored var mirrorLoupeActive = false
    var mirrorShowsVideo = false
    var mirrorVideoSize: CGSize?
    /// Decides what to decode and when to ask for a key frame or JPEG.
    @ObservationIgnored var mirrorWatchdog = MirrorVideoWatchdog(now: 0)
    /// HEVC gave up in this session; the mirror asks for JPEG from now on.
    @ObservationIgnored var mirrorHEVCFellBack = false
    @ObservationIgnored var mirrorLastRequestedCodec: MirrorCodec?
    /// S14: the window the mirror asked for and the one the Mac shows.
    var mirrorWindowSelection = MirrorWindowSelection()
    /// The latest cursor update's "over the mirrored display / window".
    var mirrorCursorInsideMirror: Bool?
    /// A passing notice over the mirror (a mirrored window ended and the
    /// mirror went back to its display), and the task that clears it.
    var mirrorNotice: String?
    @ObservationIgnored var mirrorNoticeTask: Task<Void, Never>?
    /// S17: plays the Mac's sound (own stream, MirrorAudioReceiver). Logic
    /// in ControlSessionModel+Audio.swift.
    @ObservationIgnored let mirrorAudio = MirrorAudioPlayer()
    /// UX-041: Picture in Picture (its controller and layer), the frames it
    /// shows (pointer drawn in), its state, and whether the system would
    /// start it now. Logic in Mirror/ControlSessionModel+PiP.swift.
    @ObservationIgnored let mirrorPiP = MirrorPiPController()
    @ObservationIgnored let mirrorPiPCompositor = MirrorPiPCompositor()
    var mirrorPiPState = MirrorPiPState()
    var mirrorPiPPossible = false
    /// The app is in the background (the inline layer can't decode there).
    @ObservationIgnored var mirrorAppInBackground = false
    /// Perf lane: the Mac's mirror was stopped because the app is in the
    /// background without PiP (`MirrorBackgroundPause`); it starts again
    /// in front.
    @ObservationIgnored var mirrorPausedInBackground = false
    @ObservationIgnored var mirrorBackgroundPauseTask: Task<Void, Never>?

    // MARK: Pairing
    // Approval status, the resync poll, pairing codes and "Forget" (S4).
    // Logic in ControlSessionModel+Pairing.swift (pairing lane).

    /// `true` once a decisive `authorizationStatus` has arrived from the
    /// host. Stops the resync poll.
    @ObservationIgnored var hasReceivedAuthStatus = false
    /// Last status received — keeps a "denied" verdict from being stomped
    /// by a liveness timeout.
    @ObservationIgnored var lastAuthStatus = "pending"
    /// The Mac as its handshake proved it; `nil` until read (or if Loom
    /// couldn't verify it).
    @ObservationIgnored var pairingMac: TrustCandidate?
    /// Whether the Mac said this device is paired during this session, so
    /// a later "not paired" reads as the Mac forgetting it.
    @ObservationIgnored var pairedThisSession = false
    @ObservationIgnored var pairingTasks: [Task<Void, Never>] = []
    @ObservationIgnored var pairingSessionToken: UUID?

    // MARK: Network
    // Heartbeat, keep-alive tick, background pause and the link judgement.
    // Logic in ControlSessionModel+Network.swift (network lane).

    /// The link this session runs over as shown to the user ("Wired" over
    /// a USB cable). Set only by ControlSessionModel+Network.swift.
    var link: LinkKind = .unknown
    /// In front or not, this side's link and the Mac's report.
    @ObservationIgnored var keepAlive = KeepAliveGate()
    /// The current connection's liveness clock, made in `startNetwork`.
    @ObservationIgnored var livenessClock: LivenessClock?
    @ObservationIgnored var pingSeq: UInt64 = 0
    @ObservationIgnored var networkTasks: [Task<Void, Never>] = []
    @ObservationIgnored var lifecycleObservers: [NSObjectProtocol] = []
    /// S15: ping/pong round trips and the "away" mirror policy (VPN or a
    /// long round trip lowers the mirror request).
    @ObservationIgnored var roundTrips = RoundTripEstimator()
    var awayQuality = AwayQualityPolicy()
    /// The codec last actually sent in `mirror.start` (after the away policy).
    @ObservationIgnored var awaySentMirrorCodec: MirrorCodec?

    // ── Host capabilities ───────────────────────────────────────────
    /// What the Mac can actually execute right now, as reported by the
    /// host on session start and refreshed periodically. `nil` = not yet
    /// reported. Drives the warning banner so "nothing happens" always
    /// has a visible reason.
    private(set) var hostAccessibilityGranted: Bool?
    private(set) var hostScreenRecordingGranted: Bool?

    // MARK: Mac system
    // Pushed by the Mac (protocol 3). Logic: ControlSessionModel+MacSystem.swift.

    /// Whether the Mac is locked; most requests are refused while it is.
    var macLockState: MacLockState = .unlocked
    /// The Mac's displays, Spaces and pointer display. `nil` until the Mac
    /// sends it. The Mirror lane builds the display picker, desktop dots
    /// and cursor badge on it.
    var displayLayout: DisplayLayout?
    /// The Mac's focused text field (OT-12, the Type panel's loupe), while
    /// this remote watches it (`TrackpadSender.watchFocus(true)`). `nil`
    /// until the Mac sends one; the last value stays after watching stops.
    var focusedField: FocusedFieldSnapshot?
    /// Live text sync (protocol 17): the Type panel's Live field shows the
    /// Mac's focused field while it's open (`setLiveTextWanted`).
    let liveText = LiveTextSync()
    /// The Live field is open and on screen: watch the focus with text.
    /// Build 38: follows `liveTextGate`, which keeps it through a short
    /// gap (the panel leaving the screen and coming straight back).
    @ObservationIgnored var liveTextWanted = false
    /// Build 38 (`test29`): Live leaving the screen takes effect only
    /// after `LiveTextWatchGate.releaseDelay` with nothing wanting it.
    @ObservationIgnored var liveTextGate = LiveTextWatchGate()
    /// Runs the gate's pending release.
    @ObservationIgnored var liveTextReleaseTask: Task<Void, Never>?
    /// `watchFocus` messages go out one after another, in the order they
    /// were asked for (separate tasks could overtake: "on" before "off").
    @ObservationIgnored var focusWatchChain: Task<Void, Never>?
    /// The app this remote targets, kept while Universal Control or other
    /// transient system UI is in front, and whether sync waits meanwhile
    /// (build 31, bug 3; Core `FrontAppTarget`).
    private(set) var frontAppTarget = FrontAppTarget()

    // MARK: iOS interaction
    // Clipboard sync (S10). Logic: ControlSessionModel+Input.swift.

    /// What came from the Mac's clipboard and the last Paste to Mac.
    let clipboard = RemoteClipboard()
    /// Read for Share Clipboard when the Mac's text arrives.
    @ObservationIgnored weak var interactionSettings: DeckHandSettings?

    init(connection: LoomConnectionHandle?, onAuthStatusChanged: @escaping (String) -> Void) {
        self.loomConnection = connection
        self.onAuthStatusChanged = onAuthStatusChanged
    }

    // MARK: - Session lifetime

    /// The body of `ControlView`'s `.task`: returns when the Mac's message
    /// stream ends, and is cancelled with the view.
    func run(settings: DeckHandSettings) async {
        let s = TrackpadSender(handle: connection)
        sender = s
        mirrorSettings = settings
        capture.sender = s
        liveText.sender = s
        // The panel's Live field (or the loupe) asked before the session
        // ran: ask the Mac now.
        if liveTextWanted || mirrorLoupeActive { updateFocusWatch() }
        await s.setSendRate(hz: settings.inputSendRate.rawValue)
        // Load cached app list for instant display
        if let cached = Self.loadCachedAppList() {
            installedApps = cached
        }
        // Then request fresh list from Mac
        Task { await s.requestAppList() }

        // ── Pairing: approval resync poll, Mac identity, QR invite ──
        // See ControlSessionModel+Pairing.swift.
        startPairing(sender: s)
        defer { stopPairing() }

        // ── Network: heartbeat, keep-alive tick, link ──────────
        // See ControlSessionModel+Network.swift. Structured with this
        // .task: everything stops when the view goes away.
        let liveness = startNetwork(sender: s)
        defer { stopNetwork() }

        // The mirror's binary stream has its own reader, and its stats go
        // back to the Mac once a second while the mirror runs.
        let mirror = Task { [weak self] in await self?.runMirrorReceiver() }
        let mirrorStats = Task { [weak self] in await self?.runMirrorStatsLoop() }
        defer {
            mirror.cancel()
            mirrorStats.cancel()
        }

        // Clipboard sync on/off to the Mac (ControlSessionModel+Input.swift).
        let interaction = Task { [weak self] in await self?.runInteraction(sender: s, settings: settings) }
        defer { interaction.cancel() }

        // Transfers to and from this Mac (Sharing lane, ControlSessionModel+Transfer.swift).
        let transfers = Task { [weak self] in await self?.runTransfers() }
        defer { transfers.cancel() }

        // Single consolidated message loop — no competing consumers
        await listenForHostMessages(liveness: liveness)
    }

    #if DEBUG
    private func messageTypeName(_ m: ControlMessage) -> String {
        // "domain.case", for example "apps.activeAppUpdate".
        let parts = String(describing: m).split(separator: "(")
        let caseName = parts.count > 1 ? parts[1].split(separator: ".").last.map(String.init) ?? "?" : "?"
        return "\(m.domain.rawValue).\(caseName)"
    }
    #endif

    // MARK: - Single Message Listener
    //
    // All messages from the Mac come through here. Splitting this loop
    // across multiple views causes AsyncSequence racing where messages get
    // silently consumed by the wrong listener.

    private func listenForHostMessages(liveness: LivenessClock) async {
        for await data in connection.messages {
            // Anything from the Mac proves it's alive, so a pong stuck
            // behind mirror frames can't read as a dead host.
            liveness.noteInbound()
            let message: ControlMessage
            do {
                message = try ControlMessageCoding.decode(data)
            } catch {
                DeckHandLog.connection.error("Dropped an undecodable message from the Mac (\(data.count, privacy: .public) B): \(String(describing: error), privacy: .public)")
                continue
            }
            #if DEBUG
            if case .diagnostics = message {} else {
                print("DeckHandiOS: 📥 \(data.count)B \(messageTypeName(message))")
            }
            #endif
            // Feature flags and receipts only concern the sender actor; no
            // UI state changes, so they skip the UI handling below.
            switch message {
            case let .session(.pong(seq)):
                liveness.noteHeartbeat()
                notePong(seq: seq)
                continue
            case let .deck(.receipt(requestID, outcome)):
                await sender?.receivedReceipt(requestID: requestID, outcome: outcome)
                continue
            case let .session(.hostStatus(status)):
                await sender?.setHostSendsReceipts(status.supports(.commandReceipts))
            default:
                break
            }
            handleOnMain(message)
        }

        // Say which side ended it: if the heartbeat didn't give up, the
        // stream ended because the Mac closed the connection.
        if liveness.gaveUp {
            DeckHandLog.connection.info("Host message stream ended after the iPad gave up (see the heartbeat line above)")
        } else {
            let since = Date().timeIntervalSince(liveness.snapshot.lastInboundAt)
            DeckHandLog.connection.info("Host message stream ended: the Mac closed the connection (MAC GAVE UP, quit or revoked; last message \(since, format: .fixed(precision: 1), privacy: .public)s ago)")
        }

        // No stream-end inference here. Liveness is decided by exactly one
        // mechanism — the ping/pong heartbeat above — which can't misfire
        // on view replacement (it's a structured child of the view's
        // .task) and detects every real death within seconds, including
        // abrupt host kills the transport never notices. ContentRootView's
        // events loop still handles explicit `.disconnected` events.
    }

    /// UI state changes for one inbound message.
    private func handleOnMain(_ message: ControlMessage) {
        switch message {
        case let .session(.link(kind)):
            applyHostLink(kind)

        case let .session(.remoteHosts(hosts)):
            applyRemoteHosts(hosts)

        case let .session(.hostStatus(hostStatus)):
            withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
                hostAccessibilityGranted = hostStatus.accessibility
                hostScreenRecordingGranted = hostStatus.screenRecording
            }

        case let .pairing(.authorizationStatus(state)):
            handleAuthorizationStatus(state)

        case let .pairing(.codeResult(result)):
            handleCodeResult(result)

        case let .pairing(.refused(reason)):
            handleRefused(reason)

        case let .pairing(.pairedStatus(paired)):
            handlePairedStatus(paired)

        case let .apps(.activeAppUpdate(name, bundleID)):
            // Pixel Hand's own menu-bar panel (VQ-063), Universal Control
            // and other transient system UI (build 31, bug 3) aren't apps
            // to drive: keep the one that was in front. Transient UI also
            // pauses live sync until a real app is back.
            if case let .adopt(app) = frontAppTarget.frontAppChanged(name: name, bundleID: bundleID) {
                withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
                    activeAppName = app.name
                    activeBundleID = app.bundleID
                }
                TypingTarget.shared.frontApp = app.name
                TypingTarget.shared.frontBundleID = app.bundleID
            }
            frontAppPauseChanged()

        case let .capture(.screenshotData(requestID, data)):
            capture.handleScreenshotData(requestID: requestID, data: data)

        case let .mirror(.error(message, fallbackDisplayID)):
            handleMirrorError(message, fallbackDisplayID: fallbackDisplayID)

        case let .capture(.screenshotError(requestID, message)):
            // Build 19: a locked Mac reads as locked, whatever it sent.
            capture.handleScreenshotError(
                requestID: requestID,
                message: macLockState.isLocked ? LockPolicy.lockedErrorMessage : message
            )

        case let .capture(.windowListResponse(requestID, windows)):
            capture.handleWindowList(requestID: requestID, windows: windows)

        case let .apps(.appListResponse(apps)):
            withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
                installedApps = apps
            }
            // Cache to disk for instant display on next connect
            Self.cacheAppList(apps)

        case let .apps(.runningAppsUpdate(ids)):
            withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
                runningBundleIDs = ids
            }

        case let .apps(.uiContextUpdate(snapshot)):
            #if DEBUG
            switch snapshot {
            case .none:
                print("DeckHandiOS: 📥 uiContextUpdate .none")
            case .dialog(let ctx):
                print("DeckHandiOS: 📥 uiContextUpdate dialog title='\(ctx.title ?? "")' buttons=\(ctx.buttons.map(\.title))")
            case .textField(let ctx):
                print("DeckHandiOS: 📥 uiContextUpdate textField kind=\(ctx.kind.rawValue)")
            }
            #endif
            withAnimation(PixelHandMotion.forSystem(PixelHandMotion.spring)) {
                uiContext = snapshot
            }

        case let .system(m):
            handleSystemMessage(m)

        case let .mirror(.displayList(displays, selectedDisplayID, window)):
            handleMirrorDisplayList(displays, selected: selectedDisplayID, window: window)

        case let .mirror(.audioError(message)):
            handleMirrorAudioError(message)

        case let .diagnostics(.mirrorStats(stats)):
            mirrorHostStats = stats

        case let .sharing(m):
            handleSharingMessage(m)

        case let .deck(.appMenuShortcutsResponse(bundleID, shortcuts)):
            // A reply the deck's suggestions asked for isn't imported (UX-021).
            if DeckSuggestionsModel.shared.claim(bundleID: bundleID, shortcuts: shortcuts) { break }
            // Filtered through the shelves (08-Deck-Rethink §1): Mac keys
            // to the Mac page, the rest ranked onto the app page or More.
            let appName = installedApps.first { $0.bundleID == bundleID }?.displayName
            let result = ShortcutStore.shared.importBindings(shortcuts, for: bundleID, appName: appName)
            NotificationCenter.default.post(
                name: .appMenuShortcutsImported,
                object: nil,
                userInfo: [
                    "bundleID": bundleID,
                    "added": result.total,
                    "toApp": result.toApp,
                    "toMore": result.toMore,
                    "toMac": result.toMac,
                    "total": shortcuts.count
                ]
            )

        default:
            break
        }
    }
}

// MARK: - App List Caching

extension ControlSessionModel {
    private nonisolated static var appListCacheURL: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        return caches.appendingPathComponent("deckhand_installed_apps.json")
    }

    nonisolated static func cacheAppList(_ apps: [InstalledAppInfo]) {
        Task.detached(priority: .utility) {
            if let data = try? JSONEncoder().encode(apps) {
                try? data.write(to: appListCacheURL, options: .atomic)
            }
        }
    }

    nonisolated static func loadCachedAppList() -> [InstalledAppInfo]? {
        guard let data = try? Data(contentsOf: appListCacheURL),
              let apps = try? JSONDecoder().decode([InstalledAppInfo].self, from: data) else {
            return nil
        }
        return apps
    }
}

#if DEBUG
// MARK: - App Store screenshot demo

extension ControlSessionModel {
    /// The App Store screenshot demo (`StoreDemoLaunch`, Debug builds only):
    /// what a connected Mac would have reported, with no Mac. Here, beside
    /// the `private(set)` state it fills. Starts a sender that drops every
    /// message, so the shell shows its surfaces.
    func applyStoreDemo(
        apps: [InstalledAppInfo],
        front: InstalledAppInfo,
        running: [String],
        display: DisplayInfo,
        picture: UIImage?
    ) {
        if sender == nil {
            let s = TrackpadSender(handle: nil)
            sender = s
            capture.sender = s
            liveText.sender = s
        }
        installedApps = apps
        runningBundleIDs = running
        if case let .adopt(app) = frontAppTarget.frontAppChanged(name: front.displayName, bundleID: front.bundleID) {
            activeAppName = app.name
            activeBundleID = app.bundleID
            TypingTarget.shared.frontApp = app.name
            TypingTarget.shared.frontBundleID = app.bundleID
        }
        hostAccessibilityGranted = true
        hostScreenRecordingGranted = true
        link = .wifi
        mirrorDisplays = [display]
        selectedMirrorDisplayID = display.displayID
        mirrorImage = picture
        isMirrorActive = picture != nil
        // The pointer over the picture (drawn as the pixel pointer, as
        // before a shape arrives).
        mirrorCursor = MirrorCursorState(x: 0.57, y: 0.41, shapeID: 0, displayID: display.displayID, isOnMirroredDisplay: true, isHidden: false)
        mirrorCursorDisplayID = display.displayID
    }
}
#endif
