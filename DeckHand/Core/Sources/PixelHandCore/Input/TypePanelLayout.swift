//
//  TypePanelLayout.swift
//  PixelHandCore
//
//  How the Type panel's blocks share the panel (owner testing, build 26,
//  OT-11). Build 25 sized the panel by its width only: the arrows stayed
//  44 pt whatever the panel, a lone Paste button sat in a strip under the
//  field, and the arrow cluster left an empty block under it. Now the
//  person sizes the panel in both directions and **every block is cut
//  from the panel's current width and height**, with nothing left over:
//
//    one block   wide and short: field │ actions │ arrows │ keys, one band
//                two rows tall.
//    stacked     field │ actions │ arrows on top, the key rows under them
//                spanning the whole width.
//    numpad      only the arrows and the numpad (and, in Compose, the
//                draft), filling the panel together.
//
//  Rows grow from 44 pt (the touch target) to 72 pt; the key rows' cells
//  stretch to the panel's width; the field takes what the keys leave and
//  can show two lines. At the shortest heights the arrows go to one row
//  (← ↑ ↓ →). Pure rules, tested on Linux; `DeckHandiOS/Keyboard/
//  TypePanel.swift` places its views at these frames.
//

import Foundation

/// The panel's blocks, each with its frame inside the panel's body (below
/// the header, inside the padding) and its cells.
public struct TypePanelLayout: Sendable, Hashable {
    /// What the panel shows.
    public enum Body: String, Sendable, Hashable {
        /// Header, field, actions, arrows and keys.
        case full
        /// A hardware keyboard types: the field holds focus to take the
        /// keys. Live keeps Accept; Compose keeps +⏎ and Send (build 31
        /// bug 4: with nothing on screen, nobody knew Return sends).
        case keysOnly
    }

    /// How the blocks share the panel.
    public enum Arrangement: String, Sendable, Hashable {
        /// Field, actions, arrows and keys side by side in one band.
        case oneBlock
        /// Field, actions and arrows on top; the two key rows under them.
        case stacked
        /// The numpad is on: only the arrows and the numpad (plus the
        /// draft in Compose).
        case numpad
    }

    /// The panel's blocks.
    public enum Block: String, Sendable, Hashable, CaseIterable {
        case field, actions, arrows, keys, numpad
    }

    /// The small buttons beside the field.
    public enum Action: String, Sendable, Hashable {
        /// Live: press Tab, which takes the Mac app's inline suggestion
        /// (OT-13).
        case accept
        /// Live: paste this device's clipboard on the Mac.
        case paste
        /// Compose: press Return after sending.
        case sendReturn
        /// Compose: send the draft.
        case send
    }

    /// A block's frame and its grid of cells. Cells may be wider than tall
    /// (the key rows stretch to the panel's width).
    public struct Grid: Sendable, Hashable {
        /// In the body's space: origin at the body's top-leading corner.
        public let rect: PanelRect
        public let columns: Int
        public let rows: Int

        public var cellWidth: Double { columns > 0 ? rect.width / Double(columns) : 0 }
        public var cellHeight: Double { rows > 0 ? rect.height / Double(rows) : 0 }
    }

    /// An action button and its cell in the action block.
    public struct ActionCell: Sendable, Hashable {
        public let action: Action
        public let column: Int
        public let row: Int
        /// Rows the button spans: 2 when it is the only action beside the
        /// inverted T (Accept with a hardware keyboard), so no cell is
        /// left empty under it.
        public var rowSpan: Int = 1
    }

    // MARK: Constants (points)

