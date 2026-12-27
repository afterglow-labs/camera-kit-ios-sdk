//  Copyright Snap Inc. All rights reserved.

import SCSDKCameraKit
import SCSDKCameraKitReferenceUI
import SwiftUI
import UIKit

/// SwiftUI wrapper for the reference UI carousel view.
public struct CarouselView: UIViewRepresentable {
    /// The lenses that should be visible in the carousel
    @Binding var availableLenses: [Lens]

    /// The currently selected lens, if one is selected.
    @Binding var selectedLens: Lens?

    let orientation: SCSDKCameraKitReferenceUI.CarouselView.Orientation
    let maximumVisibleItemCount: Int
    let loops: Bool
    let cameraController: CameraController
    let lensContextMenuProvider: ((Lens) -> UIMenu?)?

    public init(
        availableLenses: Binding<[Lens]>,
        selectedLens: Binding<Lens?>,
        orientation: SCSDKCameraKitReferenceUI.CarouselView.Orientation = .horizontal,
        maximumVisibleItemCount: Int = 5,
        loops: Bool = false,
        cameraController: CameraController,
        lensContextMenuProvider: ((Lens) -> UIMenu?)? = nil
    ) {
        self._availableLenses = availableLenses
        self._selectedLens = selectedLens
        self.orientation = orientation
        self.maximumVisibleItemCount = maximumVisibleItemCount
        self.loops = loops
        self.cameraController = cameraController
        self.lensContextMenuProvider = lensContextMenuProvider
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> SCSDKCameraKitReferenceUI.CarouselView {
        let inner = SCSDKCameraKitReferenceUI.CarouselView()
        inner.orientation = orientation
        inner.maximumVisibleItemCount = maximumVisibleItemCount
        inner.loops = loops
        inner.delegate = context.coordinator
        inner.dataSource = context.coordinator
        // Let the SwiftUI frame decide the size, as Auto Layout does in the UIKit camera; otherwise
        // the 62pt intrinsic height wins and the Lenses render larger than the slot they were given.
        inner.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        inner.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return inner
    }

    public func updateUIView(_ uiView: SCSDKCameraKitReferenceUI.CarouselView, context: Context) {
        context.coordinator.parent = self
        uiView.orientation = orientation
        uiView.maximumVisibleItemCount = maximumVisibleItemCount
        uiView.loops = loops
        let item = context.coordinator.item(for: selectedLens)
        // Lens IDs are only unique within a group, so compare both, in order.
        if context.coordinator.availableLenses.map(Self.identity) != availableLenses.map(Self.identity) {
            context.coordinator.availableLenses = availableLenses
            uiView.reloadData()
        }
        if uiView.selectedItem != item {
            uiView.selectItem(item)
        }
    }

    @available(iOS 16.0, *)
    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: SCSDKCameraKitReferenceUI.CarouselView,
        context: Context
    ) -> CGSize? {
        let intrinsic = uiView.intrinsicContentSize
        return CGSize(
            width: proposal.width ?? max(0, intrinsic.width),
            height: proposal.height ?? max(0, intrinsic.height)
        )
    }

    private static func identity(of lens: Lens) -> [String] {
        [lens.groupId, lens.id]
    }
}

public extension CarouselView {
    class Coordinator: NSObject, CarouselViewDelegate, CarouselViewDataSource {
        var parent: CarouselView
        var availableLenses: [Lens] = []

        init(_ parent: CarouselView) {
            self.parent = parent
        }

        // MARK: CarouselViewDelegate

        public func carouselView(
            _ view: SCSDKCameraKitReferenceUI.CarouselView, didSelect item: CarouselItem, at index: Int
        ) {
            let lensIndex = parent.loops ? index : index - 1
            if lensIndex >= 0, lensIndex < availableLenses.count {
                parent.selectedLens = availableLenses[lensIndex]
            } else {
                parent.selectedLens = nil
            }
        }

        // MARK: CarouselViewDataSource

        public func itemsForCarouselView(_ view: SCSDKCameraKitReferenceUI.CarouselView) -> [CarouselItem] {
            (parent.loops ? [] : [EmptyItem()])
                + availableLenses.map {
                    item(for: $0)
                }
        }

        public func item(for lens: Lens?) -> CarouselItem {
            guard let lens else { return EmptyItem() }
            return CarouselItem(
                lensId: lens.id,
                groupId: lens.groupId,
                imageUrl: lens.iconUrl,
                contextMenuProvider: { [weak self] in
                    guard let self else { return nil }
                    return LensLayerContextMenu.make(
                        for: lens,
                        controller: self.parent.cameraController,
                        supplemental: self.parent.lensContextMenuProvider?(lens)
                    )
                }
            )
        }
    }
}
