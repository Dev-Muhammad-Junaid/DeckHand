//
//  MirrorThumbnailView.swift
//  DeckHandiOS
//
//  Floating live-mirror thumbnail (WID-403). Renders the latest frame the
//  Mac streamed, draggable anywhere over the control surface, pinchable
//  from a corner tile up to nearly the whole screen, with a close
//  affordance. Edge chevrons switch Mission Control Spaces; the current
//  frame slides off in the direction of travel while the live stream
//  comes in from the other side.
//
//  Placement: the tile rests at its home anchor's top-trailing corner (the
//  Pointer pad, else the canvas), 12 pt in, and every drag, pinch and
//  layout change is clamped by `MirrorTilePlacement` (Core) so it stays on
//  the canvas and clear of the areas the surface reserves (the Pointer
//  surface's click strip, caption row and keyboard button; the deck header,
//  and the edit grid while editing). While the deck is edited and no clear
//  spot is left (iPhone), the tile steps aside until Done (VQ-083).
//
//  The view is intentionally dumb: frame decode, the cursor and the
//  start/stop protocol live in `ControlSessionModel+Mirror` and the binary
//  stream reader. This shows whatever `image` (JPEG) or `videoLayer` (HEVC,
//  S5) it's handed with the layers
//  `MirrorOverlay` passes in (pointer, display picker, badge, stats), and
//  reports the stream width its current size warrants.
//

import SwiftUI

struct MirrorThumbnailView: View {
    let image: UIImage?
    /// Size of the region the mirror floats in. Zoom limits and drag bounds
    /// are derived from it, so the mirror can't be pinched larger than the
    /// screen or dragged out of reach on any device.
    let containerSize: CGSize
    let onClose: () -> Void
    var onSwitchSpace: (SpaceDirection) -> Void = { _ in }
    /// Fired with the pixel width the host should stream, whenever the
    /// mirror settles into a different resolution tier.
    var onStreamWidthChanged: (Int) -> Void = { _ in }
    /// Size and position to open at. Values are stored unclamped and bounded
    /// at render time, because the container is not measured yet on appear.
    var initialLayout: MirrorLayout?
    /// Fired whenever a drag or pinch settles, so the layout can be persisted.
    var onLayoutChanged: (MirrorLayout) -> Void = { _ in }
    /// Drawn exactly over the live picture (the Mac's pointer, S3). Moves
    /// with the picture during a Space slide.
    var cursorLayer: AnyView = AnyView(EmptyView())
    /// Drawn under the live picture, same frame (UX-041: PiP's layer,
    /// which must be in the window for PiP to be possible).
    var pictureBackground: AnyView = AnyView(EmptyView())
    /// Top-left corner chrome (the display picker).
    var topLeadingAccessory: AnyView = AnyView(EmptyView())
    /// Bottom-edge chrome (the cursor badge, the stats line).
    var bottomAccessory: AnyView = AnyView(EmptyView())
    /// Drawn just under the mirror, outside its frame (the desktop dots).
    /// Doesn't take part in layout, so drag and pinch bounds are unchanged.
    var belowAccessory: AnyView = AnyView(EmptyView())
    /// How ‹ and › are drawn: dimmed at either end of the mirrored
    /// display's Spaces, hidden when it has only one (`MirrorSpaceStrip`).
    var previousChevron: MirrorChevronState = .enabled
    var nextChevron: MirrorChevronState = .enabled
    /// HEVC video (S5): when set, drawn instead of `image` (the display
    /// layer), at `videoSize`'s aspect.
    var videoLayer: AnyView?
    var videoSize: CGSize?
    /// The rect the tile's home is anchored to (top-trailing), in container
    /// coordinates: the Pointer pad. The container when nil.
    var homeAnchor: CGRect?
    /// Areas the tile never covers, in container coordinates.
    var keepOut: [CGRect] = []
    /// Height of `belowAccessory` plus its gap, counted when clearing
    /// `keepOut` so the dots don't land on a reserved area either.
    var belowAccessoryHeight: CGFloat = 0
    /// While the deck is being edited (VQ-083): with no spot clear of the
    /// deck header and the edit grid, the tile steps aside until Done
    /// instead of covering Done or the key slots.
    var stepsAsideWhenCrowded: Bool = false

    /// Persisted drag offset (committed at drag end) + live in-drag delta.
    @State private var committedOffset: CGSize = .zero
    @GestureState private var dragDelta: CGSize = .zero

    /// Persisted width (committed at pinch end) + live in-pinch scale.
    @State private var committedWidth: CGFloat = Layout.compactWidth
    @GestureState private var pinchScale: CGFloat = 1

