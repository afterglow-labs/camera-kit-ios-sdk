import UIKit

/// The toggle reserves vertical space inside the narrow camera stack. Its panel grows
/// inward over the preview without moving the shutter, carousel or other camera controls.
final class LensButtonPanel: UIView {
    let anchor = UIView()
    private let side: LensButtonSide
    private let extensionBackground = UIView()
    private var preferredHeight: NSLayoutConstraint?
    private var panelWidth: NSLayoutConstraint?
    private var columns = [LensSlotScrollView]()
    private var layout = [[Int]]()
    private var pinnedRows: [Int: Int] = [:]
    private var active: Set<Int> = []
    private var compact = false
    static let visibleCount = 10

    init(side: LensButtonSide) {
        self.side = side
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        extensionBackground.isUserInteractionEnabled = false
        extensionBackground.layer.cornerRadius = 12
        extensionBackground.layer.maskedCorners = side == .left
            ? [.layerMaxXMinYCorner, .layerMaxXMaxYCorner] : [.layerMinXMinYCorner, .layerMinXMaxYCorner]
        addSubview(extensionBackground)
    }

    required init?(coder: NSCoder) { fatalError("Use init(side:)") }

    func install(in actions: CameraActionsView) {
        actions.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: anchor.topAnchor),
            bottomAnchor.constraint(equalTo: anchor.bottomAnchor),
            side == .left ? leadingAnchor.constraint(equalTo: anchor.leadingAnchor)
                          : trailingAnchor.constraint(equalTo: anchor.trailingAnchor),
        ])
    }

    func apply(appearance: CameraActionsView.Appearance) {
        extensionBackground.backgroundColor = appearance.housingTint
    }

    func configure(columns indices: [[Int]], actions: [CameraConfigurableActionView]) {
        guard layout != indices else { return }
        layout = indices
        preferredHeight?.isActive = false
        let rows = min(indices.first?.count ?? 0, Self.visibleCount)
        let height = anchor.heightAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: CGFloat(rows))
        height.priority = .defaultHigh
        height.isActive = true
        preferredHeight = height

        while columns.count > indices.count { columns.removeLast().removeFromSuperview() }
        for (index, ids) in indices.enumerated() {
            if columns.count == index {
                let column = LensSlotScrollView()
                let prefix = side == .left ? "left" : "right"
                column.accessibilityIdentifier = prefix + "LensButtonScroll" + (index == 0 ? "" : String(index + 1))
                column.accessibilityLabel = (side == .left ? "Left" : "Right") + " lens column \(index + 1)"
                columns.append(column)
                addSubview(column)
            }
            columns[index].configure(buttons: ids.map { actions[$0] })
        }
        updateFixedRows()
        updateWidth()
    }

    func setFixedButtons(pinned: [Int: Int], active: Set<Int>) {
        guard pinnedRows != pinned || self.active != active else { return }
        pinnedRows = pinned
        self.active = active
        updateFixedRows()
    }

    func row(of id: Int) -> Int? {
        for (column, ids) in zip(columns, layout) {
            if let index = ids.firstIndex(of: id) { return column.visibleRow(of: index) }
        }
        return nil
    }

    private func updateFixedRows() {
        for (column, ids) in zip(columns, layout) {
            var pins = [Int: Int]()
            var selected = [Int]()
            for (index, id) in ids.enumerated() {
                if let row = pinnedRows[id] { pins[index] = row }
                if active.contains(id) { selected.append(index) }
            }
            column.updateFixed(pins: pins, active: selected)
        }
    }

    /// The trailing edge stays pinned. Keeping the scroll views in place while this
    /// panel widens slides the first column inward without losing its scroll position.
    func setCompact(_ value: Bool) {
        guard compact != value else { return }
        compact = value
        updateWidth()
    }

    private func updateWidth() {
        panelWidth?.isActive = false
        let count = compact ? min(1, columns.count) : columns.count
        panelWidth = widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: CGFloat(count))
        panelWidth?.isActive = true
        for (index, column) in columns.enumerated() { column.accessibilityElementsHidden = index >= count }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !columns.isEmpty, bounds.height > 0 else { return }
        let width = bounds.width / CGFloat(compact ? 1 : columns.count)
        let rows = min(layout[0].count, Self.visibleCount)
        let height = bounds.height / CGFloat(rows)
        // The fixed housing already extends six points past its first column.
        let covered = width * (46 / 40)
        extensionBackground.frame = CGRect(x: side == .left ? covered : 0, y: 0,
                                           width: max(0, bounds.width - covered), height: bounds.height)
        for (index, column) in columns.enumerated() {
            let columnHeight = CGFloat(min(rows, layout[index].count)) * height
            column.frame = CGRect(x: CGFloat(index) * width, y: bounds.height - columnHeight, width: width, height: columnHeight)
        }
    }
}

/// The scrolling ring contains only movable buttons. Its visible positions use
/// the unoccupied rows, so a fixed button can never appear a second time.
struct LensColumnRows {
    let count: Int
    let visible: Int
    private(set) var fixed = [Int: Int]()
    private(set) var moving: [Int]
    private(set) var free: [Int]
    private var phase = 0

    init(count: Int) {
        self.count = count
        visible = min(count, LensButtonPanel.visibleCount)
        moving = Array(0..<count)
        free = Array(0..<visible)
    }

    func distance(_ index: Int, step: Int) -> Int {
        let n = (free.count - 1 - index - step + phase) % moving.count
        return n < 0 ? n + moving.count : n
    }