    /// The smallest cell: every key keeps a 44 pt touch target.
    public static let keyPitch: Double = 44
    /// The tallest row: past this the keys stop growing and the panel
    /// stops getting taller (a 72 pt cap is already a big target; more
    /// would just cover the Mac picture).
    public static let maximumRowHeight: Double = 72
    /// The gap inside a cell between caps.
    public static let keyGap: Double = 4
    public static var keyCap: Double { keyPitch - keyGap }
    /// Between blocks.
    public static let blockGap: Double = 8
    /// The panel's inner padding.
    public static let padding: Double = 12
    /// The header row, and the space under it.
    public static let headerHeight: Double = 44
    public static let headerSpacing: Double = 8
    /// The field never gets narrower than this (about 13 characters of
    /// body text, two lines when the band is tall enough).
    public static let fieldMinimumWidth: Double = 144
    /// The share of a band's width the field keeps before the arrows and
    /// actions beside it widen past square (build 27): on a wide panel the
    /// cells take the rest, up to `maximumRowHeight` wide.
    public static let fieldShare: Double = 0.5
    /// The panel never grows past this wide: a block of keys, not a bar.
    public static let wideMaximumWidth: Double = 760
    /// Below this much room above the keyboard the header row goes.
    public static let headerMinimumRoom: Double = 300
    /// The field's text stops growing here (VG-036): the layout sizes the
    /// field in ~22 pt lines (`lines(forFieldHeight:)`), and at AX sizes
    /// body text was taller than the field.
    public static let fieldMaximumPointSize: Double = 22
    /// The shortest a numpad row gets in a short room (VG-038).
    public static let shortRowFloor: Double = 36
    /// From this panel width the header names the app beside its icon.
    public static let appNameMinimumWidth: Double = 560
    /// From this width the header is one row: grip 44, Live│Compose 144,
    /// the target chip 44, numpad 44, collapse 44, close 44, six 4 pt
    /// gaps and the padding. Narrower, the mode switch and the app's name
    /// take a second row.
    public static let oneRowHeaderMinimumWidth: Double = 2 * padding + 6 * 44 + 144 + 6 * 4

    /// The key block's cells as build 25 drew them (44 pt), for reference.
    public static var keyBlockSize: (width: Double, height: Double) {
        (Double(TypeKeyBlock.columns) * keyPitch, Double(TypeKeyBlock.rows) * keyPitch)
    }
    public static var arrowsSize: (width: Double, height: Double) {
        (Double(ArrowCluster.columns) * keyPitch, Double(ArrowCluster.rows) * keyPitch)
    }
    public static var numpadSize: (width: Double, height: Double) {
        (Double(NumpadKey.columns) * keyPitch, Double(NumpadKey.rows) * keyPitch)
    }

    // MARK: Output

    public let body: Body
    public let mode: TypeMode
    /// The header row. Off when the room above the keyboard is short
    /// (iPhone landscape): the field row then carries the grip and the
    /// close button, and the field's placeholder names the target.
    public let showsHeader: Bool
    /// 1, or 2 on narrow panels (the mode switch and the app's name go to
    /// a second row); 0 without a header.
    public let headerRows: Int
    /// The header names the app beside its icon (else the icon alone).
    public let showsAppName: Bool

    /// Where the target chip (the Mac app's icon, and the loupe's button)
    /// sits: in the header, or, with no header (iPhone landscape with the
    /// keyboard up), in the field's row beside the grip and the close
    /// button (build 27 bug 5, VQ-105). Either way the field's placeholder
    /// stays neutral, so the target shows exactly once.
    public enum TargetPlace: String, Sendable, Hashable {
        case header, fieldRow
    }

    public var targetPlace: TargetPlace { showsHeader ? .header : .fieldRow }
    /// The widest the panel may be in this window when no width is given.
    public let maximumWidth: Double
    public let panelWidth: Double
    /// The whole panel's height: padding, header and body.
    public let panelHeight: Double
    /// The heights this panel may take at its width (`TypePanelGeometry`
    /// clamps a resize to it).
    public let heightRange: ClosedRange<Double>
    public let arrangement: Arrangement
    public let arrowShape: ArrowCluster.Shape
    /// The blocks shown, with their frames. A block not listed is hidden
    /// (the view keeps it in the tree with no size, so the field never
    /// loses the keyboard to a reflow, OT-2).
    public let blocks: [Block: Grid]
    public let actionCells: [ActionCell]
    /// Lines the field shows before it scrolls.
    public let fieldLines: Int
    /// The numpad is on and a row above it shows the field: Compose's
    /// draft, or (build 31 suggestion) synced Live's one line of the
    /// Mac's text, so you see what the numpad types.
    public let showsFieldRow: Bool
    /// The side margin of the window.
    public let margin: Double

    public func grid(_ block: Block) -> Grid? { blocks[block] }

    /// The band at the panel's top that holds the target chip and Close
    /// (b37): the padding and the header, or without a header the field's
    /// row, which carries them (`fieldRowColumns`). The loupe never covers
    /// it (`TypePanelGeometry.loupeFrame(controlsHeight:)`).
    public var controlsBandHeight: Double {
        if showsHeader {
            return Self.padding + Double(headerRows) * Self.headerHeight + Double(max(0, headerRows - 1)) * Self.headerSpacing
        }
        guard let field = grid(.field) else { return Self.padding + Self.keyPitch }
        return Self.padding + field.rect.maxY
    }
    public func shows(_ block: Block) -> Bool { blocks[block] != nil }

