//
//  TrackpadView.swift
//  DeckHandiOS
//

import QuartzCore
import SwiftUI
import UIKit

// MARK: - Trackpad input layer

/// The dot field and the multi-touch surface, wired to the Mac. Used by
/// the shell's `PointerSurface` (UX-004) and the Screen's picture pointer,
/// so typing, drags, S11 gestures and S12 Pencil hover behave the same in
/// both. (The classic layout's `TrackpadView` was removed, DA-029.)
struct TrackpadInputLayer: View {
    let sender: TrackpadSender
    let dots: DotFieldModel
    /// Gesture → Mac view, with toggle-back (S11). A click forgets what a
    /// gesture opened.
    @Binding var gestureMap: GestureMap
    var scrollMode = false
    /// Draws the dot field under the touch surface. Off when the host lays
    /// the field out itself (the Pointer surface runs it under its click
    /// strip too); both start at the same top-leading origin.
    var drawsDotField = true
    var onGestureChanged: (TrackpadGestureKind?) -> Void = { _ in }
    /// A three- or four-finger gesture reached the Mac.
    var onSystemGesture: (MultiFingerGesture) -> Void = { _ in }
    /// OR-16: multiplies the pointer sensitivity (the mirror picture passes
    /// 1 / zoom, `PicturePointerMapping`). The Pointer surface leaves it at 1.
    var sensitivityScale: Float = 1
    /// OR-16: set on the mirror picture. Two fingers are arbitrated
    /// (`TwoFingerArbiter`): pinch zooms and pans the picture through these,
    /// two fingers still scroll the Mac, a two-finger tap right-clicks.
    var picture: PictureGestureHandlers?

    @EnvironmentObject private var settings: DeckHandSettings

    var body: some View {
        ZStack {
            if drawsDotField {
                DotField(model: dots)
            } else {
                // A SwiftUI node for the layer's accessibility element and
                // identifier to sit on: with only the UIKit view inside,
                // `ph.mirror.pointerSurface` never appeared (VQ-093). Clear
                // and without a content shape, so touches reach the pad.
                Color.clear
            }
            MultiTouchTrackpad(
                callbacks: callbacks,
                sensitivity: settings.pointerSensitivity * sensitivityScale,
                scrollMode: scrollMode,
                naturalScrolling: settings.naturalScrolling,
                systemGestures: settings.trackpadGestures,
                pencilHover: settings.pencilHoverPointer,
                arbitratesTwoFingers: picture != nil
            )
        }
    }

    private var callbacks: TrackpadCallbacks {
        let sender = self.sender
        let dots = self.dots
        let gestureMap = self.$gestureMap
        let onGestureChanged = self.onGestureChanged
        let onSystemGesture = self.onSystemGesture
        let picture = self.picture
        return TrackpadCallbacks(
            onCursorDelta: { dx, dy in
                Task { await sender.sendMouseDelta(dx: dx, dy: dy) }
            },
            onScrollDelta: { dx, dy in
                Task { await sender.sendScroll(dx: dx, dy: dy) }
            },
            onScrollEnded: {
                Task { await sender.endScroll() }
            },
            onSystemGesture: { gesture in
                if MacSwitcher.shared.handleTrackpadGesture(gesture) { return } // Multi-Mac lane: three fingers sideways switch Macs
                // Toggle-back: the opposite gesture closes what this one
                // opened; the same one again waits.
                guard let command = gestureMap.wrappedValue.resolve(gesture) else { return }
                onSystemGesture(gesture)
                Task { await sender.sendGesture(command) }
            },
            onTap: { pos in
                gestureMap.wrappedValue.forget()
                Task { await sender.sendClick(.left) }
                dots.pulse(at: pos)
            },
            onDoubleTap: { pos in
                gestureMap.wrappedValue.forget()
                Task { await sender.sendDoubleClick(.left) }
                dots.pulse(at: pos)
            },
            onLongPress: { pos in
                gestureMap.wrappedValue.forget()
                Task { await sender.sendClick(.right) }
                // Filled ring: a right-click reads differently from a tap.
                dots.pulse(at: pos, filled: true)
            },
            onDragButton: { isDown in
                gestureMap.wrappedValue.forget()
                Task {
                    if isDown {
                        await sender.sendMouseDown(.left)
                    } else {
                        await sender.sendMouseUp(.left)
                    }
                }
            },
            onGestureChanged: onGestureChanged,
            onTouchesChanged: { points in
                dots.setTouches(points)
            },
            onPictureZoom: { scale, anchor, pan in
                picture?.onZoom(scale, anchor, pan)
            },
            onPictureZoomEnded: {
                picture?.onZoomEnded()
            },
            onTwoFingerTap: { pos in
                gestureMap.wrappedValue.forget()
                Task { await sender.sendClick(.right) }
                dots.pulse(at: pos, filled: true)
            }
        )
    }
}

