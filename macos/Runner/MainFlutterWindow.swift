import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Opening size and the smallest size the sidebar + content layout supports.
    self.title = "Woxelo"
    self.contentMinSize = NSSize(width: 960, height: 640)
    self.setContentSize(NSSize(width: 1360, height: 860))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
