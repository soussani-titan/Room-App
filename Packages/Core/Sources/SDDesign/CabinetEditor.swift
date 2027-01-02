import Foundation
import SDCore

/// Changes a cabinet that is made to measure. Sizes are in metres, and the whole always stays
/// as wide and as high as it was.
public struct CabinetEditor: Sendable, Equatable {
    public typealias Column = Cabinet.Column
    public typealias Row = Cabinet.Row
    public typealias Cell = Cabinet.Cell

    /// Widths of its columns add up to `size.x`, and the heights in each column to `innerHeight`.
    public private(set) var cabinet: Cabinet
    /// Width, height and depth, without handles.
    public private(set) var size: SIMD3<Double>

    public static let narrowest = 0.15
    public static let lowest = 0.05
    /// Wider shelves bend, and wider doors sag.
    public static let widest = 1.2

    public init(_ cabinet: Cabinet, size: SIMD3<Double>) {
        self.cabinet = cabinet
        self.size = size
        normalize()
    }

    public var base: Double { cabinet.standHeight(size.y) }
    /// From the bottom board to the top, boards included.
    public var innerHeight: Double { size.y - base - (cabinet.hasTop ? Cabinet.topThickness : 0) }

    private static func mm(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }

    /// Makes shares into metres that add up to the millimetre.
    private static func fit(_ shares: [Double], to total: Double) -> [Double] {
        let sum = shares.reduce(0, +)
        guard sum > 0, !shares.isEmpty else { return shares }
        var sizes = shares.map { mm($0 / sum * total) }
        let rest = total - sizes.reduce(0, +)
        let largest = sizes.indices.max { sizes[$0] < sizes[$1] }!
        sizes[largest] += rest
        return sizes
    }

    private mutating func normalize() {
        if cabinet.columns.isEmpty { cabinet.columns = [Column([Row(.open)])] }
        let widths = Self.fit(cabinet.columns.map(\.width), to: size.x)
        for column in cabinet.columns.indices {
            if cabinet.columns[column].rows.isEmpty { cabinet.columns[column].rows = [Row(.open)] }
            cabinet.columns[column].width = widths[column]
            let heights = Self.fit(cabinet.columns[column].rows.map(\.height), to: innerHeight)
            for row in heights.indices { cabinet.columns[column].rows[row].height = heights[row] }
        }
    }

    public func contains(_ cell: Cell) -> Bool {
        cabinet.columns.indices.contains(cell.column)
            && cabinet.columns[cell.column].rows.indices.contains(cell.row)
    }

    public func row(at cell: Cell) -> Row? {
        contains(cell) ? cabinet.columns[cell.column].rows[cell.row] : nil
    }

    // MARK: The whole

    /// Columns share a new width. In a new height, drawers and the like keep theirs as long as
    /// there is something else that can take up the difference.
    public mutating func resize(to new: SIMD3<Double>) {
        let old = innerHeight
        size = new
        let change = innerHeight - old
        for column in cabinet.columns.indices where abs(change) > 1e-9 {
            let rows = cabinet.columns[column].rows
            let soft = rows.indices.filter { !rows[$0].fill.keepsHeight }
            let space = soft.reduce(0) { $0 + rows[$1].height }
            guard space + change > Double(soft.count) * 0.1 else { continue }
            for row in soft { cabinet.columns[column].rows[row].height *= (space + change) / space }
        }
        normalize()
        // None gets too narrow while another one could give.
        for column in cabinet.columns.indices where cabinet.columns[column].width < Self.narrowest {
            setWidth(Self.narrowest, of: column)
        }
        for column in cabinet.columns.indices { raiseLowRows(of: column) }
    }

    /// The highest row gives what rows lack that became too low to use.
    private mutating func raiseLowRows(of column: Int) {
        var rows = cabinet.columns[column].rows
        while rows.count > 1, Double(rows.count) * Self.lowest > innerHeight { rows.removeFirst() }
        for row in rows.indices where rows[row].height < Self.lowest {
            let highest = rows.indices.max { rows[$0].height < rows[$1].height }!
            rows[highest].height -= Self.lowest - rows[row].height
            rows[row].height = Self.lowest
        }
        setRows(rows, of: column)
    }

    public mutating func change(_ make: (inout Cabinet) -> Void) {
        make(&cabinet)
        normalize()
    }

    /// Doors in front of everything leave no fronts and no space for legs behind them.
    public mutating func setDoors(_ doors: Cabinet.Doors?) {
        change {
            $0.doors = doors
            if doors == nil { $0.isShownOpen = nil }
            guard doors != nil else { return }
            for column in $0.columns.indices {
                for row in $0.columns[column].rows.indices
                where ![.rail, .drawer].contains($0.columns[column].rows[row].fill) {
                    $0.columns[column].rows[row].fill = .open
                }
            }
        }
    }

    // MARK: Columns

    public var mostColumns: Int { max(Int(size.x / Self.narrowest), 1) }

    /// Equal columns. New ones look like the last one.
    public mutating func setColumns(_ count: Int) {
        let count = min(max(count, 1), mostColumns)
        while cabinet.columns.count > count { cabinet.columns.removeLast() }
        while cabinet.columns.count < count { cabinet.columns.append(cabinet.columns.last!) }
        for column in cabinet.columns.indices { cabinet.columns[column].width = 1 }
        normalize()
    }

