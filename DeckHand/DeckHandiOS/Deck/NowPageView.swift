//
//  NowPageView.swift
//  DeckHandiOS – Deck
//
//  The Now page (`08-Deck-Rethink.md` §7, mockup "A Home page that follows
//  you"): the Deck's first tab. Two titled rows of six keys:
//
//    For <front app>        the app's essentials (the strip's ranking),
//                           Actions first
//    Your usual next step   the app usually opened next, keys often used
//                           at this hour, then 2–3 Mac keys
//
//  Suggested keys carry their reason on the line under the name ("After
//  Chrome", "Used 9× this week"). Long-press › Pin keeps a key in its slot;
//  Unpin lets it go. The plan is Core's `NowPagePlan`; what it learns is
//  `NowHabitStore`, on this device only.
//
//  Keys are the Deck's own `DeckKeyButton`: the same face, press highlight,
//  haptic and delivery dots, and the same confirmation for keys that ask
//  first. Nothing animates when the plan changes (an app switch): the keys
//  are simply redrawn, and never under a finger mid-press.
//

import PixelHandCore
import SwiftUI

struct NowPageView: View {
    let session: ControlSessionModel
    let sender: TrackpadSender
    /// Shows the Deck's Pages tab (the empty state's button, VG-014).
    var onOpenPages: (() -> Void)?

    @ObservedObject private var store = DeckStore.shared
    @ObservedObject private var habits = NowHabitStore.shared
    @Environment(\.entitlements) private var entitlements
    @Environment(\.dynamicTypeSize) private var typeSize

    private var apps: [String: InstalledAppInfo] { InstalledAppsLookup.byBundleID(session.installedApps) }

