//
//  DeckSurface.swift
//  DeckHandiOS – Surfaces
//
//  The Deck surface (UX-020, D2/D3): the deck's pages from `DeckStore`,
//  one at a time, swiped or picked with the page dots. The header names the
//  page (the app's icon when it follows the front app), the dot-matrix
//  `PageCounter`, the pin and Edit. Keys sit on the whole-point grid
//  (`DeckGrid.pane`): 4 / 5–6 / 3 by class, 3 at AX1–AX2, rows at AX3+.
//  Each key shows its delivery dots from the Mac's receipt.
//
//  Edit mode: dotted keys with remove badges, tap a key for the inspector,
//  drag to reorder, the ghost "Add key" opens the action library, Undo /
//  Redo and the page menu in the header. Decks are Pro: in the free plan
//  the surface is one empty state whose button carries the Pro lock.
//  The header goes to two rows when one would crush it (`DeckHeaderPlan`);
//  the page number is only in the page dots (build 38, VG-043).
//
//  Suggestions (UX-021, D7): under an app page's grid (and the Context
//  page's, for the front app), `DeckSuggestionsPanel` offers ghost keys
//  from the app's real menus, ranked on the device.
//
//  Shelves (`08-Deck-Rethink.md` §2–§4): outside edit mode an app page
//  shows its ranked essentials (at most 12, pinned first, usage-ranked on
//  the device) and a "More" key for the rest, which opens the Shortcuts
//  sheet; the Context page does the same for the front app. Edit mode
//  shows every stored key. The Mac group is the last page ("Mac") and the
//  header's ⋯ menus (`ph.deck.macMenu`, `ph.deck.macPage`).
//  Spec: `04-Interaction-Model.md` §2 Deck, §6; board "Deck", "Deck editor
//  (1.2)", "Deck at AX3", "Free tier".
//

import PixelHandCore
import SwiftUI

struct DeckSurface: View {
    let session: ControlSessionModel
    let sender: TrackpadSender

    @ObservedObject private var model = DeckSurfaceModel.shared
    @ObservedObject private var store = DeckStore.shared
    @ObservedObject private var shortcuts = ShortcutStore.shared
    @Environment(\.entitlements) private var entitlements
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var inspected: InspectedKey?
    @State private var pendingInspect: InspectedKey?
    @State private var isLibraryPresented = false
    @State private var isRenaming = false
    @State private var renameText = ""
    @State private var isConfirmingDelete = false
    /// The app whose Shortcuts sheet the "More" key opened.
    @State private var moreApp: InstalledAppInfo?
    /// A Mac key from the header menu waiting for "Run" (Lock Screen…).
    @State private var macConfirm: PixelHandCore.DeckKey?

    private var apps: [String: InstalledAppInfo] { InstalledAppsLookup.byBundleID(session.installedApps) }
    private var pages: [DeckPage] { store.document.orderedPages }
    private var isUnlocked: Bool { entitlements.allows(.decks) }

    private var shownPage: DeckPage? {
        model.shownPageID.flatMap { store.document.page(id: $0) } ?? pages.first
    }

