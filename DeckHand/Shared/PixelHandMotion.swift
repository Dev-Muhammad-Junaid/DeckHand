//
//  PixelHandMotion.swift
//  Pixel Hand – Shared
//
//  The one motion table (`02-Design-System.md` §5). The numbers live in
//  Core (`MotionToken`), so tests pin them; this file turns them into
//  SwiftUI animations. The old `DeckHandMotion` table (bounce 0.12) was
//  folded in here (DA-016): `tap` → `quick`, `spring` → `spring`,
//  `reveal` → `hero`, `ambient` → `ambient`.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension View {
    /// `.animation(_:value:)` that honours Reduce Motion: movement becomes
    /// the 160 ms cross-fade (DA-017).
    func phAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(ReducedMotionAnimation(animation: animation, value: value))
    }
}

private struct ReducedMotionAnimation<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(PixelHandMotion.reduced(animation, reduceMotion: reduceMotion), value: value)
    }
}

// MARK: - Pixel Hand motion tokens (UX-001)

/// The motion tokens of the design system (`02-Design-System.md` §5) and
/// the pixel transitions' timings (`06-Pixel-Identity.md` §7), which come
/// from `PixelTransitionPlan` in Core so tests pin them. Every
/// animation reads Reduce Motion: movement becomes a 160 ms cross-fade and dot
/// effects freeze (`reduced`).
enum PixelHandMotion {
    /// 160 ms ease-out. Press states, dot changes.
    static let quick = PixelHandMotion.animation(.quick)
    /// 240 ms. Show/hide chips, strip changes.
    static let standard = PixelHandMotion.animation(.standard)
    /// 180 ms ease-in-out. Panels and status rows fading in and out (the
    /// owner's 150–200 ms rule).
    static let panelFade = PixelHandMotion.animation(.panelFade)
    /// 0.4 s, bounce 0.15. Arrangement changes, docks, sheets.
    static let spring = PixelHandMotion.animation(.spring)
    /// 0.8 s, no bounce. Onboarding, pairing success, approval results.
    static let hero = PixelHandMotion.animation(.hero)
    /// A 2.4 s breathing loop for live indicators. At most one per screen;
    /// stops under Reduce Motion (`resolved`).
    static let ambient = PixelHandMotion.animation(.ambient)
    /// What every movement becomes under Reduce Motion.
    static let reducedFade = Animation.easeInOut(duration: MotionTokens.reducedFadeDuration)

    /// The SwiftUI animation for a Core motion token.
    static func animation(_ token: MotionToken) -> Animation {
        switch token.curve {
        case .easeOut: .easeOut(duration: token.duration)
        case .easeInOut: .easeInOut(duration: token.duration)
        case .smooth: .smooth(duration: token.duration)
        case let .spring(bounce): .spring(duration: token.duration, bounce: bounce)
        case .breathing: .easeInOut(duration: token.duration).repeatForever(autoreverses: true)
        }
    }

    /// Pixel dissolve between surfaces or Macs.
    static let dissolveDuration: Double = PixelTransitionPlan.dissolveDuration
    /// Cell size of the dissolve: 8 pt, 6 pt on compact widths.
    static let dissolveCell = CGFloat(PixelTransitionPlan.dissolveCell)
    static let dissolveCellCompact = CGFloat(PixelTransitionPlan.dissolveCellCompact)
    /// Scanline sweep when the mirror connects or changes display.
    static let scanlineDuration: Double = PixelTransitionPlan.scanlineDuration
    /// Power-on: launch, pairing success, Pro unlocked.
    static let powerOnDuration: Double = PixelTransitionPlan.powerOnDuration
    /// Delivery strip: stagger per dot, hold, hold when refused.
    static let deliveryStagger: Double = 0.045
    static let deliveryHold: Double = 0.9
    static let deliveryHoldRefused: Double = 1.4
    /// Loading dot wave period.
    static let wavePeriod: Double = 1.2
    /// Press flash of a key's or chip's glyph dots.
    static let pressFlash: Double = 0.12
    /// Empty-state accent breathing.
    static let breathe: Double = MotionToken.ambient.duration

    /// `animation`, or the 160 ms cross-fade under Reduce Motion.
    static func reduced(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reducedFade : animation
    }

    /// `animation`, or the 160 ms cross-fade when the system's Reduce
    /// Motion is on. For `withAnimation` in models and helpers that can't
    /// read the environment (DA-017).
    @MainActor
    static func forSystem(_ animation: Animation) -> Animation {
        #if canImport(UIKit)
        reduced(animation, reduceMotion: UIAccessibility.isReduceMotionEnabled)
        #elseif canImport(AppKit)
        reduced(animation, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        #else
        animation
        #endif
    }

    /// `animation`, or none at all under Reduce Motion: for loops and
    /// effects that should freeze rather than fade.
    static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}
