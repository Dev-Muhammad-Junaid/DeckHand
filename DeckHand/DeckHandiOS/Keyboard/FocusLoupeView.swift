//
//  FocusLoupeView.swift
//  DeckHandiOS – Keyboard
//
//  Zoom to the input (owner testing, build 26, OT-12): the Mac's focused
//  text field up close, attached to the Type panel, so you can read what
//  you type without hunting for it on the mirror. The Mac reports where
//  the field and its caret are (`system.focusState`, while the loupe asks
//  with `watchFocus`); Core's `FocusLoupe` picks the crop (zoom to the
//  field's width, pan with the caret, clamp to the display); this view cuts
//  that crop out of the mirror's own frames: a second HEVC layer fed the
//  same samples (`mirrorLoupeRenderer`), or the JPEG frame.
//
//  It needs the mirror: the Mac has one capture and one encoder per iPad,
//  so a separate crop stream would replace the mirror (see
//  `LANE-owner26.md`). With the mirror off it says so and offers to start
//  it. Pro, like the mirror.
//
//  Live sync phase 3 (`LANE-live-sync-loupe.md`): a tap clicks the Mac
//  there (caret placed natively in any app, pointer put back), hold-then-
//  drag selects, a one-finger slide or a pinch looks around the loupe
//  (`LoupePointerModel`, `LoupeTouchSurface`). Off while the Mac is locked,
//  in a secure field and while Universal Control has the pointer.
//  QA: `-qa.fakeLoupeMirror YES` shows a drawn stand-in for the mirror
//  and records the requests instead of sending them (`LoupeQA`).
//

import SwiftUI

struct FocusLoupeView: View {
    let session: ControlSessionModel
    /// Closes the loupe (VG-023: it had no close control of its own).
    var onClose: (() -> Void)?