    /// The field's width (0 when hidden).
    public var fieldWidth: Double { blocks[.field]?.rect.width ?? 0 }
    /// The body's size (the union of the blocks).
    public var bodySize: (width: Double, height: Double) {
        let rects = blocks.values.map(\.rect)
        return (rects.map(\.maxX).max() ?? 0, rects.map(\.maxY).max() ?? 0)
    }

    /// Kept for build 25's callers: Compose's line count is the field's.
    public var composeLines: Int { fieldLines }

    // MARK: Init

    /// - Parameters:
    ///   - width / height: the window's (the shell's planning size).
    ///   - keyboard / keyboardOverlap: what covers the window.
    ///   - panelWidth: the panel's width (`TypePanelGeometry`); `nil` lays
    ///     out for the widest the window allows.
    ///   - panelHeight: the height the person gave it; `nil` takes the
    ///     shortest (the compact default). Clamped to `heightRange`.
    ///   - roomHeight: the free room's height; a panel taller than the
    ///     room shrinks to it (never below the range's minimum).
    ///   - showsNumpad: the numpad is on.
    ///   - mode: Live or Compose (the action column differs).
    ///   - liveLine: Live shows the Mac's text (synced): with the numpad
    ///     on, a one-line field shows above it.
    public init(
        width: Double,
        height: Double,
        keyboard: KeyboardKind,
        keyboardOverlap: Double = 0,
        panelWidth: Double? = nil,
        panelHeight: Double? = nil,
        roomHeight: Double? = nil,
        showsNumpad: Bool = false,
        mode: TypeMode = .live,
        liveLine: Bool = false
    ) {
        let metrics = LayoutMetrics(width: width, height: height)
        margin = metrics.margin
        self.mode = mode
        let body: Body = keyboard == .hardware ? .keysOnly : .full
        self.body = body
        maximumWidth = min(Self.wideMaximumWidth, max(0, width - 2 * metrics.margin))
        let panel = max(0, min(panelWidth ?? maximumWidth, Self.wideMaximumWidth))
        self.panelWidth = panel
        let above = height - (keyboard == .software ? keyboardOverlap : 0)
        showsHeader = above >= Self.headerMinimumRoom
        headerRows = showsHeader ? (panel >= Self.oneRowHeaderMinimumWidth ? 1 : 2) : 0
        showsAppName = panel >= Self.appNameMinimumWidth || headerRows == 2

        var spec = Spec(inner: max(0, panel - 2 * Self.padding), body: body, mode: mode, numpad: showsNumpad, liveLine: liveLine)
        showsFieldRow = spec.fieldRow
        let chrome = 2 * Self.padding + (showsHeader
            ? Double(headerRows) * Self.headerHeight + Self.headerSpacing * Double(headerRows)
            : 0)
        // VG-038 (build 37): in a room shorter than the numpad's 44 pt
        // rows need (iPhone landscape, docked, with the app dock), the rows
        // shrink to fit, never under `shortRowFloor`, instead of the last
        // row running past the bottom edge into the home indicator.
        if showsNumpad, let roomHeight, roomHeight.isFinite, chrome + spec.bodyRange.lowerBound > roomHeight {
            let rows = spec.numpadRowCount
            let fitted = ((roomHeight - chrome - spec.numpadGaps) / rows).rounded(.down)
            spec.rowFloor = min(Self.keyPitch, max(Self.shortRowFloor, fitted))
        }
        let bodyRange = spec.bodyRange
        heightRange = (chrome + bodyRange.lowerBound)...(chrome + bodyRange.upperBound)
        var wanted = panelHeight ?? heightRange.lowerBound
        if !wanted.isFinite { wanted = heightRange.lowerBound }
        if let roomHeight, roomHeight.isFinite { wanted = min(wanted, roomHeight) }
        let bodyHeight = min(bodyRange.upperBound, max(bodyRange.lowerBound, wanted - chrome))
        let plan = spec.plan(bodyHeight: bodyHeight)
        arrangement = plan.arrangement
        arrowShape = plan.arrowShape
        blocks = plan.blocks
        actionCells = plan.actions
        let used = plan.blocks.values.map(\.rect.maxY).max() ?? 0
        self.panelHeight = (chrome + used).rounded()
        fieldLines = plan.blocks[.field].map { Self.lines(forFieldHeight: $0.rect.height) } ?? 1
    }

