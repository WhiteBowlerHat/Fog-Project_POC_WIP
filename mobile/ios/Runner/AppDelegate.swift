import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Hermes notifications (flutter_local_notifications): shown and tappable
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FogSecure") {
      FogSecure.shared.attach(registrar.messenger())
    }
  }
}

/// Screens that show a key (QR code, password). iOS cannot block screenshots
/// like Android's FLAG_SECURE, so while such a screen is open the window is
/// covered when the app leaves the foreground (the app-switcher thumbnail
/// stays blank) and while the screen is being recorded or mirrored.
final class FogSecure: NSObject {
  static let shared = FogSecure()

  private var channel: FlutterMethodChannel?
  private var on = false
  private var inactive = false
  private var cover: UIView?

  func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "fog/secure", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setSecure" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any]
      self?.on = (args?["on"] as? Bool) ?? false
      self?.refresh()
      result(nil)
    }
    self.channel = channel

    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(willDeactivate),
                       name: UIScene.willDeactivateNotification, object: nil)
    center.addObserver(self, selector: #selector(didActivate),
                       name: UIScene.didActivateNotification, object: nil)
    center.addObserver(self, selector: #selector(captureChanged),
                       name: UIScreen.capturedDidChangeNotification, object: nil)
  }

  @objc private func willDeactivate() {
    inactive = true
    refresh()
  }

  @objc private func didActivate() {
    inactive = false
    refresh()
  }

  @objc private func captureChanged() {
    refresh()
  }

  private func window() -> UIWindow? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    return windows.first { $0.isKeyWindow } ?? windows.first
  }

  private func refresh() {
    let window = window()
    let captured = window?.windowScene?.screen.isCaptured ?? false
    if on && (inactive || captured) {
      guard cover == nil, let window = window else { return }
      let view = UIView(frame: window.bounds)
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.backgroundColor = UIColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1)
      let lock = UIImageView(image: UIImage(systemName: "lock.fill"))
      lock.tintColor = .lightGray
      lock.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(lock)
      NSLayoutConstraint.activate([
        lock.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        lock.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        lock.widthAnchor.constraint(equalToConstant: 44),
        lock.heightAnchor.constraint(equalToConstant: 52),
      ])
      window.addSubview(view)
      cover = view
    } else {
      cover?.removeFromSuperview()
      cover = nil
    }
  }
}
