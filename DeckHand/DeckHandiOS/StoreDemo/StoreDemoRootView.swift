//
//  StoreDemoRootView.swift
//  DeckHandiOS – StoreDemo
//
//  The App Store screenshot demo's root (`StoreDemoLaunch`, Debug builds
//  only): the real Pixel Hand shell over a session filled in with the
//  sample Mac "Studio" (`StoreDemo` in Core). There is no connection: the
//  session's sender drops every message, Loom never starts, and nothing
//  from the device, the network or a real Mac is shown.
//
//  Shown instead of `ContentRootView` by `DeckHandApp`, so there is no
//  picker and no onboarding. With `-storeDemo.paywall YES` the paywall
//  opens at launch on the free plan (the subscription review screenshot).
//

import PixelHandCore
import SwiftUI
import UIKit

#if DEBUG
struct StoreDemoRootView: View {
    @State private var session = StoreDemoRootView.makeSession()
    @State private var isSettingsPresented = false
    @State private var isPaywallPresented = StoreDemoLaunch.opensPaywall

    var body: some View {
        PixelHandShell(
            session: session,
            peerName: StoreDemo.macName,
            authStatus: "granted",
            onSettings: { isSettingsPresented = true },
            onDisconnect: {}
        )
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
        .sheet(isPresented: $isPaywallPresented) {
            PaywallView(reason: .settings)
        }
    }

    /// A session that looks connected to the sample Mac.
    @MainActor
    static func makeSession() -> ControlSessionModel {
        let session = ControlSessionModel(connection: nil, onAuthStatusChanged: { _ in })
        let apps = StoreDemo.apps.map {
            InstalledAppInfo(bundleID: $0.bundleID, displayName: $0.name, iconData: StoreDemoIcons.png(for: $0))
        }
        let front = apps.first { $0.bundleID == StoreDemo.frontApp.bundleID } ?? apps[0]
        session.applyStoreDemo(
            apps: apps,
            front: front,
            running: StoreDemo.runningBundleIDs,
            display: StoreDemo.display,
            picture: UIImage(named: StoreDemo.mirrorAssetName)
        )
        return session
    }
}

/// The sample apps' icons, drawn like the Mac would send them: a rounded
/// square in the app's colour with its pixel glyph in white, 72 px
/// (`AppIconPolicy.pixelSide`) PNG with transparency.
enum StoreDemoIcons {
    static func png(for app: StoreDemo.App) -> Data? {
        let side: CGFloat = 72
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let image = renderer.image { context in
            let cg = context.cgContext
            let inset: CGFloat = 4
            let tile = CGRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
            let tint = UIColor(
                red: CGFloat((app.tint >> 16) & 0xFF) / 255,
                green: CGFloat((app.tint >> 8) & 0xFF) / 255,
                blue: CGFloat(app.tint & 0xFF) / 255,
                alpha: 1
            )
            cg.setFillColor(tint.cgColor)
            cg.addPath(UIBezierPath(roundedRect: tile, cornerRadius: tile.width * 0.23).cgPath)
            cg.fillPath()
            guard let glyph = PixelGlyphs.named(app.glyph) else { return }
            let pitch: CGFloat = 5
            let dot = pitch * 0.78
            let origin = CGPoint(x: (side - pitch * 9) / 2, y: (side - pitch * 9) / 2)
            cg.setFillColor(UIColor.white.cgColor)
            for y in 0..<9 {
                for x in 0..<9 where glyph.isOn(x, y) {
                    let rect = CGRect(
                        x: origin.x + CGFloat(x) * pitch + (pitch - dot) / 2,
                        y: origin.y + CGFloat(y) * pitch + (pitch - dot) / 2,
                        width: dot,
                        height: dot
                    )
                    cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: dot * 0.3).cgPath)
                }
            }
            cg.fillPath()
        }
        return image.pngData()
    }
}
#endif
