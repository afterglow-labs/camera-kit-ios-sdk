//  Copyright Snap Inc. All rights reserved.

import AVFoundation
import AVKit
import SCSDKCameraKit
import UIKit

/// Describes an interface to control app orientation
public protocol AppOrientationDelegate: AnyObject {
    /// Lock app orientation
    /// - Parameter orientation: interface orientation mask to lock orientations to
    func lockOrientation(_ orientation: UIInterfaceOrientationMask)

    /// Unlock orientation
    func unlockOrientation()
}

/// This is the default view controller which handles setting up the camera, lenses, carousel, etc.
open class CameraViewController: UIViewController, CameraControllerUIDelegate {
    // MARK: CameraKit properties

    /// A controller which manages the camera and lenses stack on behalf of the view controller
    public let cameraController: CameraController

    /// App orientation delegate to control app orientation
    public weak var appOrientationDelegate: AppOrientationDelegate?

    /// Receives completed recordings instead of presenting the reference video preview.
    public var onVideoRecorded: ((URL) -> Void)?

    /// Receives captured photos instead of presenting the reference photo preview.
    public var onPhotoCaptured: ((UIImage) -> Void)?

    /// Selects the on-screen video shown while Camera Kit records.
    public var recordingPreviewMode: RecordingPreviewMode = .lens {
        didSet {
            guard oldValue != recordingPreviewMode, isViewLoaded else { return }
            updateRecordingPreview()
        }
    }

    /// Mirrors the direct capture-session preview shown by Raw Camera recording mode.
    public var rawRecordingPreviewMirrored = true {
        didSet {
            guard oldValue != rawRecordingPreviewMirrored, isViewLoaded else { return }
            cameraView.rawCameraPreviewView.isVideoMirrored = rawRecordingPreviewMirrored
        }
    }

    /// Provides native context menus for Lens carousel items.
    public var lensContextMenuProvider: ((Lens) -> UIMenu?)?
    
    private var lastUsedOrientation = UIInterfaceOrientation.portrait

    /// convenience prop to get current interface orientation of application/scene
    fileprivate var applicationInterfaceOrientation: UIInterfaceOrientation {
        viewIfLoaded?.window?.windowScene?.interfaceOrientation
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first(where: { $0.activationState == .foregroundActive })?
                .interfaceOrientation
            ?? .portrait
    }

    /// convenience prop to get current interface orientation mask to lock device from rotation
    fileprivate var currentInterfaceOrientationMask: UIInterfaceOrientationMask {
        switch applicationInterfaceOrientation {
        case .portrait, .unknown: return .portrait
        case .portraitUpsideDown: return .portraitUpsideDown
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        @unknown default:
            return .portrait
        }
    }

    // The backing view
    public let cameraView = CameraView()

    private var recordingActive = false
    private var recordingFinalizing = false
    private var lensPreviewOutputAttached = false

    override open func loadView() {
        view = cameraView
    }

    override open func viewDidLoad() {
        super.viewDidLoad()
        setup()
    }

