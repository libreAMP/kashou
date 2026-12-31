import AppIntents
import Foundation

struct NowPlaying: Codable, Equatable {
  var title: String?
  var artist: String?
  var playing = false
  var color: [Double] = [0.16, 0.15, 0.2]

  static let kind = "player"

  private static let group =
    (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String])?
    .first { $0.contains("kashou") } ?? "group.com.libreamp.kashou"
  private static let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
  static let art = folder?.appendingPathComponent("art.jpg")
  private static let file = folder?.appendingPathComponent("playing.json")

  static func load() -> NowPlaying {
    guard let file, let data = try? Data(contentsOf: file) else { return NowPlaying() }
    return (try? JSONDecoder().decode(NowPlaying.self, from: data)) ?? NowPlaying()
  }

  func save() {
    guard let file = Self.file else { return }
    try? JSONEncoder().encode(self).write(to: file, options: .atomic)
  }
}

@available(iOS 17.0, *)
struct PressIntent: AudioPlaybackIntent {
  static let title: LocalizedStringResource = "Player button"
  static let isDiscoverable = false

  @Parameter(title: "Button")
  var button: String

  init() {}

  init(_ button: String) {
    self.button = button
  }

  func perform() async throws -> some IntentResult {
    #if !WIDGET
    if await !PlayerWidget.press(button) { throw needsToContinueInForegroundError() }
    #endif
    return .result()
  }
}

#if !WIDGET
@available(iOS 17.0, *)
extension PressIntent: ForegroundContinuableIntent {}
#endif
