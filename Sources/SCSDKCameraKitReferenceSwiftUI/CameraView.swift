//  Copyright Snap Inc. All rights reserved.

import SCSDKCameraKit
import SCSDKCameraKitReferenceUI
import AVFoundation
import SwiftUI
import UIKit

@available(iOS 14.0, *)
public enum CameraPreviewAspectRatio {
    case fullScreen
    case nineBySixteen
    case threeByFour
    case square

    var widthToHeight: CGFloat? {
        switch self {
        case .fullScreen:
            return nil
        case .nineBySixteen:
            return 9.0 / 16.0
        case .threeByFour:
            return 3.0 / 4.0
        case .square:
            return 1.0
        }
    }
}

@available(iOS 14.0, *)
/// A sample implementation of a minimal SwiftUI view for a CameraKit camera experience.
public struct CameraView: View {
    /// Relevant state for the view
    @StateObject private var state = CameraViewState()

    /// A controller which manages the camera and lenses stack on behalf of the view
    private var cameraController: CameraController

    @Binding private var chromeHidden: Bool
    private let onChromeHiddenChange: ((Bool) -> Void)?
    private let previewAspectRatio: CameraPreviewAspectRatio
    private let previewMirrored: Bool
    private let rawRecordingPreviewMirrored: Bool
    private let showsCaptureChrome: Bool
    private let showsLensCarousel: Bool
    private let lensCarouselMaximumVisibleItemCount: Int
    private let showsCameraKitControls: Bool
    private let showsChromeVisibilityButton: Bool
    private let recordingPreviewMode: RecordingPreviewMode
    private let lensContextMenuProvider: ((Lens) -> UIMenu?)?
    private let onVideoRecorded: ((URL) -> Void)?
    private let onPhotoCaptured: ((UIImage) -> Void)?
    private let hostBottomInset: CGFloat
    private let hostTopInset: CGFloat
    private let toolbarAtTop: Bool
    private let visibleLensButtonCount: Int
    private let visibleLeftLensButtonCount: Int
    private let lensButtonSortNames: [String?]
    private let captureButtonsInToolbar: Bool
    private let contentTopInset: CGFloat
    private let previewOverlay: AnyView?
    private let showsSnapAttribution: Bool
    private let sideControlsAppearance: CameraActionsView.Appearance

    public init(
        cameraController: CameraController,
        previewAspectRatio: CameraPreviewAspectRatio = .fullScreen,
        previewMirrored: Bool = false,
        rawRecordingPreviewMirrored: Bool = true,
        chromeHidden: Binding<Bool> = .constant(false),
        showsCaptureChrome: Bool = true,
        showsLensCarousel: Bool = true,
        lensCarouselMaximumVisibleItemCount: Int = 5,
        showsCameraKitControls: Bool = true,
        showsChromeVisibilityButton: Bool = true,
        recordingPreviewMode: RecordingPreviewMode = .lens,
        lensContextMenuProvider: ((Lens) -> UIMenu?)? = nil,
        onVideoRecorded: ((URL) -> Void)? = nil,
        onPhotoCaptured: ((UIImage) -> Void)? = nil,
        onChromeHiddenChange: ((Bool) -> Void)? = nil,
        hostBottomInset: CGFloat = 0,
        hostTopInset: CGFloat = 0,
        toolbarAtTop: Bool = false,
        visibleLensButtonCount: Int = LensButtonSide.right.indices.count,
        visibleLeftLensButtonCount: Int = LensButtonSide.left.indices.count,
        lensButtonSortNames: [String?] = [],
        captureButtonsInToolbar: Bool = false,
        contentTopInset: CGFloat = 0,
        previewOverlay: AnyView? = nil,
        showsSnapAttribution: Bool = true,
        sideControlsAppearance: CameraActionsView.Appearance = .standard
    ) {
        self.cameraController = cameraController
        self.previewAspectRatio = previewAspectRatio
        self.previewMirrored = previewMirrored
        self.rawRecordingPreviewMirrored = rawRecordingPreviewMirrored
        self._chromeHidden = chromeHidden
        self.showsCaptureChrome = showsCaptureChrome
        self.showsLensCarousel = showsLensCarousel
        self.lensCarouselMaximumVisibleItemCount = lensCarouselMaximumVisibleItemCount
        self.showsCameraKitControls = showsCameraKitControls
        self.showsChromeVisibilityButton = showsChromeVisibilityButton
        self.recordingPreviewMode = recordingPreviewMode
        self.lensContextMenuProvider = lensContextMenuProvider
        self.onVideoRecorded = onVideoRecorded
        self.onPhotoCaptured = onPhotoCaptured
        self.onChromeHiddenChange = onChromeHiddenChange
        self.hostBottomInset = hostBottomInset
        self.hostTopInset = hostTopInset
        self.toolbarAtTop = toolbarAtTop
        self.visibleLensButtonCount = visibleLensButtonCount
        self.visibleLeftLensButtonCount = visibleLeftLensButtonCount
        self.lensButtonSortNames = lensButtonSortNames
        self.captureButtonsInToolbar = captureButtonsInToolbar
        self.contentTopInset = contentTopInset
        self.previewOverlay = previewOverlay
        self.showsSnapAttribution = showsSnapAttribution
        self.sideControlsAppearance = sideControlsAppearance
    }

