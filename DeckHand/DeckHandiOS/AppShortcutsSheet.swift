//
//  AppShortcutsSheet.swift
//  DeckHandiOS
//
//  Bottom sheet that lists every shortcut bound to a specific macOS app,
//  lets the user trigger one with a tap, and manage (add / edit / delete)
//  custom bindings. Shown from the dock's and the strip's "Shortcuts" items
//  and the Deck's "More…" chip (`08-Deck-Rethink.md` §2): every
//  shortcut grouped by menu, searchable, with short titles and category
//  glyphs (§4). An import goes through the shelves and says how many keys
//  went to the app and how many to More.
//

import SwiftUI
import UIKit

struct AppShortcutsSheet: View {
    let app: InstalledAppInfo
    let sender: TrackpadSender
    let onDismiss: () -> Void

    @ObservedObject private var store = ShortcutStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editing: AppShortcutBinding?
    @State private var isAdding = false
    @State private var isImporting = false
    @State private var importBanner: String?
    @State private var query = ""

    private var allBindings: [AppShortcutBinding] { store.bindings(for: app.bundleID) }

    /// What the list shows: everything, or what matches the search (title,
    /// menu or chord).
    private var bindings: [AppShortcutBinding] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return allBindings }
        return allBindings.filter { binding in
            binding.displayName.localizedCaseInsensitiveContains(needle)
                || (binding.effectiveCategory?.localizedCaseInsensitiveContains(needle) ?? false)
                || binding.keyGlyphs.localizedCaseInsensitiveContains(needle)
        }
    }

    /// Per-session expand/collapse state for category sections. Defaults are
    /// set lazily in `isExpanded(_:)` — system-ish categories (Window, Help,
    /// Apple) start collapsed, everything else expanded.
    @State private var expandedOverrides: [String: Bool] = [:]

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    // MARK: - Sectioning

    /// Top-level menus that the user almost certainly doesn't care about by
    /// default — these come from macOS itself and appear in every app's
    /// menu bar. Start collapsed; expose a disclosure chevron so the user
    /// can still dig in when they want a window-tiling shortcut.
    private static let collapsedByDefault: Set<String> = [
        "Window", "Help", "Apple", "Services", "Edit"
    ]

    private struct Section: Identifiable {
        let id: String            // "" = "My Shortcuts"
        let title: String
        let bindings: [AppShortcutBinding]
        let collapsible: Bool
    }

    private var sections: [Section] {
        var uncategorized: [AppShortcutBinding] = []
        var grouped: [String: [AppShortcutBinding]] = [:]
        var insertionOrder: [String] = []

        for binding in bindings {
            if let category = binding.effectiveCategory {
                if grouped[category] == nil {
                    grouped[category] = []
                    insertionOrder.append(category)
                }
                grouped[category]!.append(binding)
            } else {
                uncategorized.append(binding)
            }
        }

        var result: [Section] = []
        if !uncategorized.isEmpty {
            result.append(Section(
                id: "",
                title: "My shortcuts",
                bindings: uncategorized,
                collapsible: false
            ))
        }

        // App-specific menus (File, View, app name) first, then system menus.
        let sorted = insertionOrder.sorted { lhs, rhs in
            let lSystem = Self.collapsedByDefault.contains(lhs)
            let rSystem = Self.collapsedByDefault.contains(rhs)
            if lSystem != rSystem { return !lSystem }   // non-system first
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
        for category in sorted {
            result.append(Section(
                id: category,
                title: category,
                bindings: grouped[category] ?? [],
                collapsible: true
            ))
        }
        return result
    }

    private func isExpanded(_ section: Section) -> Bool {
        if let override = expandedOverrides[section.id] { return override }
        return !Self.collapsedByDefault.contains(section.id)
    }

    private func toggle(_ section: Section) {
        withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
            expandedOverrides[section.id] = !isExpanded(section)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PixelHandTheme.color(PaletteTokens.canvas, for: colorScheme).ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                            .padding(.horizontal, 20)
                            .padding(.top, 4)
                            .padding(.bottom, 18)

                        if allBindings.isEmpty {
                            emptyState
                        } else if bindings.isEmpty {
                            Text("No shortcuts match “\(query)”")
                                .font(.subheadline)
                                .foregroundStyle(PixelHandTheme.ink2)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 32)
                                // Build 38 (`test37`, `test58`): an ID the
                                // walks find it by.
                                .accessibilityIdentifier("ph.apps.shortcuts.noMatch")
                        } else {
                            ForEach(sections) { section in
                                sectionView(section)
                            }
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let banner = importBanner {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .accessibilityHidden(true)
                        Text(banner)
                            .font(.system(.footnote, design: .rounded, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(PixelHandTheme.accent)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(PixelHandTheme.color(PaletteTokens.fill, for: colorScheme))
                    .transition(.opacity) // Glyph rule: status rows fade, never slide.
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done", action: onDismiss)
                        .font(.system(.subheadline, design: .rounded, weight: .medium))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            isAdding = true
                        } label: {
                            Label("New shortcut", systemImage: "plus")
                        }
                        Button {
                            importFromApp()
                        } label: {
                            Label("Import from \(app.displayName)", systemImage: "square.and.arrow.down")
                        }
                        .disabled(isImporting)
                        if !CuratedShortcuts.bindings(for: app.bundleID).isEmpty,
                           (store.hiddenCuratedIDs[app.bundleID]?.isEmpty == false) {
                            Button {
                                store.restoreCurated(for: app.bundleID)
                            } label: {
                                Label("Restore built-in", systemImage: "arrow.counterclockwise")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("Shortcut options")
                }
                // UX-018: the dot wave instead of a spinner, beside the menu
                // (a menu label in a toolbar can't host an animated view).
                ToolbarItem(placement: .topBarTrailing) {
                    if isImporting {
                        DotWave(pitch: 3, label: "Importing shortcuts")
                    }
                }
            }
            .navigationTitle("Shortcuts")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search \(app.displayName)’s shortcuts")
        }
        .accessibilityIdentifier("ph.apps.shortcuts")
        .onReceive(NotificationCenter.default.publisher(for: .appMenuShortcutsImported)) { note in
            guard let bundleID = note.userInfo?["bundleID"] as? String,
                  bundleID == app.bundleID else { return }
            let result = ShortcutImportResult(
                toApp: (note.userInfo?["toApp"] as? Int) ?? 0,
                toMore: (note.userInfo?["toMore"] as? Int) ?? 0,
                toMac: (note.userInfo?["toMac"] as? Int) ?? 0
            )
            let total = (note.userInfo?["total"] as? Int) ?? 0
            isImporting = false
            withAnimation(PixelHandMotion.forSystem(PixelHandMotion.standard)) {
                importBanner = ShortcutImportCopy.banner(result, found: total, appName: app.displayName)
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                withAnimation(PixelHandMotion.forSystem(PixelHandMotion.standard)) { importBanner = nil }
            }
        }
        .sheet(isPresented: $isAdding) {
            ShortcutEditor(bundleID: app.bundleID, existing: nil) { binding in
                store.addCustom(binding)
            }
        }
        .sheet(item: $editing) { binding in
            ShortcutEditor(bundleID: app.bundleID, existing: binding) { updated in
                store.updateCustom(updated)
            }
        }
    }

    // MARK: - Section

    @ViewBuilder
    private func sectionView(_ section: Section) -> some View {
        let expanded = isExpanded(section)
        let useShortNames = !section.id.isEmpty
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(section, expanded: expanded)
                .padding(.horizontal, 20)
                .padding(.top, 8)

            if expanded {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(section.bindings) { binding in
                        ShortcutCard(
                            binding: binding,
                            appName: app.displayName,
                            colorScheme: colorScheme,
                            useShortName: useShortNames,
                            onTap: { trigger(binding) },
                            onEdit: binding.isCurated ? nil : { editing = binding },
                            onDelete: { delete(binding) }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
                .transition(.opacity) // Glyph rule: panels fade, never slide.
            }
        }
    }

    @ViewBuilder
    private func sectionHeader(_ section: Section, expanded: Bool) -> some View {
        HStack(spacing: 8) {
            Text(section.title.uppercased())
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(PixelHandTheme.ink2)
                .tracking(0.5)

            Text("\(section.bindings.count)")
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(PixelHandTheme.ink2)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(PixelHandTheme.fill)
                )

            Spacer()

            if section.collapsible {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PixelHandTheme.ink2)
                    .rotationEffect(.degrees(expanded ? 0 : -90))
                    .animation(PixelHandMotion.resolved(PixelHandMotion.panelFade, reduceMotion: reduceMotion), value: expanded)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(section.title), \(section.bindings.count)")
        .accessibilityValue(section.collapsible ? (expanded ? "Expanded" : "Collapsed") : "")
        .accessibilityAddTraits(section.collapsible ? [.isHeader, .isButton] : .isHeader)
        .onTapGesture {
            guard section.collapsible else { return }
            GestureHaptic.light.trigger()
            toggle(section)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 14) {
            appIcon
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.displayName)
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(PixelHandTheme.ink)
                Text(allBindings.isEmpty ? "No shortcuts yet" : "\(allBindings.count) shortcut\(allBindings.count == 1 ? "" : "s")")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(PixelHandTheme.ink2)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var appIcon: some View {
        if let img = AppIconImages.image(for: app) {
            Image(uiImage: img).resizable().scaledToFit()
        } else {
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd)
                .fill(PixelHandTheme.color(PaletteTokens.fill, for: colorScheme))
                .overlay(Image(systemName: "app").foregroundStyle(PixelHandTheme.ink2))
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        // The design system's empty state (DA-023), with the import as the
        // second button. "Restore built-in shortcuts" sits under it only
        // when the user hid some.
        VStack(spacing: PixelHandTheme.Space.md) {
            PHEmptyState(
                glyph: PixelGlyphs.keyboard,
                title: "No shortcuts yet",
                message: "Add one, or import the menu commands from \(app.displayName).",
                primaryTitle: "Add",
                primaryAction: { isAdding = true },
                secondaryTitle: isImporting ? nil : "Import from app",
                secondaryAction: isImporting ? nil : { importFromApp() }
            )
            .accessibilityIdentifier("ph.apps.shortcuts.empty")

            if !CuratedShortcuts.bindings(for: app.bundleID).isEmpty,
               (store.hiddenCuratedIDs[app.bundleID]?.isEmpty == false) {
                Button("Restore built-in shortcuts") {
                    store.restoreCurated(for: app.bundleID)
                }
                .buttonStyle(.ph(.secondary, size: .small))
                .accessibilityIdentifier("ph.apps.shortcuts.restore")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PixelHandTheme.Space.lg)
        .padding(.vertical, PixelHandTheme.Space.xl)
    }

    // MARK: - Actions

    private func trigger(_ binding: AppShortcutBinding) {
        GestureHaptic.medium.trigger()
        Task {
            await sender.sendAppShortcut(bundleID: binding.bundleID, keys: binding.keys)
        }
    }

    private func delete(_ binding: AppShortcutBinding) {
        withAnimation(PixelHandMotion.forSystem(PixelHandMotion.panelFade)) {
            store.delete(binding)
        }
        GestureHaptic.success.trigger()
    }

    private func importFromApp() {
        GestureHaptic.medium.trigger()
        isImporting = true
        withAnimation(PixelHandMotion.forSystem(PixelHandMotion.standard)) {
            importBanner = "Reading \(app.displayName)'s menu bar…"
        }
        Task { await sender.requestMenuShortcuts(bundleID: app.bundleID) }
    }
}

// MARK: - Shortcut card

private struct ShortcutCard: View {
    let binding: AppShortcutBinding
    /// Stripped from titles ("Quit WhatsApp" → "Quit", §4).
    let appName: String
    let colorScheme: ColorScheme
    /// When `true`, renders `binding.shortDisplayName` — strips the leading
    /// `Category › ` prefix because the category is already shown as the
    /// section header above the card.
    let useShortName: Bool
    let onTap: () -> Void
    let onEdit: (() -> Void)?
    let onDelete: () -> Void

    @State private var isPressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// In a menu's section: the short title (no path, no app name). In
    /// "My shortcuts": the name the user gave it.
    private var label: String {
        useShortName ? ShortcutLabel.title(binding.displayName, appName: appName) : binding.displayName
    }

    private var glyph: GlyphBitmap {
        ShortcutLabel.make(displayName: binding.displayName, menu: binding.effectiveCategory, appName: appName).glyph
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                PHGlyph(glyph: glyph, pitch: PixelPitch.chip)
                    .foregroundStyle(PixelHandTheme.accent)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)

                Text(label)
                    .font(.system(.footnote, design: .rounded, weight: .medium))
                    .foregroundStyle(PixelHandTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(binding.keyGlyphs)
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(PixelHandTheme.ink2)
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(PixelHandTheme.fill)
                    )
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous)
                    .fill(PixelHandTheme.color(PaletteTokens.fill, for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous)
                            .strokeBorder(PixelHandTheme.fill, lineWidth: 1)
                    )
            )
            .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1.0)
            .phAnimation(PixelHandMotion.quick, value: isPressed)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ph.apps.shortcut")
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded   { _ in isPressed = false }
        )
        .contextMenu {
            if let onEdit {
                Button { onEdit() } label: { Label("Edit", systemImage: "pencil") }
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label(binding.isCurated ? "Hide" : "Delete",
                      systemImage: binding.isCurated ? "eye.slash" : "trash")
            }
        }
    }
}

