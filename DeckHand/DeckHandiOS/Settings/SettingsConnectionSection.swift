//
//  SettingsConnectionSection.swift
//  DeckHandiOS
//
//  Settings › Connection: the live session's link (S13) and same-iCloud
//  recognition; Settings › Remote Access (S15): the addresses used to reach
//  each paired Mac over a VPN, with a test button; shown once a Mac is
//  paired (VQ-012). Split out of
//  SettingsView.swift (PH-010). Network lane.
//

import SwiftUI

struct SettingsConnectionSection: View {
    @EnvironmentObject private var settings: DeckHandSettings
    private let linkStatus = RemoteLinkStatus.shared
    private let pairing = PairedMacsStore.shared

    var body: some View {
        Section {
            if let link = linkStatus.current {
                // VG-033 (build 37): the link named as the header badge
                // names it, with the pixel glyph rather than a stock symbol.
                LabeledContent {
                    HStack(spacing: PixelHandTheme.Space.sm) {
                        PHGlyph(glyph: Self.glyph(for: link), pitch: PixelPitch.chip)
                            .accessibilityHidden(true)
                        Text(link.displayName)
                    }
                    .foregroundStyle(link == .wired ? AnyShapeStyle(PixelHandTheme.accent) : AnyShapeStyle(PixelHandTheme.ink2))
                    .accessibilityIdentifier("ph.settings.link")
                } label: {
                    Text("Link")
                }
                .accessibilityElement(children: .combine)
            }
            CloudRecognitionRow()
        } header: {
            SettingsSectionHeader("Connection", glyph: PixelGlyphs.wifi)
        } footer: {
            Text(Self.footer(link: linkStatus.current, isAway: linkStatus.isAway))
        }

        // Only paired Macs can be reached remotely, so the section waits
        // for one; Paired Macs below shows the one empty state (VQ-012).
        if !pairing.macs.isEmpty {
            Section {
                ForEach(pairing.macs) { mac in
                    NavigationLink {
                        RemoteAccessMacView(mac: mac)
                    } label: {
                        RemoteAccessMacRow(mac: mac)
                    }
                }
            } header: {
                SettingsSectionHeader("Remote access", glyph: PixelGlyphs.vpn)
            } footer: {
                Text("Reach a paired Mac over Tailscale or another VPN when it isn’t on the same Wi-Fi.")
            }
        }
    }

    static func footer(link: LinkKind?, isAway: Bool = false) -> String {
        switch link {
        case .wired:
            return "Connected by USB cable: no Wi-Fi in the way, and no keep-alive traffic needed.\n\n" + CloudRecognitionStatus.footer
        case .tunnel:
            return "Connected over a VPN to a paired Mac. The Screen uses fewer frames and a smaller picture so it stays responsive.\n\n" + CloudRecognitionStatus.footer
        default:
            // VG-033: says what the Screen is doing, not that a link the
            // card shows as Wi-Fi "is slow". Shown only while the mirror's
            // away policy is on (`AwayQualityPolicy`).
            if isAway {
                return "The round trip to the Mac is long right now, so the Screen uses fewer frames and a smaller picture to stay responsive.\n\n" + CloudRecognitionStatus.footer
            }
            return CloudRecognitionStatus.footer
        }
    }

    /// The pixel glyph for a link (VG-033).
    static func glyph(for link: LinkKind) -> GlyphBitmap {
        switch link {
        case .wired, .ethernet: PixelGlyphs.wired
        case .tunnel: PixelGlyphs.vpn
        case .loopback: PixelGlyphs.mac
        case .wifi, .peerToPeer, .cellular, .other, .unknown: PixelGlyphs.wifi
        }
    }
}

/// One paired Mac in Settings › Remote Access.
private struct RemoteAccessMacRow: View {
    let mac: PairedDevice
    private let hostsStore = RemoteHostsStore.shared

    var body: some View {
        let count = hostsStore.hosts(for: mac.ref).count
        SettingsRow(
            mac.name,
            glyph: PixelGlyphs.mac,
            subtitle: count == 0 ? "No saved addresses" : count == 1 ? "1 address" : "\(count) addresses"
        )
    }
}

