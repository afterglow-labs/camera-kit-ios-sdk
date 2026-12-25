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
        updateWidth()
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

/// A single set of real controls moves around the loop. Each assignment keeps its
/// original button, thumbnail, selection, accessibility ID and long-press menu.
private final class LensSlotScrollView: UIScrollView, UIScrollViewDelegate {
    private var buttons = [CameraConfigurableActionView]()
    private var pitch: CGFloat = 0
    private var visibleCount: Int { min(buttons.count, LensButtonPanel.visibleCount) }

    func configure(buttons: [CameraConfigurableActionView]) {
        guard self.buttons != buttons else { return }
        for old in self.buttons where old.superview === self { old.removeFromSuperview() }
        self.buttons = buttons
        for button in buttons {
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
        let period = step * CGFloat(buttons.count)
        // Leave room for normal inertial scrolling on either side. Crossing a whole
        // number of cycles is visually identical, even during a continuous drag.
        let middle = isScrollEnabled ? period * 8 : 0
        if pitch != step || contentSize.width != bounds.width {
            let offset = pitch > 0 ? (contentOffset.y / pitch).rounded() : middle / step
            pitch = step
            let scale = min(bounds.width, pitch) / 40
            for button in buttons { button.transform = CGAffineTransform(scaleX: scale, y: scale) }
            contentSize = CGSize(width: bounds.width, height: 2 * middle + bounds.height)
            contentOffset.y = offset * pitch
        }
        if isScrollEnabled && abs(contentOffset.y - middle) > period * 4 {
            contentOffset.y = middle + (contentOffset.y - middle).truncatingRemainder(dividingBy: period)
        }

        // Button 1 starts just above the toggle. Higher numbers come into view on a downward drag.
        let first = Int(floor(contentOffset.y / pitch))
        for (index, button) in buttons.enumerated() {
            let distance = (visibleCount - 1 - index - first) % buttons.count
            let row = first + (distance < 0 ? distance + buttons.count : distance)
            button.center = CGPoint(x: bounds.width / 2, y: (CGFloat(row) + 0.5) * pitch)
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
