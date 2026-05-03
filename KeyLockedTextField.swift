// KeyLockedTextField.swift
//
// PROBLEM:
//   SDL3 observes UITextFieldTextDidChangeNotification.  Every time the user
//   types a character, SDL calls SDL_StartTextInputWithProperties which calls
//   becomeFirstResponder on SDL's own hidden UITextField.  That triggers
//   resignFirstResponder on our field, dismissing the keyboard mid-sentence.
//
// SOLUTION:
//   • Lock canResignFirstResponder = false while the user is typing.
//   • Allow resign when ANOTHER KeyLockedTextField is becoming first
//     responder (user tapped a different field) via a static flag.
//   • SDL's hidden UITextField is not a KeyLockedTextField, so its
//     becomeFirstResponder never sets the flag — and our lock holds.
//
// PLATFORM:
//   Only needed on iOS and tvOS.  On macOS, AppKit handles focus differently
//   and SDL does not perform the same hijack.

#if os(iOS) || os(tvOS)
import UIKit

class KeyLockedTextField: UITextField {

    // MARK: Lock state

    var isLocked: Bool = false

    // Set to true by becomeFirstResponder on any KeyLockedTextField.
    // Allows the currently-focused field to resign for a user-initiated
    // switch, while still blocking SDL's programmatic becomeFirstResponder.
    static var anotherFieldBecomingActive = false

    // MARK: Overrides

    override var canResignFirstResponder: Bool {
        // Allow resign if the user is switching to another KeyLockedTextField.
        return !isLocked || KeyLockedTextField.anotherFieldBecomingActive
    }

    override func becomeFirstResponder() -> Bool {
        // Signal that a user-initiated transition is in progress so the
        // currently focused field is permitted to resign.
        KeyLockedTextField.anotherFieldBecomingActive = true
        let result = super.becomeFirstResponder()
        KeyLockedTextField.anotherFieldBecomingActive = false
        return result
    }

    // MARK: Sizing

    // UITextField's default intrinsicContentSize includes large touch-target
    // padding that makes it much taller than a SwiftUI TextField.
    // Hug the font's line height instead so SwiftUI layout matches.
    override var intrinsicContentSize: CGSize {
        let height = (font?.lineHeight ?? 17) + 4
        return CGSize(width: super.intrinsicContentSize.width, height: height)
    }
}

// ---------------------------------------------------------------------------
// MARK: - SDLSafeTextField  (UIViewRepresentable wrapper)
// ---------------------------------------------------------------------------
//
// Drop-in replacement for SwiftUI TextField in views that share a process
// with SDL3.  Usage:
//
//   SDLSafeTextField(text: $name,
//                   placeholder: "Your Name",
//                   returnKeyType: .next,
//                   font: UIFont.systemFont(ofSize: 16)) {
//       focusedField = .matchName  // move focus on Return
//   }
//   .padding(8)
//   .background(Color.white.opacity(0.1))
//   .cornerRadius(6)

import SwiftUI

struct SDLSafeTextField: UIViewRepresentable {

    @Binding var text: String
    let placeholder: String
    var returnKeyType: UIReturnKeyType = .default
    var font: UIFont = .systemFont(ofSize: 17)
    /// Called when the user presses Return / Next / Done.
    var onCommit: () -> Void = {}

    // MARK: UIViewRepresentable

    func makeUIView(context: Context) -> UITextField {
        let tf = KeyLockedTextField()
        tf.delegate        = context.coordinator
        tf.placeholder     = placeholder
        tf.returnKeyType   = returnKeyType
        tf.font            = font
        tf.borderStyle     = .none
        tf.backgroundColor = .clear

#if os(tvOS)
        tf.textColor   = .white
        tf.textAlignment = .center
#else
        tf.textColor   = .label
        tf.textAlignment = .left
#endif

        // Lock the field while the user types so SDL cannot steal focus.
        tf.addTarget(context.coordinator,
                     action: #selector(Coordinator.didBegin),
                     for: .editingDidBegin)
        tf.addTarget(context.coordinator,
                     action: #selector(Coordinator.didEnd),
                     for: .editingDidEnd)
        tf.addTarget(context.coordinator,
                     action: #selector(Coordinator.textChanged(_:)),
                     for: .editingChanged)

        return tf
    }

    /// Tell SwiftUI to size the view to the font's line height, not UIKit's
    /// default 44 pt touch target.
    func sizeThatFits(_ proposal: ProposedViewSize,
                      uiView: UITextField,
                      context: Context) -> CGSize? {
        let height = (uiView.font?.lineHeight ?? 17) + 4
        return CGSize(width: proposal.width ?? 200, height: height)
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        // Only push external state changes; don't reset the cursor.
        if uiView.text != text { uiView.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    // MARK: Coordinator

    class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SDLSafeTextField
        init(_ parent: SDLSafeTextField) { self.parent = parent }

        // Sync UITextField → binding while typing.
        @objc func textChanged(_ tf: UITextField) {
            parent.text = tf.text ?? ""
        }

        // Lock / unlock around editing to block SDL's focus steal.
        @objc func didBegin(_ tf: UITextField) {
            (tf as? KeyLockedTextField)?.isLocked = true
        }
        @objc func didEnd(_ tf: UITextField) {
            (tf as? KeyLockedTextField)?.isLocked = false
        }

        // Return key: unlock BEFORE moving focus so the system can
        // actually resign the field, then fire the commit callback.
        func textFieldShouldReturn(_ tf: UITextField) -> Bool {
            (tf as? KeyLockedTextField)?.isLocked = false
            parent.onCommit()
            return true
        }
    }
}
#endif // os(iOS) || os(tvOS)