/// A paired Mac's saved VPN addresses: add, remove, test.
struct RemoteAccessMacView: View {
    let mac: PairedDevice
    private let hostsStore = RemoteHostsStore.shared
    @State private var draft = ""
    @State private var draftError: String?
    @State private var results: [String: RemoteAccessPolicy.ProbeVerdict] = [:]
    @State private var isTesting = false

    private var hosts: [SavedRemoteHost] { hostsStore.hosts(for: mac.ref) }

    var body: some View {
        Form {
            Section {
                if hosts.isEmpty {
                    Text("No saved addresses")
                        .foregroundStyle(PixelHandTheme.ink2)
                } else {
                    ForEach(hosts) { saved in
                        hostRow(saved)
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { hosts[$0].host }
                        for host in doomed { hostsStore.remove(host, for: mac.ref) }
                    }
                }
            } header: {
                SettingsSectionHeader("Addresses", glyph: PixelGlyphs.vpn)
            } footer: {
                Text("Addresses marked “From the Mac” are updated each time you connect at home.")
            }

            Section {
                TextField("100.x.y.z or name.tailnet.ts.net", text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .accessibilityLabel("Address")
                    .accessibilityIdentifier("ph.settings.remoteAddressField")
                Button("Add address", action: add)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("ph.settings.addAddress")
            } header: {
                SettingsSectionHeader("Add an address", glyph: PixelGlyphs.add)
            } footer: {
                Text(draftError ?? "A Tailscale IP or MagicDNS name, or the Mac’s address on another VPN. Host only: no http://, port or path.")
                    .foregroundStyle(draftError == nil ? AnyShapeStyle(PixelHandTheme.ink2) : AnyShapeStyle(PixelHandTheme.danger))
            }

            Section {
                Button {
                    test()
                } label: {
                    HStack {
                        Text("Test connection")
                        Spacer()
                        if isTesting { DotWave(pitch: 3, label: "Testing") }
                    }
                }
                .disabled(hosts.isEmpty || isTesting)
                .accessibilityIdentifier("ph.settings.testConnection")
            } footer: {
                Text("Checks whether \(mac.name) answers at each address. Turn the VPN on for both devices and keep Pixel Hand open on the Mac.")
            }
        }
        .navigationTitle(mac.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func hostRow(_ saved: SavedRemoteHost) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(saved.host.value)
                .font(.body.monospaced())
                .textSelection(.enabled)
            HStack(spacing: 6) {
                Text(saved.source == .mac ? "From the Mac" : "Added by you")
                if let verdict = results[saved.host.value] {
                    Text("·")
                    Label(label(for: verdict), systemImage: icon(for: verdict))
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(verdict == .reachable ? AnyShapeStyle(PixelHandTheme.accent) : AnyShapeStyle(PixelHandTheme.warning))
                }
            }
            .font(.footnote)
            .foregroundStyle(PixelHandTheme.ink2)
            if let verdict = results[saved.host.value], verdict != .reachable {
                Text(verdict.message)
                    .font(.footnote)
                    .foregroundStyle(PixelHandTheme.ink2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func label(for verdict: RemoteAccessPolicy.ProbeVerdict) -> String {
        switch verdict {
        case .reachable: "Reachable"
        case .differentMac: "Another Mac"
        case .noAnswer: "No answer"
        }
    }

    private func icon(for verdict: RemoteAccessPolicy.ProbeVerdict) -> String {
        switch verdict {
        case .reachable: "checkmark.circle.fill"
        case .differentMac: "exclamationmark.triangle.fill"
        case .noAnswer: "xmark.circle"
        }
    }

    private func add() {
        switch hostsStore.add(draft, for: mac.ref) {
        case .success:
            draft = ""
            draftError = nil
        case let .failure(error):
            switch error {
            case let .invalid(rejection): draftError = rejection.message
            case .duplicate: draftError = "That address is already saved."
            case .full: draftError = "Remove an address first (up to \(RemoteHostBook.maxUserHostsPerMac))."
            case .notPaired: draftError = "This Mac is no longer paired."
            }
        }
    }

    private func test() {
        isTesting = true
        results = [:]
        let targets = hosts.map(\.host)
        let ref = mac.ref
        Task {
            let found = await RemoteHostTester.test(targets, for: ref)
            results = Dictionary(found.map { ($0.host.value, $0.verdict) }, uniquingKeysWith: { a, _ in a })
            isTesting = false
        }
    }
}