    /// What is left for a column when the others are as narrow as they can be.
    public func widths(of column: Int) -> ClosedRange<Double> {
        let others = Double(cabinet.columns.count - 1)
        guard others > 0 else { return size.x...size.x }
        return Self.narrowest...max(size.x - others * Self.narrowest, Self.narrowest)
    }

    /// The columns to its right make up for the difference, or for the last one those to its left.
    public mutating func setWidth(_ width: Double, of column: Int) {
        guard cabinet.columns.indices.contains(column), cabinet.columns.count > 1 else { return }
        let range = widths(of: column)
        let new = Self.mm(min(max(width, range.lowerBound), range.upperBound))
        let old = cabinet.columns[column].width
        cabinet.columns[column].width = new
        let after = Array(cabinet.columns.indices.dropFirst(column + 1))
        let before = Array(cabinet.columns.indices.prefix(column).reversed())
        take(new - old, from: after.isEmpty ? before : after, then: after.isEmpty ? [] : before)
        normalize()
    }

    /// Takes width from some columns in equal parts, as far as each can give, and then from others.
    private mutating func take(_ amount: Double, from first: [Int], then second: [Int]) {
        var rest = amount
        for group in [first, second] where abs(rest) > 1e-9 && !group.isEmpty {
            for _ in 0..<cabinet.columns.count where abs(rest) > 1e-9 {
                let able = group.filter { rest < 0 || cabinet.columns[$0].width > Self.narrowest + 1e-9 }
                guard !able.isEmpty else { break }
                let share = rest / Double(able.count)
                for column in able {
                    let width = max(cabinet.columns[column].width - share, Self.narrowest)
                    rest -= cabinet.columns[column].width - width
                    cabinet.columns[column].width = width
                }
            }
        }
    }

    public mutating func setRows(_ rows: [Row], of column: Int) {
        guard cabinet.columns.indices.contains(column) else { return }
        cabinet.columns[column].rows = rows
        normalize()
    }

    // MARK: Compartments

    /// What else a compartment can be.
    public func fills(for cell: Cell) -> [Cabinet.Fill] {
        guard contains(cell) else { return [] }
        let isLowest = cell.row == cabinet.columns[cell.column].rows.count - 1
        if cabinet.doors != nil { return [.open, .rail, .drawer] }
        return [.open, .door, .glassDoor, .drawer, .rail] + (isLowest ? [.space] : [])
    }

    public mutating func setFill(_ fill: Cabinet.Fill, at cell: Cell) {
        guard fills(for: cell).contains(fill) else { return }
        cabinet.columns[cell.column].rows[cell.row].fill = fill
    }

    public func canDivide(_ cell: Cell) -> Bool {
        row(at: cell).map { $0.height >= Self.lowest * 2 && $0.fill != .space } ?? false
    }

    /// Puts a board in the middle of a compartment.
    public mutating func divide(_ cell: Cell) {
        guard canDivide(cell), var row = row(at: cell) else { return }
        let whole = row.height
        row.height = Self.mm(whole / 2)
        cabinet.columns[cell.column].rows[cell.row].height = whole - row.height
        // One rod is enough.
        if row.fill == .rail { row.fill = .open }
        cabinet.columns[cell.column].rows.insert(row, at: cell.row + 1)
    }

    public func canRemove(_ cell: Cell) -> Bool {
        contains(cell) && cabinet.columns[cell.column].rows.count > 1
    }

    /// Takes a compartment out. An open neighbour gets its height, or else the one above it.
    public mutating func remove(_ cell: Cell) {
        guard canRemove(cell) else { return }
        let height = cabinet.columns[cell.column].rows[cell.row].height
        let heir = partner(of: cell)
        cabinet.columns[cell.column].rows[heir].height += height
        cabinet.columns[cell.column].rows.remove(at: cell.row)
    }

    /// The compartment beside one that gives or takes height.
    private func partner(of cell: Cell) -> Int {
        let rows = cabinet.columns[cell.column].rows
        let beside = [cell.row - 1, cell.row + 1].filter(rows.indices.contains)
        return beside.first { !rows[$0].fill.keepsHeight } ?? beside[0]
    }

    public func heights(of cell: Cell) -> ClosedRange<Double> {
        guard canRemove(cell) else { return innerHeight...innerHeight }
        let rows = cabinet.columns[cell.column].rows
        let most = rows[cell.row].height + rows[partner(of: cell)].height - Self.lowest
        return min(Self.lowest, most)...most
    }

    public mutating func setHeight(_ height: Double, of cell: Cell) {
        guard canRemove(cell) else { return }
        let range = heights(of: cell)
        let new = Self.mm(min(max(height, range.lowerBound), range.upperBound))
        let partner = partner(of: cell)
        let old = cabinet.columns[cell.column].rows[cell.row].height
        cabinet.columns[cell.column].rows[partner].height -= new - old
        cabinet.columns[cell.column].rows[cell.row].height = new
    }
}

extension Cabinet.Fill {
    /// Drawers and rails have heights that suit what is in them.
    var keepsHeight: Bool { self != .open && self != .space && self != .door && self != .glassDoor }
}