    override open func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        cameraController.increaseBrightnessIfNecessary()
    }

    override open func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        cameraController.restoreBrightnessIfNecessary()
    }

    // MARK: Init

    /// Returns a camera view controller initialized with a camera controller that is configured with a newly created AVCaptureSession stack
    /// and CameraKit session with the specified configuration and list of group IDs.
    /// - Parameters:
    ///   - repoGroups: List of group IDs to observe.
    ///   - sessionConfig: Config to configure session with application id and api token.
    ///   Pass this in if you wish to dynamically update or overwrite the application id and api token in the application's `Info.plist`.
    public convenience init(repoGroups: [String], sessionConfig: SessionConfig? = nil) {
        // Max size of lens content cache = 150 * 1024 * 1024 = 150MB
        // 150MB to make sure that some lenses that use large assets such as the ones required for
        // 3D body tracking (https://lensstudio.snapchat.com/templates/object/3d-body-tracking) have
        // enough cache space to fit alongside other lenses.
        let lensesConfig = LensesConfig(cacheConfig: CacheConfig(lensContentMaxSize: 150 * 1024 * 1024))
        let cameraKit = Session(
            sessionConfig: sessionConfig,
            lensesConfig: lensesConfig,
            errorHandler: CameraKitLoggingErrorHandler.shared
        )
        let captureSession = AVCaptureSession()
        self.init(cameraKit: cameraKit, captureSession: captureSession, repoGroups: repoGroups)
    }

    /// Convenience init to configure a camera controller with a specified AVCaptureSession stack, CameraKit, and list of group IDs.
    /// - Parameters:
    ///   - cameraKit: camera kit session
    ///   - captureSession: a backing AVCaptureSession to use
    ///   - repoGroups: the group IDs to observe
    public convenience init(cameraKit: CameraKitProtocol, captureSession: AVCaptureSession, repoGroups: [String]) {
        let cameraController = CameraController(cameraKit: cameraKit, captureSession: captureSession)
        cameraController.groupIDs = repoGroups
        self.init(cameraController: cameraController)
    }

    /// Initialize the view controller with a preconfigured camera controller
    /// - Parameter cameraController: the camera controller to use.
    public init(cameraController: CameraController) {
        self.cameraController = cameraController
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        cameraController.cameraKit.adjustments.processor?.removeObserver(self)
        if lensPreviewOutputAttached {
            cameraController.cameraKit.remove(output: cameraView.previewView)
        }
        cameraView.rawCameraPreviewView.disconnect()
        if cameraController.uiDelegate === self {
            cameraController.uiDelegate = nil
        }
    }

    // MARK: Overridable Helper

    /// get message to display in popup view for selected lens
    /// - Parameter lens: selected lens
    open func getMessage(lens: Lens) -> String {
        var text = lens.name ?? lens.id

        if lens.name != nil {
            text.append("\n\(lens.id)")
        }

        return text
    }

    /// Displays a message indicating that a specified lens has been displayed
    /// - Parameter lens: the lens to display info for.
    open func showMessage(lens: Lens) {
        let message = getMessage(lens: lens)
        cameraView.showMessage(text: message, numberOfLines: message.components(separatedBy: "\n").count)
    }

    override public func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        let targetVideoOrientation = videoOrientation(
            from: orientation(from: lastUsedOrientation, transform: coordinator.targetTransform))
        cameraController.cameraKit.videoOrientation = targetVideoOrientation
        cameraView.rawCameraPreviewView.videoOrientation = targetVideoOrientation
        coordinator.animate { _ in } completion: { [self] _ in
            // pre-iOS16 returns 'old' orientation, so we should capture value in completion block
            lastUsedOrientation = applicationInterfaceOrientation
        }
    }

    // MARK: Lenses Setup

    /// Apply a specific lens
    /// - Parameters:
    ///   - lens: selected lens
    open func applyLens(_ lens: Lens) {
        cameraView.activityIndicator.stopAnimating() // stop any loading indicator that may still be going on from previous lens
        cameraController.applyLens(lens) { [weak self] success in
            guard let strongSelf = self else { return }
            if success {
                print("\(lens.name ?? "Unnamed") (\(lens.id)) Applied")

                DispatchQueue.main.async {
                    strongSelf.hideAllHints()
                    if strongSelf.cameraController.pinnedBaseLens == nil {
                        strongSelf.showMessage(lens: lens)
                    } else {
                        let message = strongSelf.cameraController.lensDisplayName
                        strongSelf.cameraView.showMessage(text: message, numberOfLines: 1)
                    }
                    strongSelf.updateLensStackPresentation()
                }
            }
        }
    }

    /// Helper function to clear currently selected lens
    open func clearLens() {
        cameraView.activityIndicator.stopAnimating() // stop any loading indicator that may still be going on from current lens
        cameraController.clearLens(completion: nil)
    }

    // MARK: CameraControllerUIDelegate

    open func cameraController(_ controller: CameraController, updatedLenses lenses: [Lens]) {
        cameraView.carouselView.reloadData()
        let selectedItem = cameraView.carouselView.selectedItem

        if !(selectedItem is EmptyItem) {
            cameraView.carouselView.selectItem(selectedItem)
        }
    }

    open func cameraControllerLensStackDidChange(_ controller: CameraController) {
        updateLensStackPresentation()
    }

    open func cameraControllerRequestedActivityIndicatorShow(_ controller: CameraController) {
        cameraView.activityIndicator.startAnimating()
    }

    open func cameraControllerRequestedActivityIndicatorHide(_ controller: CameraController) {
        cameraView.activityIndicator.stopAnimating()
    }

    open func cameraControllerRequestedRingLightShow(_ controller: CameraController) {
        cameraView.ringLightView.isHidden = false
    }

    open func cameraControllerRequestedRingLightHide(_ controller: CameraController) {
        cameraView.ringLightView.isHidden = true
    }

    open func cameraControllerControlsDidChange(_ controller: CameraController) {
        cameraView.ringLightView.changeColor(to: controller.ringLightColor)
        cameraView.ringLightView.ringLightGradient.updateIntensity(
            to: controller.ringLightIntensity,
            animated: true
        )
        cameraView.flashControlView.ringLightIntensityValue = Float(controller.ringLightIntensity)
        cameraView.flashControlView.ringLightColorSelectionView.selectColor(controller.ringLightColor)

        cameraView.cameraActionsView.flashActionView.toggleButton.isSelected = controller.flashState != .off
        cameraView.cameraActionsView.highDefinitionActionView.toggleButton.isSelected =
            controller.isHighDefinitionModeEnabled
        syncRetouchAction(with: controller)
        syncNoseAdjustmentsAction(with: controller)
        cameraView.cameraActionsView.syncLensButtons(with: controller)
        syncAdjustment(
            cameraView.cameraActionsView.toneMapActionView,
            control: cameraView.toneMapControlView,
            amount: controller.toneMapAdjustmentAmount
        )
        syncAdjustment(
            cameraView.cameraActionsView.portraitActionView,
            control: cameraView.portraitControlView,
            amount: controller.portraitAdjustmentBlur
        )
    }

    open func cameraControllerRequestedFlashControlHide(_ controller: CameraController) {
        cameraView.flashControlView.isHidden = true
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

    open func cameraControllerRequestedSnapAttributionViewShow(_ controller: CameraController) {
        cameraView.snapAttributionView.isHidden = false
    }

    open func cameraControllerRequestedSnapAttributionViewHide(_ controller: CameraController) {
        cameraView.snapAttributionView.isHidden = true
    }

    open func cameraControllerRequestedCameraFlip(_ controller: CameraController) {
        flip(sender: controller)
    }

    open func cameraController(
        _ controller: CameraController, requestedHintDisplay hint: String, for lens: Lens, autohide: Bool
    ) {
        guard cameraController.appliedLenses.contains(where: {
            $0.id == lens.id && $0.groupId == lens.groupId
        }) else { return }

        cameraView.hintLabel.text = hint
        cameraView.hintLabel.layer.removeAllAnimations()
        cameraView.hintLabel.alpha = 0.0

        UIView.animate(
            withDuration: 0.5,
            animations: {
                self.cameraView.hintLabel.alpha = 1.0
            }
        ) { completed in
            guard autohide, completed else { return }
            UIView.animate(
                withDuration: 0.5, delay: 2.0,
                animations: {
                    self.cameraView.hintLabel.alpha = 0.0
                }, completion: nil
            )
        }
    }

    open func cameraController(_ controller: CameraController, requestedHintHideFor lens: Lens) {
        hideAllHints()
    }

    private func hideAllHints() {
        cameraView.hintLabel.layer.removeAllAnimations()
        cameraView.hintLabel.alpha = 0.0
    }
}

