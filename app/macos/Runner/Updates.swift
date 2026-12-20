import Cocoa
import FlutterMacOS
import Sparkle

/// Installs a new version with Sparkle, because an app in the sandbox cannot
/// replace itself.
///
/// The Dart code finds the new version and shows how far it is. Sparkle checks
/// the signature of the download, installs it and starts the app again.
final class Updates: NSObject, SPUUserDriver, SPUUpdaterDelegate {
  private let channel: FlutterMethodChannel
  private var updater: SPUUpdater?
  private var feed = ""
  private var expected: UInt64 = 0
  private var received: UInt64 = 0

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "smolflock/updates", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, call.method == "install", let feed = call.arguments as? String else {
        return result(FlutterMethodNotImplemented)
      }
      do {
        try self.install(from: feed)
        result(nil)
      } catch {
        result(FlutterError(code: "update", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func install(from feed: String) throws {
    self.feed = feed
    if updater == nil {
      let updater = SPUUpdater(
        hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
      try updater.start()
      self.updater = updater
    }
    updater?.checkForUpdates()
  }

  private func report(_ progress: Double) {
    channel.invokeMethod("progress", arguments: progress)
  }

  private func fail(_ error: Error) {
    let reason = (error as NSError).localizedRecoverySuggestion
    channel.invokeMethod(
      "failed",
      arguments: [error.localizedDescription, reason].compactMap { $0 }.joined(separator: " "))
  }

  // MARK: SPUUpdaterDelegate

  func feedURLString(for updater: SPUUpdater) -> String? { feed }

  // MARK: SPUUserDriver

  // The user has already agreed, so every question is answered with yes.

  func show(
    _ request: SPUUpdatePermissionRequest,
    reply: @escaping (SUUpdatePermissionResponse) -> Void
  ) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

  func showUpdateFound(
    with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
    reply: @escaping (SPUUserUpdateChoice) -> Void
  ) {
    reply(.install)
  }

  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    fail(error)
    acknowledgement()
  }

  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    fail(error)
    acknowledgement()
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    expected = 0
    received = 0
  }

  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
    expected = expectedContentLength
  }

  func showDownloadDidReceiveData(ofLength length: UInt64) {
    received += length
    // The end stands for the installation.
    if expected > 0 { report(min(Double(received) / Double(expected), 0.99)) }
  }

  func showDownloadDidStartExtractingUpdate() { report(1) }
  func showExtractionReceivedProgress(_ progress: Double) {}

  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    reply(.install)
  }

  func showInstallingUpdate(
    withApplicationTerminated applicationTerminated: Bool,
    retryTerminatingApplication: @escaping () -> Void
  ) {}

  func showUpdateInstalledAndRelaunched(
    _ relaunched: Bool, acknowledgement: @escaping () -> Void
  ) {
    acknowledgement()
  }

  func showUpdateInFocus() {}
  func dismissUpdateInstallation() {}
}
