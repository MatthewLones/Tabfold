import SwiftUI
import UIKit

/// Observe the owning scene synchronously so UIKit sees the cover before taking its snapshot.
/// A window-level view also covers presented sheets and the full-screen receipt viewer.
struct PrivacyGuard: UIViewRepresentable {
  func makeUIView(context: Context) -> Observer { Observer() }
  func updateUIView(_ uiView: Observer, context: Context) {}

  final class Observer: UIView {
    private let shield = UIView()

    override func didMoveToWindow() {
      super.didMoveToWindow()
      let center = NotificationCenter.default
      center.removeObserver(self)
      shield.removeFromSuperview()
      guard let scene = window?.windowScene else { return }
      center.addObserver(
        self, selector: #selector(cover), name: UIScene.willDeactivateNotification, object: scene)
      center.addObserver(
        self, selector: #selector(cover), name: UIScene.didEnterBackgroundNotification,
        object: scene)
      center.addObserver(
        self, selector: #selector(uncover), name: UIScene.didActivateNotification, object: scene)
      if scene.activationState != .foregroundActive { cover() }
    }

    @objc private func cover() {
      guard let window else { return }
      UIView.performWithoutAnimation {
        shield.frame = window.bounds
        shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        shield.backgroundColor = UIColor(red: 0, green: 0.51, blue: 1, alpha: 1)
        shield.isOpaque = true
        shield.isAccessibilityElement = true
        shield.accessibilityLabel = "edensplit"
        shield.accessibilityIdentifier = "privacyShield"
        shield.accessibilityViewIsModal = true
        if shield.subviews.isEmpty {
          let logo = UIImageView(image: UIImage(named: "Mark")?.withRenderingMode(.alwaysTemplate))
          logo.tintColor = .white
          logo.contentMode = .scaleAspectFit
          logo.bounds = CGRect(x: 0, y: 0, width: 96, height: 96)
          logo.center = CGPoint(x: shield.bounds.midX, y: shield.bounds.midY)
          logo.autoresizingMask = [
            .flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin,
          ]
          shield.addSubview(logo)
        }
        window.addSubview(shield)
        shield.layoutIfNeeded()
      }
    }

    @objc private func uncover() {
      UIView.performWithoutAnimation { shield.removeFromSuperview() }
    }
  }
}