    func visibleRow(_ button: Int, step: Int) -> Int? {
        if let row = fixed[button] { return row }
        guard let index = moving.firstIndex(of: button) else { return nil }
        let position = distance(index, step: step)
        return free.indices.contains(position) ? free[position] : nil
    }

    mutating func update(pins: [Int: Int], active: [Int], step: Int) {
        var next = [Int: Int]()
        var available = Array(0..<visible)
        func reserve(_ button: Int, row: Int) {
            guard next[button] == nil, !available.isEmpty else { return }
            let index = available.firstIndex(of: row) ?? available.count - 1
            next[button] = available.remove(at: index)
        }
        for index in pins.keys.sorted() {
            if let row = pins[index] { reserve(index, row: row) }
        }
        // Reserve actual onscreen positions before placing restored, offscreen layers.
        for index in active {
            if let row = visibleRow(index, step: step) { reserve(index, row: row) }
        }
        for index in active { reserve(index, row: visible - 1 - index % max(1, visible)) }
        guard next != fixed else { return }

        // Keep a scrolling neighbor at its old row when the ring changes size.
        let remaining = (0..<count).filter { next[$0] == nil }
        phase = moving.enumerated().reversed().compactMap { index, id -> Int? in
            let position = distance(index, step: step)
            guard free.indices.contains(position), let rank = available.firstIndex(of: free[position]),
                  let newIndex = remaining.firstIndex(of: id) else { return nil }
            return rank - (available.count - 1) + newIndex + step
        }.first ?? step
        moving = remaining
        free = available
        fixed = next
    }
}

/// A single set of real controls moves around the loop. Each assignment keeps its
/// original button, thumbnail, selection, accessibility ID and long-press menu.
private final class LensSlotScrollView: UIScrollView, UIScrollViewDelegate {
    private var buttons = [CameraConfigurableActionView]()
    private var rows = LensColumnRows(count: 0)
    private var pitch: CGFloat = 0
    private var visibleCount: Int { min(buttons.count, LensButtonPanel.visibleCount) }
    private var middleStep: Int { buttons.count > visibleCount ? 8 * buttons.count : 0 }
    private var currentStep: Int { pitch > 0 ? Int((contentOffset.y / pitch).rounded()) - middleStep : 0 }

    func visibleRow(of index: Int) -> Int? { rows.visibleRow(index, step: currentStep) }

    func updateFixed(pins: [Int: Int], active: [Int]) {
        rows.update(pins: pins, active: active, step: currentStep)
        isScrollEnabled = buttons.count > visibleCount && !rows.free.isEmpty
        setNeedsLayout()
    }

    func configure(buttons: [CameraConfigurableActionView]) {
        guard self.buttons != buttons else { return }
        for old in self.buttons where old.superview === self { old.removeFromSuperview() }
        self.buttons = buttons
        rows = LensColumnRows(count: buttons.count)
        for button in buttons {
            button.transform = .identity
            button.bounds = CGRect(x: 0, y: 0, width: 40, height: 40)
            addSubview(button)
        }
        delegate = self
        scrollsToTop = false
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        bounces = false
        isScrollEnabled = buttons.count > visibleCount
        decelerationRate = .fast
        pitch = 0
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !buttons.isEmpty, bounds.width > 0, bounds.height > 0 else { return }
        let step = bounds.height / CGFloat(visibleCount)
        let period = step * CGFloat(max(1, rows.moving.count))
        // Leave room for normal inertial scrolling on either side. Crossing a whole
        // number of cycles is visually identical, even during a continuous drag.
        let middle = CGFloat(middleStep) * step
        let scale = min(bounds.width, step) / 40
        if pitch != step || contentSize.width != bounds.width {
            let offset = pitch > 0 ? (contentOffset.y / pitch).rounded() : middle / step
            pitch = step
            contentSize = CGSize(width: bounds.width, height: 2 * middle + bounds.height)
            contentOffset.y = offset * pitch
        }
        if isScrollEnabled && abs(contentOffset.y - middle) > period * 4 {
            contentOffset.y = middle + (contentOffset.y - middle).truncatingRemainder(dividingBy: period)
        }

        let offset = (contentOffset.y - middle) / pitch
        let first = Int(floor(offset))
        let fraction = offset - CGFloat(first)
        func place(_ index: Int, center: CGFloat, factor: CGFloat = 1) {
            let button = buttons[index]
            let size = scale * max(0.001, factor)
            if button.transform.a != size { button.transform = CGAffineTransform(scaleX: size, y: size) }
            button.center = CGPoint(x: bounds.width / 2, y: contentOffset.y + center * pitch)
        }
        for (index, row) in rows.fixed { place(index, center: CGFloat(row) + 0.5) }
        for (index, id) in rows.moving.enumerated() {
            let position = rows.distance(index, step: first)
            let row = position < rows.free.count ? rows.free[position] : visibleCount + position - rows.free.count
            let previous = position == 0 ? -1 : position <= rows.free.count ? rows.free[position - 1] : row - 1
            // At a gap, exit at one edge and enter at the other. Never draw or
            // leave a touch target over a pinned control, even between snap points.
            let crossesGap = row - previous > 1
            let base = crossesGap && fraction >= 0.5 ? previous + 1 : row
            place(id, center: CGFloat(base) + 0.5 - fraction, factor: crossesGap ? abs(1 - 2 * fraction) : 1)
        }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard !decelerate, pitch > 0 else { return }
        setContentOffset(CGPoint(x: 0, y: (contentOffset.y / pitch).rounded() * pitch), animated: true)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard pitch > 0 else { return }
        targetContentOffset.pointee.y = (targetContentOffset.pointee.y / pitch).rounded() * pitch
    }
}