    var body: some View {
        GeometryReader { proxy in
            let band = typeSize.typeBand
            let grid = DeckGrid.pane(width: proxy.size.width, height: proxy.size.height, band: band)
            let asRows = band == .huge
            let headerWidth = Double(proxy.size.width) - Double(grid.leadingMargin) - Double(grid.trailingMargin)
            let plan = DeckHeaderPlan(
                width: headerWidth,
                band: band,
                pageCount: pages.count
            )
            // The Mac ⋯ menu needs one more 44 pt button and a gap on a
            // one-row header; the two-row header always has room.
            let showsMacMenu = !plan.isOneRow || headerWidth >= DeckHeaderPlan.oneRowMinimumWidth + 56
            if isUnlocked {
                VStack(spacing: PixelHandTheme.Space.md) {
                    Group {
                        if model.isEditing {
                            editHeader(grid: grid, plan: plan)
                        } else {
                            header(grid: grid, plan: plan, showsMacMenu: showsMacMenu)
                        }
                    }
                    // The whole header row, centred as before: the floating
                    // screen tile keeps clear of its pin and Edit
                    // (build 19, `MirrorTilePlacement.surfaceLayout`).
                    .frame(maxWidth: .infinity)
                    .mirrorTileKeepOut(.deckHeader, owner: sender)
                    pager(grid: grid, asRows: asRows)
                        // VQ-083: while editing, the key slots are kept
                        // clear too; on iPhone that leaves no room, so the
                        // tile steps aside until Done.
                        .mirrorTileKeepOut(.deckEditGrid, owner: sender, isActive: model.isEditing)
                    pageDots
                }
                .padding(.top, PixelHandTheme.Space.xs)
                .opacity(isMacLocked ? 0.55 : 1)
            } else {
                // Free plan: one state, never the upsell over the empty
                // page (VQ-025, OR-03); the lock sits on the button.
                lockedState
                    .padding(.leading, grid.leadingMargin)
                    .padding(.trailing, grid.trailingMargin)
                    .padding(.vertical, PixelHandTheme.Space.xs)
            }
        }
        .onChange(of: session.activeBundleID, initial: true) { _, bundleID in
            model.frontAppChanged(to: bundleID)
        }
        .onAppear {
            if isUnlocked { model.ensureStandardPages() }
            DeckSuggestionsModel.shared.reorderer = isUnlocked ? OnDeviceDeckRanker.makeIfAvailable() : nil
        }
        .onChange(of: isUnlocked) { _, unlocked in
            if !unlocked { model.isEditing = false }
        }
        .sheet(isPresented: $isLibraryPresented, onDismiss: presentPendingInspector) {
            ActionLibrarySheet(
                frontBundleID: session.activeBundleID,
                apps: session.installedApps,
                onPick: { key, needsDetails in
                    guard let pageID = shownPage?.id else { return }
                    if needsDetails {
                        pendingInspect = InspectedKey(pageID: pageID, key: key, isNew: true)
                    } else {
                        model.edit { _ = $0.addKey(key, toPage: pageID) }
                    }
                    isLibraryPresented = false
                }
            )
        }
        .sheet(item: $inspected) { item in
            KeyInspectorSheet(
                key: item.key,
                isNew: item.isNew,
                apps: session.installedApps,
                frontBundleID: session.activeBundleID,
                onSave: { key in
                    model.edit { document in
                        if item.isNew { _ = document.addKey(key, toPage: item.pageID) } else { document.updateKey(key, onPage: item.pageID) }
                    }
                },
                onDelete: item.isNew ? nil : {
                    model.edit { $0.removeKey(id: item.key.id, fromPage: item.pageID) }
                }
            )
            // The Action editor's Test buttons (§6).
            .environment(\.actionSender, sender)
        }
        .alert("Rename page", isPresented: $isRenaming) {
            TextField("Title", text: $renameText)
            Button("Rename") {
                guard let id = shownPage?.id else { return }
                model.edit { $0.renamePage(id: id, to: renameText) }
            }
            .accessibilityIdentifier("ph.deck.page.renameConfirm")
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $moreApp) { app in
            AppShortcutsSheet(app: app, sender: sender) { moreApp = nil }
        }
        // Build 38 (VG-015): the same opaque confirm sheet as the keys.
        .sheet(item: $macConfirm) { key in
            KeyRunConfirmSheet(
                title: "Run “\(key.label)”?",
                message: key.action.summary { apps[$0]?.displayName },
                onRun: { runMacKey(key) }
            )
        }
        .confirmationDialog("Delete “\(shownTitle)”?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete page", role: .destructive) { model.deleteShownPage() }
                .accessibilityIdentifier("ph.deck.page.deleteConfirm")
        } message: {
            Text("Its keys go too. You can undo this while editing.")
        }
    }

    /// The dialog open on the Mac, for the Context page's keys.
    private var dialog: DialogContext? {
        if case let .dialog(dialog) = session.uiContext { return dialog }
        return nil
    }

    private var isMacLocked: Bool {
        session.macLockState.bannerText(macName: "") != nil
    }

    private var shownTitle: String {
        shownPage?.displayTitle { apps[$0]?.displayName } ?? "Deck"
    }

    private var shownIndex: Int {
        guard let id = shownPage?.id else { return 0 }
        return pages.firstIndex { $0.id == id } ?? 0
    }

    // MARK: Header

    /// Name, pin and Edit: one row when `DeckHeaderPlan` says it
    /// fits, otherwise the name on its own row and the controls under it
    /// (iPad deck columns, Large and Huge type; VQ-024, VQ-065).
    @ViewBuilder
    private func header(grid: DeckGrid, plan: DeckHeaderPlan, showsMacMenu: Bool) -> some View {
        Group {
            if plan.isOneRow {
                // Build 38 (VG-043): the page dots are the one page
                // indicator; the counter repeated them.
                HStack(spacing: PixelHandTheme.Space.md) {
                    pageBadge
                    pageTitle
                    if showsMacMenu { macMenu }
                    pinButton
                    editButton
                }
            } else {
                VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                    HStack(spacing: PixelHandTheme.Space.md) {
                        pageBadge
                        pageTitle
                    }
                    // VG-013: at AX sizes Edit was cut by the column's edge;
                    // the controls wrap onto a second line instead.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PixelHandTheme.Space.sm) {
                            Spacer(minLength: 0)
                            if showsMacMenu { macMenu }
                            pinButton
                            editButton
                        }
                        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                            HStack(spacing: PixelHandTheme.Space.sm) {
                                if showsMacMenu { macMenu }
                                pinButton
                            }
                            editButton
                        }
                    }
                }
            }
        }
        .padding(.leading, grid.leadingMargin)
        .padding(.trailing, grid.trailingMargin)
    }

    private var pageTitle: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.xs) {
            Text(shownTitle)
                .font(.headline)
                .foregroundStyle(PixelHandTheme.ink)
                .lineLimit(typeSize.typeBand == .huge ? 2 : 1)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PixelHandTheme.ink2)
                    .lineLimit(typeSize.typeBand == .standard ? 1 : 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var pinButton: some View {
        Button {
            model.togglePin()
        } label: {
            PHGlyph(glyph: PixelGlyphs.pin, pitch: PixelPitch.chip)
                .foregroundStyle(isPinned ? PixelHandTheme.accent : PixelHandTheme.ink2)
                .frame(width: 36, height: 36)
                .background(isPinned ? PixelHandTheme.accentTint : PixelHandTheme.fill2, in: Capsule())
                .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
        .accessibilityLabel(isPinned ? "Unpin page" : "Pin page")
        .accessibilityIdentifier("ph.deck.pin")
        .help(isPinned ? "Unpin page" : "Pin page") // VG-020
        .accessibilityHint("A pinned page stays when the app in front changes")
    }

    private var editButton: some View {
        Button("Edit") {
            GestureHaptic.light.trigger()
            withAnimation(PixelHandMotion.reduced(PixelHandMotion.standard, reduceMotion: reduceMotion)) { model.isEditing = true }
        }
        .buttonStyle(.ph(.secondary, size: .small))
        .accessibilityIdentifier("ph.deck.edit")
    }

    private var isPinned: Bool {
        guard let id = shownPage?.id else { return false }
        return store.document.pinnedPageID == id
    }

    private var subtitle: String? {
        DeckHeaderPlan.subtitle(
            isPinned: isPinned,
            followsApp: model.followedBundleID != nil,
            followingOn: store.document.followFrontApp
        )
    }

    @ViewBuilder
    private var pageBadge: some View {
        if let bundleID = shownPage?.appBundleID, let icon = DeckAppIcons.image(for: bundleID, in: apps) {
            icon.resizable().interpolation(.high).scaledToFit()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
                .accessibilityHidden(true)
        } else {
            PHGlyph(glyph: pageGlyph(shownPage), pitch: PixelPitch.chip)
                .foregroundStyle(PixelHandTheme.accent)
                .frame(width: 32, height: 32)
                .background(PixelHandTheme.accentTint, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
        }
    }

    private func pageGlyph(_ page: DeckPage?) -> GlyphBitmap {
        if page?.isMacPage == true { return PixelGlyphs.mac }
        return switch page?.kind {
        case .home?: PixelGlyphs.deck
        case .context?: PixelGlyphs.click
        case .shortcuts?: PixelGlyphs.run
        case .app?: PixelGlyphs.mac
        case .custom?, nil: PixelGlyphs.deck
        }
    }

    /// Undo, the page name, the page menu and Done; the name gets its own
    /// row when one row would wrap a button (VQ-065).
    @ViewBuilder
    private func editHeader(grid: DeckGrid, plan: DeckHeaderPlan) -> some View {
        Group {
            if plan.isOneRow {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    undoButton(glyphOnly: plan.undoIsGlyphOnly)
                    editTitle
                        .frame(maxWidth: .infinity)
                    pageMenu
                    doneButton
                }
            } else {
                VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                    editTitle
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PixelHandTheme.Space.sm) {
                            undoButton(glyphOnly: plan.undoIsGlyphOnly)
                            Spacer(minLength: 0)
                            pageMenu
                            doneButton
                        }
                        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                            HStack(spacing: PixelHandTheme.Space.sm) {
                                undoButton(glyphOnly: plan.undoIsGlyphOnly)
                                pageMenu
                            }
                            doneButton
                        }
                    }
                }
            }
        }
        .padding(.leading, grid.leadingMargin)
        .padding(.trailing, grid.trailingMargin)
    }

    private var editTitle: some View {
        Text("Edit “\(shownTitle)”")
            .font(.headline)
            .foregroundStyle(PixelHandTheme.ink)
            .lineLimit(typeSize.typeBand == .huge ? 2 : 1)
    }

    @ViewBuilder
    private func undoButton(glyphOnly: Bool) -> some View {
        Button {
            model.undo()
        } label: {
            if glyphOnly {
                Image(systemName: "arrow.uturn.backward")
                    .accessibilityLabel("Undo")
            } else {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
        }
        .buttonStyle(.ph(.secondary, size: .small))
        .disabled(!model.history.canUndo)
        .keyboardShortcut("z", modifiers: .command)
        .accessibilityShowsLargeContentViewer {
            Label("Undo", systemImage: "arrow.uturn.backward")
        }
    }

    private var doneButton: some View {
        Button("Done") {
            GestureHaptic.light.trigger()
            withAnimation(PixelHandMotion.reduced(PixelHandMotion.standard, reduceMotion: reduceMotion)) { model.isEditing = false }
        }
        .buttonStyle(.ph(.primary, size: .small))
        .accessibilityIdentifier("ph.deck.done")
    }

    private var pageMenu: some View {
        Menu {
            Button {
                model.redo()
            } label: {
                Label("Redo", systemImage: "arrow.uturn.forward")
            }
            .accessibilityIdentifier("ph.deck.page.redo")
            .disabled(!model.history.canRedo)
            Section("Pages") {
                Button {
                    model.addPage(title: "Page \(pages.count + 1)", kind: .custom)
                } label: {
                    Label("New page", systemImage: "plus.rectangle.on.rectangle")
                }
                .accessibilityIdentifier("ph.deck.page.new")
                if let front = session.activeBundleID, store.document.appPage(for: front) == nil {
                    Button {
                        model.addPage(title: apps[front]?.displayName ?? "", kind: .app(bundleID: front))
                    } label: {
                        Label("Page for \(apps[front]?.displayName ?? "this app")", systemImage: "app.badge")
                    }
                    .accessibilityIdentifier("ph.deck.page.forApp")
                }
                if !store.document.pages.contains(where: { $0.kind == .context }) {
                    Button {
                        model.addPage(title: "Context", kind: .context)
                    } label: {
                        Label("Context page", systemImage: "rectangle.on.rectangle")
                    }
                    .accessibilityIdentifier("ph.deck.page.context")
                }
                if !store.document.pages.contains(where: { $0.kind == .shortcuts }) {
                    Button {
                        model.addPage(title: "Mac shortcuts", kind: .shortcuts)
                    } label: {
                        Label("Mac shortcuts page", systemImage: "square.stack.3d.up")
                    }
                    .accessibilityIdentifier("ph.deck.page.macShortcuts")
                }
            }
            macSection
            Section {
                Button {
                    renameText = shownPage?.title ?? ""
                    isRenaming = true
                } label: {
                    Label("Rename page", systemImage: "pencil")
                }
                .accessibilityIdentifier("ph.deck.page.rename")
                Toggle(isOn: Binding(get: { store.document.followFrontApp }, set: { model.setFollowsFrontApp($0) })) {
                    Label("Follow front app", systemImage: "arrow.triangle.2.circlepath")
                }
                .accessibilityIdentifier("ph.deck.page.followFrontApp")
                if shownPage?.isDeletable == true {
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Label("Delete page", systemImage: "trash")
                    }
                    .accessibilityIdentifier("ph.deck.page.delete")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(PixelHandTheme.ink)
                .frame(width: 36, height: 36)
                .background(PixelHandTheme.fill2, in: Circle())
                .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                .contentShape(Rectangle())
        }
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
        .accessibilityLabel("Page options")
        .accessibilityIdentifier("ph.deck.pageMenu")
        .help("Page options") // VG-020
    }

    // MARK: Pages

    private func pager(grid: DeckGrid, asRows: Bool) -> some View {
        TabView(selection: Binding(
            get: { shownPage?.id ?? "" },
            set: { model.select(pageID: $0) }
        )) {
            ForEach(pages) { page in
                pageContent(page, grid: grid, asRows: asRows)
                    .tag(page.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .animation(PixelHandMotion.reduced(PixelHandMotion.standard, reduceMotion: reduceMotion), value: shownPage?.id)
    }

    @ViewBuilder
    private func pageContent(_ page: DeckPage, grid: DeckGrid, asRows: Bool) -> some View {
        let editing = model.isEditing && isUnlocked
        let shelved = PixelHandPerf.measure(.deckRender) { shelvedKeys(on: page, editing: editing) }
        let keys = shelved.keys
        let target = suggestionTarget(page)
        if keys.isEmpty && !editing && target == nil {
            emptyPage(page)
                .padding(.leading, grid.leadingMargin)
                .padding(.trailing, grid.trailingMargin)
                .padding(.bottom, PixelHandTheme.Space.sm)
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: PixelHandTheme.Space.md) {
                    if keys.isEmpty && !editing {
                        emptyPage(page)
                    } else if asRows {
                        LazyVStack(spacing: PixelHandTheme.Space.sm) {
                            ForEach(keys) { shown in keyView(shown, page: page, grid: grid, asRow: true, caption: shelved.captions[shown.id]) }
                            if let more = shelved.more { moreRow(more) }
                            if editing { addRow }
                        }
                    } else {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.fixed(grid.keySize), spacing: grid.gutter), count: grid.columns),
                            alignment: .leading,
                            spacing: grid.gutter
                        ) {
                            ForEach(keys) { shown in keyView(shown, page: page, grid: grid, asRow: false, caption: shelved.captions[shown.id]) }
                            if let more = shelved.more { moreKey(more, size: grid.keySize) }
                            if editing {
                                // Build 38 (VG-042): "Add key" is the one
                                // empty slot. The grey dashed slots after it
                                // looked tappable and did nothing visible.
                                addKey(size: grid.keySize)
                            }
                        }
                    }
                    if let target {
                        // Ready-made Actions for the app (§6, actions-palette).
                        ActionSuggestionsPanel(
                            bundleID: target,
                            appName: apps[target]?.displayName ?? page.displayTitle { apps[$0]?.displayName },
                            sender: sender,
                            apps: apps
                        )
                        DeckSuggestionsPanel(
                            bundleID: target,
                            appName: apps[target]?.displayName ?? page.displayTitle { apps[$0]?.displayName },
                            isFrontApp: target == session.activeBundleID,
                            sender: sender,
                            apps: apps,
                            grid: grid,
                            asRows: asRows
                        )
                    }
                }
                .padding(.leading, grid.leadingMargin)
                .padding(.trailing, grid.trailingMargin)
                .padding(.top, editing ? 14 : 2)
                .padding(.bottom, PixelHandTheme.Space.lg)
            }
        }
    }

    /// The app a page suggests keys for (UX-021): an app page's own app,
    /// or the front app on the Context page. `nil` in the free plan.
    private func suggestionTarget(_ page: DeckPage) -> String? {
        guard isUnlocked else { return nil }
        switch page.kind {
        case let .app(bundleID): return bundleID
        case .context: return session.activeBundleID
        case .home, .shortcuts, .custom: return nil
        }
    }

    private func keyView(_ shown: DeckShownKey, page: DeckPage, grid: DeckGrid, asRow: Bool, caption: String? = nil) -> some View {
        let editing = model.isEditing && isUnlocked
        // The front app's keys belong to that app's page; dialog buttons
        // only exist while the dialog is open.
        let canEdit = shown.isEditable
        return DeckKeyButton(
            key: shown.key,
            sender: sender,
            apps: apps,
            size: grid.keySize,
            asRow: asRow,
            isEditing: editing && canEdit,
            onEdit: { inspect(shown, page: page) },
            onRemove: { model.edit { $0.removeKey(id: shown.id, fromPage: page.id) } },
            caption: caption
        )
        .opacity(editing && !canEdit ? 0.45 : 1)
        // Build 33 fixes: the scroll keys' display height, and no context
        // menu on a held key outside edit mode (its long press would end
        // the hold).
        .environment(\.deckScrollHeight, DeckScrollKeys.visibleHeight(displays: session.mirrorDisplays, selectedID: session.selectedMirrorDisplayID))
        .contextMenu {
            if canEdit, editing || DeckScrollKeys.press(for: shown.key) == .tap {
                keyMenu(shown, page: page)
            }
        }
        .modifier(ReorderModifier(isOn: editing && shown.source == .stored, keyID: shown.id) { dragged in
            model.edit { $0.moveKey(id: dragged, onto: shown.id, onPage: page.id) }
        })
        .accessibilityActions {
            if editing && shown.source == .stored {
                Button("Move earlier") { model.edit { $0.nudgeKey(id: shown.id, by: -1, onPage: page.id) } }
                Button("Move later") { model.edit { $0.nudgeKey(id: shown.id, by: 1, onPage: page.id) } }
            }
        }
    }

    @ViewBuilder
    private func keyMenu(_ shown: DeckShownKey, page: DeckPage) -> some View {
        Button {
            model.isEditing = true
            inspect(shown, page: page)
        } label: {
            Label("Edit key", systemImage: "slider.horizontal.3")
        }
        .accessibilityIdentifier("ph.deck.key.edit")
        // A key that types always asks first (OT-8): no switch to offer.
        if shown.key.asksFirstLockReason == nil {
            Button {
                var key = shown.key
                key.confirm.toggle()
                model.edit { $0.updateKey(key, onPage: page.id) }
            } label: {
                Label(shown.key.confirm ? "Run without asking" : "Ask before running", systemImage: shown.key.confirm ? "checkmark.circle" : "questionmark.circle")
            }
            .accessibilityIdentifier("ph.deck.key.confirm")
        }
        Button {
            var key = shown.key
            key.pinnedToFirstRow.toggle()
            model.edit { $0.updateKey(key, onPage: page.id) }
        } label: {
            Label(shown.key.pinnedToFirstRow ? "Unpin from first row" : "Pin to first row", systemImage: "pin")
        }
        .accessibilityIdentifier("ph.deck.key.pinFirstRow")
        Button {
            model.edit { _ = $0.duplicateKey(id: shown.id, onPage: page.id, frontBundleID: session.activeBundleID) }
        } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }
        .accessibilityIdentifier("ph.deck.key.duplicate")
        Button(role: .destructive) {
            model.edit { $0.removeKey(id: shown.id, fromPage: page.id) }
        } label: {
            Label(shown.source == .curated ? "Hide" : "Remove", systemImage: "minus.circle")
        }
        .accessibilityIdentifier("ph.deck.key.remove")
    }

    private func inspect(_ shown: DeckShownKey, page: DeckPage) {
        inspected = InspectedKey(pageID: page.id, key: shown.key, isNew: false)
    }

    private func presentPendingInspector() {
        guard let pending = pendingInspect else { return }
        pendingInspect = nil
        inspected = pending
    }

    private func addKey(size: CGFloat) -> some View {
        DeckKey(title: "Add key", glyph: PixelGlyphs.add, size: size, kind: .ghost) {
            isLibraryPresented = true
        }
        .accessibilityLabel("Add key")
        .accessibilityHint("Opens the action library")
    }

    private var addRow: some View {
        DeckKeyRow(title: "Add key", glyph: PixelGlyphs.add) {
            isLibraryPresented = true
        }
        .overlay {
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.key, style: .continuous)
                .strokeBorder(PixelHandTheme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .allowsHitTesting(false)
        }
    }

    private func emptyPage(_ page: DeckPage) -> some View {
        let appName = page.appBundleID.flatMap { apps[$0]?.displayName }
        let message: String = switch page.kind {
        case .shortcuts: "Add a key that runs a Mac shortcut from the Shortcuts app."
        case .context: "Keys for the app in front show here."
        default: appName.map { "Add keys for \($0) from the action library." } ?? "Add keys from the action library."
        }
        return PixelSurface(cornerRadius: PixelHandTheme.Radius.pane) {
            PHEmptyState(
                glyph: PixelGlyphs.deck,
                title: "No keys yet",
                message: message,
                primaryTitle: "Add keys",
                primaryAction: {
                    model.isEditing = true
                    isLibraryPresented = true
                }
            )
            // VQ-098: the floating tile covered "No keys yet" at AX3 and
            // most of this at AX5. Only the page on screen reports (the
            // pager keeps its neighbours alive off screen).
            .mirrorTileKeepOut(.deckEmptyState, owner: sender, isActive: page.id == shownPage?.id)
        }
    }

    // MARK: Shelves (08-Deck-Rethink §2–§4)

    /// What a page shows outside edit mode: an app page's ranked
    /// essentials, the Context page's own keys then the front app's
    /// essentials; every other page (and every page while editing) as
    /// stored. `more` is the app whose other shortcuts the "More" key
    /// opens, with how many there are.
    private func shelvedKeys(on page: DeckPage, editing: Bool) -> ShelvedKeys {
        let all = store.document.shownKeys(on: page, frontBundleID: session.activeBundleID, dialog: dialog)
        guard !editing else { return ShelvedKeys(keys: all) }
        let bundleID: String
        switch page.kind {
        case let .app(id): bundleID = id
        case .context:
            guard let front = session.activeBundleID else { return ShelvedKeys(keys: all) }
            bundleID = front
        default:
            return ShelvedKeys(keys: all)
        }
        let layout = shortcuts.shelves(for: bundleID, appName: apps[bundleID]?.displayName)
        var captions: [String: String] = [:]
        for item in layout.page { if let caption = item.label.caption { captions[item.id] = caption } }
        let more = layout.more.isEmpty ? nil : apps[bundleID].map { MoreShortcuts(app: $0, count: layout.more.count) }
        if page.kind == .context {
            // The page's own keys and the dialog's buttons stay; the front
            // app's keys are its essentials.
            let own = all.filter { $0.source != .frontApp }
            let front = layout.page.map { DeckShownKey(key: $0.key, source: .frontApp) }
            return ShelvedKeys(keys: own + front, captions: captions, more: more)
        }
        let shown = layout.page.map { DeckShownKey(key: $0.key, source: $0.source) }
        // Keys a chip can't be ranked as (none today) stay after them.
        let ranked = Set(layout.ranked.map(\.id))
        let rest = all.filter { !ranked.contains($0.id) }
        return ShelvedKeys(keys: shown + rest, captions: captions, more: more)
    }

    private func moreKey(_ more: MoreShortcuts, size: CGFloat) -> some View {
        DeckKey(title: "More", glyph: PixelGlyphs.deck, chord: "\(more.count)", size: size, kind: .ghost) {
            GestureHaptic.light.trigger()
            moreApp = more.app
        }
        .accessibilityLabel("More shortcuts for \(more.app.displayName), \(more.count)")
        .accessibilityIdentifier("ph.deck.more")
    }

    private func moreRow(_ more: MoreShortcuts) -> some View {
        DeckKeyRow(title: "More (\(more.count))", glyph: PixelGlyphs.deck) {
            GestureHaptic.light.trigger()
            moreApp = more.app
        }
        .accessibilityLabel("More shortcuts for \(more.app.displayName), \(more.count)")
        .accessibilityIdentifier("ph.deck.more")
    }

    // MARK: Mac group

    /// The Mac page's keys, or the Mac set when the deck has no Mac page.
    private var macKeys: [PixelHandCore.DeckKey] {
        store.document.macPage?.keys ?? ShortcutShelves.defaultMacKeys
    }

    @ViewBuilder
    private var macSection: some View {
        Section("Mac") {
            ForEach(macKeys) { key in
                Button {
                    if key.asksFirst { macConfirm = key } else { runMacKey(key) }
                } label: {
                    Text(key.label)
                }
            }
            if let mac = store.document.macPage {
                Button {
                    model.select(pageID: mac.id)
                } label: {
                    Label("Mac page", systemImage: "desktopcomputer")
                }
                .accessibilityIdentifier("ph.deck.macPage")
            }
        }
    }

    /// The header's ⋯ outside edit mode: the Mac group (§2).
    private var macMenu: some View {
        Menu {
            macSection
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(PixelHandTheme.ink)
                .frame(width: 36, height: 36)
                .background(PixelHandTheme.fill2, in: Circle())
                .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
        .accessibilityLabel("Mac keys")
        .accessibilityIdentifier("ph.deck.macMenu")
        .help("Mac keys") // VG-020
    }

    private func runMacKey(_ key: PixelHandCore.DeckKey) {
        GestureHaptic.medium.trigger()
        let action = key.action
        let sender = sender
        Task { @MainActor in _ = await sender.sendConfirmed(action) }
    }

    // MARK: Page dots

    @ViewBuilder
    private var pageDots: some View {
        if pages.count > 1 {
            // DA-046: each dot is 20 (12) × 28 pt, under the 44 pt minimum.
            // The row is one 44 pt-tall target: a tap anywhere along it, gaps
            // included, picks the dot's slot, and a finger can scrub across
            // (`HitTargetPlan.pageIndex`). The dots keep their size and the
            // row its 28 pt of layout.
            let dotWidth: CGFloat = pages.count > 8 ? 12 : 20
            let dotGap: CGFloat = 6
            HStack(spacing: dotGap) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    Button {
                        model.select(pageID: page.id)
                    } label: {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(index == shownIndex ? PixelHandTheme.accent : PixelHandTheme.ink3)
                            .frame(width: 6, height: 6)
                            .frame(width: dotWidth, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(page.displayTitle { apps[$0]?.displayName })
                    .accessibilityAddTraits(index == shownIndex ? [.isSelected, .isButton] : .isButton)
                    .accessibilityIdentifier("ph.deck.pageDot")
                }
            }
            .padding(.horizontal, dotGap / 2)
            .frame(height: PixelHandTheme.ControlHeight.hit)
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard let index = HitTargetPlan.pageIndex(
                                    atX: Double(value.location.x),
                                    slotWidth: Double(dotWidth + dotGap),
                                    count: pages.count
                                ), index != shownIndex else { return }
                                model.select(pageID: pages[index].id)
                            }
                    )
            }
            .padding(.vertical, -(PixelHandTheme.ControlHeight.hit - 28) / 2)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pages")
            .padding(.bottom, PixelHandTheme.Space.xs)
        }
    }

    // MARK: Free plan

    /// The free plan's deck: one empty state whose button carries the Pro
    /// lock (OR-03: no upsell card; the paywall opens from the button).
    private var lockedState: some View {
        PixelSurface(cornerRadius: PixelHandTheme.Radius.pane) {
            PHEmptyState(
                glyph: PixelGlyphs.deck,
                title: "Decks",
                message: "Keys for every app, built from their real menus.",
                primaryTitle: "Show decks",
                primaryAction: {},
                primaryRequires: .decks
            )
        }
    }
}

