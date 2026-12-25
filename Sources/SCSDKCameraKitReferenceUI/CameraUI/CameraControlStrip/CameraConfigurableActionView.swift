//  Copyright Snap Inc. All rights reserved.
//  SCSDKCameraKitReferenceUI

import UIKit

/// View to use for camera actions that can be enabled/disabled and configured via separate buttons.
public class CameraConfigurableActionView: UIView {
    private var layoutScale: CGFloat = 1

    /// Outline drawn around this action's icons in place of their drop shadow; nil keeps the shadow.
    public var iconOutline: UIColor? {
        didSet { setNeedsLayout() }
    }
    private var buttonSizeConstraints: [NSLayoutConstraint] = []

    // MARK: - Public

    /// Whether or not the action is currently configurable via a control view.
    /// If this is false, then the action can only be toggled on/off.
    public var configurable = true {
        didSet {
            if !configurable {
                collapse()
                hideActionSettings?()
            } else if toggleButton.isSelected {
                expand()
            }
        }
    }

    // MARK: Views

    /// Button used to enable/disable camera action.
    /// By default, this button has no image and it should be set.
    public lazy var toggleButton: UIButton = {
        let button = UIButton(type: .custom)
        button.addTarget(self, action: #selector(toggleButtonTapped(sender:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false

        return button
    }()

    /// Button used to open/close the settings for the camera action.
    /// By default, this button has no image and it should be set.
    public lazy var configurationButton: UIButton = {
        let button = UIButton(type: .custom)
        button.addTarget(self, action: #selector(configurationButtonTapped(sender:)), for: .touchUpInside)
        button.isHidden = true
        button.translatesAutoresizingMaskIntoConstraints = false

        return button
    }()

    /// View that provides the stack view with its blurred background.
    public let blurEffectView: UIVisualEffectView = {
        let blurEffect: UIBlurEffect
        blurEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)

        let view = UIVisualEffectView(effect: blurEffect)
        view.isHidden = true
        view.translatesAutoresizingMaskIntoConstraints = false
        view.layer.cornerRadius = 20
        view.clipsToBounds = true

        return view
    }()

    /// Stack view used to arrange the view's two buttons.
    private lazy var buttonStackView: UIStackView = {
        let stackView = UIStackView(arrangedSubviews: [toggleButton, configurationButton])
        stackView.axis = .vertical
        stackView.translatesAutoresizingMaskIntoConstraints = false

        return stackView
    }()

    // An action normally reveals its configuration button. A lens group reveals its
    // numbered buttons above the toggle, inside that same button stack.
    private var customExpansion: UIView?
    /// A multi-column group can have a compact state in addition to open and closed.
    var customToggleAction: (() -> Void)?
    private var expansionView: UIView { customExpansion ?? configurationButton }

    func setExpansionAboveToggle(_ content: UIView, alignment: UIStackView.Alignment) {
        customExpansion?.removeFromSuperview()
        customExpansion = content
        configurationButton.isHidden = true
        content.isHidden = !toggleButton.isSelected || !configurable
        buttonStackView.alignment = alignment
        buttonStackView.insertArrangedSubview(content, at: 0)
        content.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
    }

    // MARK: View Configuration

    // Hide the configuration button for the action, along with the blurred background.
    public func collapse() {
        expansionView.isHidden = true
        blurEffectView.isHidden = true
    }

    // Show the configuration button for the action, along with the blurred background.
    public func expand() {
        expansionView.isHidden = false
        // Lens panels use the themed housing across every column.
        blurEffectView.isHidden = customExpansion != nil
    }

    // MARK: Init

    override public init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        toggleButton.applyCameraActionButtonShadow(scale: layoutScale, outline: iconOutline)
        configurationButton.applyCameraActionButtonShadow(scale: layoutScale, outline: iconOutline)
    }

