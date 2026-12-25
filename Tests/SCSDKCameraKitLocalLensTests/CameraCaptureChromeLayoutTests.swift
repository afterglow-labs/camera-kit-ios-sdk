import UIKit
import XCTest
@testable import SCSDKCameraKitReferenceUI

final class CameraCaptureChromeLayoutTests: XCTestCase {
    func testIPhone16ProUsesTheUnmodifiedBaselineGeometry() {
        let metrics = CameraCaptureChromeLayout.metrics(
            for: CameraCaptureChromeLayout.iPhone16ProViewport
        )

        XCTAssertEqual(metrics.scale, 1, accuracy: 0.0001)
        XCTAssertEqual(metrics.photoButtonDiameter, 46.8, accuracy: 0.01)
        XCTAssertEqual(metrics.videoButtonDiameter, 52.2, accuracy: 0.01)
        XCTAssertEqual(metrics.captureControlSpacing, 18, accuracy: 0.01)
        XCTAssertEqual(metrics.captureControlsHeight, 64, accuracy: 0.01)
        XCTAssertEqual(metrics.swiftUIFooterBottomPadding, 76, accuracy: 0.01)
        XCTAssertEqual(metrics.attributionFontSize, 9, accuracy: 0.01)
    }

    func testOtherDevicesUseOneUniformScaleFromTheIPhone16Pro() {
        let compactViewport = CGSize(width: 375, height: 812)
        let expectedScale = min(375.0 / 402.0, 812.0 / 874.0)
        let metrics = CameraCaptureChromeLayout.metrics(for: compactViewport)

        XCTAssertEqual(metrics.scale, expectedScale, accuracy: 0.0001)
        XCTAssertEqual(metrics.photoButtonDiameter, 46.8 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.videoButtonDiameter, 52.2 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.captureControlSpacing, 18 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.captureControlsHeight, 64 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.swiftUIFooterBottomPadding, 76 * expectedScale, accuracy: 0.01)
        XCTAssertEqual(metrics.attributionFontSize, 9 * expectedScale, accuracy: 0.01)
    }

    func testInvalidViewportFallsBackToBaselineScale() {
        XCTAssertEqual(
            CameraCaptureChromeLayout.metrics(for: .zero).scale,
            1,
            accuracy: 0.0001
        )
    }

    func testNoseAdjustmentsControlUsesTheLensName() {
        let cameraView = laidOutCameraView()

        XCTAssertEqual(
            cameraView.cameraActionsView.noseAdjustmentsActionView.toggleButton.accessibilityLabel,
            "Nose Adjustments"
        )
    }

    func testNoseAdjustmentsControlProvidesAnEditSubButton() {
        let action = laidOutCameraView().cameraActionsView.noseAdjustmentsActionView

        XCTAssertTrue(action.configurable)
        XCTAssertEqual(action.configurationButton.accessibilityLabel, "Edit Nose")
    }

    func testUIKitRestoresTheBaselineCaptureGroup() {
        let cameraView = laidOutCameraView()
        let metrics = CameraCaptureChromeLayout.metrics(for: CameraCaptureChromeLayout.iPhone16ProViewport)
        let photoFrame = cameraView.photoCaptureButton.convert(
            cameraView.photoCaptureButton.bounds,
            to: cameraView
        )
        let videoFrame = cameraView.videoCaptureButton.convert(
            cameraView.videoCaptureButton.bounds,
            to: cameraView
        )
        let groupFrame = cameraView.captureControlsView.convert(
            cameraView.captureControlsView.bounds,
            to: cameraView
        )

        XCTAssertEqual(photoFrame.width, metrics.photoButtonDiameter, accuracy: 0.5)
        XCTAssertEqual(videoFrame.width, metrics.videoButtonDiameter, accuracy: 0.5)
        XCTAssertEqual(groupFrame.midX, cameraView.bounds.midX, accuracy: 0.5)
        XCTAssertLessThan(photoFrame.maxX, videoFrame.minX)
        XCTAssertEqual(
            cameraView.bounds.maxY - groupFrame.maxY,
            metrics.bottomCarouselBottomGap + metrics.bottomCarouselHeight + metrics.captureControlsCarouselGap,
            accuracy: 0.5
        )
    }

    func testUIKitScalesTheSameBaselineOnACompactViewport() {
        let viewport = CGSize(width: 375, height: 812)
        let cameraView = laidOutCameraView(width: viewport.width, height: viewport.height)
        let metrics = CameraCaptureChromeLayout.metrics(for: viewport)
        let photoFrame = cameraView.photoCaptureButton.convert(
            cameraView.photoCaptureButton.bounds,
            to: cameraView
        )
        let videoFrame = cameraView.videoCaptureButton.convert(
            cameraView.videoCaptureButton.bounds,
            to: cameraView
        )

        XCTAssertEqual(photoFrame.width, metrics.photoButtonDiameter, accuracy: 0.5)
        XCTAssertEqual(videoFrame.width, metrics.videoButtonDiameter, accuracy: 0.5)
        XCTAssertEqual(
            cameraView.bounds.maxY - cameraView.captureControlsView.frame.maxY,
            metrics.bottomCarouselBottomGap + metrics.bottomCarouselHeight + metrics.captureControlsCarouselGap,
            accuracy: 0.5
        )
    }

