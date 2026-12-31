import AVFoundation
#if os(macOS)
import FlutterMacOS
#else
import Flutter
#endif

enum Waveform {
  static func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.libreamp.kashou/waveform", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      guard call.method == "read", let path = args?["path"] as? String, let bars = args?["bars"] as? Int else {
        return result(FlutterMethodNotImplemented)
      }
      DispatchQueue.global(qos: .utility).async {
        let levels = try? read(path, bars: bars)
        DispatchQueue.main.async { result(levels) }
      }
    }
  }

  static func read(_ path: String, bars: Int) throws -> [Double]? {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let total = file.length
    guard total > 0, bars > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 32768)
    else { return nil }
    var sums = [Double](repeating: 0, count: bars)
    var counts = [Double](repeating: 0, count: bars)
    var at: AVAudioFramePosition = 0
    while at < total {
      try file.read(into: buffer)
      let frames = Int(buffer.frameLength)
      guard frames > 0, let samples = buffer.floatChannelData?[0] else { break }
      for i in stride(from: 0, to: frames, by: 4) {
        let bar = min(bars - 1, Int((at + Int64(i)) * Int64(bars) / total))
        sums[bar] += Double(samples[i] * samples[i])
        counts[bar] += 1
      }
      at += Int64(frames)
    }
    return zip(sums, counts).map { $1 == 0 ? 0 : ($0 / $1).squareRoot() }
  }
}