/// A key the inspector is open for.
struct InspectedKey: Identifiable {
    let pageID: String
    let key: PixelHandCore.DeckKey
    let isNew: Bool
    var id: String { pageID + "/" + key.id }
}

/// Drag a stored key onto another to reorder (edit mode only).
private struct ReorderModifier: ViewModifier {
    let isOn: Bool
    let keyID: String
    let onDrop: (String) -> Void

    @State private var isTargeted = false

    func body(content: Content) -> some View {
        if isOn {
            content
                .draggable(keyID)
                .dropDestination(for: String.self) { items, _ in
                    guard let dragged = items.first, dragged != keyID else { return false }
                    GestureHaptic.selection.trigger()
                    onDrop(dragged)
                    return true
                } isTargeted: { isTargeted = $0 }
                .scaleEffect(isTargeted ? 1.06 : 1)
                .animation(.snappy(duration: 0.15), value: isTargeted)
        } else {
            content
        }
    }
}

/// A page's keys after the shelves, with the menu captions and the
/// "More" key's target.
private struct ShelvedKeys {
    var keys: [DeckShownKey]
    var captions: [String: String] = [:]
    var more: MoreShortcuts?
}

/// The app the "More" key opens the Shortcuts sheet for, and how many
/// shortcuts wait there.
private struct MoreShortcuts {
    let app: InstalledAppInfo
    let count: Int
}