    @EnvironmentObject private var settings: DeckHandSettings
    @Environment(\.entitlements) private var entitlements
    @State private var crop: FocusLoupeCrop?
    /// Live sync phase 3: taps, drags and the loupe's own pan and zoom.
    @State private var pointer = LoupePointerModel()
    private let fake = LoupeQA.fakesMirror

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                    .fill(Color.black)
                content(size: size)
                    .clipShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
            }
            // The loupe is exactly the frame the host gives it.
            .frame(width: size.width, height: size.height)
            .clipped()
            .onAppear { update(size: size) }
            .onChange(of: session.focusedField) { _, _ in update(size: size) }
            .onChange(of: size) { _, newSize in update(size: newSize) }
            .onChange(of: availability) { _, next in pointer.availability = next }
        }
        .overlay(
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                .strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline)
        )
        // VG-023 (build 37): what it is, what a tap and a drag do, and a
        // way to close it, on the loupe itself.
        .overlay(alignment: .top) { titleBar }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 3)
        // Build 27 bug 1: the picture inside is the whole mirror frame
        // scaled up and offset (about 4,536 pt wide on iPad), and neither
        // `.clipped()` nor `.clipShape` trims hit-testing or the
        // accessibility frame. The loupe's own shape is now the only thing
        // that takes touches, so the Type panel's target chip and close
        // button next to it stay hittable.
        .contentShape(Rectangle())
        .onAppear {
            session.setMirrorLoupe(active: true)
            wirePointer()
        }
        .onDisappear {
            pointer.reset()
            session.setMirrorLoupe(active: false)
        }
        // One container at the loupe's own frame: its text line and the
        // Start the mirror button inside stay reachable; the picture is
        // hidden from VoiceOver (it would report the scaled frame).
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loupeDescription)
        .accessibilityIdentifier("ph.type.loupe")
    }

    private var titleBar: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            Text(LoupeCopy.caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, PixelHandTheme.Space.sm)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                // Taps go through to the loupe under it.
                .allowsHitTesting(false)
                .accessibilityIdentifier("ph.type.loupe.caption")
            Spacer(minLength: 0)
            if let onClose {
                Button(action: onClose) {
                    PHGlyph(glyph: PixelGlyphs.close, pitch: 1.4)
                        .foregroundStyle(Color.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the loupe")
                .accessibilityIdentifier("ph.type.loupe.close")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.leading, PixelHandTheme.Space.sm)
        .padding(.top, 2)
    }

    /// What VoiceOver says for the loupe: what it shows, by state.
    private var loupeDescription: String {
        if !session.isMirrorActive { return "Zoom to the input. The Screen is off." }
        guard let field = session.focusedField else { return "Zoom to the input. Looking for the text field." }
        if field.source == FocusedFieldSnapshot.Source.none { return "Zoom to the input. No text field in focus on the Mac." }
        if crop?.mode == .pointer { return "Zoom to the input, around the pointer in \(field.app ?? "the Mac app")." }
        return "Zoom to the input: the text field in \(field.app ?? "the Mac app"), up close."
    }

    // MARK: Content

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        if fake, let shown = displayed {
            ZStack(alignment: .bottomLeading) {
                LoupeQA.picture(crop: shown.rect, size: size)
                pointerLayers(crop: shown, size: size)
                if let hint = availability.hint { smallPrint(hint) }
                LoupeQA.recorder(pointer.lastRequestSummary)
            }
        } else if !session.isMirrorActive {
            message(
                "The loupe cuts from the Mac's picture.",
                detail: "Show the Screen to see the text field up close.",
                action: ("Show screen", { session.toggleMirror(settings: settings) })
            )
        } else if session.mirrorWindowSelection.window != nil {
            message("The loupe needs a whole display on the Screen.", detail: "Show a display, not a window, to zoom to the input.", action: nil)
        } else if let crop = displayed, hasFrame {
            ZStack(alignment: .bottomLeading) {
                picture(crop: crop, size: size)
                pointerLayers(crop: crop, size: size)
                if let hint = availability.hint {
                    smallPrint(hint)
                } else if crop.mode == .pointer {
                    smallPrint("Around the pointer: \(session.focusedField?.app ?? "this app") doesn't say where its text field is.")
                } else if let readout = FocusedTextReadout(session.focusedField?.text) {
                    textLine(readout)
                }
            }
        } else if session.focusedField?.source == FocusedFieldSnapshot.Source.none {
            message("No text field in focus on the Mac.", detail: "Click into one there, or start typing.", action: nil)
        } else if session.focusedField != nil, crop == nil {
            message("The text field is on another display.", detail: "Show that display on the Screen to zoom to it.", action: nil)
        } else {
            message("Looking for the text field…", detail: nil, action: nil)
        }
    }

    private var hasFrame: Bool { session.mirrorShowsVideo || session.mirrorImage != nil }

    /// The focused field: the Mac's, or the QA stand-in.
    private var snapshot: FocusedFieldSnapshot? { fake ? LoupeQA.snapshot : session.focusedField }

    /// What the loupe shows: the automatic crop, unless the person panned
    /// or pinched, or a finger holds it still for a drag.
    private var displayed: FocusLoupeCrop? {
        guard let crop else { return nil }
        guard let rect = pointer.displayedCrop, rect != crop.rect else { return crop }
        let zoom = pointer.displayedZoom ?? crop.zoom
        return FocusLoupeCrop(rect: rect, zoom: zoom, mode: crop.mode)
    }

    /// Whether taps and drags reach the Mac (Core `LoupePointerAvailability`).
    private var availability: LoupePointerAvailability {
        let target = TypingTarget.shared
        return LoupePointerAvailability.decide(
            entitled: entitlements.allows(.mirror),
            mirrorActive: fake || (session.isMirrorActive && hasFrame),
            windowMirror: !fake && session.mirrorWindowSelection.window != nil,
            hasCrop: crop != nil && snapshot?.source != FocusedFieldSnapshot.Source.none,
            lock: session.macLockState,
            secure: target.requiresSecureEntry(readability: session.liveText.readability),
            pointerElsewhere: target.pauseReason != nil
        )
    }

    /// The caret mark, the ripple and selection, and the touch layer.
    @ViewBuilder
    private func pointerLayers(crop: FocusLoupeCrop, size: CGSize) -> some View {
        caretMark(crop: crop, size: size)
        LoupePointerOverlay(model: pointer)
        // Pro only (free never gets here: the loupe is Pro); otherwise the
        // layer stays even when taps are off, so pan and pinch still look
        // around.
        if availability != .needsPro {
            LoupeTouchSurface(model: pointer)
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(true)
        }
    }

    private func wirePointer() {
        pointer.availability = availability
        pointer.onHaptic = { kind in
            switch kind {
            case .armed: GestureHaptic.light.trigger()
            case .click: GestureHaptic.selection.trigger()
            }
        }
        if fake {
            // Never click the real Mac at a stand-in's coordinates.
            pointer.recordsForQA = true
            pointer.send = nil
        } else {
            pointer.send = { [session] request in
                await session.sender?.sendPointAt(request)
            }
        }
    }

    /// The whole mirror frame, scaled so the crop fills the loupe, shifted
    /// so the crop's corner is at the loupe's.
    @ViewBuilder
    private func picture(crop: FocusLoupeCrop, size: CGSize) -> some View {
        let rect = crop.rect
        let full = CGSize(width: size.width / CGFloat(max(rect.width, 0.0001)), height: size.height / CGFloat(max(rect.height, 0.0001)))
        let origin = CGPoint(x: -CGFloat(rect.x) * full.width, y: -CGFloat(rect.y) * full.height)
        Group {
            if session.mirrorShowsVideo {
                MirrorVideoLayerView(renderer: session.mirrorLoupeRenderer)
            } else if let image = session.mirrorImage {
                Image(uiImage: image).resizable().interpolation(.high)
            }
        }
        .frame(width: full.width, height: full.height)
        .offset(x: origin.x, y: origin.y)
        // Build 27 bug 1: the scaled frame reaches far outside the loupe.
        // It takes no touches and isn't an accessibility element, so only
        // the loupe's own rectangle counts.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .contentShape(Rectangle())
    }

    /// A thin accent bar where the caret is, so the eye finds it.
    @ViewBuilder
    private func caretMark(crop: FocusLoupeCrop, size: CGSize) -> some View {
        if let field = snapshot, let caret = field.caret,
           let normal = FocusLoupe.normalized(caret, displayWidth: field.displayWidth, displayHeight: field.displayHeight),
           let spot = FocusLoupe.position(of: normal, inCrop: crop.rect) {
            Rectangle()
                .fill(PixelHandTheme.accent.opacity(0.85))
                .frame(width: 2, height: max(8, CGFloat(spot.height) * size.height))
                .position(x: CGFloat(spot.x) * size.width, y: CGFloat(spot.y + spot.height / 2) * size.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// OT-13: a native field's text around the caret, read by the Mac's
    /// Accessibility, with the caret marked and any inline suggestion
    /// dimmed after it (Accept ⇥ takes it). Web and Electron fields send
    /// no text, so they show the picture alone.
    private func textLine(_ readout: FocusedTextReadout) -> some View {
        (Text(readout.before)
            + Text(readout.selected).foregroundColor(PixelHandTheme.Brand.glow)
            + Text("|").foregroundColor(PixelHandTheme.accent)
            + Text(readout.suggestion ?? "").foregroundColor(Color.white.opacity(0.4))
            + Text(readout.suggestion == nil ? readout.after : ""))
            .font(.system(.footnote, design: .monospaced))
            .foregroundStyle(Color.white)
            .phLineLimit(1)
            .truncationMode(.head)
            .padding(.horizontal, PixelHandTheme.Space.sm)
            .padding(.vertical, PixelHandTheme.Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.6))
            // Phase 3: taps go through to the touch layer under it.
            .allowsHitTesting(false)
            .accessibilityLabel(readout.spoken)
            .accessibilityIdentifier("ph.type.loupe.text")
    }

    private func smallPrint(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption2, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.85))
            .phLineLimit(1)
            .padding(.horizontal, PixelHandTheme.Space.sm)
            .padding(.vertical, PixelHandTheme.Space.xs)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .padding(PixelHandTheme.Space.sm)
            .allowsHitTesting(false)
    }

    private func message(_ title: String, detail: String?, action: (String, () -> Void)?) -> some View {
        VStack(spacing: PixelHandTheme.Space.xs) {
            PHGlyph(glyph: PixelGlyphs.find, pitch: 2)
                .foregroundStyle(PixelHandTheme.Brand.glow)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(PHButtonStyle(kind: .primary, size: .small))
                    .accessibilityIdentifier("ph.type.loupe.startMirror")
            }
        }
        .multilineTextAlignment(.center)
        .padding(PixelHandTheme.Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Crop

    private func update(size: CGSize) {
        defer {
            pointer.update(snapshot: snapshot, autoCrop: crop?.rect, loupeWidth: Double(size.width), loupeHeight: Double(size.height))
            pointer.availability = availability
        }
        guard let snapshot, size.width > 0, size.height > 0 else {
            crop = nil
            return
        }
        let next = FocusLoupe.crop(
            for: snapshot,
            mirroredDisplayID: fake ? snapshot.displayID : session.selectedMirrorDisplayID,
            loupeWidth: Double(size.width),
            loupeHeight: Double(size.height),
            previous: crop
        )
        // Build 31 bug 9: the picture already trails the text line (it
        // comes from the mirror); caret steps jump at once, only a move to
        // somewhere else eases.
        if let next, FocusLoupe.easesPan(from: crop?.rect, to: next.rect) {
            withAnimation(PixelHandMotion.quick) { crop = next }
        } else {
            crop = next
        }
    }
}

