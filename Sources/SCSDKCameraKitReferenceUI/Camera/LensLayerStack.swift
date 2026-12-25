import Foundation

/// Keep every existing storage ID. Append R61–300, then L41–200.
public enum LensButtonSide: CaseIterable {
    case right, left

    public static let columnCapacity = 100
    private static let rightIDs = Array(0..<20) + Array(30..<70) + Array(100..<340)
    private static let leftIDs = Array(20..<30) + Array(70..<100) + Array(340..<500)
    static let allIndices = 0..<(rightIDs.count + leftIDs.count)
    private static let numbers = Dictionary(uniqueKeysWithValues: allCases.flatMap { side in
        side.indices.enumerated().map { ($0.element, $0.offset + 1) }
    })
    private static let leftSet = Set(leftIDs)

    public var indices: [Int] { self == .right ? Self.rightIDs : Self.leftIDs }

    public func visibleIndices(count: Int) -> ArraySlice<Int> {
        indices.prefix(max(0, count))
    }

    /// Sort only the visible slots on this side. Equal names and empty slots retain number order.
    public func columns(count: Int, sortNames: [String?] = []) -> [[Int]] {
        var slots = Array(visibleIndices(count: count))
        if !sortNames.isEmpty {
            func name(_ index: Int) -> String? {
                guard sortNames.indices.contains(index), let value = sortNames[index], !value.isEmpty else { return nil }
                return value
            }
            slots.sort { a, b in
                guard let first = name(a) else { return false }
                guard let second = name(b) else { return true }
                return first.localizedStandardCompare(second) == .orderedAscending
            }
        }
        let capacity = Self.columnCapacity
        return stride(from: 0, to: slots.count, by: capacity).map { Array(slots[$0...].prefix(capacity)) }
    }

    static func number(for index: Int) -> Int {
        numbers[index] ?? (index + 1)
    }

    public static func label(for index: Int) -> String {
        (leftSet.contains(index) ? "L" : "R") + String(number(for: index))
    }
}

/// Button position identifies the assignment. Activation order determines the layer.
struct LensButtonOrder: Equatable {
    private(set) var indices: [Int] = []

    init(_ saved: [Int] = []) {
        for index in saved where LensButtonSide.allIndices.contains(index) {
            setEnabled(true, at: index)
        }
    }

    mutating func swapSlots(_ source: Int, _ destination: Int) {
        indices = indices.map { $0 == source ? destination : ($0 == destination ? source : $0) }
    }

    mutating func setEnabled(_ enabled: Bool, at index: Int) {
        if enabled {
            if !indices.contains(index) { indices.append(index) }
        } else {
            indices.removeAll { $0 == index }
        }
    }
}

struct LensLayerStack<Element> {
    private(set) var persistentBases: [Element] = []
    private(set) var buttonOrder = LensButtonOrder()
    private(set) var pinnedBase: Element?
    private(set) var selectedTop: Element?

    var current: Element? {
        selectedTop ?? pinnedBase
    }

    var applied: [Element] {
        persistentBases + [pinnedBase, selectedTop].compactMap { $0 }
    }

    /// Resolve a duplicate in favor of its topmost occurrence, including the carousel.
    func uniqueLayers(matches: (Element, Element) -> Bool) -> [Element] {
        var result: [Element] = []
        for lens in applied.reversed() where !result.contains(where: { matches($0, lens) }) {
            result.append(lens)
        }
        return result.reversed()
    }

    mutating func setPersistentBases(_ elements: [Element], buttonOrder: LensButtonOrder = .init()) {
        persistentBases = elements
        self.buttonOrder = buttonOrder
    }

    mutating func swapSlots(_ source: Int, _ destination: Int) {
        buttonOrder.swapSlots(source, destination)
    }

    mutating func select(_ element: Element, matches: (Element, Element) -> Bool) {
        if let pinnedBase, matches(pinnedBase, element) {
            selectedTop = nil
        } else {
            selectedTop = element
        }
    }

    @discardableResult
    mutating func pinCurrent() -> Bool {
        guard pinnedBase == nil, let selectedTop else { return false }

        pinnedBase = selectedTop
        self.selectedTop = nil
        return true
    }

    @discardableResult
    mutating func replaceBaseWithCurrent() -> Bool {
        guard let selectedTop else { return false }

        pinnedBase = selectedTop
        self.selectedTop = nil
        return true
    }

    mutating func unpin() {
        pinnedBase = nil
    }

    mutating func clearTop() {
        selectedTop = nil
    }

    mutating func remove(where shouldRemove: (Element) -> Bool) {
        persistentBases.removeAll(where: shouldRemove)
        if let pinnedBase, shouldRemove(pinnedBase) {
            self.pinnedBase = nil
        }
        if let selectedTop, shouldRemove(selectedTop) {
            self.selectedTop = nil
        }
    }

    mutating func reset() {
        persistentBases.removeAll()
        buttonOrder = .init()
        pinnedBase = nil
        selectedTop = nil
    }
}

struct LensLayerIdentity: Equatable {
    let id: String
    let groupID: String
}

enum LensLayerDisplay {
    static func name(persistentBases: [String], base: String?, top: String?) -> String {
        let names = persistentBases + [base, top].compactMap { $0 }
        guard !names.isEmpty else { return "" }
        let pinnedSuffix = base != nil && top == nil ? " (Pinned)" : ""
        return names.joined(separator: " + ") + pinnedSuffix
    }

    static func name(base: String?, top: String?) -> String {
        switch (base, top) {
        case let (base?, top?):
            return "\(base) + \(top)"
        case let (base?, nil):
            return "\(base) (Pinned)"
        case let (nil, top?):
            return top
        case (nil, nil):
            return ""
        }
    }
}
