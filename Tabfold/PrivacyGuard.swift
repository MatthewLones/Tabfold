import SwiftUI
import UIKit

/// Observe the owning scene synchronously so UIKit sees the cover before taking its snapshot.
/// A window-level view also covers presented sheets and the full-screen receipt viewer.
struct PrivacyGuard: UIViewRepresentable {
  func makeUIView(context: Context) -> Observer { Observer() }
  func updateUIView(_ uiView: Observer, context: Context) {}

  final class Observer: UIView {
    private let shield = UIView()
    private var tour: UIWindow?
    private var needsTour = true
    private let completionKey = "edensplit.welcome.v1"

    private var replay: Bool {
      #if EDENSPLIT_PREVIEW
        return true
      #elseif DEBUG
        return ProcessInfo.processInfo.arguments.contains("-previewWelcome")
      #else
        return false
      #endif
    }

    // Use a separate scene window so resuming over a modal never discards a draft.
    private func presentTour() {
      guard needsTour, let scene = window?.windowScene else { return }
      needsTour = false
      guard replay || (!UserDefaults.standard.bool(forKey: completionKey)
          && !ProcessInfo.processInfo.arguments.contains("-uiTesting")) else { return }
      let overlay = UIWindow(windowScene: scene)
      overlay.windowLevel = .normal + 1
      let canStart = Store.shared.groups.isEmpty && window?.rootViewController?.presentedViewController == nil
      overlay.rootViewController = UIHostingController(rootView: Welcome(canStart: canStart) {
        [weak self] destination in
        guard let self else { return }
        if !self.replay { UserDefaults.standard.set(true, forKey: self.completionKey) }
        self.tour?.isHidden = true
        self.tour = nil
        self.window?.makeKey()
        if let destination { Store.shared.welcomeDestination = destination }
      })
      tour = overlay
      overlay.makeKeyAndVisible()
    }

    @objc private func backgrounded() {
      cover()
      if replay {
        tour = nil
        needsTour = true
      }
    }


    override func didMoveToWindow() {
      super.didMoveToWindow()
      let center = NotificationCenter.default
      center.removeObserver(self)
      shield.removeFromSuperview()
      guard let scene = window?.windowScene else { return }
      center.addObserver(
        self, selector: #selector(cover), name: UIScene.willDeactivateNotification, object: scene)
      center.addObserver(
        self, selector: #selector(backgrounded), name: UIScene.didEnterBackgroundNotification,
        object: scene)
      center.addObserver(
        self, selector: #selector(uncover), name: UIScene.didActivateNotification, object: scene)
      if scene.activationState != .foregroundActive { cover() }
      else { DispatchQueue.main.async { [weak self] in self?.uncover() } }
    }

    @objc private func cover() {
      guard let window else { return }
      UIView.performWithoutAnimation {
        tour?.isHidden = true
        shield.frame = window.bounds
        shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        shield.backgroundColor = UIColor(red: 0, green: 0.51, blue: 1, alpha: 1)
        shield.isOpaque = true
        shield.isAccessibilityElement = true
        shield.accessibilityLabel = "Edensplit"
        shield.accessibilityIdentifier = "privacyShield"
        shield.accessibilityViewIsModal = true
        if shield.subviews.isEmpty {
          let logo = UILabel()
          logo.text = "Edensplit"
          logo.textColor = .white
          logo.font = UIFont(name: "Montserrat-Bold", size: 38) ?? .boldSystemFont(ofSize: 38)
          logo.sizeToFit()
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
      guard window?.windowScene?.activationState == .foregroundActive else { return }
      UIView.performWithoutAnimation { shield.removeFromSuperview() }
      tour?.makeKeyAndVisible()
      presentTour()
    }
  }
}