// MARK: - QA: a stand-in for the mirror

/// `-qa.fakeLoupeMirror YES` (UI walk `test61_LoupeTapAndDrag`): the loupe
/// shows a drawn text field on a drawn 1512 × 982 pt display instead of the
/// mirror, and records each tap or drag (`ph.type.loupe.lastPointer`)
/// instead of sending it. Off unless a walk sets it.
enum LoupeQA {
    static let key = "qa.fakeLoupeMirror"
    static var fakesMirror: Bool { UserDefaults.standard.bool(forKey: key) }

    static let field = FocusRect(x: 420, y: 360, width: 520, height: 64)
    static let snapshot = FocusedFieldSnapshot(
        displayID: 1, displayWidth: 1512, displayHeight: 982,
        field: field,
        caret: FocusRect(x: 600, y: 368, width: 1, height: 18),
        pointer: FocusRect(x: 900, y: 600, width: 24, height: 24),
        source: .accessibility, app: "TextEdit", role: .textArea, text: nil
    )

    /// The stand-in display, scaled and offset like the real picture.
    static func picture(crop: LoupeRect, size: CGSize) -> some View {
        let full = CGSize(width: size.width / CGFloat(max(crop.width, 0.0001)), height: size.height / CGFloat(max(crop.height, 0.0001)))
        let sx = full.width / CGFloat(snapshot.displayWidth), sy = full.height / CGFloat(snapshot.displayHeight)
        return Canvas { context, _ in
            context.fill(Path(CGRect(origin: .zero, size: full)), with: .color(Color(white: 0.16)))
            let f = CGRect(x: field.x * sx, y: field.y * sy, width: field.width * sx, height: field.height * sy)
            context.fill(Path(f), with: .color(.white))
            // Two lines of "text": grey bars a line apart.
            for line in 0..<2 {
                let y = (field.y + 10 + Double(line) * 22) * sy
                context.fill(Path(CGRect(x: (field.x + 8) * sx, y: y, width: (line == 0 ? 360 : 240) * sx, height: 12 * sy)), with: .color(Color(white: 0.55)))
            }
        }
        .frame(width: full.width, height: full.height)
        .offset(x: -CGFloat(crop.x) * full.width, y: -CGFloat(crop.y) * full.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// The last request, for the walk to read.
    static func recorder(_ summary: String) -> some View {
        Rectangle()
            .fill(Color.black.opacity(0.01))
            .frame(width: 2, height: 2)
            .accessibilityElement()
            .accessibilityLabel("Last loupe pointer request")
            .accessibilityValue(summary)
            .accessibilityIdentifier("ph.type.loupe.lastPointer")
    }
}
