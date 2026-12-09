//
//  AppSearchSheet.swift
//  DeckHandiOS – Shell
//
//  The dock's app search (owner suggestion, build 31; the old layout had
//  an Apps section): the search button at the end of the dock opens this
//  compact sheet over the Mac's installed apps (`apps.appListResponse`,
//  with the transparent icons from OT-1). Typing narrows the grid with
//  Core's ranking (`AppSearchIndex`: prefix, word start, initials,
//  contains, fuzzy); with nothing typed it shows Recent, Suggested
//  (running on the Mac) and All apps (`AppSearchPlan`). A tap, or Return
//  for the first result, opens the app on the Mac and closes the sheet.
//
//  Pixel identity: the canvas background, a dot-matrix title, the Ask
//  field's shape for the search field (52, `raised`, radius 24, hairline),
//  icons drawn as their own shapes with no plate (as in the dock), names
//  under them in two lines at most, 44 pt targets.
//
//  Presented from the shell's root (`PixelHandShell`), not from the dock,
//  which each arrangement builds in its own place, so a rotation keeps it
//  open with its query (the lesson of build 31, bug 6).
//
//  Pinning an app to the dock is a follow-up: the dock shows the Mac's
//  running apps only (`AppDockPlan`) and has no custom slots yet.
//

import SwiftUI
import UIKit

struct AppSearchSheet: View {
    let apps: [InstalledAppInfo]
    let running: [String]
    let front: String?
    let onOpen: (InstalledAppInfo) -> Void

    @State private var query = ""
    @State private var index = AppSearchIndex(apps: [])
    @State private var recent: [String] = AppSearchRecents.load()
    @FocusState private var fieldFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var sections: [AppSearchPlan.Section] {
        PixelHandPerf.measure(.appSearch) {
            AppSearchPlan.sections(index: index, query: query, recent: recent, running: running, front: front)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField
                .padding(.horizontal, PixelHandTheme.Space.xl)
                .padding(.bottom, PixelHandTheme.Space.md)
            content
        }
        .background(PixelHandTheme.canvas)
        .onAppear {
            index = AppSearchIndex(apps: apps)
            fieldFocused = true
        }
        .onChange(of: apps) { _, apps in index = AppSearchIndex(apps: apps) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ph.appSearch")
    }

    // MARK: Header and field

    private var header: some View {
        HStack(spacing: PixelHandTheme.Space.md) {
            DotMatrixText("OPEN AN APP", pitch: 1.6, label: "Open an app on the Mac", glows: false)
                .foregroundStyle(PixelHandTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: PixelHandTheme.Space.sm)
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(PixelHandTheme.accent)
                    .lineLimit(1)
                    .frame(minWidth: PixelHandTheme.ControlHeight.hit, minHeight: PixelHandTheme.ControlHeight.hit, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
            .accessibilityIdentifier("ph.appSearch.done")
        }
        .padding(.horizontal, PixelHandTheme.Space.xl)
        .padding(.vertical, PixelHandTheme.Space.sm)
    }

    private var searchField: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            PHGlyph(glyph: PixelGlyphs.find, pitch: PixelPitch.chip)
                .foregroundStyle(PixelHandTheme.ink2)
                .accessibilityHidden(true)
            TextField("Search the Mac's apps", text: $query)
                .focused($fieldFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(openFirst)
                .font(.body)
                .foregroundStyle(PixelHandTheme.ink)
                .accessibilityIdentifier("ph.appSearch.field")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    PHGlyph(glyph: PixelGlyphs.close, pitch: PixelPitch.chip)
                        .foregroundStyle(PixelHandTheme.ink2)
                        .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
                .accessibilityIdentifier("ph.appSearch.clear")
            }
        }
        .padding(.leading, PixelHandTheme.Space.lg)
        .padding(.trailing, PixelHandTheme.Space.xs)
        .frame(minHeight: PixelHandTheme.ControlHeight.primary)
        .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                .strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline)
        )
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if apps.isEmpty {
            // The Mac's list hasn't come yet (it follows the connection).
            DotWave(pitch: 3, label: "Loading apps")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let sections = self.sections
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PixelHandTheme.Space.lg) {
                    ForEach(sections) { section in
                        if section.kind == .results, section.apps.isEmpty {
                            Text("No app on the Mac matches “\(query.trimmingCharacters(in: .whitespaces))”")
                                .font(.subheadline)
                                .foregroundStyle(PixelHandTheme.ink2)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, PixelHandTheme.Space.xl)
                                .accessibilityIdentifier("ph.appSearch.empty")
                        } else {
                            sectionView(section)
                        }
                    }
                }
                .padding(.horizontal, PixelHandTheme.Space.xl)
                .padding(.bottom, PixelHandTheme.Space.xl)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func sectionView(_ section: AppSearchPlan.Section) -> some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            if section.kind != .results {
                Text(section.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PixelHandTheme.ink2)
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: PixelHandTheme.Space.md) {
                ForEach(section.apps) { app in
                    AppSearchTile(app: app, isRunning: running.contains(app.bundleID)) { open(app) }
                }
            }
        }
    }

    /// As many 80 pt columns as fit (wider at large text sizes).
    private var columns: [GridItem] {
        let minimum: CGFloat = typeSize.isAccessibilitySize ? 112 : 80
        return [GridItem(.adaptive(minimum: minimum, maximum: minimum + 24), spacing: PixelHandTheme.Space.sm, alignment: .top)]
    }

    // MARK: Opening

    private func openFirst() {
        guard let first = sections.first(where: { $0.kind == .results })?.apps.first else { return }
        open(first)
    }

    private func open(_ app: InstalledAppInfo) {
        GestureHaptic.medium.trigger()
        recent = AppSearchPlan.recording(app.bundleID, in: recent)
        AppSearchRecents.save(recent)
        onOpen(app)
        dismiss()
    }
}

