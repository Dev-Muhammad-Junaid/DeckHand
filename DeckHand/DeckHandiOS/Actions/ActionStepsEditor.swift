//
//  ActionStepsEditor.swift
//  DeckHandiOS – Actions
//
//  The Action editor (08-Deck-Rethink §6): an Action's steps in the key
//  inspector. Add a step (Keys, Type text, Wait, Open app, Ask me, Run a
//  shortcut), edit each one, reorder (drag, or Move up / Move down), delete
//  (swipe, or the row's menu), and Test one step on the Mac. A question
//  step is edited in place, with a line saying where its answer is typed;
//  testing a step that types the answer asks for a sample answer first.
//  Rules and copy are Core's `ActionEditing` / `ActionStepKind`.
//

import PixelHandCore
import SwiftUI

/// The sender the editor's Test buttons use; `nil` hides them (not
/// connected).
private struct ActionSenderKey: EnvironmentKey {
    static let defaultValue: TrackpadSender? = nil
}

extension EnvironmentValues {
    var actionSender: TrackpadSender? {
        get { self[ActionSenderKey.self] }
        set { self[ActionSenderKey.self] = newValue }
    }
}

struct ActionStepsEditor: View {
    @Binding var steps: [SequenceStep]
    let apps: [InstalledAppInfo]
    let frontBundleID: String?

    @Environment(\.actionSender) private var sender
    @State private var testing: Int?
    /// Build 38 (VG-016): Add step opens the step picker as a sheet.
    @State private var isPickingStep = false

    private var appsByID: [String: InstalledAppInfo] { InstalledAppInfo.byBundleID(apps) }

