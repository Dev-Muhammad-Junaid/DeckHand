//
//  AskSheet.swift
//  DeckHandiOS – Surfaces
//
//  Ask (UX-022, A1), opened from the Ask circle in the tab bar, the Ask
//  field on wide windows, and ⌘K. Board "Ask: a plan before anything runs":
//  the Ask glyph and "Ask <Mac>", an "On device" pill while Apple
//  Intelligence plans, a field (type, or dictate with the keyboard's mic),
//  then a numbered plan of typed steps with their chords; Run · Save as key
//  · Edit; "Try" chips under an empty field.
//
//  Nothing runs until Run. Steps that are destructive or type on the Mac
//  ask once more (`AskSafety`). While the Mac is locked the plan shows but
//  Run is off, and the Mac's own gate refuses anyway. Ask is Pro: in the
//  free plan the field carries the small Pro lock (`.requiresPro(.ai)`),
//  plans nothing, and a tap on it opens the paywall. No upsell card (OR-03).
//  Thinking = a cyan dot scan over the plan area; the step that is running
//  shows the dot wave. Those are real waits, so they get the loader; no
//  sparkles.
//
//  Every stage keeps a way on (owner testing, build 24, OT-5; the flow is
//  Core's `AskFlow`): the request field is always there to start over;
//  after a run the result line ("Done on Studio.") comes with New request,
//  Run again, Save as key and Edit; Save as key is a short Name · Save ·
//  Cancel flow that returns to the plan or result; Edit returns to the
//  plan with Done. Under an empty field: recent requests, then "Try".
//
//  `AskPanel` is the content, one view for both places Ask runs: the sheet
//  (compact windows, and arrangements without a right column) and the
//  right column's Ask switch (OR-06). Both read `AskModel.shared`, so a
//  request typed in one shows in the other.
//

import PixelHandCore
import SwiftUI
import UIKit

struct AskSheet: View {
    let session: ControlSessionModel
    let macName: String

    @ObservedObject private var model = AskModel.shared
    @Environment(\.entitlements) private var entitlements
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AskPanel(session: session, macName: macName, placement: .sheet)
                .background(PixelHandTheme.canvas.ignoresSafeArea())
                .toolbar {
                    ToolbarItem(placement: .principal) { AskTitle(macName: macName) }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .accessibilityIdentifier("ph.ask.close")
                    }
                    if entitlements.allows(.ai), model.planner != nil {
                        ToolbarItem(placement: .primaryAction) { OnDevicePill() }
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// The sheet's title: the Ask glyph and "Ask", never a truncated "Ask
/// Muhammad’s Mac…" (VQ-050); VoiceOver still hears which Mac.
private struct AskTitle: View {
    let macName: String

    var body: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            PHGlyph(glyph: PixelGlyphs.ask, pitch: PixelPitch.header)
                .foregroundStyle(PixelHandTheme.ink)
            Text("Ask")
                .font(.headline)
                .foregroundStyle(PixelHandTheme.ink)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ask \(macName)")
    }
}

/// "Plans on this iPad" while Apple Intelligence plans: a plain status
/// line in the status strip's style, not a capsule that reads as a button
/// (VG-039, build 37).
private struct OnDevicePill: View {
    private var device: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }

    var body: some View {
        Text("Plans on this \(device)")
            .font(.caption)
            .foregroundStyle(PixelHandTheme.ink3)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityLabel("Plans on this \(device) with Apple Intelligence")
            .accessibilityIdentifier("ph.ask.onDevice")
    }
}

/// Ask's content: the typed request, the plan and the step-by-step run.
struct AskPanel: View {
    enum Placement {
        /// In the Ask sheet: closing it stops a run.
        case sheet
        /// In the right column: the run keeps going while the column shows
        /// the deck, and the column is narrower.
        case column
    }

    let session: ControlSessionModel
    let macName: String
    var placement: Placement = .sheet
    /// Bumped by the shell each time Ask is opened in the column (⌘K, the
    /// Ask field), to focus the field.
    var focusRequest: Int = 0
    /// Told when the request field gains or loses focus, so the header's
    /// ⌘K button can show Ask is being typed into (OT-18).
    var onFieldFocus: ((Bool) -> Void)?

