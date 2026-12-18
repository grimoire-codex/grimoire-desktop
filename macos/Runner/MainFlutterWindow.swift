import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // A first-run window big enough for a cover grid beside the sidebar;
    // macOS restores the user's own size and position after that.
    self.minSize = NSSize(width: 900, height: 600)
    if let screen = NSScreen.main?.visibleFrame {
      let size = NSSize(width: min(1360, screen.width * 0.85), height: min(880, screen.height * 0.85))
      self.setContentSize(size)
      self.center()
    }
    self.setFrameAutosaveName("GrimoireMainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