// MARK: - Editor

struct ShortcutEditor: View {
    let bundleID: String
    let existing: AppShortcutBinding?
    let onSave: (AppShortcutBinding) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var displayName: String = ""
    @State private var sfSymbol: String = "keyboard"
    @State private var keyLiteral: String = ""
    @State private var cmd: Bool = false
    @State private var shift: Bool = false
    @State private var option: Bool = false
    @State private var ctrl: Bool = false
    /// Kept so editing a binding like fn+F11 doesn't silently drop `fn`.
    @State private var fn: Bool = false

    private var previewKeys: [String] {
        var keys: [String] = []
        if cmd { keys.append("cmd") }
        if shift { keys.append("shift") }
        if option { keys.append("option") }
        if ctrl { keys.append("ctrl") }
        if fn { keys.append("fn") }
        if !keyLiteral.isEmpty { keys.append(keyLiteral.lowercased()) }
        return keys
    }

    private var previewBinding: AppShortcutBinding {
        AppShortcutBinding(
            id: existing?.id ?? UUID().uuidString,
            bundleID: bundleID,
            displayName: displayName.isEmpty ? "Shortcut" : displayName,
            keys: previewKeys,
            sfSymbol: sfSymbol.isEmpty ? "keyboard" : sfSymbol,
            isCurated: false
        )
    }