    @ObservedObject private var model = AskModel.shared
    /// The ⌘K palette above the field (08-Deck-Rethink §6).
    @ObservedObject private var palette = PaletteModel.shared
    @ObservedObject private var deckStore = DeckStore.shared
    @Environment(\.entitlements) private var entitlements
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isFieldFocused: Bool

    @State private var isConfirming = false
    /// When Return last submitted, so a keyboard that also fires
    /// `onSubmit` doesn't plan twice (build 33 bug D).
    @State private var lastSubmit = Date.distantPast
    @FocusState private var isNameFocused: Bool
    /// VQ-104: the Type panel's model reads the keyboard's frame for the
    /// window; the shell lays out under the keyboard (OT-2), so the column
    /// gets no keyboard safe area of its own.
    @Environment(\.typePanel) private var keyboardFrame
    /// The scroll view's bottom edge, in the window's coordinates.
    @State private var scrollMaxY: CGFloat = 0
    /// The scroll view's top edge, in the window's coordinates.
    @State private var scrollMinY: CGFloat = 0
    /// The request field's frame, in the window's coordinates (build 36,
    /// `AskFieldReveal`).
    @State private var fieldFrame: CGRect = .zero
    /// Until when a move of the field (from typing, focus or the keyboard)
    /// scrolls it back into view; a scroll by hand after that is left be.
    @State private var revealsFieldUntil = Date.distantPast

    /// Where Save as key's row scrolls to (VQ-104).
    private static let namingAnchor = "ph.ask.namingAnchor"
    /// The request field, kept in view while it has focus (build 36).
    private static let fieldAnchor = "ph.ask.fieldAnchor"

    /// The bottom margin that lets the last row scroll above the keyboard
    /// where the system doesn't lift the view (the column).
    private var keyboardInset: CGFloat {
        CGFloat(KeyboardAvoidance.bottomInset(
            viewMaxY: Double(scrollMaxY),
            keyboardMinY: keyboardFrame?.keyboardMinY
        ))
    }

    private var isUnlocked: Bool { entitlements.allows(.ai) }
    private var isMacLocked: Bool { session.macLockState.isLocked }
    private var catalog: AskAppCatalog { AskAppCatalog(installed: session.installedApps) }
    private var padding: CGFloat { placement == .sheet ? PixelHandTheme.Space.lg : PixelHandTheme.Space.md }

    var body: some View {
        ScrollViewReader { scroller in
            scrollingBody(scroller)
        }
    }

