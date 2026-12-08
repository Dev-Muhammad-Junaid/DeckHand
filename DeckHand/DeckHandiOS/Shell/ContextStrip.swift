//
//  ContextStrip.swift
//  DeckHandiOS – Shell
//
//  The context strip (UX-005): one scrolling row of `ContextChip`s between
//  the canvas and the app dock. What it shows comes from
//  `ContextStripPlan`: a dialog's buttons first (default first on compact),
//  otherwise the front app's chips, then text editing when a field has focus,
//  then "More" (the rest of the app's shortcuts, in the Shortcuts sheet):
//  a solid chip with the ⋯ glyph, pinned after the row (build 38, VG-034).
//  The app's chips are its ranked essentials (`ShortcutStore.stripBindings`,
//  `08-Deck-Rethink.md` §2–§4): at most 6, short titles, a category glyph,
//  never a Mac key; a press is counted on the device for the ranking. Free plan:
//  labelled media keys (Previous, Play/Pause, Next) and a dashed
//  "App chips · Pro" chip.
//
//  Dynamic Type bands (`07-Polish-Spec.md` §6): standard is one row; large
//  wraps into two rows with the chord under the label (the chip does that);
//  huge collapses into one "Actions" button that opens a menu.
//
//  On short windows the app dock folds into a leading app chip
//  (`foldedApps`): the front app's icon with a menu of running apps.
//  Board: `.strip`, `.chip`, `.chip--app` (iPhone SE).
//

import SwiftUI

