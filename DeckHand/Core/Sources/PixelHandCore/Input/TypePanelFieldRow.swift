//
//  TypePanelFieldRow.swift
//  PixelHandCore
//
//  The field's row without a header (build 33 fixes gap, b34-typepanel).
//  With little room above the keyboard (iPhone landscape with the
//  keyboard up) the panel has no header, so the field's row carries the
//  grip, the target chip and the close button (build 27 bug 5). It had
//  no Live │ Compose switch: someone left in Compose there couldn't get
//  back to Live (and its Accept ⇥) without rotating or hiding the
//  keyboard. Now the row has a compact mode toggle too.
//
//  The controls stand in columns, leading to trailing; a column's
//  controls stack top to bottom. When the field is two rows tall the
//  toggle sits under the grip, so the field's text loses no width to it;
//  in a one-row field it takes its own column.
//

import Foundation

extension TypePanelLayout {
    /// A control in the field's row when there's no header.
    public enum FieldRowControl: String, Sendable, Hashable, CaseIterable {
        /// ⠿: drag the panel.
        case grip
        /// The compact Live │ Compose toggle.
        case mode
        /// The Mac app's icon (and the loupe's button).
        case target
        /// Hide the keyboard panel.
        case close
    }

    /// The field row's controls in columns, leading to trailing; each
    /// column's controls stack top to bottom. Empty with a header (the
    /// header carries them) or when the field isn't shown.
    public var fieldRowColumns: [[FieldRowControl]] {
        guard !showsHeader, let field = grid(.field) else { return [] }
        if field.rect.height >= 2 * Self.keyPitch - 0.5 {
            return [[.grip, .mode], [.target], [.close]]
        }
        return [[.grip], [.mode], [.target], [.close]]
    }

    /// The field's row shows the compact mode toggle.
    public var showsCompactModeSwitch: Bool {
        fieldRowColumns.contains { $0.contains(.mode) }
    }

    /// The narrowest the field's text gets once the row's controls take
    /// their columns (each at least a 44 pt target, `fieldRowSpacing`
    /// apart); the field's whole width with a header.
    public var fieldTextMinimumWidth: Double {
        let columns = Double(fieldRowColumns.count)
        return max(0, fieldWidth - columns * (Self.keyPitch + Self.fieldRowSpacing))
    }

    /// The gap between the field's row controls and the field.
    public static let fieldRowSpacing: Double = 4
}

extension TypeMode {
    /// The compact toggle (no header): what a tap switches to.
    public var other: TypeMode {
        switch self {
        case .live: .compose
        case .compose: .live
        }
    }

    /// What VoiceOver says for the compact toggle's hint.
    public var compactToggleHint: String {
        "Switches to \(other.title). \(other.spokenHint)"
    }
}
