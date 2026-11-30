//
//  WebTextPrompter.swift
//  DeckHandMac
//
//  The Mac's one-time confirmation for web text (protocol 18), shown the
//  way pairing shows a request: a notification with Allow / Don't Allow
//  and the app's icon, and a row at the top of the menu-bar panel
//  (`WebTextRequestRow`). Either answer goes to `WebTextAccess.decide`,
//  which remembers it. The menu-bar icon counts it as a waiting request.
//
//  The notification category is registered with pairing's
//  (`DeviceAuthorizationManager.prepareNotifications`), whose delegate
//  hands this category's actions here.
//

import AppKit
import Foundation
import PixelHandCore
import UserNotifications

@MainActor
final class WebTextPrompter {
    static let shared = WebTextPrompter()

    nonisolated static let categoryID = "WEB_TEXT_REQUEST"
    nonisolated static let allowAction = "WEB_TEXT_ALLOW"
    nonisolated static let denyAction = "WEB_TEXT_DENY"
    nonisolated static let bundleKey = "bundleID"

    /// The category, registered alongside pairing's.
    nonisolated static var category: UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoryID,
            actions: [
                UNNotificationAction(identifier: allowAction, title: WebTextPromptCopy.allow, options: []),
                UNNotificationAction(identifier: denyAction, title: WebTextPromptCopy.deny, options: .destructive),
            ],
            intentIdentifiers: [],
            options: []
        )
    }

    private var shownID: String?

    private init() {}

    /// At launch: follow `WebTextAccess`'s confirmation.
    func start() {
        WebTextAccess.shared.onPromptChanged = { [weak self] prompt in
            self?.show(prompt)
        }
    }

    /// A notification action for this category (from the shared delegate).
    func handle(actionIdentifier: String, userInfo: [AnyHashable: Any]) {
        let bundleID = userInfo[Self.bundleKey] as? String
        switch actionIdentifier {
        case Self.allowAction: WebTextAccess.shared.decide(allow: true, bundleID: bundleID)
        case Self.denyAction: WebTextAccess.shared.decide(allow: false, bundleID: bundleID)
        default: break // a click on the banner itself: the panel row decides
        }
    }

    // MARK: Private

    private func show(_ prompt: WebTextAccess.Prompt?) {
        let center = UNUserNotificationCenter.current()
        if let shownID {
            center.removePendingNotificationRequests(withIdentifiers: [shownID])
            center.removeDeliveredNotifications(withIdentifiers: [shownID])
            self.shownID = nil
        }
        guard let prompt else { return }
        let content = UNMutableNotificationContent()
        content.title = WebTextPromptCopy.title(app: prompt.appName, device: prompt.deviceNames.count == 1 ? prompt.deviceNames[0] : nil)
        content.body = WebTextPromptCopy.body(app: prompt.appName, devices: prompt.deviceNames)
        content.sound = .default
        content.categoryIdentifier = Self.categoryID
        content.userInfo = [Self.bundleKey: prompt.bundleID]
        if let attachment = Self.iconAttachment(bundleID: prompt.bundleID) {
            content.attachments = [attachment]
        }
        let id = "web-text-\(prompt.bundleID)-\(Int(prompt.askedAt.timeIntervalSince1970))"
        shownID = id
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    /// The app's icon as a PNG in the caches folder, for the notification.
    private static func iconAttachment(bundleID: String) -> UNNotificationAttachment? {
        guard let image = WebTextAppInfo.icon(bundleID: bundleID),
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("WebTextIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(UUID().uuidString).png")
        guard (try? png.write(to: url)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "icon", url: url, options: nil)
    }
}

/// An app's icon and name by bundle ID, for the confirmation and Settings.
enum WebTextAppInfo {
    @MainActor
    static func icon(bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 64, height: 64)
        return image
    }
}
