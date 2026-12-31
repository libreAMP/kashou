import AVFoundation
import Flutter

@MainActor
enum UsbDac {
  private static let session = AVAudioSession.sharedInstance()
  private static var channel: FlutterMethodChannel?
  private static var wanted = 0.0
  private static var tries: Task<Void, Never>?

  static func attach(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "com.libreamp.kashou/usb", binaryMessenger: messenger)
    channel?.setMethodCallHandler { call, result in
      switch call.method {
      case "usbInfo":
        result(["supported": true, "device": port?.portName as Any])
      case "match":
        match(call.arguments as? [String: Any] ?? [:])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    NotificationCenter.default.addObserver(
      forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
    ) { note in
      let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
        .flatMap(AVAudioSession.RouteChangeReason.init)
      Task { @MainActor in
        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable: chase()
        case .routeConfigurationChange, .categoryChange: report()
        default: break
        }
      }
    }
  }

  private static var port: AVAudioSessionPortDescription? {
    session.currentRoute.outputs.first { $0.portType == .usbAudio }
  }

  private static func match(_ args: [String: Any]) {
    let file = (args["path"] as? String).flatMap { try? AVAudioFile(forReading: URL(fileURLWithPath: $0)) }
    wanted = file?.fileFormat.sampleRate ?? args["rate"] as? Double ?? 0
    chase()
  }

  private static func chase() {
    tries?.cancel()
    tries = Task {
      for wait in [0, 0.3, 1, 2, 4] {
        try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
        if Task.isCancelled { return }
        let target = port == nil ? 0 : wanted
        if session.preferredSampleRate != target || target > 0 && session.sampleRate != target {
          try? session.setPreferredSampleRate(target)
        }
        if target == 0 || session.sampleRate == target { break }
      }
      report()
    }
  }

  private static func report() {
    let live = port != nil && wanted > 0 && session.sampleRate == wanted
    channel?.invokeMethod("usbChanged", arguments: live ? ["rate": Int(wanted)] : nil)
  }
}