// MARK: General Camera Setup

private extension CameraViewController {
    /// Calls the relevant setup methods on the camera controller
    func setup() {
        lastUsedOrientation = applicationInterfaceOrientation
        cameraController.configure(
            orientation: videoOrientation(from: applicationInterfaceOrientation),
            textInputContextProvider: TextInputContextProviderImpl(cameraViewController: self),
            agreementsPresentationContextProvider: AgreementsPresentationContextProviderImpl(
                cameraViewController: self),
            completion: { [weak self] in
                // Re-check adjustment availability and add observer only after completion, because during first setup
                // permissions may not have been granted yet/the session may not start immediately until permissions
                // are granted.
                guard let self else { return }
                self.updateAdjustmentButtonStatus()
                self.cameraController.cameraKit.adjustments.processor?.addObserver(self)
            }
        )
        setupActions()
        cameraView.rawCameraPreviewView.videoOrientation = videoOrientation(from: applicationInterfaceOrientation)
        setLensPreviewOutputAttached(true)
        cameraController.uiDelegate = self
        setupSystemNotificationObservers()
    }

    func updateRecordingPreview() {
        let presentation = RecordingPreviewPresentation.resolve(
            mode: recordingPreviewMode,
            isRecording: recordingActive
        )
        if presentation.showsRawCamera {
            cameraView.rawCameraPreviewView.isVideoMirrored = rawRecordingPreviewMirrored
            cameraView.rawCameraPreviewView.connect(to: cameraController.captureSession)
            cameraView.rawCameraPreviewView.isHidden = false
        } else {
            cameraView.rawCameraPreviewView.isHidden = true
            cameraView.rawCameraPreviewView.disconnect()
        }
        setLensPreviewOutputAttached(presentation.attachesLensOutput)
        cameraView.previewView.isHidden = !presentation.attachesLensOutput
    }

