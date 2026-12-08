//
//  PeerPickerView.swift
//  DeckHandiOS
//

import Loom
import LoomKit
import SwiftUI
import UIKit

/// What this device calls itself in "Please update Pixel Hand on your …".
@MainActor
private var thisDeviceKind: String {
    UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
}

struct PeerPickerView: View {
    /// Set when Loom couldn't start: discovery isn't running, so the picker
    /// says so (with Retry) instead of "Looking for your Mac" forever.
    var startError: String? = nil
    var onRetryStart: () -> Void = {}
    let onConnected: (LoomConnectionHandle, String) -> Void

    @Environment(\.loomContext) private var loomContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @LoomQuery(.peers(sort: .name)) private var discoveredPeers: [LoomPeerSnapshot]
    /// Only Macs: other iPads and iPhones running Pixel Hand advertise the
    /// same service (build 19, `PeerRole`).
    private var peers: [LoomPeerSnapshot] { discoveredPeers.macsOnly }

    @State private var connecting: UUID?
    @State private var errorMessage: String?
    /// The one sheet on screen: Settings, or pairing (S4: type the code, or
    /// scan the Mac's QR code from there; this device connects to that Mac
    /// and sends the code once the Mac answers).
    @State private var sheet: PickerSheet?
    /// A sheet asked for while another was still closing: shown once that
    /// one is gone, so the tap isn't lost (VQ-020).
    @State private var queuedSheet: PickerSheet?
    @State private var isSheetClosing = false
    /// No Mac after 10 s: show the three checks (04 §7, VQ-069).
    @State private var showsChecks = false
    /// Bumped by Try again on the checks card, so the 10 s wait for them
    /// starts over (build 22: Try again joins a start still in flight, or
    /// refreshes discovery, and the card comes back if still no Mac).
    @State private var checksRound = 0
    /// The top of the scrolling column, relative to the scroll view: below
    /// zero once it scrolls under the Pair and Settings buttons (VQ-102).
    @State private var contentTop: CGFloat = 0
    /// The bottom of the Pair and Settings row, in global coordinates.
    @State private var topBarBottom: CGFloat = 0
    private let pairing = PairedMacsStore.shared

    private enum PickerSheet: String, Identifiable {
        case settings, pair
        var id: String { rawValue }
    }

    private enum Layout {
        /// Caps the content column so cards stay a readable width on a 13"
        /// iPad instead of stretching the full display.
        static let column: CGFloat = 520
    }

