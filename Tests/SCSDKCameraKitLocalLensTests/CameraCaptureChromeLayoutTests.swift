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

    func testLensColumnsStayOneButtonWideAndScrollIndependently() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 812))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let actions = CameraActionsView(frame: CGRect(x: 0, y: 0, width: 375, height: 500))
        host.view.addSubview(actions)
        let scale = CameraCaptureChromeLayout.metrics(for: CGSize(width: 375, height: 812)).scale
        actions.apply(scale: scale)
        let right = try XCTUnwrap(actions.lensButtonStackView.arrangedSubviews.first as? CameraConfigurableActionView)
        let left = try XCTUnwrap(actions.buttonStackView.arrangedSubviews.first as? CameraConfigurableActionView)
        let width = 40 * scale
        for group in [right, left] {
            group.toggleButton.isSelected = true
            group.expand()
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))

        func scrollView(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
        }
        let rightScroll = try XCTUnwrap(scrollView(in: right))
        let leftScroll = try XCTUnwrap(scrollView(in: left))
        for (scroll, count) in [(rightScroll, 50), (leftScroll, 10)] {
            XCTAssertEqual(scroll.bounds.width, width, accuracy: 0.5)
            XCTAssertEqual(scroll.contentSize.width, width, accuracy: 0.5)
            XCTAssertEqual(scroll.contentSize.height, CGFloat(count) * width, accuracy: 1)
            XCTAssertGreaterThan(scroll.bounds.height, 0)
            XCTAssertEqual(scroll.contentOffset.y, max(0, scroll.contentSize.height - scroll.bounds.height), accuracy: 1)
        }
        XCTAssertGreaterThan(rightScroll.contentSize.height, rightScroll.bounds.height)
        let leftOffset = leftScroll.contentOffset
        rightScroll.contentOffset = .zero
        actions.layoutIfNeeded()
        XCTAssertEqual(rightScroll.contentOffset.y, 0, accuracy: 0.5)
        XCTAssertEqual(leftScroll.contentOffset, leftOffset)
        XCTAssertEqual(actions.lensSlotOneActionView.frame.maxY, rightScroll.contentSize.height, accuracy: 1)

        actions.visibleLensButtonCount = 0
        XCTAssertTrue(right.isHidden)
        XCTAssertFalse(left.isHidden)
        actions.visibleLensButtonCount = 21
        XCTAssertFalse(right.isHidden)
        XCTAssertEqual(right.toggleButton.title(for: .normal), "1–21")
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
