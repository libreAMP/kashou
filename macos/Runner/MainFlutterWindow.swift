import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 480, height: 640)
    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    toolbar = NSToolbar()
    toolbarStyle = .unified

    RegisterGeneratedPlugins(registry: flutterViewController)
    Waveform.attach(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  override func performClose(_ sender: Any?) {
    orderOut(nil)
  }
}
