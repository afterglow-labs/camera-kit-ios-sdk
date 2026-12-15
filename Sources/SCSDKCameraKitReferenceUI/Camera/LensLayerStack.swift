/// Keep the original right-hand identifiers stable when the left rail is enabled or resized.
public enum LensButtonSide: CaseIterable {
    case right, left

    public var indices: Range<Int> { self == .right ? 0..<20 : 20..<30 }

    public func visibleIndices(count: Int) -> Range<Int> {
        indices.prefix(max(0, count))
    }

    static func number(for index: Int) -> Int {
        index - (left.indices.contains(index) ? left.indices.lowerBound : right.indices.lowerBound) + 1
    }

    public static func label(for index: Int) -> String {
        (left.indices.contains(index) ? "L" : "R") + String(number(for: index))
    }
}

/// Button position identifies the assignment. Activation order determines the layer.
struct LensButtonOrder: Equatable {
    private(set) var indices: [Int] = []

    init(_ saved: [Int] = []) {
        for index in saved where LensButtonSide.allCases.contains(where: { $0.indices.contains(index) }) {
            setEnabled(true, at: index)
        }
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