    func setLensPreviewOutputAttached(_ attached: Bool) {
        guard lensPreviewOutputAttached != attached else { return }
        lensPreviewOutputAttached = attached
        if attached {
            cameraController.cameraKit.add(output: cameraView.previewView)
        } else {
            cameraController.cameraKit.remove(output: cameraView.previewView)
        }
    }

    @objc private func reconnectLensTouches() {
        let view = cameraView.previewView
        cameraController.cameraKit.lenses.processor?.removeTouchHandling(in: view)
        cameraController.cameraKit.lenses.processor?.configureTouchHandling(in: view, gestureRecognizerDelegate: nil)
    }

    /// Configures the target actions and delegates needed for the view controller to function
    func setupActions() {
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(sender:)))
        cameraView.previewView.addGestureRecognizer(singleTap)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(flip(sender:)))
        doubleTap.numberOfTapsRequired = 2
        cameraView.previewView.addGestureRecognizer(doubleTap)

        let pinchGestureRecognizer = UIPinchGestureRecognizer(target: self, action: #selector(zoom(sender:)))
        cameraView.previewView.addGestureRecognizer(pinchGestureRecognizer)
        cameraView.previewView.automaticallyConfiguresTouchHandler = true
        NotificationCenter.default.addObserver(self, selector: #selector(reconnectLensTouches),
                                              name: CameraController.offlineInputDidStart, object: cameraController.cameraKit)

        cameraView.cameraBottomBar.closeButton.addTarget(
            self, action: #selector(closeButtonPressed(_:)), for: .touchUpInside
        )
        cameraView.cameraBottomBar.snapButton.addTarget(
            self, action: #selector(snapchatButtonPressed(_:)), for: .touchUpInside
        )

        cameraView.cameraActionsView.flipCameraButton.addTarget(
            self, action: #selector(flip(sender:)), for: .touchUpInside
        )
        cameraView.photoCaptureButton.addTarget(
            self, action: #selector(photoCaptureButtonPressed(_:)), for: .touchUpInside
        )
        cameraView.videoCaptureButton.addTarget(
            self, action: #selector(videoCaptureButtonPressed(_:)), for: .touchUpInside
        )

        setupFlashButtons()
        setupToneMapAdjustmentButtons()
        setupPortraitAdjustmentButtons()
        setupRetouchButton()
        setupNoseAdjustmentsButton()
        cameraView.cameraActionsView.connectLensButtons(to: cameraController) { [weak self] hint in
            self?.cameraView.showTransientHint(hint)
        }
        setupHighDefinitionRenderingButton()

        cameraView.carouselView.delegate = self
        cameraView.carouselView.dataSource = self

        cameraView.mediaPickerView.provider = cameraController.lensMediaProvider
        cameraView.mediaPickerView.delegate = cameraController
        cameraController.lensMediaProvider.uiDelegate = cameraView.mediaPickerView

        cameraView.toneMapControlView.delegate = cameraController
        cameraView.portraitControlView.delegate = cameraController

        cameraView.flashControlView.delegate = self
    }
}

// MARK: Persistent Retouch Lens

extension CameraViewController {
    private func setupRetouchButton() {
        let action = cameraView.cameraActionsView.retouchActionView
        action.enableAction = { [weak cameraController] in
            cameraController?.setRetouchEnabled(true)
        }
        action.disableAction = { [weak cameraController] in
            cameraController?.setRetouchEnabled(false)
        }
        syncRetouchAction(with: cameraController)
    }

    private func syncRetouchAction(with controller: CameraController) {
        let action = cameraView.cameraActionsView.retouchActionView
        action.isHidden = !controller.isRetouchAvailable
        action.toggleButton.isSelected = controller.isRetouchEnabled
        action.updateRetouchVariantMenu(
            variants: controller.availableRetouchLensVariants,
            selected: controller.selectedRetouchLensVariant
        ) { [weak controller] variant in
            controller?.setRetouchLensVariant(variant)
        }
        if controller.isRetouchEnabled, action.configurable {
            action.expand()
        } else {
            action.collapse()
        }
    }
}

// MARK: Persistent Nose Adjustments Lens

