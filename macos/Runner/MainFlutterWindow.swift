import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // Transparent so the window's popover material shows behind the UI.
    flutterViewController.backgroundColor = .clear
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // The window stays hidden until the tray icon is clicked, and Flutter
    // only starts the engine when a view appears. Start it now so the app
    // can create the tray icon.
    flutterViewController.engine.run(withEntrypoint: nil)

    super.awakeFromNib()
  }
}