struct ContextStrip: View {
    let sender: TrackpadSender
    let mode: ContextStripPlan.Mode
    let frontApp: InstalledAppInfo?
    let bindings: [AppShortcutBinding]
    /// Used Actions that lead the chips (08-Deck-Rethink §6).
    var actions: [PixelHandCore.DeckKey] = []
    /// When set, the dock is folded into a leading app chip with these apps.
    var foldedApps: [InstalledAppInfo]?
    var margin: CGFloat = PixelHandTheme.Space.lg
    let onOpenAppSheet: (InstalledAppInfo) -> Void
    let onActivate: (InstalledAppInfo) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.typeBand == .huge {
                hugeRow
            } else {
                HStack(spacing: PixelHandTheme.Space.xs) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        content
                            .padding(.leading, margin)
                            .padding(.trailing, TrailingFade.overflowWidth)
                            .padding(.vertical, PixelHandTheme.Space.xs)
                    }
                    // VQ-088: a chip wide, so a label cut at the edge reads as
                    // "more this way" (24 pt went unseen).
                    .mask { TrailingFade() }
                    // Build 33 (`test37`): More is pinned after the row, so
                    // it is always in view and tappable. At the end of the
                    // scrolling row it sat past the edge, under the fade,
                    // whenever the chips filled the width.
                    if pinsMore {
                        StripChip(item: .moreShortcuts, sender: sender, frontApp: frontApp, onOpenAppSheet: onOpenAppSheet)
                            .fixedSize()
                            .padding(.trailing, margin)
                            .padding(.vertical, PixelHandTheme.Space.xs)
                            // Build 38 (VG-034): nothing of the row shows
                            // through or beside it; above the row in z.
                            .zIndex(1)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContextStripPlan.accessibilityLabel(mode: mode, appName: frontApp?.displayName))
        .accessibilityIdentifier("ph.strip")
    }

    // MARK: Standard and large bands

    /// More sits outside the scrolling row (standard and large bands).
    private var pinsMore: Bool {
        items.contains { if case .moreShortcuts = $0 { return true } else { return false } }
    }

    @ViewBuilder
    private var content: some View {
        // More is pinned beside the row (`pinsMore`), not scrolled with it.
        let items = self.items.filter { if case .moreShortcuts = $0 { return false } else { return true } }
        if typeSize.typeBand == .large, items.count > 2 {
            // Two rows: the first half, then the rest, so reading order
            // still runs left to right, top to bottom.
            let split = (items.count + 1) / 2
            HStack(alignment: .top, spacing: PixelHandTheme.Space.sm) {
                leading
                VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                    row(Array(items[..<split]))
                    row(Array(items[split...]))
                }
            }
        } else {
            HStack(spacing: PixelHandTheme.Space.sm) {
                leading
                row(items)
            }
        }
    }

    private func row(_ items: [StripItem]) -> some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            ForEach(items) { item in
                StripChip(item: item, sender: sender, frontApp: frontApp, onOpenAppSheet: onOpenAppSheet)
            }
        }
    }

    @ViewBuilder
    private var leading: some View {
        if let foldedApps {
            FoldedDockChip(frontApp: frontApp, apps: foldedApps, onActivate: onActivate, onShortcuts: onOpenAppSheet)
        }
        if case .dialog(let title, let message, _) = mode, typeSize.typeBand == .standard,
           let text = [title, message].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PixelHandTheme.ink2)
                .lineLimit(2)
                .frame(maxWidth: 96, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Huge band

    private var hugeRow: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            leading
            Menu {
                ForEach(menuItems) { item in
                    Button(item.title) { StripChip.perform(item, sender: sender, frontApp: frontApp, onOpenAppSheet: onOpenAppSheet) }
                }
            } label: {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    PHGlyph(glyph: PixelGlyphs.deck, pitch: PixelPitch.chip)
                        .foregroundStyle(PixelHandTheme.accent)
                    Text(menuTitle)
                        .font(.phChip)
                        .foregroundStyle(PixelHandTheme.ink)
                        .lineLimit(2)
                }
                .padding(.horizontal, PixelHandTheme.Space.lg)
                .frame(minHeight: PixelHandTheme.ControlHeight.standard)
                .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous)
                        .strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline)
                )
            }
            .disabled(menuItems.isEmpty)
            .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
            .accessibilityIdentifier("ph.strip.actions")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, margin)
        .padding(.vertical, PixelHandTheme.Space.xs)
    }

    /// The huge band's menu: everything that does something.
    private var menuItems: [StripItem] {
        items.filter { item in
            if case .idle = item { return false }
            if case .proUpsell = item { return false }
            return true
        }
    }

    private var menuTitle: String {
        if case .dialog = mode { return "Dialog buttons" }
        return "Actions"
    }

    // MARK: Items

    private var items: [StripItem] {
        switch mode {
        case .dialog(_, _, let buttons):
            return buttons.map(StripItem.dialog)
        case .app(let limit, let editing):
            let leading = actions.prefix(limit).map(StripItem.action)
            var result = leading + bindings.prefix(max(0, limit - leading.count)).map(StripItem.shortcut)
            if let editing {
                // Build 38 (VG-057): only the editing chips the keyboard
                // doesn't cover (`ContextStripPlan.editingActionIDs`).
                let kept = ContextStripPlan.editingActionIDs(for: editing)
                let actions = TextFieldAction.actions(for: editing)
                result += kept.compactMap { id in actions.first { $0.id == id } }.map(StripItem.edit)
            }
            if frontApp != nil {
                result.append(.moreShortcuts)
            }
            return result
        case .idle:
            return [.idle]
        case .free:
            return [.media(.previous), .media(.playPause), .media(.next), .proUpsell]
        }
    }
}

// MARK: - Items

enum StripItem: Identifiable {
    case dialog(DialogButton)
    case shortcut(AppShortcutBinding)
    /// A used Action from the app's page (§6): asks its questions first.
    case action(PixelHandCore.DeckKey)
    case edit(TextFieldAction)
    case media(MediaKey)
    case moreShortcuts
    case proUpsell
    case idle

