import Flutter
import ImageIO
import UIKit
import WidgetKit

@MainActor
enum PlayerWidget {
  private static var channel: FlutterMethodChannel?
  private static var pending: String?
  private static var ready = false
  private static var song = NowPlaying()

  static func attach(_ messenger: FlutterBinaryMessenger) {
    ready = false
    channel = FlutterMethodChannel(name: "com.libreamp.kashou/widget", binaryMessenger: messenger)
    channel?.setMethodCallHandler { call, result in
      guard call.method == "show", let args = call.arguments as? [String: Any] else {
        return result(FlutterMethodNotImplemented)
      }
      show(args)
      result(nil)
      ready = true
      if let button = pending { channel?.invokeMethod(button, arguments: nil) }
      pending = nil
    }
  }

  static func press(_ button: String) async -> Bool {
    guard ready, let channel else {
      pending = button
      return false
    }
    await withCheckedContinuation { done in
      channel.invokeMethod(button, arguments: nil) { _ in done.resume() }
    }
    return true
  }

  static func stop() {
    song.playing = false
    song.save()
    WidgetCenter.shared.reloadTimelines(ofKind: NowPlaying.kind)
  }

  private static func show(_ args: [String: Any]) {
    song.title = args["title"] as? String
    song.artist = args["artist"] as? String
    song.playing = args["playing"] as? Bool ?? false
    if let art = args["art"], let file = NowPlaying.art {
      let cover = (art as? FlutterStandardTypedData).flatMap { shrink($0.data, to: 400) }
      if let cover {
        try? cover.jpegData(compressionQuality: 0.85)?.write(to: file, options: .atomic)
      } else {
        try? FileManager.default.removeItem(at: file)
      }
      song.color = cover?.cgImage.flatMap(tint) ?? NowPlaying().color
    }
    song.save()
    WidgetCenter.shared.reloadTimelines(ofKind: NowPlaying.kind)
  }

  private static func shrink(_ data: Data, to size: Int) -> UIImage? {
    let options = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceThumbnailMaxPixelSize: size,
    ] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    else { return nil }
    return UIImage(cgImage: image)
  }

  private static func tint(_ image: CGImage) -> [Double]? {
    var pixel = [UInt8](repeating: 0, count: 4)
    guard let context = CGContext(
      data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let rgb = pixel.prefix(3).map { Double($0) / 255 }
    let light = 0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2]
    return rgb.map { $0 * min(1, 0.32 / max(light, 0.01)) }
  }
}