extension CameraViewController {
    private func setupNoseAdjustmentsButton() {
        let action = cameraView.cameraActionsView.noseAdjustmentsActionView
        action.enableAction = { [weak cameraController] in
            cameraController?.showNoseAdjustmentControls(reapply: false)
            cameraController?.setNoseAdjustmentsEnabled(true)
        }
        action.disableAction = { [weak cameraController] in
            cameraController?.setNoseAdjustmentsEnabled(false)
        }
        action.toggleActionSettingsVisibility = { [weak cameraController] in
            cameraController?.showNoseAdjustmentControls()
        }
        syncNoseAdjustmentsAction(with: cameraController)
    }

    private func syncNoseAdjustmentsAction(with controller: CameraController) {
        let action = cameraView.cameraActionsView.noseAdjustmentsActionView
        action.isHidden = !controller.isNoseAdjustmentsAvailable
        action.toggleButton.isSelected = controller.isNoseAdjustmentsEnabled
        if controller.isNoseAdjustmentsEnabled, action.configurable {
            action.expand()
        } else {
            action.collapse()
        }
    }
}

// MARK: High-Definition Lens Rendering

extension CameraViewController {
    private func setupHighDefinitionRenderingButton() {
        let action = cameraView.cameraActionsView.highDefinitionActionView
        action.isHidden = !cameraController.supportsHighDefinitionLensRendering
        action.toggleButton.isSelected = cameraController.isHighDefinitionModeEnabled
        action.enableAction = { [weak cameraController] in
            cameraController?.setHighDefinitionModeEnabled(true)
        }
        action.disableAction = { [weak cameraController] in
            cameraController?.setHighDefinitionModeEnabled(false)
        }
    }
}

// MARK: Camera Bottom Bar

extension CameraViewController {
    /// Clears the current lens and scrolls the carousel back to the "empty" item.
    /// - Parameter sender: the caller
    @objc
    private func closeButtonPressed(_ sender: UIButton) {
        clearLens()
        cameraView.carouselView.selectItem(EmptyItem())
    }

    /// Opens Snapchat to the lens or profile specified
    /// - Parameter sender: the caller
    @objc
    private func snapchatButtonPressed(_ sender: UIButton) {
        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        if let lens = cameraController.currentLens {
            let lensAction = UIAlertAction(title: "Open Lens in Snapchat", style: .default) { _ in
                self.cameraController.snapchatDelegate?.cameraKitViewController(self, openSnapchat: .lens(lens))
            }

            alertController.addAction(lensAction)
        }

        let profileAction = UIAlertAction(title: "View Profile on Snapchat", style: .default) { _ in
            self.cameraController.snapchatDelegate?.cameraKitViewController(self, openSnapchat: .profile)
        }

        let cancelAction = UIAlertAction(title: "Cancel", style: .cancel, handler: nil)

        alertController.addAction(profileAction)
        alertController.addAction(cancelAction)
        present(alertController, animated: true, completion: nil)
    }
}

// MARK: Single Tap

extension CameraViewController {
    /// Handles a single tap gesture by dismissing the tone map control if it is visible and setting the point
    /// of interest otherwise.
    /// - Parameter sender: The single tap gesture recognizer.
    @objc
    private func handleSingleTap(sender: UITapGestureRecognizer) {
        if cameraView.isAnyControlVisible {
            cameraView.hideAllControls()
        } else {
            setPointOfInterest(sender: sender)
        }
    }
}

// MARK: Camera Point of Interest

private extension CameraViewController {
    /// Sets the camera's point of interest for focus and exposure based on where the user tapped
    /// - Parameter sender: the caller
    @objc
    func setPointOfInterest(sender: UITapGestureRecognizer) {
        cameraView.drawTapAnimationView(at: sender.location(in: sender.view))

        guard let focusPoint = sender.captureDevicePoint else { return }

        cameraController.setPointOfInterest(at: focusPoint)
    }
}

// MARK: Camera Flip

private extension CameraViewController {
    /// Flips the camera
    /// - Parameter sender: the caller
    @objc
    func flip(sender: Any) {
        cameraController.flipCamera()
        switch cameraController.cameraPosition {
        case .front:
            cameraView.cameraActionsView.setupFlashToggleButtonForFront()
            cameraView.cameraActionsView.flipCameraButton.accessibilityValue = CameraElements.CameraFlip.front
        case .back:
            cameraView.cameraActionsView.setupFlashToggleButtonForBack()
            cameraView.cameraActionsView.flipCameraButton.accessibilityValue = CameraElements.CameraFlip.back
        default:
            break
        }
    }
}