    func testUIKitScalesButtonsInsideTheCameraActionsStrip() {
        let viewport = CGSize(width: 375, height: 812)
        let cameraView = laidOutCameraView(width: viewport.width, height: viewport.height)
        let metrics = CameraCaptureChromeLayout.metrics(for: viewport)
        let flipFrame = cameraView.cameraActionsView.flipCameraButton.convert(
            cameraView.cameraActionsView.flipCameraButton.bounds,
            to: cameraView
        )
        let flashFrame = cameraView.cameraActionsView.flashActionView.toggleButton.convert(
            cameraView.cameraActionsView.flashActionView.toggleButton.bounds,
            to: cameraView
        )

        XCTAssertEqual(flipFrame.width, 40 * metrics.scale, accuracy: 0.5)
        XCTAssertEqual(flipFrame.height, 40 * metrics.scale, accuracy: 0.5)
        XCTAssertEqual(flashFrame.width, 40 * metrics.scale, accuracy: 0.5)
        XCTAssertEqual(flashFrame.height, 40 * metrics.scale, accuracy: 0.5)
    }

    func testPreviewChangesLeaveBothEndsOfTheToolbarsInsideHostInsets() {
        let camera = laidOutCameraView()
        let actions = camera.cameraActionsView
        for top in [false, true] {
            camera.toolbarAtTop = top
            camera.hostTopInset = top ? 126 : 62
            camera.hostBottomInset = top ? 34 : 78
            for ratio: CGFloat? in [nil, 9.0 / 16.0, 3.0 / 4.0, 1, nil] {
                camera.previewAspectRatio = ratio
                camera.layoutIfNeeded()
                camera.layoutIfNeeded()
                XCTAssertEqual(actions.frame.minY, camera.hostTopInset, accuracy: 0.5)
                XCTAssertEqual(actions.frame.maxY, camera.bounds.height - camera.hostBottomInset, accuracy: 0.5)
                for stack in [actions.buttonStackView, actions.lensButtonStackView] {
                    let frame = stack.convert(stack.bounds, to: camera)
                    XCTAssertGreaterThanOrEqual(frame.minY, camera.hostTopInset - 0.5)
                    XCTAssertLessThanOrEqual(frame.maxY, camera.bounds.height - camera.hostBottomInset + 0.5)
                }
            }
        }
    }