    /// Width a tap restores to after minimising. Tracks the last size the
    /// user pinched to, so once they've chosen a working size, tap becomes
    /// minimise/restore rather than a fixed two-step toggle.
    @State private var restoreWidth: CGFloat = Layout.expandedWidth

    /// Snapshot of the frame that is sliding out during a Space switch.
    @State private var outgoingSnapshot: UIImage?
    /// `.next` slides the current desktop left; `.previous` slides it right.
    @State private var spaceDirection: SpaceDirection?
    /// 0 at tap, 1 when the slide has settled.
    @State private var spaceProgress: CGFloat = 0

    /// Under Reduce Motion a Space switch swaps frames instead of sliding.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let compactWidth: CGFloat = 200
        /// Where a tap expands to before the user has pinched to anything.
        static let expandedWidth: CGFloat = 340
        /// Fraction of the container the mirror may fill at full zoom.
        static let maxFill: CGFloat = 0.94
        static let cornerRadius: CGFloat = 10
    }

    // MARK: - Geometry

    /// Aspect (height / width) of the streamed frame. Falls back to 16:10
    /// until the first frame lands, matching the placeholder.
    private var frameAspect: CGFloat {
        if videoLayer != nil {
            guard let videoSize, videoSize.width > 0 else { return 10.0 / 16.0 }
            return videoSize.height / videoSize.width
        }
        guard let image, image.size.width > 0 else { return 10.0 / 16.0 }
        return image.size.height / image.size.width
    }

    /// Largest the mirror may be pinched. Bounded on both axes so a wide
    /// frame can't overflow a short container, or vice versa.
    private var maxWidth: CGFloat {
        guard containerSize.width > 0, containerSize.height > 0 else {
            return Layout.expandedWidth
        }
        let byWidth = containerSize.width * Layout.maxFill
        let byHeight = containerSize.height * Layout.maxFill / frameAspect
        return max(Layout.compactWidth, min(byWidth, byHeight))
    }

    private var minWidth: CGFloat { min(Layout.compactWidth, maxWidth) }

    /// On-screen width right now, including any in-flight pinch, capped so
    /// the tile still has a clear spot beside the reserved areas.
    private var width: CGFloat { fittedWidth(committedWidth * pinchScale) }

    private func clampWidth(_ proposed: CGFloat) -> CGFloat {
        min(max(proposed, minWidth), maxWidth)
    }

    private func fittedWidth(_ proposed: CGFloat) -> CGFloat {
        let clamped = clampWidth(proposed)
        guard containerSize.width > 0, containerSize.height > 0 else { return clamped }
        return CGFloat(MirrorTilePlacement.fittingWidth(
            proposed: Double(clamped),
            minimum: Double(minWidth),
            aspect: Double(frameAspect),
            extraHeight: Double(belowAccessoryHeight),
            in: bounds,
            avoiding: keepOutRects
        ))
    }

    private var bounds: MirrorRect {
        MirrorRect(x: 0, y: 0, width: Double(containerSize.width), height: Double(containerSize.height))
    }

    private var keepOutRects: [MirrorRect] { keepOut.map(MirrorRect.init) }

    /// False only while the deck is edited and even the smallest tile has
    /// no clear spot (`MirrorTilePlacement.isShown`).
    private var isShown: Bool {
        guard containerSize.width > 0, containerSize.height > 0 else { return true }
        return MirrorTilePlacement.isShown(
            MirrorTileSurfacePlan(
                anchor: homeAnchor.map(MirrorRect.init),
                keepOut: keepOutRects,
                stepsAsideWhenCrowded: stepsAsideWhenCrowded
            ),
            minimumWidth: Double(minWidth),
            aspect: Double(frameAspect),
            extraHeight: Double(belowAccessoryHeight),
            in: bounds
        )
    }

    /// The tile's resting frame at this width (offset zero).
    private func home(width: CGFloat) -> MirrorRect {
        MirrorTilePlacement.home(
            width: Double(width),
            height: Double(width * frameAspect + belowAccessoryHeight),
            anchor: homeAnchor.map(MirrorRect.init) ?? bounds
        )
    }

    /// Where the tile sits for an offset from home: on the canvas and clear
    /// of `keepOut`, however far it was dragged or however big it was
    /// pinched.
    private func placedOrigin(_ offset: CGSize, width: CGFloat) -> CGPoint {
        let rest = home(width: width)
        guard containerSize.width > 0, containerSize.height > 0 else {
            return CGPoint(x: rest.x + Double(offset.width), y: rest.y + Double(offset.height))
        }
        var proposed = rest
        proposed.x += Double(offset.width)
        proposed.y += Double(offset.height)
        let placed = MirrorTilePlacement.place(proposed, in: bounds, avoiding: keepOutRects)
        return CGPoint(x: placed.x, y: placed.y)
    }

    /// The offset from home that `placedOrigin` settled on, so a committed
    /// drag or pinch stores where the tile really is.
    private func clampOffset(_ proposed: CGSize, width: CGFloat) -> CGSize {
        let origin = placedOrigin(proposed, width: width)
        let rest = home(width: width)
        return CGSize(width: origin.x - CGFloat(rest.x), height: origin.y - CGFloat(rest.y))
    }

    private var liveOrigin: CGPoint {
        placedOrigin(
            CGSize(
                width: committedOffset.width + dragDelta.width,
                height: committedOffset.height + dragDelta.height
            ),
            width: width
        )
    }

    // MARK: - Stream resolution

    /// Stream width for a given on-screen size. Tiered rather than
    /// continuous because changing resolution restarts the stream, and that
    /// hiccup shouldn't fire on every pinch frame. The top tier is the
    /// host's ceiling.
    static func streamWidth(for width: CGFloat) -> Int {
        switch width {
        case ..<260: return 640
        case ..<480: return 1024
        case ..<760: return 1440
        default: return 1920
        }
    }

    private func commitWidth(_ proposed: CGFloat) {
        let before = Self.streamWidth(for: committedWidth)
        committedWidth = clampWidth(proposed)
        let after = Self.streamWidth(for: committedWidth)
        if after != before { onStreamWidthChanged(after) }
    }

    private func toggleSize() {
        withAnimation(.snappy(duration: 0.2)) {
            if committedWidth > minWidth * 1.05 {
                restoreWidth = committedWidth
                commitWidth(minWidth)
            } else {
                commitWidth(restoreWidth)
            }
        }
        publishLayout()
    }

    private func publishLayout() {
        onLayoutChanged(
            MirrorLayout(
                width: Double(committedWidth),
                offsetX: Double(committedOffset.width),
                offsetY: Double(committedOffset.height)
            )
        )
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            frameStack
                .contentShape(Rectangle())
                .onTapGesture { toggleSize() }
                .accessibilityAction(named: "Shrink or restore") { toggleSize() }

            HStack {
                spaceChevron(direction: .previous, state: previousChevron, symbol: "chevron.left.circle.fill", label: "Previous desktop")
                Spacer(minLength: 0)
                spaceChevron(direction: .next, state: nextChevron, symbol: "chevron.right.circle.fill", label: "Next desktop")
            }
            .padding(.horizontal, 0)
        }
        .frame(width: width)
        .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: PixelHandTheme.Stroke.hairline)
        )
        .overlay(alignment: .topLeading) { topLeadingAccessory }
        .overlay(alignment: .bottom) { bottomAccessory }
        .overlay(alignment: .bottom) {
            belowAccessory
                .alignmentGuide(.bottom) { dimensions in dimensions[.top] - 4 }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                // UX-006: pixel close on a navy plate, 44 pt target.
                PHGlyph(glyph: PixelGlyphs.close, pitch: 1.6)
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(PixelHandTheme.Brand.screen.opacity(0.72), in: Circle())
                    .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
                    .pixelOnNavy()
            }
            .buttonStyle(.plain)
            .phosphorFocusable(cornerRadius: 12)
            .accessibilityLabel("Close live mirror")
            .accessibilityIdentifier("ph.mirror.close")
        }
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .offset(x: liveOrigin.x, y: liveOrigin.y)
        .gesture(
            // Global space: the tile moves under the finger, so a local
            // translation would chase itself.
            DragGesture(coordinateSpace: .global)
                .updating($dragDelta) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    committedOffset = clampOffset(
                        CGSize(
                            width: committedOffset.width + value.translation.width,
                            height: committedOffset.height + value.translation.height
                        ),
                        width: fittedWidth(committedWidth)
                    )
                    publishLayout()
                }
                .simultaneously(
                    with: MagnifyGesture()
                        .updating($pinchScale) { value, state, _ in
                            state = value.magnification
                        }
                        .onEnded { value in
                            commitWidth(committedWidth * value.magnification)
                            restoreWidth = max(committedWidth, Layout.compactWidth)
                            // A pinch that shrank the mirror can leave it
                            // parked outside the container it was dragged to.
                            committedOffset = clampOffset(committedOffset, width: fittedWidth(committedWidth))
                            publishLayout()
                        }
                )
        )
        .onAppear {
            guard let initialLayout else { return }
            committedWidth = CGFloat(initialLayout.width)
            committedOffset = CGSize(
                width: CGFloat(initialLayout.offsetX),
                height: CGFloat(initialLayout.offsetY)
            )
            restoreWidth = max(committedWidth, Layout.compactWidth)
        }
        .animation(.snappy(duration: 0.2), value: committedWidth)
        // The pad shrinking (keyboard open) or the strip appearing moves the
        // tile clear smoothly instead of jumping.
        .animation(.snappy(duration: 0.2), value: keepOut)
        .animation(.snappy(duration: 0.2), value: homeAnchor)
        // VQ-083: stepped aside while the deck is edited on a canvas with no
        // room for it; back on Done. The stream keeps running.
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .animation(.snappy(duration: 0.2), value: isShown)
        .frame(
            width: containerSize.width > 0 ? containerSize.width : nil,
            height: containerSize.height > 0 ? containerSize.height : nil,
            alignment: .topLeading
        )
        .accessibilityLabel("Live mirror of the Mac screen")
        .accessibilityHint("Drag to move. Pinch to resize. Tap to shrink or restore. Chevrons switch desktops. The menu at the top left picks a display.")
    }

    // MARK: - Frame + Space transition

    /// Live frame, with the outgoing snapshot sliding off when a Space
    /// switch is in flight. Direction matches macOS: next desktop comes
    /// from the right.
    private var frameStack: some View {
        ZStack {
            liveFrame
                .offset(x: incomingOffset)
                .opacity(incomingOpacity)

            if let outgoingSnapshot {
                Image(uiImage: outgoingSnapshot)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .offset(x: outgoingOffset)
                    .opacity(1 - spaceProgress * 0.35)
            }
        }
        .clipped()
    }

    @ViewBuilder
    private var liveFrame: some View {
        if let videoLayer {
            videoLayer
                .aspectRatio(1 / frameAspect, contentMode: .fit)
                .allowsHitTesting(false)
                .background { pictureBackground }
                .overlay { cursorLayer }
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .background { pictureBackground }
                .overlay { cursorLayer }
        } else {
            ZStack {
                Rectangle().fill(.black.opacity(0.85))
                DotWave(pitch: 4, label: "Waiting for the Mac’s screen")
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .pixelOnNavy()
        }
    }

    /// Next = current Space exits left. Previous = exits right.
    private var travelSign: CGFloat {
        spaceDirection == .previous ? 1 : -1
    }

    private var outgoingOffset: CGFloat {
        travelSign * width * spaceProgress
    }

    private var incomingOffset: CGFloat {
        guard spaceProgress > 0, spaceProgress < 1 else { return 0 }
        return -travelSign * width * (1 - spaceProgress) * 0.45
    }

    private var incomingOpacity: Double {
        guard spaceProgress > 0 else { return 1 }
        return 0.55 + 0.45 * Double(spaceProgress)
    }

    private func performSpaceSwitch(_ direction: SpaceDirection) {
        GestureHaptic.medium.trigger()
        outgoingSnapshot = reduceMotion ? nil : image
        spaceDirection = direction
        spaceProgress = 0
        onSwitchSpace(direction)
        withAnimation(DeckHandMotion.resolved(.spring(response: 0.38, dampingFraction: 0.88), reduceMotion: reduceMotion)) {
            spaceProgress = 1
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            outgoingSnapshot = nil
            spaceDirection = nil
            spaceProgress = 0
        }
    }

    @ViewBuilder
    private func spaceChevron(
        direction: SpaceDirection,
        state: MirrorChevronState,
        symbol: String,
        label: String
    ) -> some View {
        if state == .hidden {
            // Keeps the HStack's shape; nothing to tap or read out.
            Color.clear.frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit).accessibilityHidden(true)
        } else {
            Button {
                performSpaceSwitch(direction)
            } label: {
                PHGlyph(glyph: direction == .previous ? PixelGlyphs.spaceLeft : PixelGlyphs.spaceRight, pitch: 1.8)
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(PixelHandTheme.Brand.screen.opacity(0.6), in: Circle())
                    .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
                    .pixelOnNavy()
            }
            .buttonStyle(.plain)
            .disabled(state == .dimmed)
            .opacity(state == .dimmed ? 0.3 : 1)
            .animation(.easeInOut(duration: 0.2), value: state)
            .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
            .accessibilityLabel(label)
        }
    }
}
