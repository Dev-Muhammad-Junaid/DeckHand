//
//  MotionTokens.swift
//  PixelHandCore – Design
//
//  The one motion table (`02-Design-System.md` §5, DA-016) as numbers, so
//  tests pin it on Linux. The app's `PixelHandMotion` builds its SwiftUI
//  animations from these; there is no second table.
//
//  Reduce Motion: every token becomes `reducedFade` (a 160 ms cross-fade),
//  and the ambient loop stops (DA-017).
//

import Foundation

public enum MotionToken: String, CaseIterable, Sendable {
    /// 160 ms ease-out. Press states, dot changes, highlights.
    case quick
    /// 240 ms. Show and hide chips, strip changes.
    case standard
    /// 180 ms ease-in-out. Panels and status rows fading in and out (the
    /// owner's 150–200 ms rule).
    case panelFade
    /// 0.4 s, bounce 0.15. Arrangement changes, docks, sheets.
    case spring
    /// 0.8 s, no bounce. Onboarding, pairing success, approval results.
    case hero
    /// A 2.4 s breathing loop for one live indicator per screen.
    case ambient

    /// The curve a token runs on.
    public enum Curve: Equatable, Sendable {
        case easeOut
        case easeInOut
        case smooth
        /// A spring with this bounce (0 is critically damped).
        case spring(bounce: Double)
        /// Repeats forever, reversing each time.
        case breathing
    }

    public var duration: Double {
        switch self {
        case .quick: 0.16
        case .standard: 0.24
        case .panelFade: 0.18
        case .spring: 0.4
        case .hero: 0.8
        case .ambient: 2.4
        }
    }

    public var curve: Curve {
        switch self {
        case .quick: .easeOut
        case .standard: .smooth
        case .panelFade: .easeInOut
        case .spring: .spring(bounce: 0.15)
        case .hero: .spring(bounce: 0)
        case .ambient: .breathing
        }
    }

    /// What this token becomes under Reduce Motion: a cross-fade of
    /// `MotionTokens.reducedFadeDuration`, or nothing for the ambient loop.
    public func reduced(reduceMotion: Bool) -> MotionToken.Resolved {
        guard reduceMotion else { return .token(self) }
        return self == .ambient ? .none : .fade(duration: MotionTokens.reducedFadeDuration)
    }

    public enum Resolved: Equatable, Sendable {
        case token(MotionToken)
        case fade(duration: Double)
        case none
    }
}

public enum MotionTokens {
    /// What every movement becomes under Reduce Motion.
    public static let reducedFadeDuration = PixelTransitionPlan.reducedFadeDuration

    /// The token a hand-written timing maps to (the audit's mapping, DA-017):
    /// up to 160 ms is `quick`, a 170–220 ms fade is `panelFade`, up to
    /// 300 ms is `standard`, a spring is `spring`, and anything longer is
    /// `hero`.
    public static func token(forDuration seconds: Double, isSpring: Bool = false) -> MotionToken {
        if isSpring { return seconds >= 0.7 ? .hero : .spring }
        switch seconds {
        case ..<0.17: return .quick
        case ..<0.23: return .panelFade
        case ..<0.31: return .standard
        case ..<0.7: return .spring
        default: return .hero
        }
    }
}