    /// Applies the parent camera chrome's uniform scale to both action buttons.
    public func apply(scale: CGFloat) {
        guard scale.isFinite, scale > 0 else { return }
        layoutScale = scale
        layer.cornerRadius = 20 * scale
        blurEffectView.layer.cornerRadius = 20 * scale
        buttonSizeConstraints.forEach { $0.constant = 40 * scale }
        toggleButton.imageView?.transform = CGAffineTransform(scaleX: scale, y: scale)
        configurationButton.imageView?.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    // MARK: - Private

    // MARK: Callbacks

    /// Callback to enable the camera action when the toggle button is selected.
    public var enableAction: (() -> Void)?

    /// Callback to disable the camera action when the toggle button is deselected.
    public var disableAction: (() -> Void)?

    /// Callback to show the settings for the camera action.
    public var showActionSettings: (() -> Void)?

    /// Callback to hide the settings for the camera action.
    public var hideActionSettings: (() -> Void)?

    /// Callback to toggle the visibility of the settings for the camera action.
    public var toggleActionSettingsVisibility: (() -> Void)?

    // MARK: Button Touch Handlers

    /// Toggles the selected state of the toggle button and hides/shows the configuration button and blurred background as appropriate.
    /// Depending on the post-toggle `isSelected` state of the toggle button, enables/disables the camera action and shows/hides
    /// the action's configuration view.
    /// - Parameter sender: The toggle button.
    @objc
    private func toggleButtonTapped(sender: UIButton) {
        if let customToggleAction {
            customToggleAction()
            return
        }
        sender.isSelected.toggle()
        let updateExpansion = {
            if sender.isSelected && self.configurable {
                self.expand()
            } else {
                self.collapse()
            }
        }
        if customExpansion != nil, let container = superview?.superview, !UIAccessibility.isReduceMotionEnabled {
            container.layoutIfNeeded()
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                updateExpansion()
                container.layoutIfNeeded()
            }
        } else {
            updateExpansion()
        }
        if sender.isSelected {
            enableAction?()
            if configurable {
                showActionSettings?()
            }
        } else {
            disableAction?()
            hideActionSettings?()
        }
    }

    /// Toggles the selected state of the configuration button and the visibility of the camera action's configuration view.
    /// - Parameter sender: The configuration button.
    @objc
    private func configurationButtonTapped(sender: UIButton) {
        sender.isSelected.toggle()
        toggleActionSettingsVisibility?()
    }
}

extension CameraConfigurableActionView {
    public func updateRetouchVariantMenu(
        variants: [RetouchLensVariant],
        selected: RetouchLensVariant,
        onSelect: @escaping (RetouchLensVariant) -> Void
    ) {
        configurable = variants.count > 1
        toggleButton.accessibilityValue = selected.displayName

        guard #available(iOS 14.0, *), variants.count > 1 else {
            configurationButton.menu = nil
            toggleButton.menu = nil
            return
        }

        let actions = variants.map { variant in
            UIAction(
                title: variant.displayName,
                state: variant == selected ? .on : .off
            ) { _ in
                onSelect(variant)
            }
        }
        let menu = UIMenu(title: "Retouch Style", options: .displayInline, children: actions)
        configurationButton.menu = menu
        configurationButton.showsMenuAsPrimaryAction = true
        toggleButton.menu = menu
    }
}

// MARK: General View Setup

extension CameraConfigurableActionView {
    private func commonInit() {
        layer.cornerRadius = 20
        setupBlurEffect()
        setupButtonStack()
    }
}

// MARK: Blur Effect

extension CameraConfigurableActionView {
    private func setupBlurEffect() {
        addSubview(blurEffectView)
        NSLayoutConstraint.activate([
            blurEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            blurEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            blurEffectView.topAnchor.constraint(equalTo: topAnchor),
            blurEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
}

// MARK: Button Stack

extension CameraConfigurableActionView {
    private func setupButtonStack() {
        addSubview(buttonStackView)
        NSLayoutConstraint.activate([
            buttonStackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            buttonStackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            buttonStackView.topAnchor.constraint(equalTo: topAnchor),
            buttonStackView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for subview in buttonStackView.arrangedSubviews {
            let constraints = [
                subview.widthAnchor.constraint(equalToConstant: 40),
                subview.heightAnchor.constraint(equalToConstant: 40),
            ]
            buttonSizeConstraints.append(contentsOf: constraints)
            NSLayoutConstraint.activate(constraints)
        }
    }
}