// MARK: Adjustment Observer

extension CameraViewController: AdjustmentsProcessorObserver {
    public func processorUpdatedAdjustmentsAvailability(_ adjustmentsProcessor: AdjustmentsProcessor) {
        updateAdjustmentButtonStatus()
    }

    func updateAdjustmentButtonStatus() {
        cameraView.cameraActionsView.toneMapActionView.isHidden = !cameraController.isToneMapAdjustmentAvailable
        cameraView.cameraActionsView.portraitActionView.isHidden = !cameraController.isPortraitAdjustmentAvailable
        cameraView.cameraActionsView.highDefinitionActionView.isHidden =
            !cameraController.supportsHighDefinitionLensRendering
        cameraView.cameraActionsView.retouchActionView.isHidden = !cameraController.isRetouchAvailable
        cameraView.cameraActionsView.noseAdjustmentsActionView.isHidden = !cameraController.isNoseAdjustmentsAvailable
    }
}

// MARK: System Notification Observers

extension CameraViewController {
    @objc
    private func increaseBrightnessIfNecessary() {
        cameraController.increaseBrightnessIfNecessary()
    }

    @objc
    private func restoreBrightnessIfNecessary() {
        cameraController.restoreBrightnessIfNecessary()
    }

    private func setupSystemNotificationObservers() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(restoreBrightnessIfNecessary), name: UIApplication.willResignActiveNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self, selector: #selector(increaseBrightnessIfNecessary), name: UIApplication.didBecomeActiveNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self, selector: #selector(restoreBrightnessIfNecessary), name: UIApplication.willTerminateNotification,
            object: nil
        )
    }
}

// MARK: Tone Map Adjustment

extension CameraViewController {
    private func setupToneMapAdjustmentButtons() {
        cameraView.cameraActionsView.toneMapActionView.isHidden = !cameraController.isToneMapAdjustmentAvailable

        cameraView.cameraActionsView.toneMapActionView.enableAction = { [weak self] in
            guard let strongSelf = self else { return }
            let amount = strongSelf.cameraController.enableToneMapAdjustment()
            if let amount {
                strongSelf.cameraView.toneMapControlView.intensityValue = amount
            }
        }

        cameraView.cameraActionsView.toneMapActionView.disableAction = { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.cameraController.disableToneMapAdjustment()
        }
    }
}

// MARK: Portrait Adjustment

extension CameraViewController {
    private func setupPortraitAdjustmentButtons() {
        cameraView.cameraActionsView.portraitActionView.isHidden = !cameraController.isPortraitAdjustmentAvailable

        cameraView.cameraActionsView.portraitActionView.enableAction = { [weak self] in
            guard let strongSelf = self else { return }
            let blur = strongSelf.cameraController.enablePortraitAdjustment()
            if let blur {
                strongSelf.cameraView.portraitControlView.intensityValue = blur
            }
        }

        cameraView.cameraActionsView.portraitActionView.disableAction = { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.cameraController.disablePortraitAdjustment()
        }
    }
}

// MARK: Camera Zoom

private extension CameraViewController {
    /// Zooms the camera based on a pinch gesture
    /// - Parameter sender: the caller
    @objc
    func zoom(sender: UIPinchGestureRecognizer) {
        switch sender.state {
        case .changed:
            cameraController.zoomExistingLevel(by: sender.scale)
        case .ended:
            cameraController.finalizeZoom()
        default:
            break
        }
    }
}

// MARK: Carousel

extension CameraViewController: CarouselViewDelegate, CarouselViewDataSource {
    public func carouselView(_ view: CarouselView, didSelect item: CarouselItem, at index: Int) {
        // first item is empty item
        guard index > 0 else {
            clearLens()
            return
        }

        guard let lens = cameraController.cameraKit.lenses.repository.lens(id: item.lensId, groupID: item.groupId)
        else { return }
        applyLens(lens)
    }

    public func itemsForCarouselView(_ view: CarouselView) -> [CarouselItem] {
        [EmptyItem()]
            + cameraController.carouselLenses.map {
                let lens = $0
                return CarouselItem(
                    lensId: lens.id,
                    groupId: lens.groupId,
                    imageUrl: lens.iconUrl,
                    contextMenuProvider: { [weak self] in
                        guard let self else { return nil }
                        return LensLayerContextMenu.make(
                            for: lens,
                            controller: self.cameraController,
                            supplemental: self.lensContextMenuProvider?(lens)
                        )
                    }
                )
            }
    }
}