    private func scrollingBody(_ scroller: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.lg) {
                if placement == .column, isUnlocked, model.planner != nil {
                    OnDevicePill()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                // VG-009 (build 37): the field stays at the top and the
                // palette's results open under it, so Return's row is right
                // below what's typed and the field never jumps.
                field
                if showsPalette {
                    PaletteResultsList(
                        query: model.request,
                        results: paletteResults,
                        onRun: runPalette,
                        onAsk: { text in
                            model.request = text
                            plan()
                        }
                    )
                }
                if isUnlocked {
                    if let lock = session.macLockState.bannerText(macName: macName) {
                        banner(lock, tint: PixelHandTheme.warningTint)
                    }
                    content
                } else {
                    // VG-018 (build 37): the free plan says what Ask is and
                    // that it's Pro, like the Deck and Screen empty states.
                    PixelSurface(cornerRadius: PixelHandTheme.Radius.pane) {
                        PHEmptyState(
                            glyph: PixelGlyphs.ask,
                            title: "Ask",
                            message: "Say what to do on your Mac. Ask plans the steps, and you check them before anything runs.",
                            primaryTitle: "Try Pro",
                            primaryAction: {},
                            primaryRequires: .ai
                        )
                    }
                    .accessibilityIdentifier("ph.ask.locked")
                }
            }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // VG-004 (build 37): the plan's buttons are pinned under the steps,
        // which scroll above them, so Run and Save as key are never cut by
        // the column's bottom edge.
        .safeAreaInset(edge: .bottom, spacing: 0) { pinnedActions }
        // VQ-104: room to scroll the last row above the keyboard in the
        // column (the sheet gets it from the system, and this is 0 there).
        .contentMargins(.bottom, keyboardInset, for: .scrollContent)
        .onGeometryChange(for: CGRect.self) { geometry in
            geometry.frame(in: .global)
        } action: { frame in
            scrollMaxY = frame.maxY
            scrollMinY = frame.minY
        }
        // Build 36 (`test19`, iPad): in the column the palette grows above
        // the field as you type, and nothing lifts the column for the
        // keyboard, so the field and its Plan button were pushed out of
        // view. While it has focus it's kept in view (`AskFieldReveal`).
        .onChange(of: fieldFrame) { _, _ in
            if Date() < revealsFieldUntil { revealField(scroller) }
        }
        .onChange(of: model.request) { _, _ in revealField(scroller, settling: true) }
        // VQ-104: Save as key's name, Save and Cancel scroll into view
        // above the keyboard: when the name takes focus, and again once
        // the keyboard has finished moving (its frame changes the inset).
        .onChange(of: isNameFocused) { _, focused in
            if focused { revealNaming(scroller, delay: true) }
        }
        .onChange(of: model.flow.namingName != nil) { _, naming in
            if naming { revealNaming(scroller, delay: true) }
        }
        .onChange(of: keyboardFrame?.keyboardMinY) { _, _ in
            if model.flow.namingName != nil { revealNaming(scroller, delay: false) }
            revealField(scroller, settling: true)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            model.planner = isUnlocked ? OnDeviceAskPlanner.makeIfAvailable() : nil
            // The sheet focuses on open; the column only when Ask was asked
            // for (⌘K, the Ask field), which may be what made it appear.
            let asked = placement == .sheet || focusRequest > 0
            if isUnlocked, model.plan == nil, asked { isFieldFocused = true }
        }
        .onChange(of: focusRequest) { _, _ in
            if isUnlocked, !model.isRunning { isFieldFocused = true }
        }
        // New request: the cleared field takes focus.
        .onChange(of: model.flow.fieldResetRequest) { _, _ in
            if isUnlocked { isFieldFocused = true }
        }
        // Build 25 bug 2: with a plan or result showing, the field still
        // holds the request that made it. Focusing it selects that text,
        // so typing starts a new request instead of joining the old one
        // ("nowTake a screenshot"). After the focus lands, so the field is
        // the first responder.
        .onChange(of: isFieldFocused) { _, focused in
            onFieldFocus?(focused)
            if focused { revealField(scroller, settling: true) }
            guard focused, model.flow.selectsFieldOnFocus, !model.request.isEmpty else { return }
            DispatchQueue.main.async {
                UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
            }
        }
        .onDisappear {
            onFieldFocus?(false)
            if placement == .sheet { model.cancelRun() }
        }
        .confirmationDialog("Run this plan on \(macName)?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Run", role: model.confirmationReasons == [.typesText] ? nil : .destructive) { startRun() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(AskSafety.confirmationMessage(for: model.confirmationReasons, macName: macName))
        }
    }

    // MARK: Header and field