    var id: String {
        switch self {
        case .dialog(let button): "dialog-\(button.id)"
        case .shortcut(let binding): "shortcut-\(binding.id)"
        case .action(let key): "action-\(key.id)"
        case .edit(let action): "edit-\(action.id)"
        case .media(let key): "media-\(key.rawValue)"
        case .moreShortcuts: "more"
        case .proUpsell: "pro"
        case .idle: "idle"
        }
    }

    var title: String {
        switch self {
        case .dialog(let button): button.title
        case .shortcut(let binding): binding.shortDisplayName
        case .action(let key): key.label
        case .edit(let action): action.label
        case .media(.previous): "Previous track"
        case .media(.playPause): "Play or pause"
        case .media(.next): "Next track"
        case .moreShortcuts: "More"
        // VG-017: the Deck rethink retired "App chips".
        case .proUpsell: "Deck keys · Pro"
        // VQ-091: short enough for the landscape rail ("…front c…" was
        // cut there); VoiceOver still hears "on the Mac".
        case .idle: "Bring an app to the front"
        }
    }
}

/// One chip with its own delivery receipt.
private struct StripChip: View {
    let item: StripItem
    let sender: TrackpadSender
    let frontApp: InstalledAppInfo?
    let onOpenAppSheet: (InstalledAppInfo) -> Void

    @State private var delivery = DeliveryTracker()

    var body: some View {
        switch item {
        case .dialog(let button):
            chip(title: button.title, chord: button.isDefault ? "↩" : (button.isCancel ? "esc" : nil),
                 kind: button.isDefault ? .defaultAction : .dialog)
        case .shortcut(let binding):
            chip(
                title: binding.shortDisplayName,
                glyph: ShortcutLabel.make(displayName: binding.displayName, menu: binding.category, appName: nil).glyph,
                chord: binding.keyGlyphs
            )
        case .action(let key):
            chip(title: key.label, glyph: PixelGlyphs.named(PaletteCatalog.glyphName(for: key)) ?? PixelGlyphs.build)
        case .edit(let action):
            chip(title: action.label, chord: ChordText.glyphs(action.keys))
        case .media(let key):
            // Labelled, so they read as media keys, not navigation (VQ-056).
            chip(title: Self.shortTitle(for: key), glyph: Self.glyph(for: key), spokenTitle: item.title)
        case .moreShortcuts:
            // Build 38 (VG-034, VG-021): a solid chip with the ⋯ glyph. The
            // dashed outline had no fill, so the faded chip scrolling under
            // the row's end showed through it, and dashed means a ghost or
            // a suggestion, which More isn't.
            ContextChip(
                title: "More",
                glyph: ShellGlyphs.more,
                kind: .standard,
                accessibilityTitle: frontApp.map { "More shortcuts for \($0.displayName)" } ?? "More shortcuts",
                identifier: "ph.chip.more"
            ) {
                if let frontApp { onOpenAppSheet(frontApp) }
            }
        case .proUpsell:
            // VG-021: the lock says Pro; dashed is for ghosts only. VG-017: "Deck keys".
            ContextChip(title: "Deck keys · Pro", glyph: PixelGlyphs.lock, kind: .standard, accessibilityTitle: "Deck keys, Pro") {}
                .requiresPro(.decks)
        case .idle:
            HStack(spacing: PixelHandTheme.Space.sm) {
                StatusPixel(state: .off, size: 6)
                Text(item.title)
                    .font(.subheadline)
                    .foregroundStyle(PixelHandTheme.ink3)
                    .lineLimit(1)
            }
            .frame(minHeight: PixelHandTheme.ControlHeight.standard)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Bring an app to the front on the Mac")
        }
    }

    private func chip(title: String, glyph: GlyphBitmap? = nil, chord: String? = nil, kind: ContextChip.Kind = .standard, spokenTitle: String? = nil) -> some View {
        ContextChip(title: title, glyph: glyph, chord: chord, kind: kind, delivery: delivery.state, accessibilityTitle: spokenTitle ?? title) {
            Self.haptic(for: item).trigger()
            Task { await DeliveryTracker.run($delivery) { await Self.send(item, sender: sender) } }
        }
    }