private extension CameraViewController {
    func updateLensStackPresentation() {
        cameraView.showLensTitle(cameraController.lensDisplayName)
        cameraView.cameraBottomBar.closeButton.isHidden = cameraController.currentLens == nil

        if let currentLens = cameraController.currentLens {
            cameraView.carouselView.selectItem(
                CarouselItem(lensId: currentLens.id, groupId: currentLens.groupId)
            )
        } else {
            cameraView.carouselView.selectItem(EmptyItem())
        }
    }
}

// MARK: Capture Controls

extension CameraViewController {
    @objc
    private func photoCaptureButtonPressed(_ sender: UIButton) {
        capturePhoto()
    }

    @objc
    private func videoCaptureButtonPressed(_ sender: UIButton) {
        guard !recordingFinalizing else { return }
        if recordingActive {
            finishVideoRecording()
        } else {
            startVideoRecording()
        }
    }

    private func capturePhoto() {
        if let onPhotoCaptured {
            // Saving a captured image does not require retaining the camera screen.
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

        cameraController.takePhoto { [weak self] image, error in
            guard let image else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.cameraController.restoreBrightnessIfNecessary()
                let viewController = ImagePreviewViewController(image: image)
                viewController.snapchatDelegate = self.cameraController.snapchatDelegate
                viewController.presentationController?.delegate = self
                viewController.onDismiss = { [weak self] in
                    self?.cameraController.reapplyCurrentLens()
                    self?.cameraController.increaseBrightnessIfNecessary()
                }
                self.present(viewController, animated: true) { [weak self] in
                    self?.cameraController.clearLens(willReapply: true)
                }
            }
        }
    }

    private func startVideoRecording() {
        guard !recordingActive, !recordingFinalizing, cameraController.shouldBeginRecording?() != false else { return }
        recordingActive = true
        cameraView.setVideoCaptureButtonRecording(true)
        print("Start recording")
        cameraController.startRecording()
        updateRecordingPreview()
        appOrientationDelegate?.lockOrientation(currentInterfaceOrientationMask)
        if #available(iOS 16.0, *) {
            UIView.performWithoutAnimation {
                setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
        cameraView.mediaPickerView.dismiss()
    }

    private func cancelVideoRecording() {
        guard recordingActive else { return }
        recordingActive = false
        cameraView.setVideoCaptureButtonRecording(false)
        updateRecordingPreview()
        cameraController.cancelRecording()
        restoreActiveCameraState()
    }

    private func finishVideoRecording() {
        guard recordingActive else { return }
        recordingActive = false
        recordingFinalizing = true
        cameraView.setVideoCaptureButtonRecording(false)
        updateRecordingPreview()
        print("Finish recording")
        // Keep delivery of the finished file independent of the camera screen's lifetime.
        let onVideoRecorded = onVideoRecorded
        cameraController.finishRecording { [weak self] url, error in
            DispatchQueue.main.async { [weak self] in
                if let url, let onVideoRecorded {
                    self?.restoreActiveCameraState()
                    onVideoRecorded(url)
                    return
                }

                guard let self else { return }
                self.recordingFinalizing = false
                guard let url else {
                    self.restoreActiveCameraState()
                    if let error {
                        let alert = UIAlertController(
                            title: "Recording Failed",
                            message: error.localizedDescription,
                            preferredStyle: .alert
                        )
                        alert.addAction(UIAlertAction(title: "OK", style: .default))
                        self.present(alert, animated: true)
                    }
                    return
                }

                self.cameraController.clearLens(willReapply: true)
                self.cameraController.restoreBrightnessIfNecessary()
                let player = VideoPreviewViewController(videoUrl: url)
                player.snapchatDelegate = self.cameraController.snapchatDelegate
                player.presentationController?.delegate = self
                player.onDismiss = { [weak self] in
                    self?.cameraController.reapplyCurrentLens()
                    self?.cameraController.increaseBrightnessIfNecessary()
                }
                self.present(player, animated: true) {
                    self.restoreActiveCameraState()
                }
            }
        }
    }

    private func restoreActiveCameraState() {
        recordingActive = false
        recordingFinalizing = false
        cameraView.setVideoCaptureButtonRecording(false)
        updateRecordingPreview()
        appOrientationDelegate?.unlockOrientation()
        if #available(iOS 16.0, *) {
            UIView.performWithoutAnimation {
                setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
    }
}

// MARK: Ring Light Control Delegate

extension CameraViewController: FlashControlViewDelegate {
    public func flashControlView(_ view: FlashControlView, updatedRingLightValue value: Float) {
        cameraController.setRingLightIntensity(CGFloat(value))
    }

    public func flashControlView(_ view: FlashControlView, selectedRingLightColor color: UIColor) {
        cameraController.setRingLightColor(color)
    }

    public func flashControlView(_ view: FlashControlView, updatedFlashMode flashMode: CameraController.FlashMode) {
        cameraController.flashState = .on(flashMode)
    }
}

// MARK: Flash Buttons

extension CameraViewController {
    private func setupFlashButtons() {
        cameraView.cameraActionsView.flashActionView.enableAction = { [weak self] in
            self?.cameraController.enableFlash()
        }

        cameraView.cameraActionsView.flashActionView.disableAction = { [weak self] in
            self?.cameraController.disableFlash()
        }
    }
}

private extension MediaPickerView {
    func dismiss() {
        if let provider {
            mediaPickerProviderRequestedUIDismissal(provider)
        }
    }
}

// MARK: Presentation Delegate

extension CameraViewController: UIAdaptivePresentationControllerDelegate {
    open func presentationControllerWillDismiss(_ presentationController: UIPresentationController) {
        guard presentationController.presentedViewController is PreviewViewController else { return }
        cameraController.reapplyCurrentLens()
        cameraController.increaseBrightnessIfNecessary()
    }
}

// MARK: Agreements presentation context

extension CameraViewController {
    class AgreementsPresentationContextProviderImpl: NSObject, AgreementsPresentationContextProvider {
        weak var cameraViewController: CameraViewController?

        init(cameraViewController: CameraViewController) {
            self.cameraViewController = cameraViewController
        }

        public var viewControllerForPresentingAgreements: UIViewController {
            if let cameraViewController {
                return cameraViewController
            }
            if let rootViewController = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)?
                .rootViewController {
                return rootViewController
            }
            return UIViewController()
        }

        public func dismissAgreementsViewController(_ viewController: UIViewController, accepted: Bool) {
            viewController.dismiss(animated: true, completion: nil)
            if !accepted {
                if cameraViewController?.cameraController.currentLens == nil {
                    cameraViewController?.cameraView.carouselView.selectItem(EmptyItem())
                }
            } else {
                cameraViewController?.cameraView.snapAttributionView.isHidden = false
            }
        }
    }
}

// MARK: Text input context

extension CameraViewController {
    class TextInputContextProviderImpl: NSObject, TextInputContextProvider {
        public let keyboardAccessoryProvider: TextInputKeyboardAccessoryProvider? = KeyboardAccessoryViewProvider()
        weak var cameraViewController: CameraViewController?