    public var body: some View {
        let captureChromeVisible = showsCaptureChrome && !state.chromeHidden
        let lensCarouselVisible = showsLensCarousel && !state.chromeHidden
        let cameraKitControlsVisible = showsCameraKitControls && !state.chromeHidden

        GeometryReader { proxy in
            let viewportSize = proxy.size
            let metrics = CameraCaptureChromeLayout.metrics(for: viewportSize)
            let controlsBottomInset = max(hostBottomInset, proxy.safeAreaInsets.bottom)
            let footerBottomOffset = controlsBottomInset + metrics.bottomCarouselBottomGap
                + metrics.bottomCarouselHeight + metrics.captureControlsCarouselGap

            ZStack {
                PreviewLayer(
                    state: state,
                    cameraController: cameraController,
                    aspectRatio: previewAspectRatio,
                    mirrored: previewMirrored,
                    rawRecordingPreviewMirrored: rawRecordingPreviewMirrored,
                    recordingPreviewMode: recordingPreviewMode,
                    lensUIClearance: metrics.lensUIControlsClearance
                )
                .edgesIgnoringSafeArea(.all)
                // Host chrome belongs between the preview and the interactive lens controls.
                previewOverlay?.allowsHitTesting(false)
                if cameraKitControlsVisible {
                    CameraInclusiveControlsRepresentable(
                        state: state,
                        cameraController: cameraController,
                        metrics: metrics,
                        hostBottomInset: hostBottomInset,
                        hostTopInset: hostTopInset,
                        toolbarAtTop: toolbarAtTop,
                        visibleLensButtonCount: visibleLensButtonCount,
                        visibleLeftLensButtonCount: visibleLeftLensButtonCount,
                        lensButtonSortNames: lensButtonSortNames,
                        captureButtonsInToolbar: captureButtonsInToolbar,
                        showsCaptureControls: captureChromeVisible,
                        onVideoRecorded: onVideoRecorded,
                        onPhotoCaptured: onPhotoCaptured,
                        sideControlsAppearance: sideControlsAppearance
                    )
                    .frame(width: viewportSize.width, height: viewportSize.height)
                    .edgesIgnoringSafeArea(.all)
                    .transition(.opacity)
                }
                if captureChromeVisible || cameraKitControlsVisible {
                    VStack {
                        LensHeader(lensName: state.activeLensDisplayName)
                            .padding(.top, max(contentTopInset, proxy.safeAreaInsets.top) + metrics.lensLabelTopInset)
                        if captureChromeVisible && lensCarouselVisible {
                            MessageView(
                                lensName: state.activeLensDisplayName,
                                lensID: state.activeLensDisplayID,
                                showing: state.showingMessage
                            )
                        }
                        Spacer()
                    }
                    .edgesIgnoringSafeArea(.top)
                    .transition(.opacity)
                }
                if captureChromeVisible {
                    if toolbarAtTop {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: hostTopInset + 4 * metrics.scale)
                            MediaPickerView(provider: cameraController.lensMediaProvider)
                            Spacer(minLength: 0)
                        }
                        .edgesIgnoringSafeArea(.all)
                    }
                    // Keep the capture row independent of the media picker's reserved height.
                    VStack(spacing: 0) {
                        if toolbarAtTop {
                            Color.clear.frame(height: hostTopInset + metrics.bottomCarouselBottomGap + metrics.bottomCarouselHeight + metrics.captureControlsCarouselGap)
                        }
                        if !toolbarAtTop { Spacer(minLength: 0) }
                        if !toolbarAtTop {
                            MediaPickerView(provider: cameraController.lensMediaProvider)
                        }
                        if !captureButtonsInToolbar {
                        LensFooter(
                            state: state,
                            cameraController: cameraController,
                            onVideoRecorded: onVideoRecorded,
                            onPhotoCaptured: onPhotoCaptured,
                            metrics: metrics,
                            showingSnapAttribution: showsSnapAttribution && state.showingSnapAttribution
                        )
                        }
                        if !toolbarAtTop { Color.clear.frame(height: footerBottomOffset) }
                        if toolbarAtTop { Spacer(minLength: 0) }
                    }
                    .frame(width: viewportSize.width)
                    .edgesIgnoringSafeArea(.bottom)
                    .transition(.opacity)
                }
                if lensCarouselVisible {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        CarouselView(
                            availableLenses: $state.lenses,
                            selectedLens: $state.selectedLens,
                            orientation: .horizontal,
                            maximumVisibleItemCount: lensCarouselMaximumVisibleItemCount,
                            cameraController: cameraController,
                            lensContextMenuProvider: lensContextMenuProvider
                        )
                        .frame(maxWidth: metrics.bottomCarouselMaximumWidth)
                        .frame(height: metrics.bottomCarouselHeight)
                        Color.clear.frame(height: controlsBottomInset + metrics.bottomCarouselBottomGap)
                    }
                    .frame(width: viewportSize.width)
                    .edgesIgnoringSafeArea(.bottom)
                    .transition(.opacity)
                }
                if captureChromeVisible {
                    HintView(hint: state.hint)
                        .transition(.opacity)
                }
                if state.loading && captureChromeVisible {
                    ProgressView()
                        .transition(.opacity)
                }
                if showsChromeVisibilityButton {
                    ChromeVisibilityButton(hidden: $state.chromeHidden)
                }
            }
            .frame(width: viewportSize.width, height: viewportSize.height)
        }
        .onAppear {
            state.chromeHidden = chromeHidden
            state.configureIfNeeded(
                cameraController: cameraController,
                onChromeHiddenChange: onChromeHiddenChange
            )
        }
        .onChange(of: chromeHidden) { hidden in
            guard state.chromeHidden != hidden else { return }
            state.chromeHidden = hidden
        }
        .onChange(of: state.chromeHidden) { hidden in
            if chromeHidden != hidden {
                chromeHidden = hidden
            }
            onChromeHiddenChange?(hidden)
        }
        .onDisappear(perform: state.tearDown)
        .sheet(item: $state.captured, onDismiss: cameraController.reapplyCurrentLens) { item in
            switch item {
            case let .photo(image):
                ImagePreviewView(image: image, snapchatDelegate: cameraController.snapchatDelegate)
                    .edgesIgnoringSafeArea(.bottom)
            case let .video(url):
                VideoPreviewView(video: url, snapchatDelegate: cameraController.snapchatDelegate)
                    .edgesIgnoringSafeArea(.bottom)
            }
        }
    }
}