    /// The lines a field this tall shows (body text: about 22 pt a line
    /// and 8 pt of inset above and below).
    public static func lines(forFieldHeight height: Double) -> Int {
        max(1, Int(((height - 16) / 22).rounded(.down)))
    }

    /// The panel's bottom padding inside its container: it sits `gap`
    /// above whichever is higher of the on-screen keyboard and the app
    /// dock. All values share the window's coordinate space.
    public static func bottomPadding(containerMaxY: Double, keyboardMinY: Double?, dockMinY: Double?, gap: Double = 8) -> Double {
        let obstacles = [keyboardMinY, dockMinY].compactMap { $0 }.filter { $0 < containerMaxY }
        guard let top = obstacles.min() else { return gap }
        return containerMaxY - top + gap
    }
}

// MARK: - The rules

extension TypePanelLayout {
    /// The arrangement rules for one inner width, body, mode and numpad.
    struct Spec {
        let inner: Double
        let body: Body
        let mode: TypeMode
        let numpad: Bool
        var liveLine = false
        /// The numpad's shortest row: 44, or less in a short room (VG-038).
        var rowFloor: Double = TypePanelLayout.keyPitch

        typealias Plan = (arrangement: Arrangement, arrowShape: ArrowCluster.Shape, blocks: [Block: Grid], actions: [ActionCell])

        private var gap: Double { TypePanelLayout.blockGap }
        private var minCell: Double { TypePanelLayout.keyPitch }
        private var maxRow: Double { TypePanelLayout.maximumRowHeight }
        private var fieldMin: Double { TypePanelLayout.fieldMinimumWidth }

        /// The action buttons beside the field, in order. With a hardware
        /// keyboard (`keysOnly`) Live keeps Accept ⇥ (build 28 bug 1,
        /// OT-13: the iPhone with a keyboard attached had none, so the
        /// Mac's inline suggestion couldn't be taken with a tap); Compose
        /// keeps +⏎ and Send (build 31 bug 4: it had none, on the grounds
        /// that Return sends, and nothing said so).
        var actions: [Action] {
            switch (body, mode) {
            case (.full, .live): [.accept, .paste]
            case (.full, .compose): [.sendReturn, .send]
            case (.keysOnly, .live): [.accept]
            case (.keysOnly, .compose): [.sendReturn, .send]
            }
        }

        /// The cell the narrowest windows fall back to: in a panel
        /// narrower than seven 44 pt cells (a 320 pt Slide Over window),
        /// cells shrink so the key rows still fit, never under 32.
        private var floorCell: Double {
            min(minCell, max(32, (inner / Double(TypeKeyBlock.columns)).rounded(.down)))
        }

        /// The cells a field band of `rows` rows needs beside the field.
        private func bandColumns(rows: Int) -> Int {
            let shape: ArrowCluster.Shape = rows == 2 ? .invertedT : .row
            let actionColumns = actions.isEmpty ? 0 : (rows == 2 ? 1 : actions.count)
            return shape.columns + actionColumns
        }

        private func bandGaps(extraColumns: Bool) -> Double {
            (actions.isEmpty ? 1 : 2) * gap + (extraColumns ? gap : 0)
        }

        /// Whether the field keeps its minimum beside `columns` 44 pt cells.
        private func fieldFits(columns: Int, gaps: Double) -> Bool {
            inner - gaps - Double(columns) * minCell >= fieldMin - 0.5
        }

        /// One band, side by side: field, actions, inverted T, 7 key columns.
        var oneBlockFits: Bool {
            fieldFits(columns: bandColumns(rows: 2) + TypeKeyBlock.columns, gaps: bandGaps(extraColumns: true))
        }

        /// The arrows in one row beside the field (the shortest stacked).
        var rowArrowsFit: Bool {
            fieldFits(columns: bandColumns(rows: 1), gaps: bandGaps(extraColumns: false))
        }

        /// Arrows and numpad side by side: 3 + 5 columns of 44 pt.
        var numpadBesideFits: Bool {
            (inner - gap) / 8 >= minCell - 0.001
        }

