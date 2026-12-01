//
//  AppCatalogCache.swift
//  DeckHandiOS – Performance
//
//  Perf lane: the Mac's installed-app list (about 500 apps, each with an
//  icon) was re-processed inside view bodies on every redraw:
//
//  - icons were decoded with `UIImage(data:)` in the dock, the strip's
//    pills, the app switcher, the Deck's keys and the shortcuts sheet, on
//    the main thread, every time those views redrew;
//  - the shell, the Deck and the Now page rebuilt a 500-entry
//    bundle-ID dictionary per access (the Deck once per key view).
//
//  `AppIconImages` decodes each icon once (keyed by Core's
//  `AppIconCacheKey`, so a changed icon decodes again) and keeps it ready
//  for display. `InstalledAppsLookup` builds the dictionary once per app
//  list: the list is the same array until the Mac sends a new one, and an
//  array compared with itself answers at once.
//

import Foundation
import PixelHandCore
import UIKit

/// Not tied to the main actor: `NSCache` is thread-safe, and plain
/// structs (`DeckKeyFace`) ask for icons from their initialisers.
enum AppIconImages {
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 700 // the whole list and then some
        return cache
    }()

    /// `app`'s icon, decoded once and ready for display, or `nil`.
    static func image(for app: InstalledAppInfo) -> UIImage? {
        guard let data = app.iconData else { return nil }
        let key = AppIconCacheKey.make(bundleID: app.bundleID, data: data) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let decoded = UIImage(data: data) else { return nil }
        let ready = decoded.preparingForDisplay() ?? decoded
        cache.setObject(ready, forKey: key)
        return ready
    }
}

@MainActor
enum InstalledAppsLookup {
    private static var lastApps: [InstalledAppInfo] = []
    private static var lastLookup: [String: InstalledAppInfo] = [:]

    /// `InstalledAppInfo.byBundleID(apps)`, built once per list.
    static func byBundleID(_ apps: [InstalledAppInfo]) -> [String: InstalledAppInfo] {
        if apps.count == lastApps.count, apps == lastApps { return lastLookup }
        lastApps = apps
        lastLookup = InstalledAppInfo.byBundleID(apps)
        return lastLookup
    }
}