@available(iOS 14.0, *)
private struct PreviewLayer: View {
    @ObservedObject var state: CameraViewState
    let cameraController: CameraController
    let aspectRatio: CameraPreviewAspectRatio
    let mirrored: Bool
    let rawRecordingPreviewMirrored: Bool
    let recordingPreviewMode: RecordingPreviewMode
    let lensUIClearance: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let previewSize = fittedPreviewSize(in: proxy.size, aspectRatio: aspectRatio.widthToHeight)
            let previewBottom = (proxy.size.height + previewSize.height) / 2
            // Kept while chrome is hidden too, so Lens UI doesn't jump when controls hide.
            let lensUIBottomInset = state.lensControlsTop.map {
                max(0, previewBottom - ($0 - lensUIClearance))
            } ?? 0
            let presentation = RecordingPreviewPresentation.resolve(
                mode: recordingPreviewMode,
                isRecording: state.recording
            )
            ZStack {
                if presentation.showsRawCamera {
                    RawCameraPreviewRepresentable(
                        captureSession: cameraController.captureSession,
                        mirrored: rawRecordingPreviewMirrored
                    )
                        .frame(width: previewSize.width, height: previewSize.height)
                }
                PreviewView(
                    cameraKit: cameraController.cameraKit,
                    bottomSafeAreaInset: lensUIBottomInset,
                    topSafeAreaInset: max(0, state.lensControlsBottom + lensUIClearance - (proxy.size.height - previewSize.height) / 2),
                    outputEnabled: presentation.attachesLensOutput
                )
                    .frame(width: previewSize.width, height: previewSize.height)
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                    .opacity(presentation.attachesLensOutput ? 1 : 0)
                    .onTapGesture(count: 2, perform: cameraController.flipCamera)
                    .gesture(
                        MagnificationGesture(minimumScaleDelta: 0)
                            .onChanged(cameraController.zoomExistingLevel(by:))
                            .onEnded { _ in
                                cameraController.finalizeZoom()
                            })
                    .allowsHitTesting(presentation.attachesLensOutput)
                CameraRingLightEffectLayer(state: state)
                AspectRatioMatte(availableSize: proxy.size, aspectRatio: aspectRatio.widthToHeight)
                    .allowsHitTesting(false)
            }
        }
        .background(Color.black)
    }

    private func fittedPreviewSize(in availableSize: CGSize, aspectRatio: CGFloat?) -> CGSize {
        guard
            let aspectRatio,
            aspectRatio.isFinite,
            aspectRatio > 0,
            availableSize.width > 0,
            availableSize.height > 0
        else {
            return availableSize
        }

        let availableRatio = availableSize.width / availableSize.height
        if availableRatio > aspectRatio {
            return CGSize(width: availableSize.height * aspectRatio, height: availableSize.height)
        }
        return CGSize(width: availableSize.width, height: availableSize.width / aspectRatio)
    }
}

@available(iOS 14.0, *)
struct CameraRingLightEffectLayer: View {
    @ObservedObject var state: CameraViewState

    var body: some View {
        ZStack {
            RingLightRepresentable(state: state)
                .allowsHitTesting(false)
                .opacity(state.showingRingLight ? 1 : 0)
            RingLightStroke(color: Color(state.ringLightColor))
                .allowsHitTesting(false)
                .opacity(state.showingRingLight ? min(1, max(0.42, state.ringLightIntensity + 0.28)) : 0)
        }
    }
}

@available(iOS 14.0, *)
private struct AspectRatioMatte: View {
    let availableSize: CGSize
    let aspectRatio: CGFloat?

    var body: some View {
        ZStack {
            if let frame = matteFrame {
                Color.black
                    .frame(width: availableSize.width, height: topBarHeight(for: frame))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                Color.black
                    .frame(width: availableSize.width, height: topBarHeight(for: frame))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                Color.black
                    .frame(width: sideBarWidth(for: frame), height: availableSize.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                Color.black
                    .frame(width: sideBarWidth(for: frame), height: availableSize.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
        }
    }

    private var matteFrame: CGSize? {
        guard let aspectRatio, aspectRatio > 0, availableSize.width > 0, availableSize.height > 0 else {
            return nil
        }

        let availableRatio = availableSize.width / availableSize.height
        if availableRatio > aspectRatio {
            let height = availableSize.height
            return CGSize(width: height * aspectRatio, height: height)
        } else {
            let width = availableSize.width
            return CGSize(width: width, height: width / aspectRatio)
        }
    }

    private func topBarHeight(for frame: CGSize) -> CGFloat {
        max(0, (availableSize.height - frame.height) / 2)
    }

    private func sideBarWidth(for frame: CGSize) -> CGFloat {
        max(0, (availableSize.width - frame.width) / 2)
    }
}

@available(iOS 14.0, *)
private struct RingLightStroke: View {
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(color, lineWidth: ringWidth(for: proxy.size))
                .shadow(color: color.opacity(0.55), radius: 18)
                .padding(2)
        }
    }

    private func ringWidth(for size: CGSize) -> CGFloat {
        max(10, min(22, min(size.width, size.height) * 0.028))
    }
}

@available(iOS 14.0, *)
private struct ChromeVisibilityButton: View {
    @Binding var hidden: Bool

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Button(action: { hidden.toggle() }) {
                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(hidden ? 0.46 : 0.36))
                        .clipShape(Circle())
                        .opacity(hidden ? 0.86 : 0.9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hidden ? "Show camera controls" : "Hide camera controls")
                .padding(.leading, 14)
                .padding(.bottom, 16)
                Spacer()
            }
        }
    }
}

@available(iOS 14.0, *)
private struct RingLightRepresentable: UIViewRepresentable {
    @ObservedObject var state: CameraViewState

    func makeUIView(context: Context) -> LayoutAwareRingLightContainerView {
        let view = LayoutAwareRingLightContainerView()
        view.apply(intensity: state.ringLightIntensity, color: state.ringLightColor, animated: false)
        return view
    }

    func updateUIView(_ uiView: LayoutAwareRingLightContainerView, context: Context) {
        uiView.apply(intensity: state.ringLightIntensity, color: state.ringLightColor, animated: true)
    }
}

private final class LayoutAwareRingLightContainerView: UIView {
    private let ringLightView = RingLightView()
    private var currentIntensity: CGFloat = 0.2
    private var currentColor: UIColor = .white

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func apply(intensity: CGFloat, color: UIColor, animated: Bool) {
        currentIntensity = intensity
        currentColor = color
        ringLightView.changeColor(to: color)
        setNeedsLayout()
        layoutIfNeeded()
        ringLightView.ringLightGradient.updateIntensity(to: intensity, animated: animated && bounds != .zero)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ringLightView.changeColor(to: currentColor)
        ringLightView.ringLightGradient.updateIntensity(to: currentIntensity, animated: false)
    }

