// DialogBridge.swift
// Swift singleton that presents and dismisses the SwiftUI dialog.
//
// KEY INSIGHT: We must route game controller input to UIKit while the dialog
// is visible, then hand it back to SDL when it closes.  On tvOS this is done
// via GCEventViewController.  On iOS we just present normally — UIKit handles
// focus naturally.

import SwiftUI

#if os(iOS) || os(tvOS)
import UIKit
import GameController
#elseif os(macOS)
import AppKit
#endif

// Callback type returned to Objective-C / C.
typealias DialogCompletion = @convention(block) (Bool, String, String) -> Void

// ---------------------------------------------------------------------------
// MARK: - DialogBridge (ObjC-visible singleton)
// ---------------------------------------------------------------------------

@objc public class DialogBridge: NSObject {

    @objc public static let shared = DialogBridge()
    private override init() {}

    // MARK: Stored state

#if os(iOS) || os(tvOS)
    private weak var hostWindow: UIWindow?
    private var presentedVC: UIViewController?
#elseif os(macOS)
    private weak var hostNSWindow: NSWindow?
    private var dialogWindow: NSWindow?
#endif

    private var pendingCompletion: DialogCompletion?

    // MARK: Init / shutdown

#if os(iOS) || os(tvOS)
    @objc public func initWithWindow(_ window: UIWindow) {
        hostWindow = window
    }
#elseif os(macOS)
    @objc public func initWithNSWindow(_ window: NSWindow) {
        hostNSWindow = window
    }
#endif

    @objc public func shutdown() {
        closeDialog(confirmed: false, playerName: "", matchName: "")
    }

    // MARK: Show / close

    @objc public func showDialog(completion: @escaping DialogCompletion) {
        pendingCompletion = completion

        Task { @MainActor in
#if os(iOS) || os(tvOS)
            showOnApple()
#elseif os(macOS)
            showOnMac()
#endif
        }
    }

    // Called from DemoDialogView.onDisappear — handles B-button / swipe dismissal
    // that bypasses the OK / Cancel buttons. Guard on pendingCompletion so it
    // is a no-op when the buttons already handled the close.
    @MainActor
    func handleUnexpectedDismissal() {
        guard pendingCompletion != nil else { return }
        closeDialog(confirmed: false, playerName: "", matchName: "")
    }

    // Called by the SwiftUI view's OK / Cancel buttons.
    @MainActor
    func closeDialog(confirmed: Bool, playerName: String, matchName: String) {
        let completion = pendingCompletion
        pendingCompletion = nil

#if os(iOS) || os(tvOS)
        setControllerRouting(enabled: false)
        let vc = presentedVC
        presentedVC = nil
        vc?.dismiss(animated: true)
#elseif os(macOS)
        dialogWindow?.close()
        dialogWindow = nil
        hostNSWindow?.makeKeyAndOrderFront(nil)
#endif

        completion?(confirmed, playerName, matchName)
    }

    // MARK: Controller routing (tvOS)

    /// On tvOS: hand all game-controller input to UIKit (not SDL) while dialog
    /// is visible so the Siri Remote / gamepad navigates SwiftUI buttons.
    /// On iOS this is not needed — UIKit owns focus naturally.
    private func setControllerRouting(enabled: Bool) {
#if os(tvOS)
        guard let vc = hostWindow?.rootViewController as? GCEventViewController else {
            return
        }
        vc.controllerUserInteractionEnabled = enabled
#endif
    }

    // MARK: Platform-specific presentation

#if os(iOS) || os(tvOS)
    @MainActor
    private func showOnApple() {
        guard let rootVC = hostWindow?.rootViewController else { return }

        let content = DemoDialogView(bridge: self)
        let hosting  = UIHostingController(rootView: content)

#if os(tvOS)
        hosting.modalPresentationStyle = .overFullScreen
#else
        hosting.modalPresentationStyle = .formSheet
        hosting.preferredContentSize   = CGSize(width: 480, height: 340)
#endif

        setControllerRouting(enabled: true)
        presentedVC = hosting
        rootVC.present(hosting, animated: true)
    }
#endif

#if os(macOS)
    @MainActor
    private func showOnMac() {
        let content = DemoDialogView(bridge: self)
        let hosting  = NSHostingController(rootView: content)

        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask   = [.titled, .closable, .fullSizeContentView]
        panel.title       = ""
        panel.level       = .modalPanel
        panel.isFloatingPanel = true
        panel.setContentSize(NSSize(width: 480, height: 340))
        panel.center()

        dialogWindow = panel
        panel.makeKeyAndOrderFront(nil)
    }
#endif
}