/// One app: its icon (no plate), the name under it in two lines at most,
/// a small mint dot when it's running on the Mac.
private struct AppSearchTile: View {
    let app: InstalledAppInfo
    let isRunning: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: PixelHandTheme.Space.xs) {
                AppIconTile(app: app, side: 44)
                    .overlay(alignment: .bottom) {
                        Circle()
                            .fill(PixelHandTheme.Brand.mint)
                            .frame(width: 4, height: 4)
                            .offset(y: 6)
                            .opacity(isRunning ? 1 : 0)
                    }
                    .padding(.bottom, 4)
                Text(app.displayName)
                    .font(.caption)
                    .foregroundStyle(PixelHandTheme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: PixelHandTheme.ControlHeight.hit)
            .padding(.vertical, PixelHandTheme.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(ChipPressStyle())
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isRunning ? "\(app.displayName), running" : app.displayName)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens it on the Mac.")
        .accessibilityIdentifier("ph.appSearch.app")
    }
}

extension View {
    /// The app search's size: iPhone, a sheet at half height that can go
    /// to Large (the keyboard takes the rest); iPad, a compact form sheet
    /// centred on the window, in both orientations.
    func appSearchPresentation() -> some View {
        modifier(AppSearchPresentation())
    }
}

private struct AppSearchPresentation: ViewModifier {
    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            if #available(iOS 18.0, *) {
                content
                    .presentationSizing(.form)
                    .presentationCornerRadius(PixelHandTheme.Radius.sheet)
                    .presentationBackground(PixelHandTheme.canvas)
            } else {
                content
                    .presentationCornerRadius(PixelHandTheme.Radius.sheet)
                    .presentationBackground(PixelHandTheme.canvas)
            }
        } else {
            content
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(PixelHandTheme.Radius.sheet)
                .presentationBackground(PixelHandTheme.canvas)
        }
    }
}

/// Apps opened from the search, newest first (`AppSearchPlan.recording`).
/// One list on this device; apps a Mac doesn't have are left out when
/// shown.
enum AppSearchRecents {
    private static let key = "ph.appSearch.recents"

    static func load() -> [String] {
        defaults.stringArray(forKey: key) ?? []
    }

    static func save(_ recent: [String]) {
        defaults.set(recent, forKey: key)
    }

    /// The store screenshot demo keeps its own list (StoreDemoLaunch).
    private static var defaults: UserDefaults {
        #if DEBUG
        if StoreDemoLaunch.isActive { return StoreDemoLaunch.defaults }
        #endif
        return .standard
    }
}