    private func setup() {
        isUserInteractionEnabled = false
        ringLightView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(ringLightView)
        NSLayoutConstraint.activate([
            ringLightView.leadingAnchor.constraint(equalTo: leadingAnchor),
            ringLightView.trailingAnchor.constraint(equalTo: trailingAnchor),
            ringLightView.topAnchor.constraint(equalTo: topAnchor),
            ringLightView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
}

private struct SnapAttributionRepresentable: UIViewRepresentable {
    let metrics: CameraCaptureChromeLayout.Metrics

    func makeUIView(context: Context) -> SnapAttributionView {
        let view = SnapAttributionView()
        view.isUserInteractionEnabled = false
        view.apply(metrics: metrics)
        return view
    }

    func updateUIView(_ uiView: SnapAttributionView, context: Context) {
        uiView.apply(metrics: metrics)
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SnapAttributionView, context: Context) -> CGSize? {
        uiView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    }
}

@available(iOS 14.0, *)
private struct CameraInclusiveControlsRepresentable: UIViewRepresentable {
    @ObservedObject var state: CameraViewState
    let cameraController: CameraController
    let metrics: CameraCaptureChromeLayout.Metrics
    let hostBottomInset: CGFloat
    let hostTopInset: CGFloat
    let toolbarAtTop: Bool
    let visibleLensButtonCount: Int
    let visibleLeftLensButtonCount: Int
    let lensButtonSortNames: [String?]
    let captureButtonsInToolbar: Bool
    let showsCaptureControls: Bool
    let onVideoRecorded: ((URL) -> Void)?
    let onPhotoCaptured: ((UIImage) -> Void)?
    let sideControlsAppearance: CameraActionsView.Appearance

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state, cameraController: cameraController)
    }

    func makeUIView(context: Context) -> InclusiveCameraControlsView {
        let view = InclusiveCameraControlsView()
        context.coordinator.controlsView = view
        view.configure(cameraController: cameraController, coordinator: context.coordinator)
        view.onControlsBottomChange = { [weak state] bottom in
            guard state?.lensControlsBottom != bottom else { return }
            DispatchQueue.main.async { state?.lensControlsBottom = bottom }
        }
        view.onControlsTopChange = { [weak state] top in
            DispatchQueue.main.async { state?.lensControlsTop = top }
        }
        view.apply(metrics: metrics, hostBottomInset: hostBottomInset, hostTopInset: hostTopInset, toolbarAtTop: toolbarAtTop)
        updateCaptureControls(in: view, coordinator: context.coordinator)
        view.cameraActionsView.visibleLensButtonCount = visibleLensButtonCount
        view.cameraActionsView.visibleLeftLensButtonCount = visibleLeftLensButtonCount
        view.cameraActionsView.lensButtonSortNames = lensButtonSortNames
        view.cameraActionsView.appearance = sideControlsAppearance
        view.updateAdjustmentAvailability(
            tone: state.toneMapAvailable || cameraController.isToneMapAdjustmentAvailable,
            portrait: state.portraitAvailable || cameraController.isPortraitAdjustmentAvailable,
            retouch: state.retouchAvailable || cameraController.isRetouchAvailable,
            noseAdjustments: state.noseAdjustmentsAvailable || cameraController.isNoseAdjustmentsAvailable,
            highDefinition: cameraController.supportsHighDefinitionLensRendering
        )
        return view
    }

    func updateUIView(_ uiView: InclusiveCameraControlsView, context: Context) {
        uiView.apply(metrics: metrics, hostBottomInset: hostBottomInset, hostTopInset: hostTopInset, toolbarAtTop: toolbarAtTop)
        updateCaptureControls(in: uiView, coordinator: context.coordinator)
        uiView.cameraActionsView.visibleLensButtonCount = visibleLensButtonCount
        uiView.cameraActionsView.visibleLeftLensButtonCount = visibleLeftLensButtonCount
        uiView.cameraActionsView.lensButtonSortNames = lensButtonSortNames
        uiView.cameraActionsView.appearance = sideControlsAppearance
        uiView.updateAdjustmentAvailability(
            tone: state.toneMapAvailable || cameraController.isToneMapAdjustmentAvailable,
            portrait: state.portraitAvailable || cameraController.isPortraitAdjustmentAvailable,
            retouch: state.retouchAvailable || cameraController.isRetouchAvailable,
            noseAdjustments: state.noseAdjustmentsAvailable || cameraController.isNoseAdjustmentsAvailable,
            highDefinition: cameraController.supportsHighDefinitionLensRendering
        )
        uiView.updateFlashToggle(for: cameraController.cameraPosition)
        uiView.syncControlState(with: cameraController)
    }

    private func updateCaptureControls(in view: InclusiveCameraControlsView, coordinator: Coordinator) {
        for isPhoto in [true, false] {
            let footer = LensFooter(
                state: state, cameraController: cameraController,
                onVideoRecorded: onVideoRecorded, onPhotoCaptured: onPhotoCaptured,
                metrics: metrics, showingSnapAttribution: false, photoOnly: isPhoto
            )
            let host: UIHostingController<LensFooter>
            if let existing = coordinator.captureHosts[isPhoto] {
                host = existing
                host.rootView = footer
            } else {
                host = UIHostingController(rootView: footer)
                host.view.backgroundColor = .clear
                host.view.translatesAutoresizingMaskIntoConstraints = false
                let height = host.view.heightAnchor.constraint(equalToConstant: 56 * metrics.scale)
                height.priority = .init(999)
                height.isActive = true
                let width = host.view.widthAnchor.constraint(equalToConstant: 40 * metrics.scale)
                width.isActive = true
                coordinator.captureWidths[isPhoto] = width
                coordinator.captureHeights[isPhoto] = height
                coordinator.captureHosts[isPhoto] = host
            }
            let stack = isPhoto ? view.cameraActionsView.buttonStackView : view.cameraActionsView.lensButtonStackView
            // Keep the numbered lens group first, including with docked capture buttons.
            let topIndex = 1
            let isAtCorrectEnd = toolbarAtTop ? stack.arrangedSubviews.dropFirst(topIndex).first === host.view : stack.arrangedSubviews.last === host.view
            if !isAtCorrectEnd {
                stack.removeArrangedSubview(host.view)
                host.view.removeFromSuperview()
                stack.insertArrangedSubview(host.view, at: toolbarAtTop ? topIndex : stack.arrangedSubviews.count)
            }
            coordinator.captureWidths[isPhoto]?.constant = 40 * metrics.scale
            coordinator.captureHeights[isPhoto]?.constant = 56 * metrics.scale
            host.view.isHidden = !captureButtonsInToolbar || !showsCaptureControls
        }
    }

    final class Coordinator: NSObject, FlashControlViewDelegate, AdjustmentControlViewDelegate {
        var captureHosts: [Bool: UIHostingController<LensFooter>] = [:]
        var captureWidths: [Bool: NSLayoutConstraint] = [:]
        var captureHeights: [Bool: NSLayoutConstraint] = [:]
        let state: CameraViewState
        let cameraController: CameraController
        weak var controlsView: InclusiveCameraControlsView?

        init(state: CameraViewState, cameraController: CameraController) {
            self.state = state
            self.cameraController = cameraController
        }

        /// Shows `text` in the camera's hint area for a moment.
        func showTransientHint(_ text: String) {
            state.hint = text
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak state] in
                if state?.hint == text { state?.hint = nil }
            }
        }