/// OR-16: what the mirror picture does with a pinch while it works as a
/// trackpad (`TrackpadInputLayer.picture`).
struct PictureGestureHandlers {
    /// Zoom by `scale` (relative) around `anchor`, pan by `pan`; points in
    /// the input layer's coordinates.
    var onZoom: (_ scale: CGFloat, _ anchor: CGPoint, _ pan: CGSize) -> Void
    var onZoomEnded: () -> Void = { }
}

// MARK: - Sensitivity Snap

/// Discrete sensitivity stops + readout formatting. Centralized so the
/// slider, the label, and any future settings UI agree on the same set.
///
/// WID-405: the control snaps to a small set of labeled anchors instead of
/// a near-continuous 0.25 step, so the current level is readable at a
/// glance and each notch is a meaningfully different input feel.
enum TrackpadSensitivity {
    /// Recommended anchors per WID-405. Keep sorted ascending.
    static let anchors: [Float] = [0.75, 1.0, 1.5, 2.0, 3.0]
    static let defaultValue: Float = 1.5

    /// Index range for an index-driven Slider over `anchors`.
    static let indexRange: ClosedRange<Double> = 0...Double(anchors.count - 1)

    static func label(for value: Float) -> String {
        let snapped = anchors[nearestIndex(to: value)]
        if snapped == snapped.rounded() {
            return "\(Int(snapped))×"
        }
        return String(format: "%.2g×", snapped)
    }

    /// Index of the anchor closest to an arbitrary stored value, so old
    /// persisted sensitivities map onto the new stepped scale.
    static func nearestIndex(to value: Float) -> Int {
        var best = 0
        var bestDist = Float.greatestFiniteMagnitude
        for (i, anchor) in anchors.enumerated() {
            let d = abs(anchor - value)
            if d < bestDist {
                bestDist = d
                best = i
            }
        }
        return best
    }
}

// MARK: - Haptic style

enum GestureHaptic {
    case light, medium, heavy, double, selection
    /// Confirmation of a completed action (shortcut recorded, etc.).
    case success

    // Pre-allocated, process-lifetime generators. Constructing a
    // UIImpactFeedbackGenerator per trigger both churns the allocator and
    // skips the Taptic Engine warm-up, making the first pulse of each press
    // feel late. Every haptic in the app goes through here.
    @MainActor private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    @MainActor private static let selectionGen = UISelectionFeedbackGenerator()
    @MainActor private static let notificationGen = UINotificationFeedbackGenerator()

    /// The user's haptics preference, mirrored here by `DeckHandSettings`.
    /// Defaults to full so haptics work before settings are constructed.
    @MainActor static var strength: HapticStrength = .full

    @MainActor
    func trigger() {
        guard let scaled = Self.strength.resolve(self) else { return }
        scaled.play()
    }

    @MainActor
    private func play() {
        switch self {
        case .light:
            Self.lightGen.impactOccurred()
            Self.lightGen.prepare()
        case .medium:
            Self.mediumGen.impactOccurred()
            Self.mediumGen.prepare()
        case .heavy:
            Self.heavyGen.impactOccurred()
            Self.heavyGen.prepare()
        case .selection:
            Self.selectionGen.selectionChanged()
            Self.selectionGen.prepare()
        case .success:
            Self.notificationGen.notificationOccurred(.success)
            Self.notificationGen.prepare()
        case .double:
            Self.mediumGen.impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                Self.mediumGen.impactOccurred()
                Self.mediumGen.prepare()
            }
        }
    }
}