    var body: some View {
        if entitlements.allows(.decks) {
            GeometryReader { proxy in
                let band = typeSize.typeBand
                let grid = DeckGrid.pane(width: Double(proxy.size.width), height: Double(proxy.size.height), band: band)
                let plan = makePlan()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PixelHandTheme.Space.lg) {
                        row(
                            title: plan.appRowTitle,
                            slots: plan.appRow,
                            grid: grid,
                            asRows: band == .huge,
                            identifier: "ph.now.appRow",
                            empty: plan.isAppRowEmpty ? (session.activeBundleID == nil ? NowPageCopy.noFrontApp : NowPageCopy.noShortcuts) : nil
                        )
                        row(
                            title: NowPagePlan.habitRowTitle,
                            slots: plan.habitRow,
                            grid: grid,
                            asRows: band == .huge,
                            identifier: "ph.now.habitRow",
                            empty: nil
                        )
                        // VG-012: what the Asks first mark means, said once.
                        if (plan.appRow + plan.habitRow).contains(where: { $0?.key.asksFirst == true }) {
                            Text(DeckKeyFacePlan.asksFirstExplanation)
                                .font(.footnote)
                                .foregroundStyle(PixelHandTheme.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.leading, CGFloat(grid.leadingMargin))
                    .padding(.trailing, CGFloat(grid.trailingMargin))
                    .padding(.top, PixelHandTheme.Space.xs)
                    .padding(.bottom, PixelHandTheme.Space.lg)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ph.deck.now")
        } else {
            // Decks are Pro: the free plan sees the Deck's own locked state.
            DeckSurface(session: session, sender: sender)
        }
    }

    private func makePlan() -> NowPagePlan {
        let front = session.activeBundleID
        var names: [String: String] = [:]
        for app in session.installedApps { names[app.bundleID] = app.displayName }
        // Read so a clear re-plans at once.
        _ = habits.generation
        return NowPagePlan(
            document: store.document,
            frontBundleID: front,
            appNames: names,
            usage: front.map { ShortcutUsageStore.shared.weights(bundleID: $0) } ?? [:],
            habits: habits.learnedHabits,
            pins: habits.pins,
            at: Date()
        )
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(title: String, slots: [NowKey?], grid: DeckGrid, asRows: Bool, identifier: String, empty: String?) -> some View {
        // Trailing empty slots take no room; inner ones keep pinned keys
        // where they were put.
        let lastFilled = slots.lastIndex { $0 != nil }
        let shown: [Int] = lastFilled.map { Array(0...$0) } ?? []
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            // VG-030: two lines at accessibility sizes ("Your usual next
            // st…" was cut at AX3).
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PixelHandTheme.ink2)
                .lineLimit(typeSize.typeBand == .standard ? 1 : 2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let empty, shown.isEmpty {
                Text(empty)
                    .font(.footnote)
                    .foregroundStyle(PixelHandTheme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    // VG-031: the floating screen tile keeps clear of it.
                    .mirrorTileKeepOut(.deckEmptyState, owner: sender)
                // VG-014: the empty state leads somewhere: the front app's
                // page in Pages, in edit mode (made if there is none).
                if let front = session.activeBundleID {
                    Button(NowEmptyStateCopy.addKeysTitle(appName: apps[front]?.displayName)) {
                        openPage(for: front)
                    }
                    .buttonStyle(.ph(.secondary, size: .small))
                    .accessibilityIdentifier("ph.now.addKeys")
                }
            } else if asRows {
                VStack(spacing: PixelHandTheme.Space.sm) {
                    ForEach(shown, id: \.self) { index in
                        if let item = slots[index] {
                            keyView(item, size: CGFloat(grid.keySize), asRow: true)
                        }
                    }
                }
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(CGFloat(grid.keySize)), spacing: CGFloat(grid.gutter)), count: grid.columns),
                    alignment: .leading,
                    spacing: CGFloat(grid.gutter)
                ) {
                    ForEach(shown, id: \.self) { index in
                        if let item = slots[index] {
                            keyView(item, size: CGFloat(grid.keySize), asRow: false)
                        } else {
                            Color.clear
                                .frame(width: CGFloat(grid.keySize), height: CGFloat(grid.keySize))
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// Opens `bundleID`'s page in Pages, in edit mode, making the page
    /// first when the deck has none for the app (VG-014).
    private func openPage(for bundleID: String) {
        GestureHaptic.light.trigger()
        let model = DeckSurfaceModel.shared
        if let page = store.document.appPage(for: bundleID) {
            model.select(pageID: page.id)
        } else {
            _ = model.addPage(title: apps[bundleID]?.displayName ?? "", kind: .app(bundleID: bundleID))
        }
        model.isEditing = true
        onOpenPages?()
    }

    private func keyView(_ item: NowKey, size: CGFloat, asRow: Bool) -> some View {
        DeckKeyButton(
            key: item.key,
            sender: sender,
            apps: apps,
            size: size,
            asRow: asRow,
            isEditing: false,
            caption: item.caption
        )
        // A new plan (another front app) draws fresh keys, so a key's
        // delivery dots never carry over to the key that replaces it.
        .id("\(item.id)|\(item.key.id)")
        .contextMenu {
            if item.isPinned {
                Button(NowPageCopy.unpin) { habits.unpin(at: item.slot) }
            } else {
                Button(NowPageCopy.pin) { habits.pin(item.key, at: item.slot) }
            }
        }
        .accessibilityAction(named: Text(item.isPinned ? NowPageCopy.unpin : NowPageCopy.pin)) {
            if item.isPinned { habits.unpin(at: item.slot) } else { habits.pin(item.key, at: item.slot) }
        }
    }
}

/// Records the Mac's front-app changes for the Now page's "usual next
/// app". Applied once, on the shell, so it learns whichever tab is showing.
struct NowHabitRecorder: ViewModifier {
    let bundleID: String?

    func body(content: Content) -> some View {
        content.onChange(of: bundleID) { old, new in
            NowHabitStore.shared.frontAppChanged(from: old, to: new)
        }
    }
}

extension View {
    func recordsNowHabits(frontBundleID: String?) -> some View {
        modifier(NowHabitRecorder(bundleID: frontBundleID))
    }
}