    // Shared with the huge band's menu.

    @MainActor
    static func perform(_ item: StripItem, sender: TrackpadSender, frontApp: InstalledAppInfo?, onOpenAppSheet: (InstalledAppInfo) -> Void) {
        switch item {
        case .moreShortcuts:
            if let frontApp { onOpenAppSheet(frontApp) }
        case .proUpsell, .idle:
            break
        default:
            haptic(for: item).trigger()
            Task { _ = await send(item, sender: sender) }
        }
    }

    @MainActor
    static func send(_ item: StripItem, sender: TrackpadSender) async -> CommandDelivery {
        switch item {
        case .dialog(let button):
            return await sender.sendConfirmed(.contextAction(id: button.id))
        case .shortcut(let binding):
            ShortcutStore.shared.recordPress(bundleID: binding.bundleID, keyID: binding.id)
            return await sender.sendConfirmed(.appShortcut(bundleID: binding.bundleID, keys: binding.keys))
        case .action(let key):
            let outcome = await ActionRunner.run(
                key.action, title: key.label, confirm: key.confirm,
                asker: AskMePresenter.shared, sender: sender,
                frontApp: TypingTarget.shared.frontApp
            )
            guard case let .sent(delivery) = outcome else { return .sent }
            if let bundleID = ActionRunner.usageBundleID(for: key.action) {
                ShortcutStore.shared.recordPress(bundleID: bundleID, keyID: key.id)
            }
            return delivery
        case .edit(let action):
            return await sender.sendConfirmed(.shortcut(keys: action.keys))
        case .media(let key):
            return await sender.sendConfirmed(.media(key: key))
        case .moreShortcuts, .proUpsell, .idle:
            return .sent
        }
    }

    static func haptic(for item: StripItem) -> GestureHaptic {
        switch item {
        case .dialog(let button): button.isDefault ? .medium : .light
        case .shortcut: .medium
        default: .light
        }
    }

    static func shortTitle(for key: MediaKey) -> String {
        switch key {
        case .previous: "Previous"
        case .playPause: "Play/Pause"
        case .next: "Next"
        }
    }

    static func glyph(for key: MediaKey) -> GlyphBitmap {
        switch key {
        case .previous: PixelGlyphs.spaceLeft
        case .playPause: PixelGlyphs.play
        case .next: PixelGlyphs.spaceRight
        }
    }
}

/// The app dock folded into the strip on short windows: the front app's
/// icon and a chevron; the menu switches apps or opens the shortcuts.
private struct FoldedDockChip: View {
    let frontApp: InstalledAppInfo?
    let apps: [InstalledAppInfo]
    let onActivate: (InstalledAppInfo) -> Void
    let onShortcuts: (InstalledAppInfo) -> Void

    var body: some View {
        Menu {
            if let frontApp {
                Button("Shortcuts for \(frontApp.displayName)") { onShortcuts(frontApp) }
                Divider()
            }
            ForEach(apps) { app in
                Button {
                    GestureHaptic.medium.trigger()
                    onActivate(app)
                } label: {
                    if app.bundleID == frontApp?.bundleID {
                        Label(app.displayName, systemImage: "checkmark")
                    } else {
                        Text(app.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: PixelHandTheme.Space.sm) {
                if let frontApp {
                    AppIconTile(app: frontApp, side: 28)
                } else {
                    StatusPixel(state: .off, size: 8)
                        .frame(width: 28, height: 28)
                }
                PHChevron(direction: .up)
            }
            .padding(.leading, 6)
            .padding(.trailing, PixelHandTheme.Space.sm)
            .frame(minHeight: PixelHandTheme.ControlHeight.standard)
            .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous)
                    .strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline)
            )
        }
        .menuOrder(.fixed)
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
        .accessibilityLabel(frontApp.map { "\($0.displayName), switch app" } ?? "Switch app")
    }
}