        @objc
        func flipCamera() {
            cameraController.flipCamera()
            controlsView?.updateFlashToggle(for: cameraController.cameraPosition)
        }

        func flashControlView(_ view: FlashControlView, selectedRingLightColor color: UIColor) {
            cameraController.setRingLightColor(color)
        }

        func flashControlView(_ view: FlashControlView, updatedRingLightValue value: Float) {
            cameraController.setRingLightIntensity(CGFloat(value))
        }

        func flashControlView(_ view: FlashControlView, updatedFlashMode flashMode: CameraController.FlashMode) {
            cameraController.flashState = .on(flashMode)
            switch flashMode {
            case .ring:
                state.showingRingLight = true
                if state.ringLightIntensity == 0 {
                    state.ringLightIntensity = CGFloat(view.ringLightIntensityValue)
                }
            case .standard:
                state.showingRingLight = false
            }
        }

        func adjustmentControlView(_ control: AdjustmentControlView, sliderValueChanged value: Double) {
            cameraController.adjustmentControlView(control, sliderValueChanged: value)
        }
    }
}

@available(iOS 14.0, *)
private final class InclusiveCameraControlsView: UIView {
    let cameraActionsView = CameraActionsView()
    private var cameraActionsBottomConstraint: NSLayoutConstraint?
    private var cameraActionsTopConstraint: NSLayoutConstraint?
    private var toolbarAtTop = false
    private var hostTopInset: CGFloat = 0
    private var controlSpacingConstraints: [NSLayoutConstraint] = []
    private var metrics = CameraCaptureChromeLayout.metrics(for: CameraCaptureChromeLayout.iPhone16ProViewport)
    private var hostBottomInset: CGFloat = 0
    private var reportedControlsTop: CGFloat?
    /// Reports the top of the bottom controls (side stacks or the capture row and carousel, whichever is higher).
    var onControlsTopChange: ((CGFloat) -> Void)?
    var onControlsBottomChange: ((CGFloat) -> Void)?
    let flashControlView = FlashControlView()
    let flashControlDismissalHint = UILabel.controlDismissalHint()
    let toneMapControlView: AdjustmentControlView = {
        let view = AdjustmentControlView()
        let variant = AdjustmentControlView.Variant.tone
        view.tag = variant.rawValue
        view.primaryLabel.text = variant.label
        view.accessibilityIdentifier = CameraElements.toneMapControl.id
        view.accessibilityLabel = CameraKitLocalizedString(key: "camera_kit_tone_map_control", comment: "")
        return view
    }()
    let toneMapControlDismissalHint = UILabel.controlDismissalHint()
    let portraitControlView: AdjustmentControlView = {
        let view = AdjustmentControlView()
        let variant = AdjustmentControlView.Variant.portrait
        view.tag = variant.rawValue
        view.primaryLabel.text = variant.label
        view.accessibilityIdentifier = CameraElements.portraitControl.id
        view.accessibilityLabel = CameraKitLocalizedString(key: "camera_kit_portrait_control", comment: "")
        return view
    }()
    let portraitControlDismissalHint = UILabel.controlDismissalHint()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func apply(metrics: CameraCaptureChromeLayout.Metrics, hostBottomInset: CGFloat, hostTopInset: CGFloat, toolbarAtTop: Bool) {
        self.metrics = metrics
        self.hostBottomInset = hostBottomInset
        self.hostTopInset = hostTopInset
        self.toolbarAtTop = toolbarAtTop
        cameraActionsView.toolbarAtTop = toolbarAtTop
        cameraActionsTopConstraint?.constant = max(hostTopInset, safeAreaInsets.top)
        cameraActionsBottomConstraint?.constant = -max(hostBottomInset, safeAreaInsets.bottom)
        controlSpacingConstraints.forEach { $0.constant = 8 * metrics.scale }
        cameraActionsView.apply(scale: metrics.scale)
        setNeedsLayout()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        cameraActionsTopConstraint?.constant = max(hostTopInset, safeAreaInsets.top)
        cameraActionsBottomConstraint?.constant = -max(hostBottomInset, safeAreaInsets.bottom)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cameraActionsView.layoutIfNeeded()
        // Same rule as the UIKit camera: Lens UI ends at the topmost bottom control.
        let controlsBottom = bounds.maxY - max(hostBottomInset, safeAreaInsets.bottom)
        let footerTop = controlsBottom - metrics.bottomCarouselBottomGap - metrics.bottomCarouselHeight
            - metrics.captureControlsCarouselGap - metrics.captureControlsHeight
        let stackTops = [cameraActionsView.buttonStackView, cameraActionsView.lensButtonStackView]
            .filter { !$0.isHidden && $0.frame.height > 0 }
            .map { convert($0.bounds, from: $0).minY }
        let top = toolbarAtTop
            ? controlsBottom - metrics.bottomCarouselBottomGap - metrics.bottomCarouselHeight
            : (stackTops + [footerTop]).min() ?? footerTop
        let bottom = toolbarAtTop ? [cameraActionsView.buttonStackView, cameraActionsView.lensButtonStackView]
            .map { convert($0.bounds, from: $0).maxY }.max() ?? hostTopInset : 0
        onControlsBottomChange?(bottom)
        guard top.isFinite, reportedControlsTop.map({ abs($0 - top) > 0.5 }) ?? true else { return }
        reportedControlsTop = top
        onControlsTopChange?(top)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        for subview in subviews.reversed() {
            let convertedPoint = subview.convert(point, from: self)
            if let hitView = subview.hitTest(convertedPoint, with: event) {
                return hitView
            }
        }
        return nil
    }