    var body: some View {
        ZStack {
            PixelHandTheme.brandBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Centred while the content is short, scrolls once there are
                // more Macs than fit. On an iPad the column is capped so the
                // cards don't stretch into letterboxes.
                GeometryReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            // Tracks how far the column has scrolled, for
                            // the top bar's backdrop (VQ-102).
                            Color.clear
                                .frame(height: 0)
                                .onGeometryChange(for: CGFloat.self) { geometry in
                                    geometry.frame(in: .named(Self.scrollSpace)).minY
                                } action: { top in
                                    contentTop = top
                                }
                            header(isShort: proxy.size.height < 520)
                            if let startError, peers.isEmpty {
                                startFailedState(startError)
                            } else if peers.isEmpty {
                                searchingState
                            } else {
                                peerList
                            }
                        }
                        .frame(maxWidth: Layout.column)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .center)
                    }
                    .scrollIndicators(.hidden)
                    .coordinateSpace(.named(Self.scrollSpace))
                }

                if let error = errorMessage {
                    errorBanner(error)
                }

                footer
            }

            // VQ-102: once the column scrolls under the Pair and Settings
            // buttons, the bar gets a scroll-edge backdrop (the picker's own
            // background, opaque to just under the buttons, then fading), so
            // the subtitle no longer runs under them at AX5.
            topBarBackdrop

            // Reachable before connecting: appearance, pointer feel and the
            // welcome tour are all worth changing without a Mac in range.
            settingsButton
        }
        .sheet(item: $sheet, onDismiss: {
            isSheetClosing = false
            if let next = queuedSheet {
                queuedSheet = nil
                sheet = next
            }
        }) { which in
            switch which {
            case .settings:
                SettingsView()
            case .pair:
                // VQ-100: no default by list order. Core picks the Mac that
                // asked, the only Mac, or the only paired or recently used
                // one; otherwise the sheet asks on a "Pair with" row.
                PairingCodeEntryView(
                    macName: "your Mac",
                    choices: pairTargets,
                    askingDeviceID: pairing.askingMacDeviceID
                )
            }
        }
        .onChange(of: sheet) { old, new in
            if old != nil, new == nil { isSheetClosing = true }
        }
        .task(id: "\(peers.isEmpty)-\(checksRound)") {
            showsChecks = false
            guard peers.isEmpty, startError == nil else { return }
            try? await Task.sleep(for: .seconds(LANFallbackPlan.checksDelay))
            guard !Task.isCancelled else { return }
            withAnimation(PixelHandMotion.panelFade(reduceMotion: reduceMotion)) { showsChecks = true }
        }
        .task(id: "\(peers.isEmpty)-\(checksRound)") {
            // VQ-069: while Bonjour is quiet, look again on a schedule. Each
            // refresh restarts the browse and probes the paired Macs' saved
            // VPN hosts and last LAN addresses (`LastLANStore`); a paired
            // Mac that answers appears here and dials pinned to its key.
            for gap in LANFallbackPlan.refreshGaps {
                guard LANFallbackPlan.shouldRefresh(peersListed: !peers.isEmpty, discoveryRunning: startError == nil) else { return }
                try? await Task.sleep(for: .seconds(gap))
                guard !Task.isCancelled, peers.isEmpty else { return }
                DeckHandLog.connection.info("📡 No Mac listed yet; refreshing discovery and probing saved addresses")
                await loomContext.refreshPeers()
            }
        }
        // The picker is a branded surface, not a system one: it stays dark
        // regardless of the appearance preference, the same way the icon does.
        .foregroundStyle(.white)
        .pixelOnNavy()
        .preferredColorScheme(.dark)
    }

    private var settingsButton: some View {
        VStack {
            HStack(spacing: PixelHandTheme.Space.sm) {
                Spacer()
                // Labelled, not a bare glyph (07 §5.6, VQ-007).
                Button { present(.pair) } label: {
                    HStack(spacing: PixelHandTheme.Space.sm) {
                        // VG-052 (build 37): an add glyph, not a lock that
                        // reads as "locked".
                        PHGlyph(glyph: PixelGlyphs.add, pitch: CGFloat(PixelPitch.chip), stepsWithType: true)
                        Text("Pair")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(PixelHandTheme.ink)
                    .padding(.horizontal, PixelHandTheme.Space.lg)
                    .frame(height: PixelHandTheme.ControlHeight.standard)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .phGlass(in: Capsule(), interactive: true)
                .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.standard / 2)
                .accessibilityLabel("Pair with a code")
                .accessibilityIdentifier("ph.connect.pair")
                GlassCircleButton(glyph: PixelGlyphs.settings, label: "Settings") {
                    present(.settings)
                }
                .accessibilityIdentifier("ph.connect.settings")
            }
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.frame(in: .global).maxY
            } action: { bottom in
                topBarBottom = bottom
            }
            Spacer()
        }
        .padding(.horizontal, PixelHandTheme.Space.lg)
        .padding(.top, PixelHandTheme.Space.sm)
    }

    private static let scrollSpace = "ph.picker.scroll"

    /// The picker's background, masked to the top bar: drawn full screen so
    /// its gradients line up with the background under it exactly.
    private var topBarBackdrop: some View {
        let showsBackdrop = PickerTopBarPlan.showsBackdrop(contentTop: Double(contentTop))
        return PixelHandTheme.brandBackground()
            .ignoresSafeArea()
            .mask(alignment: .top) {
                VStack(spacing: 0) {
                    Rectangle()
                        .frame(height: CGFloat(PickerTopBarPlan.opaqueBottom(buttonRowBottom: Double(topBarBottom))))
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: CGFloat(PickerTopBarPlan.fadeHeight))
                    Spacer(minLength: 0)
                }
                .ignoresSafeArea()
            }
            .opacity(showsBackdrop ? 1 : 0)
            .phAnimation(PixelHandMotion.quick, value: showsBackdrop)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Header

    /// The mark, a Geist title and one line. Shrinks on short screens
    /// (landscape) so the first Mac is visible without scrolling.
    @ViewBuilder
    private func header(isShort: Bool) -> some View {
        let layout = isShort
            ? AnyLayout(HStackLayout(spacing: PixelHandTheme.Space.lg))
            : AnyLayout(VStackLayout(spacing: PixelHandTheme.Space.xl))
        layout {
            DeckHandMark(size: isShort ? 64 : 112)

            VStack(alignment: isShort ? .leading : .center, spacing: PixelHandTheme.Space.sm) {
                Text(headerTitle)
                    .phText(.displayLarge)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text(headerSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.66))
                    // VQ-084: wraps at AX3 instead of "Pick the Mac to contr…".
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(isShort ? .leading : .center)
            .contentTransition(.opacity)
        }
        .padding(.horizontal, PixelHandTheme.Space.xl)
        // Clears the glass buttons in the top corner.
        .padding(.top, isShort ? 56 : 64)
        .padding(.bottom, isShort ? PixelHandTheme.Space.xl : 40)
    }

    private var headerTitle: String {
        if !peers.isEmpty { return "Choose a Mac" }
        return startError == nil ? "Looking for your Macs" : "Can’t look for Macs"
    }

    private var headerSubtitle: String {
        if !peers.isEmpty { return "Pick the Mac to control. It needs Pixel Hand open." }
        return startError == nil
            ? "Open Pixel Hand on your Mac. Both need the same Wi-Fi or a cable."
            : "The network connection didn’t start."
    }

    // MARK: - Peers

    private var peerList: some View {
        // The user's own iCloud Macs first (stable within each group thanks
        // to the query's name sort) — they're the ones that connect without
        // an approval prompt.
        let orderedPeers = peers.sorted {
            ($0.isSameICloudDevice ? 0 : 1, $0.name) < ($1.isSameICloudDevice ? 0 : 1, $1.name)
        }

        return VStack(spacing: PixelHandTheme.Space.md) {
            ForEach(orderedPeers, id: \.id) { peer in
                // VQ-101: the launch reconnect (and a switcher dial) shows
                // on its card too, not just the tapped one.
                let busy = connecting ?? MacSwitcher.shared.connectingDeviceID
                PeerCard(
                    peer: peer,
                    isPaired: pairing.isPaired(deviceID: peer.deviceID),
                    isConnecting: busy == peer.deviceID,
                    isDimmed: busy != nil && busy != peer.deviceID
                ) {
                    connectTo(peer)
                }
                .freeMacBadge(deviceID: peer.deviceID) // Store lane
                // Glyph rule: rows fade in, never rise from the bottom;
                // Reduce Motion is instant.
                .transition(.opacity)
                .phPanelFade(value: orderedPeers.count)
            }
        }
        .padding(.horizontal, PixelHandTheme.Space.lg)
    }

    private var searchingState: some View {
        VStack(spacing: PixelHandTheme.Space.lg) {
            DotScan()
            HStack(spacing: PixelHandTheme.Space.sm) {
                // Unlit: searching isn't something the person must act on
                // (amber means "needs you", VQ-044).
                StatusPixel(state: .off)
                DotMatrixText("SEARCHING", pitch: 1.6, label: "Searching")
                    .foregroundStyle(PixelHandTheme.Brand.phosphor)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Searching for Macs")
            .accessibilityIdentifier("ph.connect.searching")
            if showsChecks {
                checks
                    .transition(.opacity)
            }
        }
        .padding(.top, PixelHandTheme.Space.md)
    }

    /// After 10 s with no Mac: the three things to check, and Try again
    /// (04 §5.4 and §7, VQ-069).
    private var checks: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.md) {
            Text("Can’t find your Mac?")
                .font(.headline)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            checkRow("Your Mac and this \(thisDeviceKind) are on the same Wi-Fi, or joined by a cable.")
            checkRow("Pixel Hand is open on the Mac (its hand is in the menu bar).")
            checkRow("Local Network is on for Pixel Hand in Settings › Privacy & Security.")
            HStack(spacing: PixelHandTheme.Space.md) {
                Button("Try again") {
                    showsChecks = false
                    checksRound += 1
                    onRetryStart()
                }
                .buttonStyle(.ph(.primary, size: .regular))
                .accessibilityIdentifier("ph.connect.tryAgain")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.ph(.secondary, size: .regular))
            }
            .padding(.top, PixelHandTheme.Space.xs)
        }
        .padding(PixelHandTheme.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                .fill(PixelHandTheme.Brand.screenGradient)
        )
        .padding(.horizontal, PixelHandTheme.Space.lg)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ph.connect.checks")
    }

    private func checkRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PixelHandTheme.Space.sm) {
            StatusPixel(state: .off)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Loom failed to start, so nothing is being searched. Say what went
    /// wrong and offer Retry; Settings stays reachable above.
    private func startFailedState(_ message: String) -> some View {
        VStack(spacing: PixelHandTheme.Space.lg) {
            PHGlyph(glyph: PixelGlyphs.wifi, pitch: CGFloat(PixelPitch.emptyState), showsUnlit: true)
                .foregroundStyle(PixelHandTheme.Brand.phosphor)
            Text("Pixel Hand couldn’t start its network connection.")
                .font(.headline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.66))
                .fixedSize(horizontal: false, vertical: true)
            Button("Try again", action: onRetryStart)
                .buttonStyle(.ph(.primary, size: .regular))
                .accessibilityIdentifier("ph.connect.retry")
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, PixelHandTheme.Space.xxl)
        .padding(.top, PixelHandTheme.Space.md)
    }

    // MARK: - Footer

    private func errorBanner(_ message: String) -> some View {
        PHToast(message: message, isFailure: true)
            .padding(.horizontal, PixelHandTheme.Space.xl)
            .padding(.top, PixelHandTheme.Space.md)
            .transition(.opacity)
    }

    /// Not a repeat of the body sentence (VQ-044): a way to the checks
    /// when a Mac is listed but not the one wanted.
    @ViewBuilder
    private var footer: some View {
        if !peers.isEmpty, !showsChecks {
            Button {
                withAnimation(PixelHandMotion.panelFade(reduceMotion: reduceMotion)) { showsChecks = true }
            } label: {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    PHGlyph(glyph: PixelGlyphs.wifi, pitch: CGFloat(PixelPitch.badge), stepsWithType: true)
                    Text("Can’t find your Mac?")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white.opacity(0.7))
                .frame(minHeight: PixelHandTheme.ControlHeight.hit)
            }
            .buttonStyle(.plain)
            .padding(.top, PixelHandTheme.Space.sm)
            .padding(.bottom, PixelHandTheme.Space.xl)
            .accessibilityIdentifier("ph.connect.help")
        } else if !peers.isEmpty, showsChecks {
            checks
                .padding(.top, PixelHandTheme.Space.sm)
                .padding(.bottom, PixelHandTheme.Space.xl)
        } else {
            Color.clear.frame(height: PixelHandTheme.Space.xxl)
        }
    }

    /// Macs in reach that a typed code could be for.
    private var pairTargets: [PairingTargetCandidate] {
        peers.filter(\.isNearby).map { peer in
            PairingTargetCandidate(
                deviceID: peer.deviceID,
                name: peer.name,
                isPaired: pairing.isPaired(deviceID: peer.deviceID),
                lastUsedAt: MacSwitcher.shared.memory(for: peer.deviceID)?.lastUsedAt
            )
        }
    }

    /// Shows `next`, or queues it while another sheet is still closing
    /// (a tap then used to be dropped, VQ-020).
    private func present(_ next: PickerSheet) {
        if sheet != nil || isSheetClosing {
            queuedSheet = next
            if sheet != nil { sheet = nil }
        } else {
            sheet = next
        }
    }

    // MARK: - Actions

    private func connectTo(_ peer: LoomPeerSnapshot) {
        guard connecting == nil else { return }
        guard SubscriptionStore.shared.admitMac(deviceID: peer.deviceID, name: peer.name, retry: { connectTo(peer) }) else { return } // Store lane: one Mac on the free plan

        // A Mac on a different Loom protocol would fail the handshake with a
        // generic error. Say which side to update instead of dialling.
        let compatibility = PeerCompatibility(advertisement: peer.advertisement)
        if let updateMessage = compatibility.updateMessage(thisDevice: thisDeviceKind, peer: "Mac") {
            DeckHandLog.connection.info("📡 Not connecting to \(peer.name, privacy: .public): protocol \(peer.advertisement.protocolVersion), ours \(PeerCompatibility.localProtocolVersion)")
            showError(updateMessage)
            return
        }

        connecting = peer.deviceID
        errorMessage = nil
        pairing.noteConnectAttempt(to: peer.deviceID)

        DeckHandLog.connection.info("📡 Connecting to \(peer.name, privacy: .public) id=\(peer.deviceID, privacy: .public) nearby=\(peer.isNearby)")
        Task {
            do {
                let handle = try await RemoteConnect.connect(peer, using: loomContext) // S15: VPN peers paired-only, key pinned
                await MainActor.run {
                    DeckHandLog.connection.info("📡 Connected to \(peer.name, privacy: .public); awaiting authorization")
                    connecting = nil
                    onConnected(handle, peer.name)
                }
            } catch {
                await MainActor.run {
                    DeckHandLog.connection.error("📡 Connect failed for \(peer.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    connecting = nil
                    showError(UserFacingError.connectFailure(macName: peer.name, detail: error.localizedDescription))
                }
            }
        }
    }

    private func showError(_ message: String) {
        withAnimation(PixelHandMotion.panelFade(reduceMotion: reduceMotion)) {
            errorMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(4))
            // Only clear this message, not a newer one shown since.
            guard errorMessage == message else { return }
            withAnimation(PixelHandMotion.panelFade(reduceMotion: reduceMotion)) { errorMessage = nil }
        }
    }
}

