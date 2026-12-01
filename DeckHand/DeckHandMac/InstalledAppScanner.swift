//
//  InstalledAppScanner.swift
//  DeckHandMac
//

import AppKit
import Combine
import Foundation

/// Scans macOS application directories and produces a lightweight catalog
/// of installed user-facing apps with compressed icon data.
@MainActor
final class InstalledAppScanner {
    static let shared = InstalledAppScanner()

    /// Cached result so we don't rescan on every iPad connect.
    private var cachedApps: [InstalledAppInfo]?
    private var cachedBundleIDs: Set<String> = []
    private var lastScanDate: Date?
    private var cancellables = Set<AnyCancellable>()
    /// The scan in flight, so two requests share one (perf lane).
    private var scanTask: Task<[InstalledAppInfo], Never>?
    /// Bumped by `invalidateCache`, so a scan that started before it
    /// isn't kept as fresh.
    private var generation = 0

    private init() {
        // Auto-invalidate when an app the cache hasn't seen launches. Newly
        // installed apps get picked up on the next iPad request without
        // having to wait out the 5-minute TTL.
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .sink { [weak self] note in
                guard let self,
                      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.activationPolicy == .regular,
                      let bundleID = app.bundleIdentifier
                else { return }
                Task { @MainActor in
                    if !self.cachedBundleIDs.contains(bundleID) {
                        self.invalidateCache()
                    }
                }
            }
            .store(in: &cancellables)
    }

    /// Returns cached apps if scanned within the last 5 minutes, otherwise rescans.
    ///
    /// Perf lane: the scan reads every app bundle in five folders and
    /// draws and encodes each icon (cached by path and date in
    /// `AppIconEncoder`, but drawn on a first scan). It ran on the main
    /// actor, where a cold scan of ~500 apps held up pointer and key
    /// injection for seconds after a remote connected. It runs off the
    /// main actor now; requests during a scan share it.
    func installedApps() async -> [InstalledAppInfo] {
        if let cached = cachedApps,
           let lastScan = lastScanDate,
           Date().timeIntervalSince(lastScan) < 300 {
            return cached
        }
        if let scanTask { return await scanTask.value }
        let startedGeneration = generation
        // What only the main thread should read, read here.
        let runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> RunningApp? in
                guard let bundleID = app.bundleIdentifier, let url = app.bundleURL else { return nil }
                return RunningApp(bundleID: bundleID, bundleURL: url, localizedName: app.localizedName)
            }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let home = NSHomeDirectory()
        let task = Task.detached(priority: .utility) {
            Self.scanInstalledApps(running: running, runningApps: runningApps, home: home)
        }
        scanTask = task
        let apps = await task.value
        scanTask = nil
        if generation == startedGeneration {
            cachedApps = apps
            cachedBundleIDs = Set(apps.map(\.bundleID))
            lastScanDate = Date()
        }
        return apps
    }

    /// A running regular app, as read on the main actor for the scan.
    private struct RunningApp: Sendable {
        let bundleID: String
        let bundleURL: URL
        let localizedName: String?
    }

    /// Force-clears the cache so the next request triggers a fresh scan.
    func invalidateCache() {
        cachedApps = nil
        cachedBundleIDs.removeAll()
        lastScanDate = nil
        generation &+= 1
    }

    // MARK: - Scanning

    private nonisolated static func scanInstalledApps(running: Set<String>, runningApps: [RunningApp], home: String) -> [InstalledAppInfo] {
        let appDirs = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Applications/Utilities"),
            URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications"),
            URL(fileURLWithPath: home + "/Applications"),
        ]

        var seen = Set<String>()   // deduplicate by bundleID
        var apps: [InstalledAppInfo] = []
        // Running apps always get full-size icons (they're the dock); the
        // rest drop to the fallback size once the list's byte budget is
        // spent (`AppIconPolicy`, OT-1).
        var iconBytes = 0

        for dir in appDirs {
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for url in contents where url.pathExtension == "app" {
                guard let info = appInfo(at: url, running: running, iconBytes: iconBytes),
                      !seen.contains(info.bundleID) else {
                    continue
                }
                seen.insert(info.bundleID)
                iconBytes += info.iconData?.count ?? 0
                apps.append(info)
            }
        }

        // Safety-net: any regular running app that the directory scan
        // missed gets added from its `NSRunningApplication.bundleURL`.
        // Modern macOS hides Safari and some system apps inside
        // cryptex / System volumes where the directory enumerator can
        // silently fail — we'd still want them in the grid so the
        // "Apps" tab actually reflects what's on the Mac.
        //
        // Uses `runningAppInfo(_:)` which bypasses the LSUIElement /
        // LSBackgroundOnly filters — a running `.regular` app is by
        // definition user-facing, regardless of what its Info.plist claims.
        for app in runningApps {
            let bundleID = app.bundleID
            guard !seen.contains(bundleID),
                  let info = runningAppInfo(app) else { continue }
            seen.insert(bundleID)
            apps.append(info)
        }

        // No artificial cap. Icons carry transparency now (PNG or HEIC with
        // alpha at 2× the dock's size, `AppIconPolicy`); the per-icon and
        // list budgets keep ~500 apps to a few MB, which streams across
        // Loom in about a second on local Wi-Fi. If this ever becomes a
        // bottleneck, paginate via a `requestAppListPage(offset:)` message
        // rather than silently truncate the alphabet.
        return apps.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    /// Reads bundle metadata and extracts a small icon for the given .app URL.
    /// Returns `nil` for background-only apps and system frameworks.
    private nonisolated static func appInfo(at url: URL, running: Set<String>, iconBytes: Int) -> InstalledAppInfo? {
        guard let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier else {
            return nil
        }

        // Filter out background-only / agent / menu-bar-only apps
        let infoDict = bundle.infoDictionary ?? [:]
        if infoDict["LSBackgroundOnly"] as? Bool == true { return nil }
        if infoDict["LSUIElement"] as? Bool == true { return nil }

        // Get display name (prefer CFBundleDisplayName, fall back to CFBundleName, then filename)
        let displayName = infoDict["CFBundleDisplayName"] as? String
            ?? infoDict["CFBundleName"] as? String
            ?? url.deletingPathExtension().lastPathComponent

        // Skip apps with no meaningful name
        if displayName.isEmpty { return nil }

        // The icon with transparency, full size while the list is in budget.
        let side = AppIconPolicy.pixelSide(usedBytes: iconBytes, isRunning: running.contains(bundleID))
        let iconData = AppIconEncoder.icon(for: url, pixelSide: side)

        return InstalledAppInfo(
            bundleID: bundleID,
            displayName: displayName,
            iconData: iconData
        )
    }

    /// Unfiltered `InstalledAppInfo` from an `NSRunningApplication`. Skips
    /// the LSUIElement/LSBackgroundOnly checks because we're being called
    /// for an app the user is literally interacting with right now —
    /// whatever its Info.plist says about itself, it's user-facing.
    private nonisolated static func runningAppInfo(_ app: RunningApp) -> InstalledAppInfo? {
        let bundleID = app.bundleID
        let bundleURL = app.bundleURL
        let bundle = Bundle(url: bundleURL)
        let info = bundle?.infoDictionary ?? [:]
        let displayName = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? app.localizedName
            ?? bundleURL.deletingPathExtension().lastPathComponent
        let iconData = AppIconEncoder.icon(for: bundleURL)
        return InstalledAppInfo(
            bundleID: bundleID,
            displayName: displayName,
            iconData: iconData
        )
    }
}
