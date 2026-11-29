//
//  DeckMigration+ShortcutCleanup.swift
//  PixelHandCore
//
//  The one-time shortcut cleanup (`08-Deck-Rethink.md` §5), run once per
//  document on the first launch of a build that has it, and recorded in
//  `DeckDocument.shortcutCleanupVersion`:
//
//  - on every app page, imported Mac keys (Apple › Lock Screen, Log Out,
//    Force Quit, Settings…) move to the Mac page, deduplicated across
//    apps; the Mac page is made (last) with the Mac set when missing;
//  - imported labels lose their menu path and the app's name;
//  - what ranks below an app page's top 12 is in More from then on (the
//    keys stay on the page in the document, hidden by the shelves).
//
//  Nothing is deleted. A key pinned to the first row or made by the user
//  never moves and keeps its label. When the Mac page can't take a key
//  (the deck is full), the key stays where it was.
//

import Foundation

extension DeckMigration {
    /// Bump to run a changed cleanup again on documents that had an older
    /// one.
    /// - 1: Mac keys to the Mac page, short labels, More (build 32+).
    public static let shortcutCleanupVersion = 1

    /// What the cleanup changed.
    public struct ShortcutCleanupReport: Sendable, Equatable {
        /// Keys taken off app pages for the Mac page (a duplicate of a key
        /// already there counts too: it is now that one key).
        public var movedToMac: Int = 0
        /// Imported labels shortened.
        public var relabelled: Int = 0
        /// Stored keys now in More (hidden from the page and strip).
        public var inMore: Int = 0
        /// Whether the Mac page was made.
        public var madeMacPage: Bool = false

        public init(movedToMac: Int = 0, relabelled: Int = 0, inMore: Int = 0, madeMacPage: Bool = false) {
            self.movedToMac = movedToMac
            self.relabelled = relabelled
            self.inMore = inMore
            self.madeMacPage = madeMacPage
        }
    }

    /// Whether `document` still needs this build's cleanup.
    public static func needsShortcutCleanup(_ document: DeckDocument) -> Bool {
        (document.shortcutCleanupVersion ?? 0) < shortcutCleanupVersion
    }

    /// `document` after the cleanup, and what changed. `appName` names an
    /// app when the caller knows it (the page title otherwise). Running it
    /// on a cleaned document changes nothing.
    public static func cleanUpShortcuts(
        _ document: DeckDocument,
        appName: (String) -> String? = { _ in nil }
    ) -> (document: DeckDocument, report: ShortcutCleanupReport) {
        guard needsShortcutCleanup(document) else { return (document, ShortcutCleanupReport()) }
        var doc = document
        var report = ShortcutCleanupReport()
        let hadMacPage = doc.macPage != nil
        if doc.ensureMacPage() != nil, !hadMacPage { report.madeMacPage = true }

        for index in doc.pages.indices {
            guard let bundleID = doc.pages[index].appBundleID else { continue }
            let name = appName(bundleID) ?? doc.appName(for: bundleID)
            var kept: [DeckKey] = []
            for var key in doc.pages[index].keys {
                guard !ShortcutRanking.isProtected(key) else {
                    kept.append(key)
                    continue
                }
                if let keys = ShortcutRanking.chord(of: key),
                   ShortcutShelves.shelf(title: key.label, menu: key.category, keys: keys, appName: name) == .mac {
                    let binding = AppShortcutBinding(id: key.id, bundleID: bundleID, displayName: key.label, keys: keys, category: key.category)
                    if doc.placeMacKey(for: binding) != .noRoom {
                        report.movedToMac += 1
                        continue
                    }
                }
                let short = String(ShortcutLabel.title(key.label, appName: name).prefix(DeckValidation.maxLabelLength))
                if short != key.label, !short.isEmpty {
                    if key.category == nil, let menu = MenuPath.path(fromDisplayName: key.label)?.first {
                        key.category = menu
                    }
                    key.appearance.label = short
                    report.relabelled += 1
                }
                kept.append(key)
            }
            doc.pages[index].keys = kept
        }

        for page in doc.pages {
            guard let bundleID = page.appBundleID else { continue }
            let layout = doc.shortcutShelves(for: bundleID, appName: appName(bundleID))
            report.inMore += layout.more.filter { $0.source == .stored }.count
        }
        doc.shortcutCleanupVersion = shortcutCleanupVersion
        return (DeckValidation.repaired(doc), report)
    }
}
