import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var updates: Updates?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.setContentSize(NSSize(width: 1080, height: 760))
    self.contentMinSize = NSSize(width: 420, height: 560)
    self.center()
    // Remembers where the user put it.
    self.setFrameAutosaveName("main")
    self.title = "SmolFlock"
    self.titlebarAppearsTransparent = true
    self.backgroundColor = NSColor(red: 0.114, green: 0.247, blue: 0.349, alpha: 1)
    self.appearance = NSAppearance(named: .darkAqua)

    RegisterGeneratedPlugins(registry: flutterViewController)
    updates = Updates(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