    private var canSave: Bool {
        !displayName.trimmingCharacters(in: .whitespaces).isEmpty &&
        !keyLiteral.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Shortcut") {
                    // No "SF Symbol" field (DA-020): the card draws a pixel
                    // glyph picked from the name and menu (`ShortcutLabel`),
                    // shown in the preview below.
                    TextField("Name", text: $displayName)
                        .textInputAutocapitalization(.words)
                }

                Section {
                    Toggle("⌘ Command", isOn: $cmd)
                    Toggle("⇧ Shift", isOn: $shift)
                    Toggle("⌥ Option", isOn: $option)
                    Toggle("⌃ Control", isOn: $ctrl)
                    Toggle("fn Function", isOn: $fn)
                    TextField("Key", text: $keyLiteral)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Keys")
                } footer: {
                    // The key inspector's wording (`ChordField`), not a
                    // technical placeholder (DA-040).
                    Text("A letter or digit, or space, return, tab, escape, delete, up, down, left, right, f1–f12.")
                }

                Section("Preview") {
                    HStack {
                        PHGlyph(
                            glyph: ShortcutLabel.make(displayName: previewBinding.displayName, menu: previewBinding.effectiveCategory, appName: nil).glyph,
                            pitch: PixelPitch.chip
                        )
                        .foregroundStyle(PixelHandTheme.accent)
                        .accessibilityHidden(true)
                        Text(previewBinding.displayName)
                            .font(.system(.body, design: .rounded))
                        Spacer()
                        Text(previewBinding.keyGlyphs)
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .foregroundStyle(PixelHandTheme.ink2)
                    }
                }
            }
            .navigationTitle(existing == nil ? "New shortcut" : "Edit shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(previewBinding)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard let existing else { return }
                displayName = existing.displayName
                sfSymbol = existing.sfSymbol
                let mods = Set(existing.keys.map { $0.lowercased() })
                cmd    = mods.contains("cmd") || mods.contains("command")
                shift  = mods.contains("shift")
                option = mods.contains("option") || mods.contains("alt")
                ctrl   = mods.contains("ctrl") || mods.contains("control")
                fn     = mods.contains("fn")
                keyLiteral = existing.keys.first {
                    let l = $0.lowercased()
                    return !["cmd", "command", "shift", "option", "alt", "ctrl", "control", "fn"].contains(l)
                } ?? ""
            }
        }
    }
}