        /// A field row above the numpad: Compose's draft (with +⏎ and
        /// Send), or synced Live's one line (no buttons: Accept and Paste
        /// stay with the keys).
        var fieldRow: Bool { numpad && (mode == .compose || liveLine) }
        private var composeDraftRow: Bool { fieldRow }
        private var rowActions: [Action] { mode == .compose ? actions : [] }

        /// The body heights this panel may take.
        /// Rows the numpad body has (its keys, the arrows' row when
        /// stacked, and the field row).
        var numpadRowCount: Double { (numpadBesideFits ? 4.0 : 5.0) + (composeDraftRow ? 1.0 : 0) }
        /// The gaps between the numpad body's bands.
        var numpadGaps: Double { (numpadBesideFits ? 0 : gap) + (composeDraftRow ? gap : 0) }

        var bodyRange: ClosedRange<Double> {
            if numpad {
                let rows = numpadRowCount
                let gaps = numpadGaps
                return (rows * rowFloor + gaps)...(rows * maxRow + gaps)
            }
            let stackedMax = 4 * maxRow + gap
            if oneBlockFits { return (2 * minCell)...stackedMax }
            if rowArrowsFit { return (3 * minCell + gap)...stackedMax }
            return (4 * floorCell + gap)...(max(4 * floorCell, 4 * maxRow) + gap)
        }

        func plan(bodyHeight h: Double) -> Plan {
            if numpad { return numpadPlan(h) }
            let rowStackedMin = 3 * minCell + gap
            let tStackedMin = 4 * minCell + gap
            if oneBlockFits && h < (rowArrowsFit ? rowStackedMin : tStackedMin) {
                return oneBlockPlan(h)
            }
            let rows = (h >= tStackedMin || !rowArrowsFit) ? 2 : 1
            return stackedPlan(h, fieldRows: rows)
        }

        // MARK: Bands

        /// Field, actions and arrows in a band `rows` tall at `y`, cells
        /// `cell` wide; returns the blocks and the action cells.
        private func fieldBand(
            y: Double, width: Double, rowHeight: Double, rows: Int, cell: Double
        ) -> (blocks: [Block: Grid], actions: [ActionCell], shape: ArrowCluster.Shape) {
            let shape: ArrowCluster.Shape = rows == 2 ? .invertedT : .row
            let actionColumns = actions.isEmpty ? 0 : (rows == 2 ? 1 : actions.count)
            let height = Double(rows) * rowHeight
            let arrowsWidth = Double(shape.columns) * cell
            let actionsWidth = Double(actionColumns) * cell
            let gaps = gap + (actionColumns > 0 ? gap : 0)
            let fieldWidth = max(0, width - arrowsWidth - actionsWidth - gaps)
            var blocks: [Block: Grid] = [:]
            blocks[.field] = Grid(rect: PanelRect(x: 0, y: y, width: fieldWidth, height: height), columns: 1, rows: 1)
            var x = fieldWidth + gap
            var cells: [ActionCell] = []
            if actionColumns > 0 {
                let actionRows = rows == 2 ? 2 : 1
                blocks[.actions] = Grid(rect: PanelRect(x: x, y: y, width: actionsWidth, height: height), columns: actionColumns, rows: actionRows)
                for (index, action) in actions.enumerated() {
                    cells.append(rows == 2
                        ? ActionCell(action: action, column: 0, row: index, rowSpan: actions.count == 1 ? 2 : 1)
                        : ActionCell(action: action, column: index, row: 0))
                }
                x += actionsWidth + gap
            }
            blocks[.arrows] = Grid(rect: PanelRect(x: x, y: y, width: arrowsWidth, height: height), columns: shape.columns, rows: shape.rows)
            return (blocks, cells, shape)
        }

        /// The cell width a band gives its arrows and actions. At least
        /// square with the row (so taller rows grow them), and on wide
        /// panels wider still: the cells take what's left once the field
        /// has `fieldShare` of the band, up to the tallest row (build 27
        /// bug 2: the owner asked for arrows that grow with the panel's
        /// width as well as its height, OT-11). Never so wide that the
        /// field drops under its minimum, never under 44 (or the narrowest
        /// windows' floor).
        private func bandCell(rowHeight: Double, columns: Int, gaps: Double) -> Double {
            let room = (inner - fieldMin - gaps) / Double(columns)
            let fieldKeeps = max(fieldMin, inner * TypePanelLayout.fieldShare)
            let share = min(maxRow, (inner - fieldKeeps - gaps) / Double(columns))
            return max(floorCell, min(room, max(rowHeight, share)))
        }

