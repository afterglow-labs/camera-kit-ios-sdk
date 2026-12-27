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

    /// A single side, e.g. for assigning incoming lenses in button-number order.
    public func columns(count: Int, sortNames: [String?] = []) -> [[Int]] {
        if !sortNames.isEmpty {
            let layout = LensButtonLayout(rightCount: self == .right ? count : 0,
                                          leftCount: self == .left ? count : 0, sortNames: sortNames)
            return self == .right ? layout.right : layout.left
        }
        return numberedColumns(count: count)
    }

    fileprivate func numberedColumns(count: Int) -> [[Int]] {
        let slots = visibleIndices(count: count)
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

/// One display order for both rails and the settings list. Buttons keep their
/// storage IDs, so changing the order never moves an assignment or an active layer.
public struct LensButtonLayout {
    public let right: [[Int]]
    public let left: [[Int]]
    public let orderedIndices: [Int]

    public init(rightCount: Int, leftCount: Int, sortNames: [String?] = []) {
        let numberedRight = LensButtonSide.right.numberedColumns(count: rightCount)
        let numberedLeft = LensButtonSide.left.numberedColumns(count: leftCount)
        let columns = numberedRight + numberedLeft
        let ids = columns.flatMap { $0 }
        guard !sortNames.isEmpty else {
            right = numberedRight
            left = numberedLeft
            orderedIndices = ids
            return
        }

        let names = Dictionary(uniqueKeysWithValues: ids.compactMap { id -> (Int, String)? in
            guard sortNames.indices.contains(id), let name = sortNames[id] else { return nil }
            let key = Self.key(name)
            return key.isEmpty ? nil : (id, key)
        })
        let available = Set(names.values)
        func family(_ key: String) -> String {
            for suffix in [" light", " lite"] where key.hasSuffix(suffix) {
                let base = String(key.dropLast(suffix.count))
                if available.contains(base) { return base }
            }
            return key
        }
        let sorted = ids.compactMap { id in
            names[id].map { (id: id, name: $0, family: family($0)) }
        }.sorted { a, b in
            if a.family != b.family { return a.family.localizedStandardCompare(b.family) == .orderedAscending }
            // A base comes before its Light variant, even if e.g. "Hour 2" also exists.
            return a.name == a.family && b.name != b.family
        }
        let named = sorted.map(\.id)
        let empty = ids.filter { names[$0] == nil }
        orderedIndices = named + empty

        // Keep the five columns populated as before. Move a cut to the edge of
        // a family instead of splitting a pair between independently scrolling lists.
        var display = [[Int]]()
        var start = 0, blanks = 0, target = 0, capacity = 0
        for (index, column) in columns.enumerated() {
            capacity += column.count
            target += column.filter { names[$0] != nil }.count
            let minimum = max(start, capacity - empty.count)
            let maximum = min(named.count, capacity - blanks)
            var end = min(max(target, minimum), maximum)
            if index + 1 < columns.count, end > start, end < named.count, sorted[end - 1].name == sorted[end].family,
               sorted[end].name != sorted[end].family {
                if end < maximum { end += 1 }
                else if end > minimum { end -= 1 }
                // With no empty buttons, let the paired column show one more and
                // its neighbor one fewer. Never shrink a short column's viewport.
                else if column.count >= 10, columns[index + 1].count > 10 { end += 1 }
            }
            let nextBlank = max(blanks, capacity - end)
            display.append(Array(named[start..<end]) + Array(empty[blanks..<nextBlank]))
            blanks = nextBlank
            start = end
        }
        right = Array(display.prefix(numberedRight.count))
        left = Array(display.dropFirst(numberedRight.count))
    }

    private static let separators = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: "_-–—()[]"))

    private static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: separators).filter { !$0.isEmpty }.joined(separator: " ")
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