    @MainActor
    func testLensColumnsWrapIndependentlyAndKeepRealButtons() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 812))
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let actions = CameraActionsView(frame: CGRect(x: 0, y: 0, width: 375, height: 500))
        window.rootViewController?.view.addSubview(actions)
        actions.apply(scale: CameraCaptureChromeLayout.metrics(for: CGSize(width: 375, height: 812)).scale)
        let right = try XCTUnwrap(actions.lensButtonStackView.arrangedSubviews.first as? CameraConfigurableActionView)
        let left = try XCTUnwrap(actions.buttonStackView.arrangedSubviews.first as? CameraConfigurableActionView)
        actions.layoutIfNeeded()
        let panels = actions.subviews.compactMap { $0 as? LensButtonPanel }
        let columns = panels.flatMap { $0.subviews.compactMap { $0 as? UIScrollView } }
        XCTAssertEqual(columns.count, 5)
        let first = try XCTUnwrap(columns.first { $0.accessibilityIdentifier == "rightLensButtonScroll" })
        let middle = try XCTUnwrap(columns.first { $0.accessibilityIdentifier == "rightLensButtonScroll2" })
        let last = try XCTUnwrap(columns.first { $0.accessibilityIdentifier == "rightLensButtonScroll3" })
        func x(_ column: UIScrollView) -> CGFloat { column.convert(column.bounds, to: actions).midX }
        let edge = x(first)
        XCTAssertEqual(edge, right.convert(right.bounds, to: actions).midX, accuracy: 0.5)
        XCTAssertGreaterThan(first.bounds.height, 0)
        XCTAssertTrue(middle.accessibilityElementsHidden)
        func tap(_ group: CameraConfigurableActionView) {
            // The package runner has no application to dispatch UIControl events.
            let selector = group.toggleButton.actions(forTarget: group, forControlEvent: .touchUpInside)!.first!
            UIView.performWithoutAnimation { _ = group.perform(NSSelectorFromString(selector), with: group.toggleButton) }
            actions.layoutIfNeeded()
        }
        tap(right)
        tap(left)
        XCTAssertLessThan(x(first), x(middle))
        XCTAssertLessThan(x(middle), x(last))
        XCTAssertEqual(x(last), edge, accuracy: 0.5)
        XCTAssertFalse(middle.accessibilityElementsHidden)
        let offsets = columns.map(\.contentOffset)
        for (index, scroll) in columns.enumerated() {
            let buttons = scroll.subviews.compactMap { $0 as? CameraConfigurableActionView }
            XCTAssertEqual(buttons.count, 100)
            guard scroll.bounds.height > 0 else { XCTFail("Column did not expand"); continue }
            let step = scroll.bounds.height / 10
            let rect = scroll.convert(scroll.bounds, to: actions)
            XCTAssertTrue(actions.bounds.insetBy(dx: -1, dy: -1).contains(rect))
            for other in columns where other !== scroll {
                XCTAssertFalse(rect.insetBy(dx: 1, dy: 1).intersects(other.convert(other.bounds, to: actions)))
            }
            func visible() -> [Int] {
                scroll.layoutIfNeeded()
                return buttons.indices.filter { scroll.bounds.contains(buttons[$0].center) }
            }
            XCTAssertEqual(visible(), Array(0..<10))
            XCTAssertTrue(buttons.allSatisfy { $0.toggleButton.image(for: .normal) != nil })
            for direction: CGFloat in [-1, 1] {
                var reached = Set<Int>()
                for _ in 0..<500 {
                    let row = (scroll.contentOffset.y / step).rounded()
                    scroll.contentOffset.y = (row + direction) * step
                    let shown = visible()
                    XCTAssertEqual(shown.count, 10)
                    reached.formUnion(shown)
                }
                XCTAssertEqual(reached, Set(0..<100))
                XCTAssertEqual(visible(), Array(0..<10))
            }
            scroll.contentOffset.y += step
            XCTAssertEqual(visible(), Array(0..<9) + [99])
            let hit = actions.hitTest(buttons[99].convert(CGPoint(x: 20, y: 20), to: actions), with: nil)
            XCTAssertTrue(hit === buttons[99].toggleButton)
            for other in columns.indices where other > index { XCTAssertEqual(columns[other].contentOffset, offsets[other]) }
        }
        let scrolled = first.contentOffset
        tap(right)
        XCTAssertEqual(x(first), edge, accuracy: 0.5)
        XCTAssertEqual(first.contentOffset, scrolled)
        tap(right)
        XCTAssertEqual(first.contentOffset, scrolled)
        actions.visibleLensButtonCount = 0
        XCTAssertTrue(right.isHidden)
        XCTAssertFalse(left.isHidden)
        actions.visibleLensButtonCount = 101
        XCTAssertFalse(right.isHidden)
        XCTAssertEqual(right.toggleButton.title(for: .normal), "1–101")
        actions.layoutIfNeeded()
        let partial = try XCTUnwrap(panels.flatMap(\.subviews).first {
            $0.accessibilityIdentifier == "rightLensButtonScroll2"
        } as? UIScrollView)
        XCTAssertFalse(partial.isScrollEnabled)
        right.collapse()
        actions.layoutIfNeeded()
        XCTAssertEqual(partial.superview?.bounds.height, 0)
    }

    func testAttributionContentRemainsInsideItsBounds() {
        for viewport in [CGSize(width: 375, height: 812), CameraCaptureChromeLayout.iPhone16ProViewport] {
            let cameraView = laidOutCameraView(width: viewport.width, height: viewport.height)
            let attribution = cameraView.snapAttributionView
            let iconFrame = attribution.snapIconImage.convert(
                attribution.snapIconImage.bounds,
                to: attribution
            )
            let labelFrame = attribution.poweredByLabel.convert(
                attribution.poweredByLabel.bounds,
                to: attribution
            )
            let attributionFrame = attribution.convert(attribution.bounds, to: cameraView)

            XCTAssertGreaterThan(attribution.bounds.width, 0)
            XCTAssertGreaterThanOrEqual(labelFrame.minX, attribution.bounds.minX - 0.5)
            XCTAssertLessThanOrEqual(labelFrame.maxX, attribution.bounds.maxX + 0.5)
            XCTAssertLessThanOrEqual(iconFrame.maxX, attribution.bounds.maxX + 0.5)
            XCTAssertLessThanOrEqual(attributionFrame.maxX, cameraView.safeAreaLayoutGuide.layoutFrame.maxX)
        }
    }

    private func laidOutCameraView(
        width: CGFloat = CameraCaptureChromeLayout.iPhone16ProViewport.width,
        height: CGFloat = CameraCaptureChromeLayout.iPhone16ProViewport.height
    ) -> SCSDKCameraKitReferenceUI.CameraView {
        let cameraView = SCSDKCameraKitReferenceUI.CameraView(
            frame: CGRect(x: 0, y: 0, width: width, height: height)
        )
        cameraView.setNeedsLayout()
        cameraView.layoutIfNeeded()
        return cameraView
    }
}