    var body: some View {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
            row(index: index, step: step)
                .contextMenu { rowMenu(index) }
                .accessibilityActions {
                    if index > 0 { Button("Move up") { move(index, by: -1) } }
                    if index < steps.count - 1 { Button("Move down") { move(index, by: 1) } }
                    Button("Delete step") { steps = ActionEditing.remove(steps, at: index) }
                }
        }
        .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
        .onDelete { steps.remove(atOffsets: $0) }
        ForEach(ActionEditing.issues(in: steps), id: \.self) { issue in
            Text(issue)
                .font(.footnote)
                .foregroundStyle(PixelHandTheme.danger)
        }
        if ActionEditing.canAdd(steps) {
            // Build 38 (VG-016): tapping Add step changed nothing on screen
            // (a menu in a form row). It opens the step picker now, and the
            // picked step is added at the end.
            Button {
                isPickingStep = true
            } label: {
                Label("Add step", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("ph.action.addStep")
            .sheet(isPresented: $isPickingStep) {
                StepKindPicker { kind in
                    steps = ActionEditing.insert(kind, into: steps, frontBundleID: frontBundleID)
                    isPickingStep = false
                }
            }
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(index: Int, step: SequenceStep) -> some View {
        let issue = ActionEditing.issue(in: step)
        let note = ActionEditing.note(for: index, in: steps)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: PixelHandTheme.Space.sm) {
                content(index: index, step: step)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if sender != nil, canTest(step) {
                    // VG-016: says what it does ("Test"), not a bare ▷.
                    Button {
                        test(index)
                    } label: {
                        HStack(spacing: 4) {
                            PHGlyph(glyph: PixelGlyphs.run, pitch: 1.6)
                            Text("Test")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(PixelHandTheme.accent)
                        .frame(minWidth: PixelHandTheme.ControlHeight.hit, minHeight: PixelHandTheme.ControlHeight.hit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(testing != nil)
                    .accessibilityLabel("Test step \(index + 1)")
                    .accessibilityIdentifier("ph.action.test")
                }
                // VG-016: move and delete in reach, not only by a long
                // press or a swipe nobody sees.
                Menu {
                    rowMenu(index)
                } label: {
                    PHGlyph(glyph: ShellGlyphs.more, pitch: 1.6)
                        .foregroundStyle(PixelHandTheme.ink2)
                        .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Step \(index + 1) options")
                .accessibilityIdentifier("ph.action.stepMenu")
            }
            if let issue {
                Text(issue)
                    .font(.caption)
                    .foregroundStyle(PixelHandTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(PixelHandTheme.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("ph.action.step")
    }

    @ViewBuilder
    private func content(index: Int, step: SequenceStep) -> some View {
        switch step {
        case let .run(action):
            NavigationLink {
                Form {
                    ActionFields(
                        action: Binding(get: { action }, set: { replace(index, with: .run(action: $0)) }),
                        apps: apps,
                        frontBundleID: frontBundleID,
                        allowsSequence: false
                    )
                    if case let .typeText(text) = action, !text.contains(AskMeStep.answerToken),
                       steps[..<index].contains(where: { $0.askPrompt != nil }) {
                        Button("Type the answer instead") {
                            replace(index, with: .run(action: .typeText(text: AskMeStep.answerToken)))
                        }
                    }
                }
                .navigationTitle("Step \(index + 1)")
            } label: {
                // VG-016: in words and sentence case ("Press Return").
                label(index: index, kind: ActionStepKind(step), title: ActionStepText.rowTitle(step) { appsByID[$0]?.displayName })
            }
        case let .delay(milliseconds):
            Stepper(
                value: Binding(get: { milliseconds }, set: { replace(index, with: .delay(milliseconds: $0)) }),
                in: 0...ActionLimits.maxDelayMilliseconds,
                step: 100
            ) {
                label(index: index, kind: .wait, title: ActionStepText.rowTitle(.delay(milliseconds: milliseconds)))
            }
        case let .ask(prompt):
            HStack(spacing: PixelHandTheme.Space.md) {
                stepNumber(index)
                PHGlyph(glyph: PixelGlyphs.ask, pitch: PixelPitch.chip)
                    .foregroundStyle(PixelHandTheme.accent)
                    .accessibilityHidden(true)
                TextField("Question, like Which chat?", text: Binding(
                    get: { prompt },
                    set: { replace(index, with: .ask(prompt: String($0.prefix(AskMeStep.maxPromptLength)))) }
                ))
                .accessibilityLabel("Ask me, step \(index + 1)")
                .accessibilityIdentifier("ph.action.question")
            }
        }
    }

    private func label(index: Int, kind: ActionStepKind, title: String) -> some View {
        HStack(spacing: PixelHandTheme.Space.md) {
            stepNumber(index)
            PHGlyph(glyph: PixelGlyphs.named(kind.glyphName) ?? PixelGlyphs.keyboard, pitch: PixelPitch.chip)
                .foregroundStyle(PixelHandTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(PixelHandTheme.ink)
                    .lineLimit(2)
                Text(kind.title)
                    .font(.caption2)
                    .foregroundStyle(PixelHandTheme.ink3)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stepNumber(_ index: Int) -> some View {
        DotMatrixText(String(format: "%02d", index + 1), pitch: 1.6, label: "Step \(index + 1)")
            .foregroundStyle(PixelHandTheme.ink3)
    }

    @ViewBuilder
    private func rowMenu(_ index: Int) -> some View {
        if index > 0 { Button("Move up") { move(index, by: -1) } }
        if index < steps.count - 1 { Button("Move down") { move(index, by: 1) } }
        if ActionEditing.canAdd(steps) {
            Menu("Add step after") {
                ForEach(ActionStepKind.allCases) { kind in
                    Button(kind.title) { steps = ActionEditing.insert(kind, into: steps, after: index, frontBundleID: frontBundleID) }
                }
            }
        }
        Button("Delete step", role: .destructive) { steps = ActionEditing.remove(steps, at: index) }
    }

    // MARK: Editing

    private func replace(_ index: Int, with step: SequenceStep) {
        guard steps.indices.contains(index) else { return }
        steps[index] = step
    }

    private func move(_ index: Int, by offset: Int) {
        steps = ActionEditing.move(steps, from: index, by: offset)
    }

    // MARK: Test

    private func canTest(_ step: SequenceStep) -> Bool {
        if case .delay = step { return false }
        return ActionEditing.issue(in: step) == nil
    }

    /// Runs one step on the Mac. A step that types the answer asks for a
    /// sample answer first; a typing step confirms like a key would.
    private func test(_ index: Int) {
        guard let sender, steps.indices.contains(index) else { return }
        let step = steps[index]
        let prompt = ActionEditing.testPrompt(for: index, in: steps)
        let apps = appsByID
        testing = index
        GestureHaptic.light.trigger()
        Task { @MainActor in
            defer { testing = nil }
            var answer = ""
            if ActionEditing.testNeedsAnswer(step) {
                let footnote = "A test: your answer is typed into the app in front."
                guard let answers = await AskMePresenter.shared.answers(title: "Test step \(index + 1)", prompts: [prompt], footnote: footnote),
                      let first = answers.first else { return }
                answer = first
            }
            guard let action = ActionEditing.testAction(for: step, answer: answer) else { return }
            _ = await ActionRunner.run(
                action,
                title: "Step \(index + 1)",
                confirm: false,
                asker: AskMePresenter.shared,
                sender: sender,
                appName: { apps[$0]?.displayName },
                frontApp: TypingTarget.shared.frontApp
            )
        }
    }
}

/// The step kinds, with what each does, for Add step (VG-016).
private struct StepKindPicker: View {
    let onPick: (ActionStepKind) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(ActionStepKind.allCases) { kind in
                Button {
                    onPick(kind)
                } label: {
                    HStack(spacing: PixelHandTheme.Space.md) {
                        PHGlyph(glyph: PixelGlyphs.named(kind.glyphName) ?? PixelGlyphs.keyboard, pitch: PixelPitch.chip)
                            .foregroundStyle(PixelHandTheme.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title)
                                .foregroundStyle(PixelHandTheme.ink)
                            Text(kind.help)
                                .font(.caption)
                                .foregroundStyle(PixelHandTheme.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityIdentifier("ph.action.stepKind")
            }
            .navigationTitle("Add step")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