        init(cameraViewController: CameraViewController) {
            self.cameraViewController = cameraViewController
        }

        public var parentView: UIView? {
            cameraViewController?.view
        }
    }
}

// MARK: Orientation Helper

private extension CameraViewController {
    /// Calculates a user interface orientation based on an input orientation and provided affine transform
    /// - Parameters:
    ///   - orientation: the base orientation
    ///   - transform: the transform specified
    /// - Returns: the resulting orientation
    func orientation(from orientation: UIInterfaceOrientation, transform: CGAffineTransform)
        -> UIInterfaceOrientation
    {
        let conversionMatrix: [UIInterfaceOrientation] = [
            .portrait, .landscapeLeft, .portraitUpsideDown, .landscapeRight,
        ]
        guard let oldIndex = conversionMatrix.firstIndex(of: orientation), oldIndex != NSNotFound else {
            return .unknown
        }
        let rotationAngle = atan2(transform.b, transform.a)
        var newIndex = Int(oldIndex) - Int(round(rotationAngle / (.pi / 2)))
        while newIndex >= 4 {
            newIndex -= 4
        }
        while newIndex < 0 {
            newIndex += 4
        }
        return conversionMatrix[newIndex]
    }

    /// Determines the applicable AVCaptureVideoOrientation from a given UIInterfaceOrientation
    /// - Parameter interfaceOrientation: the interface orientation
    /// - Returns: the relevant AVCaptureVideoOrientation
    func videoOrientation(from interfaceOrientation: UIInterfaceOrientation) -> AVCaptureVideoOrientation {
        switch interfaceOrientation {
        case .portrait, .unknown: return .portrait
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        case .portraitUpsideDown: return .portraitUpsideDown
        @unknown default: return .portrait
        }
    }
}