    func configure(cameraController: CameraController, coordinator: CameraInclusiveControlsRepresentable.Coordinator) {
        cameraActionsView.flipCameraButton.addTarget(coordinator, action: #selector(coordinator.flipCamera), for: .touchUpInside)

        flashControlView.delegate = coordinator
        toneMapControlView.delegate = coordinator
        portraitControlView.delegate = coordinator

        cameraActionsView.flashActionView.enableAction = { [weak cameraController] in
            cameraController?.enableFlash()
        }
        cameraActionsView.flashActionView.disableAction = { [weak cameraController] in
            cameraController?.disableFlash()
        }

        cameraActionsView.toneMapActionView.enableAction = { [weak self, weak cameraController] in
            guard let amount = cameraController?.enableToneMapAdjustment() else { return }
            self?.toneMapControlView.intensityValue = amount
        }
        cameraActionsView.toneMapActionView.disableAction = { [weak cameraController] in
            cameraController?.disableToneMapAdjustment()
        }

        cameraActionsView.portraitActionView.enableAction = { [weak self, weak cameraController] in
            guard let blur = cameraController?.enablePortraitAdjustment() else { return }
            self?.portraitControlView.intensityValue = blur
        }
        cameraActionsView.portraitActionView.disableAction = { [weak cameraController] in
            cameraController?.disablePortraitAdjustment()
        }

        cameraActionsView.highDefinitionActionView.enableAction = { [weak cameraController] in
            cameraController?.setHighDefinitionModeEnabled(true)
        }
        cameraActionsView.highDefinitionActionView.disableAction = { [weak cameraController] in
            cameraController?.setHighDefinitionModeEnabled(false)
        }

        cameraActionsView.retouchActionView.enableAction = { [weak cameraController] in
            cameraController?.setRetouchEnabled(true)
        }
        cameraActionsView.retouchActionView.disableAction = { [weak cameraController] in
            cameraController?.setRetouchEnabled(false)
        }

        cameraActionsView.noseAdjustmentsActionView.enableAction = { [weak cameraController] in
            cameraController?.showNoseAdjustmentControls(reapply: false)
            cameraController?.setNoseAdjustmentsEnabled(true)
        }
        cameraActionsView.noseAdjustmentsActionView.disableAction = { [weak cameraController] in
            cameraController?.setNoseAdjustmentsEnabled(false)
        }
        cameraActionsView.noseAdjustmentsActionView.toggleActionSettingsVisibility = { [weak cameraController] in
            cameraController?.showNoseAdjustmentControls()
        }
        cameraActionsView.connectLensButtons(to: cameraController) { [weak coordinator] hint in
            coordinator?.showTransientHint(hint)
        }

        configureControlVisibilityCallbacks()
        updateFlashToggle(for: cameraController.cameraPosition)
        syncControlState(with: cameraController)
    }

    func syncControlState(with cameraController: CameraController) {
        flashControlView.ringLightIntensityValue = Float(cameraController.ringLightIntensity)
        flashControlView.ringLightColorSelectionView.selectColor(cameraController.ringLightColor)
        cameraActionsView.flashActionView.toggleButton.isSelected = cameraController.flashState != .off
        cameraActionsView.highDefinitionActionView.toggleButton.isSelected =
            cameraController.isHighDefinitionModeEnabled
        cameraActionsView.retouchActionView.toggleButton.isSelected = cameraController.isRetouchEnabled
        let retouchAction = cameraActionsView.retouchActionView
        retouchAction.updateRetouchVariantMenu(
            variants: cameraController.availableRetouchLensVariants,
            selected: cameraController.selectedRetouchLensVariant
        ) { [weak cameraController] variant in
            cameraController?.setRetouchLensVariant(variant)
        }
        if cameraController.isRetouchEnabled, retouchAction.configurable {
            retouchAction.expand()
        } else {
            retouchAction.collapse()
        }
        let noseAdjustmentsAction = cameraActionsView.noseAdjustmentsActionView
        noseAdjustmentsAction.toggleButton.isSelected = cameraController.isNoseAdjustmentsEnabled
        if cameraController.isNoseAdjustmentsEnabled, noseAdjustmentsAction.configurable {
            noseAdjustmentsAction.expand()
        } else {
            noseAdjustmentsAction.collapse()
        }
        cameraActionsView.syncLensButtons(with: cameraController)
        syncAdjustment(
            cameraActionsView.toneMapActionView,
            control: toneMapControlView,
            amount: cameraController.toneMapAdjustmentAmount
        )
        syncAdjustment(
            cameraActionsView.portraitActionView,
            control: portraitControlView,
            amount: cameraController.portraitAdjustmentBlur
        )
    }

    private func syncAdjustment(
        _ action: CameraConfigurableActionView,
        control: AdjustmentControlView,
        amount: Double
    ) {
        action.toggleButton.isSelected = amount > 0
        control.intensityValue = Float(amount)
        if amount > 0, action.configurable {
            action.expand()
        } else {
            action.collapse()
            control.isHidden = true
        }
    }

    func updateAdjustmentAvailability(
        tone: Bool,
        portrait: Bool,
        retouch: Bool,
        noseAdjustments: Bool,
        highDefinition: Bool
    ) {
        cameraActionsView.toneMapActionView.isHidden = !tone
        cameraActionsView.portraitActionView.isHidden = !portrait
        cameraActionsView.retouchActionView.isHidden = !retouch
        cameraActionsView.noseAdjustmentsActionView.isHidden = !noseAdjustments
        cameraActionsView.highDefinitionActionView.isHidden = !highDefinition
        if !tone {
            toneMapControlView.isHidden = true
            toneMapControlDismissalHint.isHidden = true
        }
        if !portrait {
            portraitControlView.isHidden = true
            portraitControlDismissalHint.isHidden = true
        }
    }

    func updateFlashToggle(for position: AVCaptureDevice.Position) {
        switch position {
        case .front:
            cameraActionsView.setupFlashToggleButtonForFront()
            cameraActionsView.flipCameraButton.accessibilityValue = CameraElements.CameraFlip.front
        case .back:
            cameraActionsView.setupFlashToggleButtonForBack()
            cameraActionsView.flipCameraButton.accessibilityValue = CameraElements.CameraFlip.back
        default:
            break
        }
    }

    private func setup() {
        backgroundColor = .clear
        [cameraActionsView, flashControlView, flashControlDismissalHint, toneMapControlView,
         toneMapControlDismissalHint, portraitControlView, portraitControlDismissalHint].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }

        flashControlView.accessibilityIdentifier = CameraElements.flashControl.id
        flashControlView.accessibilityLabel = CameraKitLocalizedString(key: "camera_kit_flash_control", comment: "")
        flashControlDismissalHint.accessibilityIdentifier = CameraElements.flashControlDismissalHint.id
        toneMapControlDismissalHint.accessibilityIdentifier = CameraElements.toneMapControlDismissalHint.id
        portraitControlDismissalHint.accessibilityIdentifier = CameraElements.portraitControlDismissalHint.id

        hideAllControls()

        let bottomConstraint = cameraActionsView.bottomAnchor.constraint(equalTo: bottomAnchor)
        // Popups open beside their buttons on the leading stack and grow upward; hints sit above them.
        let flashSpacingConstraint = flashControlView.leadingAnchor.constraint(
            equalTo: cameraActionsView.flashActionView.toggleButton.trailingAnchor,
            constant: 8
        )
        let toneSpacingConstraint = toneMapControlView.leadingAnchor.constraint(
            equalTo: cameraActionsView.toneMapActionView.toggleButton.trailingAnchor,
            constant: 8
        )
        let portraitSpacingConstraint = portraitControlView.leadingAnchor.constraint(
            equalTo: cameraActionsView.portraitActionView.toggleButton.trailingAnchor,
            constant: 8
        )
        cameraActionsBottomConstraint = bottomConstraint
        let topConstraint = cameraActionsView.topAnchor.constraint(equalTo: topAnchor)
        cameraActionsTopConstraint = topConstraint
        controlSpacingConstraints = [flashSpacingConstraint, toneSpacingConstraint, portraitSpacingConstraint]

        NSLayoutConstraint.activate([
            cameraActionsView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            cameraActionsView.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            topConstraint,
            bottomConstraint,

            flashSpacingConstraint,
            flashControlView.bottomAnchor.constraint(equalTo: cameraActionsView.flashActionView.toggleButton.bottomAnchor),
            flashControlDismissalHint.leadingAnchor.constraint(equalTo: flashControlView.leadingAnchor),
            flashControlDismissalHint.trailingAnchor.constraint(equalTo: flashControlView.trailingAnchor),
            flashControlDismissalHint.bottomAnchor.constraint(equalTo: flashControlView.topAnchor),

            toneSpacingConstraint,
            toneMapControlView.bottomAnchor.constraint(equalTo: cameraActionsView.toneMapActionView.toggleButton.bottomAnchor),
            toneMapControlDismissalHint.leadingAnchor.constraint(equalTo: toneMapControlView.leadingAnchor),
            toneMapControlDismissalHint.trailingAnchor.constraint(equalTo: toneMapControlView.trailingAnchor),
            toneMapControlDismissalHint.bottomAnchor.constraint(equalTo: toneMapControlView.topAnchor),

            portraitSpacingConstraint,
            portraitControlView.bottomAnchor.constraint(equalTo: cameraActionsView.portraitActionView.toggleButton.bottomAnchor),
            portraitControlDismissalHint.leadingAnchor.constraint(equalTo: portraitControlView.leadingAnchor),
            portraitControlDismissalHint.trailingAnchor.constraint(equalTo: portraitControlView.trailingAnchor),
            portraitControlDismissalHint.bottomAnchor.constraint(equalTo: portraitControlView.topAnchor),
        ])
    }