// MARK: - PeerCard

private struct PeerCard: View {
    let peer: LoomPeerSnapshot
    /// This device is paired with the Mac (S4): it connects without asking.
    let isPaired: Bool
    let isConnecting: Bool
    /// Set while a different peer is connecting, so the tapped card is the
    /// only one that still reads as active.
    let isDimmed: Bool
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The headline size at the current Dynamic Type size.
    @ScaledMetric(relativeTo: .headline) private var nameSize: CGFloat = 17

    /// Set when this Mac runs a different Loom protocol, so the card says
    /// which side to update before anyone taps it.
    private var updateMessage: String? {
        PeerCompatibility(advertisement: peer.advertisement)
            .updateMessage(thisDevice: thisDeviceKind, peer: "Mac")
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
        Button(action: onTap) {
            HStack(spacing: PixelHandTheme.Space.md) {
                GlyphTile(glyph: PixelGlyphs.mac, side: 44, pitch: 3)

                VStack(alignment: .leading, spacing: PixelHandTheme.Space.xs) {
                    HStack(spacing: PixelHandTheme.Space.sm) {
                        // VQ-084: never cut in the middle ("Muh…ok Pro");
                        // two whole-word lines at accessibility sizes.
                        WholeWordName(
                            name: peer.name,
                            lines: typeSize.isAccessibilitySize ? 2 : 1,
                            size: nameSize,
                            color: .white
                        )

                        // Provably the user's own device (private CloudKit
                        // DB record). The Mac still asks to allow it.
                        if peer.isSameICloudDevice {
                            DotMatrixText("MY MAC", pitch: CGFloat(PixelPitch.badge), label: "My Mac", glows: false)
                                .foregroundStyle(PixelHandTheme.Brand.mint)
                                .padding(.horizontal, PixelHandTheme.Space.sm)
                                .frame(height: PixelHandTheme.ControlHeight.badge)
                                .background(Capsule().fill(PixelHandTheme.Brand.mint.opacity(0.14)))
                        }
                    }

                    if let updateMessage {
                        HStack(alignment: .firstTextBaseline, spacing: PixelHandTheme.Space.sm) {
                            StatusPixel(state: .needsYou)
                            Text(updateMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(PixelHandTheme.warning)
                                .lineLimit(3)
                        }
                    } else {
                        HStack(spacing: PixelHandTheme.Space.sm) {
                            StatusPixel(state: peer.isNearby ? .live : .needsYou)
                            Text(statusLine)
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.66))
                                // VQ-084: "Paired · Near…" at AX3. Wraps at
                                // the " · " instead.
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(statusAccessibility)
                    }
                }

                Spacer(minLength: PixelHandTheme.Space.sm)

                if isConnecting {
                    DotWave(pitch: 3, label: "Connecting")
                        .transition(.opacity)
                } else {
                    PHChevron(direction: .right, color: Color.white.opacity(0.36))
                }
            }
            .padding(.horizontal, PixelHandTheme.Space.lg)
            .padding(.vertical, PixelHandTheme.Space.md)
            .frame(minHeight: 72)
            .background(
                shape
                    .fill(PixelHandTheme.Brand.screenGradient)
                    .shadow(color: PixelHandTheme.Brand.glow.opacity(isConnecting ? 0.32 : 0), radius: 18)
            )
            .overlay {
                if isConnecting {
                    // Phosphor focus: dotted ring while this Mac answers.
                    shape
                        .strokeBorder(PixelHandTheme.Brand.phosphor.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
                } else {
                    shape.strokeBorder(PixelHandTheme.Brand.tileStroke, lineWidth: 1)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(rowAccessibilityLabel)
        .accessibilityValue(isConnecting ? "Connecting" : "")
        .accessibilityIdentifier("ph.connect.macRow")
        .opacity(isDimmed ? 0.4 : 1)
        .disabled(isConnecting || isDimmed)
        .phAnimation(PixelHandMotion.panelFade, value: isConnecting)
        .phAnimation(PixelHandMotion.panelFade, value: isDimmed)
    }

    private var statusLine: String {
        PickerCardCopy.statusLine(isPaired: isPaired, isNearby: peer.isNearby, isSameICloud: peer.isSameICloudDevice)
    }

    /// The whole card as one spoken line: "Studio, my Mac, paired, nearby".
    private var rowAccessibilityLabel: String {
        var parts = [peer.name]
        if peer.isSameICloudDevice { parts.append("my Mac") }
        if let updateMessage {
            parts.append(updateMessage)
        } else {
            if isPaired { parts.append("paired") }
            parts.append(peer.isNearby ? "nearby" : "remote")
        }
        return parts.joined(separator: ", ")
    }

    private var statusAccessibility: String {
        let place = peer.isNearby ? "Nearby" : "Remote"
        if isPaired { return "Paired: connects without asking. \(place)" }
        return PickerCardCopy.statusLine(isPaired: false, isNearby: peer.isNearby, isSameICloud: peer.isSameICloudDevice)
    }
}
