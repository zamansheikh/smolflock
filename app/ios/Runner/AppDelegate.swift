import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var phone: PhoneBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    phone = PhoneBridge(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

/// Connects the Dart code to battery and heat readings, and keeps the screen on while the
/// phone is lent. The channels are the same as in Android's MainActivity.kt.
final class PhoneBridge: NSObject, FlutterStreamHandler {
  private var events: FlutterEventSink?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    UIDevice.current.isBatteryMonitoringEnabled = true
    FlutterMethodChannel(name: "smolflock/lending", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "phoneName":
          result(UIDevice.current.name)
        case "start":
          // iOS pauses apps that are not on screen, so the screen must not go dark.
          UIApplication.shared.isIdleTimerDisabled = true
          result(nil)
        case "stop":
          UIApplication.shared.isIdleTimerDisabled = false
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    FlutterEventChannel(name: "smolflock/status", binaryMessenger: messenger)
      .setStreamHandler(self)
    for name in [
      UIDevice.batteryLevelDidChangeNotification,
      UIDevice.batteryStateDidChangeNotification,
      ProcessInfo.thermalStateDidChangeNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(statusChanged), name: name, object: nil)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    self.events = events
    sendStatus()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    events = nil
    return nil
  }

  /// The news about heat does not arrive on the main thread.
  @objc private func statusChanged() {
    DispatchQueue.main.async { self.sendStatus() }
  }

  private func sendStatus() {
    #if targetEnvironment(simulator)
      // The simulator has no battery.
      let (battery, charging) = (100, true)
    #else
      let device = UIDevice.current
      let battery = Int((max(device.batteryLevel, 0) * 100).rounded())
      let charging = device.batteryState == .charging || device.batteryState == .full
    #endif
    // In Android's numbers: 3 is severe, 4 is critical.
    let heat =
      switch ProcessInfo.processInfo.thermalState {
      case .nominal: 0
      case .fair: 1
      case .serious: 3
      case .critical: 4
      @unknown default: 0
      }
    // Apps may not read the temperature of an iPhone, so there is no "celsius".
    events?(["battery": battery, "charging": charging, "heat": heat])
  }
}