    private func configureControlVisibilityCallbacks() {
        cameraActionsView.flashActionView.showActionSettings = { [weak self] in
            self?.show(control: self?.flashControlView, hint: self?.flashControlDismissalHint)
        }
        cameraActionsView.flashActionView.hideActionSettings = { [weak self] in
            self?.hide(control: self?.flashControlView, hint: self?.flashControlDismissalHint)
        }
        cameraActionsView.flashActionView.toggleActionSettingsVisibility = { [weak self] in
            self?.toggle(control: self?.flashControlView, hint: self?.flashControlDismissalHint)
        }

        cameraActionsView.toneMapActionView.showActionSettings = { [weak self] in
            self?.show(control: self?.toneMapControlView, hint: self?.toneMapControlDismissalHint)
        }
        cameraActionsView.toneMapActionView.hideActionSettings = { [weak self] in
            self?.hide(control: self?.toneMapControlView, hint: self?.toneMapControlDismissalHint)
        }
        cameraActionsView.toneMapActionView.toggleActionSettingsVisibility = { [weak self] in
            self?.toggle(control: self?.toneMapControlView, hint: self?.toneMapControlDismissalHint)
        }

        cameraActionsView.portraitActionView.showActionSettings = { [weak self] in
            self?.show(control: self?.portraitControlView, hint: self?.portraitControlDismissalHint)
        }
        cameraActionsView.portraitActionView.hideActionSettings = { [weak self] in
            self?.hide(control: self?.portraitControlView, hint: self?.portraitControlDismissalHint)
        }
        cameraActionsView.portraitActionView.toggleActionSettingsVisibility = { [weak self] in
            self?.toggle(control: self?.portraitControlView, hint: self?.portraitControlDismissalHint)
        }
    }

    private func show(control: UIView?, hint: UIView?) {
        hideAllControls()
        control?.isHidden = false
        hint?.isHidden = false
    }

    private func hide(control: UIView?, hint: UIView?) {
        control?.isHidden = true
        hint?.isHidden = true
    }

    private func toggle(control: UIView?, hint: UIView?) {
        guard let control, let hint else { return }
        let shouldShow = control.isHidden
        hideAllControls()
        control.isHidden = !shouldShow
        hint.isHidden = !shouldShow
    }

    private func hideAllControls() {
        [flashControlView, flashControlDismissalHint, toneMapControlView,
         toneMapControlDismissalHint, portraitControlView, portraitControlDismissalHint].forEach {
            $0.isHidden = true
        }
    }
}

/// Header showing the Lens name when it changes, then fading out like video-player overlay controls.
@available(iOS 14.0, *)
struct LensHeader: View {
    let lensName: String

    @State private var visible = false
    @State private var showGeneration = 0