    private var field: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            // VQ-087: a short placeholder at AX3+ ("What shou…" in the column).
            TextField(AskFieldCopy.placeholder(band: typeSize.typeBand), text: $model.request, axis: .vertical)
                .lineLimit(1...4)
                .focused($isFieldFocused)
                .accessibilityIdentifier("ph.ask.field")
                .submitLabel(.go)
                .onSubmit(submit)
                // Build 33 bug D (iPad `test43`): a vertical field takes
                // Return as a new line and skips `onSubmit` (the iPad's
                // hardware Return). The line comes out and Return submits
                // (`AskFieldReturn`); pasted lines become one line.
                .onChange(of: model.request) { old, new in
                    let outcome = AskFieldReturn.resolve(old: old, new: new)
                    guard outcome.submits || outcome.text != new else { return }
                    model.request = outcome.text
                    if outcome.submits, !outcome.text.trimmingCharacters(in: .whitespaces).isEmpty { submit() }
                }
                .font(.body)
                .foregroundStyle(PixelHandTheme.ink)
            Button(action: plan) {
                PHGlyph(glyph: PixelGlyphs.send, pitch: PixelPitch.chip, accent: PixelHandTheme.onAccent)
                    .foregroundStyle(PixelHandTheme.onAccent)
                    .frame(width: PixelHandTheme.ControlHeight.secondary, height: PixelHandTheme.ControlHeight.secondary)
                    .background(canSubmit ? PixelHandTheme.accent : PixelHandTheme.ink3, in: Circle())
                    // 36 pt circle, 44 pt target (07 §8, DA-046).
                    .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Circle())
            }
            .disabled(!canSubmit)
            .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
            .accessibilityLabel("Plan")
            .accessibilityIdentifier("ph.ask.submit")
        }
        .padding(.leading, PixelHandTheme.Space.lg)
        .padding(.trailing, PixelHandTheme.Space.xs)
        .padding(.vertical, PixelHandTheme.Space.xs)
        .frame(minHeight: PixelHandTheme.ControlHeight.primary)
        .id(Self.fieldAnchor)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { fieldFrame = $0 }
        .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                .strokeBorder(PixelHandTheme.hairline)
        )
        // Free plan: the field is dimmed with the small lock in its corner,
        // and a tap opens the paywall for Ask (OR-03). Unlocked, no change.
        .requiresPro(.ai)
    }

    /// The field plans a new request from every stage but planning; a
    /// run in progress stops for it.
    private var canSubmit: Bool {
        !model.request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.flow.canSubmitRequest
    }

    private func submit() {
        let now = Date()
        guard now.timeIntervalSince(lastSubmit) > 0.5 else { return }
        lastSubmit = now
        // Return runs the palette's top row (§6); the "Ask" row plans.
        if showsPalette, case let .item(item)? = PaletteSearch.top(paletteResults) {
            runPalette(item)
            return
        }
        plan()
    }

    /// Plans the field's text (the arrow button, the "Ask" row, Try chips).
    private func plan() {
        guard canSubmit else { return }
        isFieldFocused = false
        model.submit(apps: session.installedApps, frontApp: session.activeBundleID)
    }

    // MARK: Palette

    /// The palette shows while a new request is typed: on a fresh Ask, or
    /// once the field holds something other than the plan's request.
    private var showsPalette: Bool {
        guard isUnlocked, !model.isRunning, model.flow.namingName == nil else { return false }
        switch model.flow.stage {
        case .request: return isFieldFocused || !model.request.isEmpty
        case .plan, .result: return isFieldFocused && model.request != model.plan?.request
        default: return false
        }
    }

    private var frontAppName: String? {
        session.activeBundleID.flatMap { id in session.installedApps.first { $0.bundleID == id }?.displayName }
    }

    private var paletteResults: [PaletteResult] {
        // Perf lane: the catalog is cached in the model, not rebuilt per keystroke.
        palette.results(
            query: model.request,
            document: deckStore.document,
            frontBundleID: session.activeBundleID,
            frontAppName: frontAppName,
            apps: session.installedApps
        )
    }

    private func runPalette(_ item: PaletteItem) {
        guard let sender = session.sender else { return }
        isFieldFocused = false
        // VG-008 (build 37): the result's text leaves the field once it
        // runs, so the next request doesn't join it ("go to apple.comnew tab").
        model.request = ""
        let apps = session.installedApps
        let front = frontAppName
        Task { _ = await palette.run(item, asker: AskMePresenter.shared, sender: sender, apps: apps, frontApp: front) }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch model.flow.stage {
        case .request:
            examples
        case .planning:
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                label(model.planner == nil ? "Planning…" : "Planning on this device…")
                DotScan(columns: 25, rows: 5, pitch: 7, plateCornerRadius: PixelHandTheme.Radius.card, platePadding: 12)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Planning")
                Button(AskFlow.Action.cancel.title) { model.cancelPlanning() }
                    .buttonStyle(.ph(.secondary, size: .small))
                    .accessibilityIdentifier(AskFlow.Action.cancel.accessibilityID)
            }
        case .plan, .editing, .running, .result, .naming:
            if let plan = model.plan {
                planView(plan)
            } else {
                examples
            }
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            if !model.flow.recent.isEmpty {
                label("Recent")
                FlowChips(items: model.flow.recent, identifier: "ph.ask.recent") { request in
                    model.request = request
                    plan()
                }
                .padding(.bottom, PixelHandTheme.Space.sm)
            }
            label("Try")
            FlowChips(items: AskModel.examples) { example in
                model.request = example
                plan()
            }
            Text("Tap the mic on the keyboard to speak.")
                .font(.footnote)
                .foregroundStyle(PixelHandTheme.ink3)
        }
    }

    private func planView(_ plan: AskPlan) -> some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            label(planLabel(plan))
            // VG-008: what was dropped from the request comes first, as a
            // warning, not a grey line under the buttons.
            ForEach(Array(plan.warningNotes.enumerated()), id: \.offset) { _, note in
                warningNote(note)
            }
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                if plan.steps.isEmpty {
                    Text("No steps. Try saying it another way, or add a step.")
                        .font(.subheadline)
                        .foregroundStyle(PixelHandTheme.ink2)
                }
                ForEach(Array(plan.steps.enumerated()), id: \.offset) { index, step in
                    stepRow(index: index, step: step, plan: plan)
                }
                if isEditing { addStepMenu }
                if let name = model.flow.namingName {
                    namingRow(name)
                }
            }
            .padding(PixelHandTheme.Space.md)
            .background(PixelHandTheme.elevated, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))

            ForEach(Array(plan.infoNotes.enumerated()), id: \.offset) { _, note in
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(PixelHandTheme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .result = model.flow.stage, let outcome = model.outcome {
                banner(outcomeMessage(outcome, plan: plan), tint: outcomeTint(outcome))
                    .accessibilityIdentifier("ph.ask.result")
            } else if case let .naming(_, back) = model.flow.stage, case .result = back, let outcome = model.outcome {
                banner(outcomeMessage(outcome, plan: plan), tint: outcomeTint(outcome))
                    .accessibilityIdentifier("ph.ask.result")
            }
            if let note = model.flow.note {
                banner(note, tint: model.flow.namingName == nil ? PixelHandTheme.accentTint : PixelHandTheme.warningTint)
                    .accessibilityIdentifier("ph.ask.note")
            }
        }
    }

    private func planLabel(_ plan: AskPlan) -> String {
        let count = plan.steps.count
        let steps = count == 1 ? "1 step" : "\(count) steps"
        let source: String
        switch plan.source {
        case .onDevice: source = " · Apple Intelligence"
        case .parser: source = ""
        case .edited: source = " · edited"
        }
        return "Plan · \(steps) on \(macName)\(source)"
    }

    private func stepRow(index: Int, step: AskStep, plan: AskPlan) -> some View {
        let invalid = plan.issues.contains { $0.stepIndex == index }
        return HStack(spacing: PixelHandTheme.Space.sm) {
            stepNumber(index)
            VStack(alignment: .leading, spacing: 2) {
                if isEditing, case let .typeText(text) = step {
                    TextField("Text", text: Binding(
                        get: { text },
                        set: { new in model.edit { $0.replace(at: index, with: .typeText(new)) } }
                    ))
                    .textFieldStyle(.roundedBorder)
                } else {
                    Text(step.summary { catalog.name(for: $0) })
                        .font(.subheadline)
                        .foregroundStyle(invalid ? PixelHandTheme.danger : PixelHandTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // VG-007: only the step that stops to ask says so.
                if !isEditing, let caption = AskStepCaption.caption(at: index, in: plan) {
                    Text(caption)
                        .font(.caption2)
                        .foregroundStyle(PixelHandTheme.ink3)
                }
                // VG-004 (AX sizes): the chord goes under the label so the
                // row keeps to the column's width.
                if typeSize.isAccessibilitySize, !isEditing { chordBadge(step) }
                // OT-8: a step that runs but can't be kept on a key says
                // why here, next to it, not as a dead end after Save.
                if !invalid, let reason = AskPlanValidation.saveReason(for: step) {
                    Text("Can’t be saved on a key: \(reason)")
                        .font(.caption2)
                        .foregroundStyle(PixelHandTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ph.ask.step.\(index).saveNote")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize || isEditing { chordBadge(step) }
            if isEditing {
                Button { model.edit { $0.move(from: index, by: -1) } } label: { Image(systemName: "chevron.up") }
                    .frame(minWidth: PixelHandTheme.ControlHeight.hit, minHeight: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("ph.ask.step.moveUp")
                    .disabled(index == 0)
                    .accessibilityLabel("Move up")
                Button { model.edit { $0.move(from: index, by: 1) } } label: { Image(systemName: "chevron.down") }
                    .frame(minWidth: PixelHandTheme.ControlHeight.hit, minHeight: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("ph.ask.step.moveDown")
                    .disabled(index == plan.steps.count - 1)
                    .accessibilityLabel("Move down")
                Button(role: .destructive) { model.edit { $0.remove(at: index) } } label: { Image(systemName: "minus.circle.fill") }
                    .frame(minWidth: PixelHandTheme.ControlHeight.hit, minHeight: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("ph.ask.step.remove")
                    .foregroundStyle(PixelHandTheme.danger)
                    .accessibilityLabel("Remove step")
            } else if model.phase == .running(index: index) {
                // The run waits on the Mac for this step: the real wait the
                // dot-matrix loader is for.
                DotWave(pitch: 3, label: "Running step \(index + 1)")
            } else {
                deliveryMark(index)
            }
        }
        .buttonStyle(.borderless)
        .frame(minHeight: 36)
        .accessibilityElement(children: isEditing ? .contain : .combine)
    }

    private func stepNumber(_ index: Int) -> some View {
        let isCurrent = model.phase == .running(index: index)
        return Text("\(index + 1)")
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(isCurrent ? PixelHandTheme.onAccent : PixelHandTheme.ink2)
            .frame(width: 24, height: 24)
            .background(isCurrent ? PixelHandTheme.accent : PixelHandTheme.fill, in: Circle())
    }

    @ViewBuilder
    private func chordBadge(_ step: AskStep) -> some View {
        if let chord = step.chord {
            PHKbd(text: ChordText.glyphs(chord))
        } else if case .action(.menuCommand) = step {
            kbdLabel("menu")
        }
    }

    private func kbdLabel(_ text: String) -> some View {
        PHKbd(text: text, monospaced: false)
    }

    @ViewBuilder
    private func deliveryMark(_ index: Int) -> some View {
        switch model.deliveries[index] {
        case .confirmed, .sent:
            Image(systemName: "checkmark")
                .foregroundStyle(PixelHandTheme.success)
                .accessibilityLabel("Done")
        case .failed, .timedOut:
            Image(systemName: "xmark")
                .foregroundStyle(PixelHandTheme.danger)
                .accessibilityLabel("Didn’t run")
        case nil:
            EmptyView()
        }
    }

    private var addStepMenu: some View {
        Menu {
            Button("Type text") { model.edit { $0.append(.typeText("text")) } }
            Button("Press Return") { model.edit { $0.append(.action(.shortcut(keys: ["return"]))) } }
            Button("Wait 1 second") { model.edit { $0.append(.delay(milliseconds: 1_000)) } }
            Button("Play or pause") { model.edit { $0.append(.action(.media(key: .playPause))) } }
        } label: {
            Label("Add step", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
        }
            .accessibilityIdentifier("ph.ask.addStep")
        .frame(minHeight: 36)
    }

    private var isEditing: Bool { model.flow.isEditing }

    /// The plan's buttons, pinned at the bottom of Ask (VG-004) while a
    /// plan shows and Save as key isn't being named.
    @ViewBuilder
    private var pinnedActions: some View {
        if isUnlocked, model.flow.showsPlan, model.flow.namingName == nil, let plan = model.plan {
            actions(plan)
                .padding(.horizontal, padding)
                .padding(.vertical, PixelHandTheme.Space.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PixelHandTheme.canvas)
                .overlay(alignment: .top) {
                    Rectangle().fill(PixelHandTheme.hairline).frame(height: 1)
                }
        }
    }

    /// The stage's buttons in Core's fixed order (`AskFlow.actions`); only
    /// `AskFlow.primaryAction` is filled (VG-005). One row when it fits,
    /// two rows in the narrow column, one per row at AX sizes (VG-004).
    private func actions(_ plan: AskPlan) -> some View {
        let actions = model.flow.actions
        let primary = model.flow.primaryAction(droppedPart: plan.droppedPart)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: PixelHandTheme.Space.sm) {
                actionButtons(actions, primary: primary, plan: plan)
            }
            // The narrow column: two rows.
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    actionButtons(Array(actions.prefix(2)), primary: primary, plan: plan)
                }
                HStack(spacing: PixelHandTheme.Space.sm) {
                    actionButtons(Array(actions.dropFirst(2)), primary: primary, plan: plan)
                }
            }
            // AX sizes: stacked, full width.
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                actionButtons(actions, primary: primary, plan: plan, fullWidth: true)
            }
        }
    }

    @ViewBuilder
    private func actionButtons(_ actions: [AskFlow.Action], primary: AskFlow.Action?, plan: AskPlan, fullWidth: Bool = false) -> some View {
        ForEach(actions, id: \.self) { action in
            let isPrimary = action == primary
            Button {
                perform(action)
            } label: {
                if action == .run || action == .runAgain {
                    Label(action.title, systemImage: "play.fill")
                } else {
                    Text(action.title)
                }
            }
            .buttonStyle(.ph(isPrimary ? .primary : .secondary, size: .small, fullWidth: fullWidth))
            .disabled(!isEnabled(action, plan: plan))
            .accessibilityHint(action == .run || action == .runAgain ? (isMacLocked ? "\(macName) is locked" : "") : "")
            .accessibilityIdentifier(action.accessibilityID)
        }
    }

    private func isEnabled(_ action: AskFlow.Action, plan: AskPlan) -> Bool {
        switch action {
        case .run, .runAgain: plan.canRun && !isMacLocked
        case .saveAsKey: !plan.isEmpty
        case .save: model.flow.canSaveName
        default: true
        }
    }

    private func perform(_ action: AskFlow.Action) {
        switch action {
        case .run, .runAgain: requestRun()
        case .stop: model.cancelRun()
        case .newRequest: model.newRequest()
        case .saveAsKey:
            model.beginSave(apps: session.installedApps)
            isNameFocused = true
        case .edit: model.beginEditing()
        case .doneEditing: model.endEditing()
        case .save: save()
        case .cancel:
            if model.flow.namingName != nil { model.cancelSave() } else { model.cancelPlanning() }
        }
    }

    /// Save as key: the key's name, then Save or Cancel.
    private func namingRow(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            label("Save as key")
            TextField("Name", text: Binding(get: { model.flow.namingName ?? name }, set: { model.rename($0) }))
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit { if model.flow.canSaveName { save() } }
                .font(.body)
                .padding(.horizontal, PixelHandTheme.Space.md)
                .frame(minHeight: PixelHandTheme.ControlHeight.standard)
                .background(PixelHandTheme.fill, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
                .accessibilityLabel("Key name")
                .accessibilityIdentifier("ph.ask.name")
            HStack(spacing: PixelHandTheme.Space.sm) {
                ForEach(model.flow.actions, id: \.self) { action in
                    Button(action.title) { perform(action) }
                        .buttonStyle(.ph(action == .save ? .primary : .secondary, size: .small))
                        .disabled(!isEnabledInNaming(action))
                        .accessibilityIdentifier(action.accessibilityID)
                }
                Spacer(minLength: 0)
            }
            // The row's bottom: scrolled to so Save and Cancel sit above
            // the keyboard, the name field right over them (VQ-104).
            Color.clear
                .frame(height: 1)
                .id(Self.namingAnchor)
                .accessibilityHidden(true)
        }
        .padding(.top, PixelHandTheme.Space.xs)
    }

    /// Keeps the focused request field in the part of the column the
    /// keyboard leaves visible (build 36, `AskFieldReveal`). The sheet is
    /// lifted by the system, so only the column needs it.
    /// `settling`: the field is about to move (a letter typed, focus, the
    /// keyboard); its moves in the next half second are followed too.
    private func revealField(_ scroller: ScrollViewProxy, settling: Bool = false) {
        guard placement == .column, isFieldFocused else { return }
        if settling { revealsFieldUntil = Date().addingTimeInterval(0.5) }
        guard fieldFrame.height > 0 else { return }
        let scroll = AskFieldReveal.scroll(
            fieldMinY: Double(fieldFrame.minY),
            fieldMaxY: Double(fieldFrame.maxY),
            viewMinY: Double(scrollMinY),
            viewMaxY: Double(scrollMaxY),
            keyboardMinY: keyboardFrame?.keyboardMinY
        )
        switch scroll {
        case .none: break
        case .bottom: scroller.scrollTo(Self.fieldAnchor, anchor: .bottom)
        case .top: scroller.scrollTo(Self.fieldAnchor, anchor: .top)
        }
    }

    /// Scrolls Save as key's Save and Cancel into view (VQ-104). With
    /// `delay`, once the keyboard's own animation has settled too.
    private func revealNaming(_ scroller: ScrollViewProxy, delay: Bool) {
        let scroll = {
            withAnimation(.easeOut(duration: 0.2)) {
                scroller.scrollTo(Self.namingAnchor, anchor: .bottom)
            }
        }
        guard delay else { scroll(); return }
        DispatchQueue.main.async(execute: scroll)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: scroll)
    }

    private func isEnabledInNaming(_ action: AskFlow.Action) -> Bool {
        action == .save ? model.flow.canSaveName : true
    }

    // MARK: Run and save

    private func requestRun() {
        // A plan that asks questions shows the Ask me sheet, which names
        // where the answer is typed: that is its confirmation.
        let asksOnly = model.plan?.askPrompts.isEmpty == false && model.confirmationReasons == [.typesText]
        if model.confirmationReasons.isEmpty || asksOnly {
            startRun()
        } else {
            isConfirming = true
        }
    }

    private func startRun() {
        guard let sender = session.sender else { return }
        GestureHaptic.light.trigger()
        let session = session
        model.run(sender: sender, asker: AskMePresenter.shared) { session.macLockState.isLocked }
    }

    private func save() {
        isNameFocused = false
        model.saveAsKey(deck: DeckSurfaceModel.shared, apps: session.installedApps)
    }

    // MARK: Pieces

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PixelHandTheme.ink2)
            .padding(.horizontal, PixelHandTheme.Space.xs)
    }

    private func banner(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(PixelHandTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(PixelHandTheme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
    }

    /// VG-006: a run that finished names what ran.
    private func outcomeMessage(_ outcome: AskModel.RunOutcome, plan: AskPlan) -> String {
        if case .done = outcome {
            return AskRunSummary.done(plan: plan, macName: macName) { catalog.name(for: $0) }
        }
        return outcome.message(macName: macName)
    }

    private func warningNote(_ note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PixelHandTheme.Space.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(PixelHandTheme.warning)
                .accessibilityHidden(true)
            Text(note)
                .font(.footnote)
                .foregroundStyle(PixelHandTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PixelHandTheme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PixelHandTheme.warningTint, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ph.ask.warning")
    }

    private func outcomeTint(_ outcome: AskModel.RunOutcome) -> Color {
        if case .done = outcome { return PixelHandTheme.successTint }
        return PixelHandTheme.warningTint
    }
}

/// Example (or recent) requests as chips.
private struct FlowChips: View {
    let items: [String]
    var identifier = "ph.ask.example"
    let onTap: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            ForEach(items, id: \.self) { item in
                Button { onTap(item) } label: {
                    Text(item)
                        .font(.subheadline)
                        .foregroundStyle(PixelHandTheme.ink)
                        .padding(.horizontal, PixelHandTheme.Space.md)
                        .frame(minHeight: PixelHandTheme.ControlHeight.secondary)
                        .background(PixelHandTheme.fill, in: Capsule())
                        .phHitTarget(height: PixelHandTheme.ControlHeight.secondary, gap: PixelHandTheme.Space.sm)
                }
                .buttonStyle(.plain)
                .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
                .accessibilityIdentifier(identifier)
            }
        }
    }
}