        private func oneBlockPlan(_ h: Double) -> Plan {
            let row = min(maxRow, max(minCell, h / 2))
            let columns = bandColumns(rows: 2) + TypeKeyBlock.columns
            let cell = bandCell(rowHeight: row, columns: columns, gaps: bandGaps(extraColumns: true))
            let keysWidth = Double(TypeKeyBlock.columns) * cell
            var band = fieldBand(y: 0, width: inner - keysWidth - gap, rowHeight: row, rows: 2, cell: cell)
            band.blocks[.keys] = Grid(
                rect: PanelRect(x: inner - keysWidth, y: 0, width: keysWidth, height: 2 * row),
                columns: TypeKeyBlock.columns, rows: TypeKeyBlock.rows
            )
            return (.oneBlock, band.shape, band.blocks, band.actions)
        }

        private func stackedPlan(_ h: Double, fieldRows: Int) -> Plan {
            let rows = Double(fieldRows + TypeKeyBlock.rows)
            let row = min(maxRow, max(floorCell, (h - gap) / rows))
            let cell = bandCell(rowHeight: row, columns: bandColumns(rows: fieldRows), gaps: bandGaps(extraColumns: false))
            var band = fieldBand(y: 0, width: inner, rowHeight: row, rows: fieldRows, cell: cell)
            let top = Double(fieldRows) * row + gap
            // The key rows span the whole width: no empty block beside them.
            band.blocks[.keys] = Grid(
                rect: PanelRect(x: 0, y: top, width: inner, height: 2 * row),
                columns: TypeKeyBlock.columns, rows: TypeKeyBlock.rows
            )
            return (.stacked, band.shape, band.blocks, band.actions)
        }

        private func numpadPlan(_ h: Double) -> Plan {
            var blocks: [Block: Grid] = [:]
            var cells: [ActionCell] = []
            let beside = numpadBesideFits
            let rows = (beside ? 4.0 : 5.0) + (composeDraftRow ? 1 : 0)
            let gaps = (beside ? 0 : gap) + (composeDraftRow ? gap : 0)
            let row = min(maxRow, max(rowFloor, (h - gaps) / rows))
            var y = 0.0
            if composeDraftRow {
                // Compose: the draft the numpad writes into, with +⏎ and
                // Send beside it, one row. Synced Live: the Mac's text, one
                // line, the whole width.
                let actions = rowActions
                let count = Double(actions.count)
                let cell = count > 0 ? max(minCell, min(row, (inner - fieldMin - gap) / count)) : 0
                let actionsWidth = count * cell
                let fieldWidth = inner - actionsWidth - (count > 0 ? gap : 0)
                blocks[.field] = Grid(rect: PanelRect(x: 0, y: 0, width: fieldWidth, height: row), columns: 1, rows: 1)
                if count > 0 {
                    blocks[.actions] = Grid(rect: PanelRect(x: inner - actionsWidth, y: 0, width: actionsWidth, height: row), columns: actions.count, rows: 1)
                    cells = actions.enumerated().map { ActionCell(action: $0.element, column: $0.offset, row: 0) }
                }
                y = row + gap
            }
            if beside {
                // Arrows (3 columns, each arrow half the height) and the
                // numpad (5 columns, 4 rows) share the width.
                let cell = (inner - gap) / 8
                let height = 4 * row
                blocks[.arrows] = Grid(rect: PanelRect(x: 0, y: y, width: 3 * cell, height: height), columns: 3, rows: 2)
                blocks[.numpad] = Grid(rect: PanelRect(x: 3 * cell + gap, y: y, width: 5 * cell, height: height), columns: NumpadKey.columns, rows: NumpadKey.rows)
                return (.numpad, .invertedT, blocks, cells)
            }
            // Narrow: the arrows in one row across, the numpad under them.
            blocks[.arrows] = Grid(rect: PanelRect(x: 0, y: y, width: inner, height: row), columns: 4, rows: 1)
            blocks[.numpad] = Grid(rect: PanelRect(x: 0, y: y + row + gap, width: inner, height: 4 * row), columns: NumpadKey.columns, rows: NumpadKey.rows)
            return (.numpad, .row, blocks, cells)
        }
    }
}