    var body: some View {
        Text(lensName)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .center)
            .font(.headline)
            .foregroundColor(.white)
            .shadow(color: .black, radius: 2, y: 1)
            .padding(.horizontal, 52)
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(false)
            .onAppear { show(lensName) }
            // The iOS 14 change handler can capture the previous view's lensName.
            .onChange(of: lensName) { newName in show(newName) }
    }

    private func show(_ name: String) {
        showGeneration &+= 1
        let generation = showGeneration
        visible = !name.isEmpty
        guard visible else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + CameraCaptureChromeLayout.lensTitleVisibleDuration) {
            guard generation == showGeneration else { return }
            withAnimation(.easeOut(duration: CameraCaptureChromeLayout.lensTitleFadeDuration)) {
                visible = false
            }
        }
    }
}

@available(iOS 14.0, *)
/// A reference implementation of a footer view, which contains a lens carousel, a camera button, and a close button
struct LensFooter: View {
    /// The state of the camera view.
    @ObservedObject var state: CameraViewState

    /// The camera controller.
    let cameraController: CameraController

    /// Receives completed recordings instead of opening the reference video preview.
    let onVideoRecorded: ((URL) -> Void)?
    let onPhotoCaptured: ((UIImage) -> Void)?

    /// Uniform geometry derived from the iPhone 16 Pro baseline.
    let metrics: CameraCaptureChromeLayout.Metrics

    /// Whether the "Powered by Snap" attribution is shown beside the record button.
    let showingSnapAttribution: Bool
    var photoOnly: Bool? = nil
    private var compact: Bool { photoOnly != nil }

    var body: some View {
        HStack(spacing: metrics.captureControlSpacing) {
            if photoOnly != false {
                Button(action: takePhoto) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: compact ? 15 * metrics.scale : metrics.photoSymbolSize, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(
                            width: compact ? 32 * metrics.scale : metrics.photoButtonDiameter,
                            height: compact ? 32 * metrics.scale : metrics.photoButtonDiameter
                        )
                        .background(Color.black.opacity(0.42))
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(
                                Color.white.opacity(0.9),
                                lineWidth: metrics.captureBorderWidth
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Take photo")
            }
            if photoOnly != true {
                Button(action: toggleRecording) {
                    Circle()
                        .fill(state.recording ? Color.red.opacity(0.72) : Color.red)
                        .frame(
                            width: compact ? 32 * metrics.scale : metrics.videoButtonDiameter,
                            height: compact ? 32 * metrics.scale : metrics.videoButtonDiameter
                        )
                        .overlay(
                            Circle()
                                .stroke(
                                    Color.white.opacity(0.9),
                                    lineWidth: metrics.captureBorderWidth
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 3 * metrics.scale)
                                .fill(Color.white.opacity(state.recording ? 0.95 : 0))
                                .frame(
                                    width: metrics.recordingStopSymbolSize,
                                    height: metrics.recordingStopSymbolSize
                                )
                        )
                }
                .buttonStyle(.plain)
                .disabled(state.recordingFinalizing)
                .opacity(state.recordingFinalizing ? 0.5 : 1)
                .accessibilityLabel(
                    state.recordingFinalizing ? "Finishing recording" : (state.recording ? "Stop recording" : "Start recording")
                )
            }
        }
        .frame(height: compact ? 56 * metrics.scale : metrics.captureControlsHeight)
        .overlay(alignment: .bottomTrailing) {
            if showingSnapAttribution {
                // A zero-width anchor on the row's trailing edge lets the attribution extend
                // to the right of the record button without shifting the centered row.
                SnapAttributionRepresentable(metrics: metrics)
                    .fixedSize()
                    .padding(.leading, metrics.attributionLeadingGap)
                    .frame(width: 0, alignment: .leading)
                    .allowsHitTesting(false)
            }
        }
    }

    private func takePhoto() {
        if let onPhotoCaptured {
            cameraController.takePhoto { image, error in
                guard let image else {
                    print("Photo capture failed: \(String(describing: error))")
                    return
                }
                DispatchQueue.main.async {
                    onPhotoCaptured(image)
                }
            }
            return
        }

        cameraController.takePhoto { image, _ in
            guard let image else { return }
            state.captured = .photo(image: image)
            cameraController.clearLens(willReapply: true)
        }
    }

    private func toggleRecording() {
        if state.recording {
            state.recording = false
            state.recordingFinalizing = true
            cameraController.finishRecording { url, _ in
                DispatchQueue.main.async {
                    state.recordingFinalizing = false
                    guard let url else { return }
                    if let onVideoRecorded {
                        onVideoRecorded(url)
                    } else {
                        state.captured = .video(url: url)
                        cameraController.clearLens(willReapply: true)
                    }
                }
            }
        } else {
            guard !state.recordingFinalizing, cameraController.shouldBeginRecording?() != false else { return }
            state.recording = true
            cameraController.startRecording()
        }
    }
}

/// A reference implementation of a message view, which shows the selected lens name and ID
struct MessageView: View {
    /// The name of the currently selected lens.
    let lensName: String

    /// The ID of the currently selected lens.
    let lensID: String

    /// Whether or not the message view is being displayed.
    let showing: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(lensName)
                    .font(.headline)
                    .foregroundColor(.white)
                Text(lensID)
                    .font(.headline)
                    .foregroundColor(.white)
            }
            .padding()
            .background(Color(white: 0, opacity: 0.65))
            .cornerRadius(4)
            .opacity(showing ? 1 : 0)
            .animation(.easeInOut, value: showing)
            .padding()
            Spacer()
        }
    }
}

@available(iOS 14.0, *)
private struct RawCameraPreviewRepresentable: UIViewRepresentable {
    let captureSession: AVCaptureSession
    let mirrored: Bool

    func makeUIView(context: Context) -> RawCameraPreviewView {
        let view = RawCameraPreviewView()
        view.videoOrientation = .portrait
        view.isVideoMirrored = mirrored
        view.connect(to: captureSession)
        return view
    }

    func updateUIView(_ uiView: RawCameraPreviewView, context: Context) {
        uiView.videoOrientation = .portrait
        uiView.isVideoMirrored = mirrored
        uiView.connect(to: captureSession)
    }

    static func dismantleUIView(_ uiView: RawCameraPreviewView, coordinator: ()) {
        uiView.disconnect()
    }
}

/// A reference implementation of a hint view, which shows hints requested to be displayed by a lens
struct HintView: View {
    /// The hint to be displayed.
    let hint: String?

    var body: some View {
        Text(hint ?? "")
            .font(.system(size: 20))
            .bold()
            .foregroundColor(.white)
            .opacity(hint == nil ? 0 : 1)
    }
}
