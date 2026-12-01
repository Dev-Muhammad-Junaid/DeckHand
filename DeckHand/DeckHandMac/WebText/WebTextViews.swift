//
//  WebTextViews.swift
//  DeckHandMac
//
//  Protocol 18, web text per app:
//
//  - `WebTextRequestRow`: the confirmation at the top of the menu-bar
//    panel while an iPad asks (the app's icon, who asks, Don't Allow /
//    Allow), like a pairing request's row.
//  - `MacSettingsView` › Privacy › "Show text from web apps"
//    (`WebTextSettingsView`): every allowed app with its icon and Remove,
//    and the apps someone said no to, with Allow and Remove. Removing an
//    app stops reading it at once.
//

import AppKit
import PixelHandCore
import SwiftUI

/// The app's icon, or a plain glyph when it can't be found.
struct WebTextAppIcon: View {
    let bundleID: String
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let image = WebTextAppInfo.icon(bundleID: bundleID) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app.dashed")
                    .resizable()
                    .foregroundStyle(PixelHandTheme.ink3)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The confirmation's row in the menu-bar panel.
struct WebTextRequestRow: View {
    let prompt: WebTextAccess.Prompt

    var body: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            HStack(alignment: .top, spacing: PixelHandTheme.Space.md) {
                WebTextAppIcon(bundleID: prompt.bundleID, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(WebTextPromptCopy.title(app: prompt.appName))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(PixelHandTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(WebTextPromptCopy.body(app: prompt.appName, devices: prompt.deviceNames))
                        .font(.caption)
                        .foregroundStyle(PixelHandTheme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: PixelHandTheme.Space.sm) {
                Spacer(minLength: 0)
                Button(WebTextPromptCopy.deny) { WebTextAccess.shared.decide(allow: false, bundleID: prompt.bundleID) }
                    .buttonStyle(.macSecondary)
                    .help("Keep \(prompt.appName)'s text on the Mac. Remembered; change it in Settings › Privacy.")
                    .accessibilityIdentifier("ph.mac.webText.deny")
                Button(WebTextPromptCopy.allow) { WebTextAccess.shared.decide(allow: true, bundleID: prompt.bundleID) }
                    .buttonStyle(.macPrimary)
                    .help("Show \(prompt.appName)'s text in the iPad's Live field. Remembered; change it in Settings › Privacy.")
                    .accessibilityIdentifier("ph.mac.webText.allow")
            }
        }
        .padding(PixelHandTheme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous)
                .fill(PixelHandTheme.warningTint)
        )
        .padding(.horizontal, PixelHandTheme.Space.lg)
        .padding(.bottom, PixelHandTheme.Space.md)
        .accessibilityIdentifier("ph.mac.webText.request")
    }
}

/// Pixel Hand's Settings window (the app's `Settings` scene).
struct MacSettingsView: View {
    var body: some View {
        TabView {
            WebTextSettingsView()
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
        }
        .frame(width: 480, height: 420)
    }
}

/// Settings › Privacy › "Show text from web apps".
struct WebTextSettingsView: View {
    @ObservedObject private var access = WebTextAccess.shared

    var body: some View {
        Form {
            Section {
                Text(WebTextPromptCopy.settingsDetail)
                    .font(.callout)
                    .foregroundStyle(PixelHandTheme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if access.list.allowed.isEmpty {
                    Text(WebTextPromptCopy.settingsEmpty)
                        .font(.callout)
                        .foregroundStyle(PixelHandTheme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(access.list.allowed) { entry in
                    row(entry, allowed: true)
                }
            } header: {
                Text(WebTextPromptCopy.settingsTitle)
            }
            if !access.list.denied.isEmpty {
                Section {
                    ForEach(access.list.denied) { entry in
                        row(entry, allowed: false)
                    }
                } header: {
                    Text(WebTextPromptCopy.deniedTitle)
                }
            }
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("ph.mac.settings.webText")
    }

    private func row(_ entry: WebTextAllowList.Entry, allowed: Bool) -> some View {
        HStack(spacing: PixelHandTheme.Space.md) {
            WebTextAppIcon(bundleID: entry.bundleID, size: 24)
            Text(entry.name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: PixelHandTheme.Space.sm)
            if !allowed {
                Button("Allow") { access.allow(entry) }
                    .accessibilityIdentifier("ph.mac.webText.allowApp")
                    .help("Show \(entry.name)'s text in the iPad's Live field")
            }
            Button("Remove") { access.remove(entry.bundleID) }
                .accessibilityIdentifier("ph.mac.webText.removeApp")
                .help(allowed ? "Stop showing \(entry.name)'s text; the iPad can ask again" : "Forget this answer; the iPad can ask again")
                .accessibilityLabel("Remove \(entry.name)")
        }
        .accessibilityElement(children: .contain)
    }
}
