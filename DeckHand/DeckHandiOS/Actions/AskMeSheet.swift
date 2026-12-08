//
//  AskMeSheet.swift
//  DeckHandiOS – Actions
//
//  The "Ask me" step's sheet (08-Deck-Rethink §6): a small text field
//  with the Action's question ("Which chat?"), Cancel and Run (Next
//  between questions). Return answers. Cancel, or swiping the sheet away,
//  stops the Action: nothing is sent until every question is answered.
//  The footnote names the app the answer is typed into.
//
//  `AskMePresenter` shows it (and the "Run …?" confirmation) over
//  whatever is on screen, so a key, a chip, the palette and the editor can
//  all ask without each owning a sheet.
//

import PixelHandCore
import SwiftUI
import UIKit

struct AskMeSheet: View {
    @State private var state: AskMeSheetState
    let footnote: String
    let onFinish: ([String]?) -> Void

    @FocusState private var isFocused: Bool

    init(title: String, prompts: [String], footnote: String, onFinish: @escaping ([String]?) -> Void) {
        _state = State(initialValue: AskMeSheetState(title: title, prompts: prompts))
        self.footnote = footnote
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.md) {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    PHGlyph(glyph: PixelGlyphs.ask, pitch: PixelPitch.chip)
                        .foregroundStyle(PixelHandTheme.accent)
                        .accessibilityHidden(true)
                    Text(state.prompt)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(PixelHandTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let progress = state.progress {
                        Text(progress)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(PixelHandTheme.ink3)
                    }
                }
                // VG-040 (build 37): the same rounded field as Ask's, not a
                // stock thin-bordered rectangle.
                TextField("Answer", text: Binding(get: { state.answer }, set: { state.answer = $0 }))
                    .font(.body)
                    .foregroundStyle(PixelHandTheme.ink)
                    .padding(.horizontal, PixelHandTheme.Space.lg)
                    .frame(minHeight: PixelHandTheme.ControlHeight.primary)
                    .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                            .strokeBorder(PixelHandTheme.hairline)
                    )
                    .focused($isFocused)
                    .submitLabel(state.isLast ? .go : .next)
                    .onSubmit(primary)
                    .accessibilityLabel(state.prompt)
                    .accessibilityIdentifier("ph.askme.field")
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(PixelHandTheme.ink3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: PixelHandTheme.Space.sm) {
                    if state.index > 0 {
                        Button("Back") {
                            _ = state.back()
                            isFocused = true
                        }
                        .buttonStyle(.ph(.secondary, size: .small))
                        .accessibilityIdentifier("ph.askme.back")
                    }
                    Spacer(minLength: 0)
                    Button(state.primaryTitle, action: primary)
                        .buttonStyle(.ph(.primary, size: .small))
                        .accessibilityIdentifier("ph.askme.run")
                }
                Spacer(minLength: 0)
            }
            .padding(PixelHandTheme.Space.lg)
            .background(PixelHandTheme.canvas.ignoresSafeArea())
            .navigationTitle(state.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(nil) }
                        .accessibilityIdentifier("ph.askme.cancel")
                }
            }
        }
        .accessibilityIdentifier("ph.askme.sheet")
        .onAppear { isFocused = true }
    }

    private func primary() {
        if state.advance() {
            onFinish(state.answers)
        } else {
            isFocused = true
        }
    }
}

/// Shows the Ask me sheet and the "Run …?" confirmation over the window in
/// front, from anywhere (`ActionRunner`).
@MainActor
final class AskMePresenter: ActionQuestionAsking {
    static let shared = AskMePresenter()

    /// Resumes its continuation once, whichever way the sheet ends.
    @MainActor
    private final class Once<T: Sendable> {
        private var continuation: CheckedContinuation<T, Never>?
        init(_ continuation: CheckedContinuation<T, Never>) { self.continuation = continuation }
        func resume(_ value: T) {
            continuation?.resume(returning: value)
            continuation = nil
        }
    }

    /// Dismissed by a swipe: counts as Cancel.
    @MainActor
    private final class DismissWatcher: NSObject, UIAdaptivePresentationControllerDelegate {
        let onDismiss: () -> Void
        init(onDismiss: @escaping () -> Void) { self.onDismiss = onDismiss }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { onDismiss() }
    }

    private var watcher: DismissWatcher?

    func answers(title: String, prompts: [String], footnote: String) async -> [String]? {
        guard let top = Self.topViewController() else { return nil }
        return await withCheckedContinuation { continuation in
            let once = Once<[String]?>(continuation)
            var host: UIHostingController<AskMeSheet>?
            let sheet = AskMeSheet(title: title, prompts: prompts, footnote: footnote) { [weak self] answers in
                host?.dismiss(animated: true)
                self?.watcher = nil
                once.resume(answers)
            }
            let controller = UIHostingController(rootView: sheet)
            host = controller
            controller.modalPresentationStyle = .formSheet
            if let sheetController = controller.sheetPresentationController {
                // VG-040: sized to its content (question, field, footnote,
                // buttons), not a half-empty medium sheet; large for AX sizes.
                let fitted = UISheetPresentationController.Detent.custom(identifier: .init("ph.askme.fitted")) { context in
                    min(340, context.maximumDetentValue)
                }
                sheetController.detents = [fitted, .large()]
                sheetController.prefersGrabberVisible = true
            }
            let watcher = DismissWatcher { [weak self] in
                self?.watcher = nil
                once.resume(nil)
            }
            self.watcher = watcher
            controller.presentationController?.delegate = watcher
            top.present(controller, animated: true)
        }
    }

    func confirm(title: String, message: String) async -> Bool {
        guard let top = Self.topViewController() else { return false }
        return await withCheckedContinuation { continuation in
            let once = Once<Bool>(continuation)
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in once.resume(false) })
            alert.addAction(UIAlertAction(title: "Run", style: .default) { _ in once.resume(true) })
            top.present(alert, animated: true)
        }
    }

    /// The view controller showing on the window in front.
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
