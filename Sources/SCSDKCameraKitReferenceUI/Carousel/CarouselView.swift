//  Copyright Snap Inc. All rights reserved.
//  CameraKit

import UIKit

/// A set of functions implemented by the delegate to be notified when the carousel responds to user interactions.
public protocol CarouselViewDelegate: AnyObject {
    /// Notifies the delegate that a given carousel's specific index was selected.
    /// - Parameters:
    ///   - view: The carousel view which contains the item that was just selected.
    ///   - item: The carousel item which was just selected.
    ///   - index: The index at which the carousel item was selected.
    func carouselView(_ view: CarouselView, didSelect item: CarouselItem, at index: Int)
}

/// A set of functions that an object adopts to manage data and provide items for a carousel view.
public protocol CarouselViewDataSource: AnyObject {
    /// Returns a list of items to show in the carousel view.
    /// - Parameters:
    ///   - view: The carousel view which will show the list of items returned.
    /// - Returns: A list of items to show in the carousel view.
    func itemsForCarouselView(_ view: CarouselView) -> [CarouselItem]
}

/// A view that manages an ordered collection of data items (eg. lenses) and displays them in a swipeable row with one item always selected.
public class CarouselView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    public enum Orientation {
        case horizontal
        case vertical

        var scrollDirection: UICollectionView.ScrollDirection {
            switch self {
            case .horizontal:
                return .horizontal
            case .vertical:
                return .vertical
            }
        }
    }

    /// The delegate for the carousel view which will be notified of the carousel view actions.
    public weak var delegate: CarouselViewDelegate?

    /// The object that manages data and provides items for the carousel view.
    public weak var dataSource: CarouselViewDataSource? {
        didSet {
            reloadData()
        }
    }

    /// Repeat the same item references around the center and recycle the scroll position
    /// between gestures. The delegate always receives an index into the original list.
    public var loops = false {
        didSet { if loops != oldValue { reloadData() } }
    }
    private var logicalCount = 0
    private var middleIndex = 0
    private var needsLoopPosition = false

    /// Reloads all of the data in the carousel view to display the latest carousel items.
    public func reloadData() {
        let source = dataSource?.itemsForCarouselView(self) ?? []
        logicalCount = source.count
        let copies = loops && logicalCount > 1 ? max(3, 100 / logicalCount) : 0
        middleIndex = copies * logicalCount
        items = copies == 0 ? source : Array(repeating: source, count: 2 * copies + 1).flatMap { $0 }
        if loops {
            selectedItem = source.first(where: { $0.id == selectedItem.id }) ?? source.first ?? EmptyItem()
        }
        collectionView.isScrollEnabled = !loops || logicalCount > 1
        needsLoopPosition = loops
        collectionView.reloadData()
        setNeedsLayout()
    }

    /// Current selected item or nil if none are selected (ie. when carousel is empty).
    public private(set) var selectedItem: CarouselItem = EmptyItem()

    public var orientation: Orientation = .horizontal {
        didSet {
            guard oldValue != orientation else { return }
            collectionViewLayout.scrollDirection = orientation.scrollDirection
            collectionView.contentInset = .zero
            updateCollectionViewportConstraints()
            lastLaidOutBoundsSize = .zero
            invalidateIntrinsicContentSize()
            setNeedsLayout()
            collectionViewLayout.invalidateLayout()
            selectItem(selectedItem, animated: false)
        }
    }

    /// Maximum number of Lens slots simultaneously visible in the carousel viewport.
    public var maximumVisibleItemCount = 5 {
        didSet {
            guard oldValue != maximumVisibleItemCount else { return }
            updateCollectionViewportConstraints()
            lastLaidOutBoundsSize = .zero
            setNeedsLayout()
        }
    }

    /// Current list of items in the carousel.
    private var items = [CarouselItem]()

    /// list of items before hiding carousel to record.
    private var storedItems = [CarouselItem]()

    private var lastLaidOutBoundsSize: CGSize = .zero
    private var collectionViewportConstraints: [NSLayoutConstraint] = []

    /// Image loader instance used to load each item icon.
    private let imageLoader: CarouselImageLoader

    // MARK: Views

    /// Custom carousel collection view layout.
    private lazy var collectionViewLayout: CarouselCollectionViewLayout = {
        let layout = CarouselCollectionViewLayout()
        layout.delegate = self
        layout.dataSource = self
        layout.minimumInteritemSpacing = 8.0
        layout.minimumLineSpacing = 8.0
        layout.scrollDirection = orientation.scrollDirection
        return layout
    }()

    /// Collection view which is the "carousel" itself.
    private lazy var collectionView: UICollectionView = {
        let view = UICollectionView(frame: .zero, collectionViewLayout: collectionViewLayout)
        view.accessibilityIdentifier = CarouselElements.collectionView.id
        view.contentInsetAdjustmentBehavior = .never
        view.delegate = self
        view.dataSource = self
        view.backgroundColor = .clear
        view.decelerationRate = .fast
        view.register(CarouselCollectionViewCell.self, forCellWithReuseIdentifier: Constants.cellIdentifier)
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.translatesAutoresizingMaskIntoConstraints = false

        return view
    }()

    /// Ring imitating the camera button.
    /// Since the carousel is on top of the camera button, this is needed in order to make the carousel appear behind the camera button as before.
    private lazy var facadeSelectionRingView: UIView = {
        let view = UIView()
        view.layer.addSublayer(ringGlowLayer)
        view.layer.addSublayer(ringLayer)
        view.isUserInteractionEnabled = false
        view.accessibilityIdentifier = CarouselElements.facadeSelectionRingView.id
        view.translatesAutoresizingMaskIntoConstraints = false

        return view
    }()

    private let ringGlowLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.fillColor = UIColor.white.withAlphaComponent(0.14).cgColor
        layer.fillRule = .evenOdd
        layer.shadowColor = UIColor.white.cgColor
        layer.shadowOffset = .zero
        layer.shadowOpacity = 0.42
        layer.shadowRadius = 4.0

        return layer
    }()

    private let ringLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.fillColor = UIColor.clear.cgColor
        layer.strokeColor = UIColor.white.withAlphaComponent(0.88).cgColor
        layer.lineCap = .round
        layer.lineWidth = 2.0

        return layer
    }()

    // MARK: Init

    override init(frame: CGRect) {
        imageLoader = DefaultCarouselImageLoader()
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        imageLoader = DefaultCarouselImageLoader()
        super.init(coder: coder)
        commonInit()
    }

    init(imageLoader: CarouselImageLoader) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        commonInit()
    }

    private func commonInit() {
        setupCollectionView()
        setupFacadeSelectionRingView()
        setContentHuggingPriority(.required, for: .vertical)
    }

    private func setupCollectionView() {
        addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.centerXAnchor.constraint(equalTo: centerXAnchor),
            collectionView.centerYAnchor.constraint(equalTo: centerYAnchor),
            collectionView.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor),
            collectionView.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor),
        ])
        updateCollectionViewportConstraints()
    }

    private func updateCollectionViewportConstraints() {
        NSLayoutConstraint.deactivate(collectionViewportConstraints)

        let visibleCount = CGFloat(max(1, maximumVisibleItemCount))
        let spacing = CGFloat(max(0, maximumVisibleItemCount - 1)) * collectionViewLayout.minimumLineSpacing
        let preferredViewportConstraint: NSLayoutConstraint
        switch orientation {
        case .horizontal:
            collectionViewportConstraints = [
                collectionView.heightAnchor.constraint(equalTo: heightAnchor),
            ]
            preferredViewportConstraint = collectionView.widthAnchor.constraint(
                equalTo: heightAnchor,
                multiplier: visibleCount,
                constant: spacing
            )
        case .vertical:
            collectionViewportConstraints = [
                collectionView.widthAnchor.constraint(equalTo: widthAnchor),
            ]
            preferredViewportConstraint = collectionView.heightAnchor.constraint(
                equalTo: widthAnchor,
                multiplier: visibleCount,
                constant: spacing
            )
        }
        preferredViewportConstraint.priority = .defaultHigh
        collectionViewportConstraints.append(preferredViewportConstraint)
        NSLayoutConstraint.activate(collectionViewportConstraints)
    }

    private func setupFacadeSelectionRingView() {
        addSubview(facadeSelectionRingView)
        NSLayoutConstraint.activate([
            facadeSelectionRingView.centerXAnchor.constraint(equalTo: centerXAnchor),
            facadeSelectionRingView.centerYAnchor.constraint(equalTo: centerYAnchor),
            facadeSelectionRingView.heightAnchor.constraint(equalTo: heightAnchor),
            facadeSelectionRingView.widthAnchor.constraint(equalTo: widthAnchor),
        ])
    }

    override public var intrinsicContentSize: CGSize {
        switch orientation {
        case .horizontal:
            return CGSize(width: UIView.noIntrinsicMetric, height: 62)
        case .vertical:
            return CGSize(width: 62, height: UIView.noIntrinsicMetric)
        }
    }

    override public func layoutSubviews() {
        super.layoutSubviews()

        guard bounds.size != lastLaidOutBoundsSize || needsLoopPosition else { return }
        lastLaidOutBoundsSize = bounds.size
        needsLoopPosition = false

        let itemLength = carouselItemLength
        let padding = max(0, primaryBoundsLength / 2.0 - itemLength / 2.0)
        switch orientation {
        case .horizontal:
            collectionView.contentInset = UIEdgeInsets(top: 0, left: padding, bottom: 0, right: padding)
        case .vertical:
            collectionView.contentInset = UIEdgeInsets(top: padding, left: 0, bottom: padding, right: 0)
        }

        let cameraRingX = bounds.midX
        let cameraRingY = bounds.midY
        let radius = max(1, min(CameraButton.Constants.ringSize, itemLength) / 2 - 5)
        let ringCenter = CGPoint(x: cameraRingX, y: cameraRingY)
        let path = UIBezierPath(
            arcCenter: ringCenter, radius: radius, startAngle: CGFloat.pi / -2.0,
            endAngle: 3 * CGFloat.pi / 2.0, clockwise: true
        )
        let glowPath = UIBezierPath(
            ovalIn: CGRect(
                x: ringCenter.x - radius - 8,
                y: ringCenter.y - radius - 8,
                width: (radius + 8) * 2,
                height: (radius + 8) * 2
            )
        )
        glowPath.append(
            UIBezierPath(
                ovalIn: CGRect(
                    x: ringCenter.x - radius - 3,
                    y: ringCenter.y - radius - 3,
                    width: (radius + 3) * 2,
                    height: (radius + 3) * 2
                )
            )
        )

        ringGlowLayer.path = glowPath.cgPath
        ringGlowLayer.shadowPath = glowPath.cgPath
        ringLayer.path = path.cgPath

        collectionViewLayout.itemSize = CGSize(width: itemLength, height: itemLength)
        collectionViewLayout.invalidateLayout()
        selectItem(selectedItem, animated: false)
    }

    // MARK: Items

    /// Select carousel item
    /// Returns true if item exists in carousel and is selected or false if failed to select item
    /// - Parameter selected: carousel item to select
    @discardableResult
    public func selectItem(_ selected: CarouselItem) -> Bool {
        selectItem(selected, animated: true)
    }

    @discardableResult
    private func selectItem(_ selected: CarouselItem, animated: Bool) -> Bool {
        if let index = items.prefix(logicalCount).firstIndex(where: { $0.id == selected.id }) {
            selectedItem = loops ? items[index] : selected
            let target = items.count > middleIndex + index ? middleIndex + index : index
            collectionView.scrollToItem(
                at: IndexPath(item: target, section: 0), at: selectedScrollPosition, animated: animated && !loops
            )
            return true
        } else {
            selectedItem = EmptyItem()
            return false
        }
    }

    /// Hide lens carousel.
    /// Sets Items to selected item and saves list to show later.
    public func hideCarousel() {
        facadeSelectionRingView.isHidden = true
        storedItems = items
        items = [selectedItem]
        collectionView.reloadData()
    }

    /// Show lens carousel.
    /// Sets Items to previous stored item list and reloads collectionView.
    public func showCarousel() {
        facadeSelectionRingView.isHidden = false
        items = storedItems
        collectionView.reloadData()
        selectItem(selectedItem)
    }

    // MARK: Collection View

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
        -> UICollectionViewCell
    {
        let cell =
            collectionView.dequeueReusableCell(withReuseIdentifier: Constants.cellIdentifier, for: indexPath)
                as! CarouselCollectionViewCell

        let item = items[indexPath.item]
        cell.imageView.image =
            item.image
                ?? UIImage(named: Constants.imagePlaceholder, in: BundleHelper.resourcesBundle, compatibleWith: nil)
        if item.image == nil, item.imageUrl != nil {
            cell.activityIndicatorView.startAnimating()
        } else {
            cell.activityIndicatorView.stopAnimating()
        }

        cell.contentView.alpha = 1.0
        cell.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)

        if item is EmptyItem {
            cell.contentView.alpha = 0.0
        }

        cell.accessibilityIdentifier = CarouselElements.lensCell.id
        cell.accessibilityLabel = item.lensId

        // handle initial state edge case issues
        // normal lens: don't transform initial state
        // empty lens: set alpha to 0
        if selectedItem.id == item.id {
            if item is EmptyItem {
                cell.contentView.alpha = 0.0
            } else {
                cell.transform = .identity
            }
        }

        return cell
    }

    public func collectionView(
        _ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath
    ) {
        guard items[indexPath.item].image == nil else {
            return
        }

        fetchImage(indexPath: indexPath)
    }

    public func collectionView(
        _ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath
    ) {
        if let cell = cell as? CarouselCollectionViewCell {
            cell.imageView.image = nil
            cell.activityIndicatorView.stopAnimating()
        }
        guard
            indexPath.item < items.count,
            let url = items[indexPath.item].imageUrl
        else { return }
        imageLoader.cancelImageLoad(from: url)
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.scrollToItem(at: indexPath, at: selectedScrollPosition, animated: true)
        selectItemHelper(at: indexPath.item)
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard
            indexPath.item >= 0,
            indexPath.item < items.count,
            !(items[indexPath.item] is EmptyItem),
            let menu = items[indexPath.item].contextMenuProvider?()
        else {
            return nil
        }

        return UIContextMenuConfiguration(
            identifier: items[indexPath.item].id as NSString,
            previewProvider: nil,
            actionProvider: { _ in menu }
        )
    }

    // MARK: Scroll View

    private func recenterLoop() {
        guard middleIndex > 0, items.count > middleIndex, logicalCount > 1 else { return }
        let extent = carouselItemLength + collectionViewLayout.minimumLineSpacing
        let offset = primaryContentOffset(in: collectionView) + primaryContentInset(in: collectionView)
        let index = Int((offset / extent).rounded())
        guard items.indices.contains(index) else { return }
        if items[index] != selectedItem { selectItemHelper(at: index) }
        let target = middleIndex + index % logicalCount
        if index != target {
            collectionView.scrollToItem(at: IndexPath(item: target, section: 0),
                                        at: selectedScrollPosition, animated: false)
        }
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { recenterLoop() }
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { recenterLoop() }
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { recenterLoop() }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let offset = primaryContentOffset(in: scrollView) + primaryContentInset(in: scrollView)
        // total item size = item size + spacing
        let totalItemSize = carouselItemLength + collectionViewLayout.minimumLineSpacing

        // get indicies for closest two items
        let index = offset / totalItemSize
        let prev = floor(index)
        let next = ceil(index)

        updateCellItem(curr: prev, offset: offset, totalItemSize: totalItemSize)
        updateCellItem(curr: next, offset: offset, totalItemSize: totalItemSize)
    }

    private func updateCellItem(curr: CGFloat, offset: CGFloat, totalItemSize: CGFloat) {
        // calculate offsets
        let currOffset = curr * totalItemSize

        // calculate offset delta
        let delta = min(abs(currOffset - offset) / totalItemSize, 1.0)

        // cell transform and alpha
        var transform: CGFloat
        var alpha: CGFloat = 1.0

        // item index
        let currIndex = Int(curr)

        // Empty items represent "no lens" and are selected by the fixed center
        // indicator, so the moving collection cell stays hidden during scroll.
        if currIndex >= 0, currIndex < items.count, items[currIndex] is EmptyItem {
            transform = 0.6 + delta * 0.20
            alpha = 0.0
        } else {
            transform = 1.0 - (delta * 0.20)
        }

        // collection cell
        let cell = collectionView.cellForItem(at: IndexPath(item: Int(curr), section: 0))

        // transform items and update alpha
        cell?.transform = CGAffineTransform(scaleX: transform, y: transform)
        cell?.contentView.alpha = alpha
    }

    // MARK: Helper

    /// Helper method to fetch image for cell at index path and update cell on completion
    /// - Parameter indexPath: index path of cell
    private func fetchImage(indexPath: IndexPath) {
        guard let url = items[indexPath.item].imageUrl else { return }
        let id = items[indexPath.item].id

        imageLoader.loadImage(url: url) { [weak self] image, error in
            guard
                let strongSelf = self,
                indexPath.item < strongSelf.items.count,
                strongSelf.items[indexPath.item].id == id
            else {
                // ensure cell index path still exists after image finishes downloading
                // since carousel data can be reloaded in that time
                return
            }
            guard let cell = strongSelf.collectionView.cellForItem(at: indexPath) as? CarouselCollectionViewCell else {
                return
            }
            cell.imageView.image = image
            cell.activityIndicatorView.stopAnimating()
        }
    }

    /// Select item at index and notify delegate
    /// - Parameter index: index of item
    private func selectItemHelper(at index: Int) {
        guard
            index >= 0,
            index < items.count
        else {
            return
        }

        selectedItem = items[index]
        delegate?.carouselView(self, didSelect: items[index], at: index % max(1, logicalCount))
    }

    private var carouselItemLength: CGFloat {
        switch orientation {
        case .horizontal:
            return max(1, bounds.height)
        case .vertical:
            return max(1, bounds.width)
        }
    }

    private var primaryBoundsLength: CGFloat {
        switch orientation {
        case .horizontal:
            return collectionView.bounds.width
        case .vertical:
            return collectionView.bounds.height
        }
    }

    private var selectedScrollPosition: UICollectionView.ScrollPosition {
        switch orientation {
        case .horizontal:
            return .centeredHorizontally
        case .vertical:
            return .centeredVertically
        }
    }

    private func primaryContentOffset(in scrollView: UIScrollView) -> CGFloat {
        switch orientation {
        case .horizontal:
            return scrollView.contentOffset.x
        case .vertical:
            return scrollView.contentOffset.y
        }
    }

    private func primaryContentInset(in scrollView: UIScrollView) -> CGFloat {
        switch orientation {
        case .horizontal:
            return scrollView.contentInset.left
        case .vertical:
            return scrollView.contentInset.top
        }
    }
}

// MARK: Collection View Layout

extension CarouselView: CarouselCollectionViewLayoutDelegate {
    public func carouselLayout(_ layout: CarouselCollectionViewLayout, willTargetIndex index: Int) {
        selectItemHelper(at: index)
    }
}

extension CarouselView: CarouselCollectionViewLayoutDataSource {
    public func carouselLayout(_ layout: CarouselCollectionViewLayout, transformForItemAt indexPath: IndexPath)
        -> CGAffineTransform
    {
        let item = items[indexPath.item]
        guard
            selectedItem.id == item.id,
            !(selectedItem is EmptyItem)
        else {
            return CGAffineTransform(scaleX: 0.8, y: 0.8)
        }

        return .identity
    }
}

// MARK: Constants

private extension CarouselView {
    enum Constants {
        static let cellIdentifier = "SCCameraKitCarouselCollectionViewCell"
        static let imagePlaceholder = "ck_lens_placeholder"
    }
}
