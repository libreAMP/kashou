import AppIntents
import Flutter
import Intents
#if canImport(MediaIntents)
import MediaIntents
#endif

@MainActor
enum Siri {
  private static var channel: FlutterMethodChannel?
  private static var pending: String?
  private(set) static var ready = false

  static func attach(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "com.libreamp.kashou/intent", binaryMessenger: messenger)
    channel?.setMethodCallHandler { call, result in
      guard call.method == "consumeLink" else { return result(FlutterMethodNotImplemented) }
      ready = true
      result(pending)
      pending = nil
      askPermission()
    }
  }

  static func play(_ query: String) {
    var link = URLComponents(string: "kashou://play")!
    link.queryItems = [URLQueryItem(name: "q", value: query)]
    if ready { channel?.invokeMethod("link", arguments: link.string) } else { pending = link.string }
  }

  private static func askPermission() {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let profile = try? Data(contentsOf: url),
      profile.range(of: Data("com.apple.developer.siri".utf8)) != nil
    else { return }
    INPreferences.requestSiriAuthorization { _ in }
  }
}

class PlayMediaHandler: NSObject, INPlayMediaIntentHandling {
  func resolveMediaItems(for intent: INPlayMediaIntent) async -> [INPlayMediaMediaItemResolutionResult] {
    let search = intent.mediaSearch
    let query = [search?.mediaName, search?.artistName, search?.albumName]
      .compactMap { $0 }.joined(separator: " ")
    let item = INMediaItem(identifier: query, title: query, type: .music, artwork: nil)
    return [INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .success(with: item))]
  }

  func handle(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse {
    let ready = await Siri.ready
    await Siri.play(intent.mediaItems?.first?.identifier ?? "")
    return INPlayMediaIntentResponse(code: ready ? .success : .continueInApp, userActivity: nil)
  }
}

@available(iOS 16.0, *)
struct PlaySongIntent: AppIntent {
  static let title: LocalizedStringResource = "Play a song"
  static let openAppWhenRun = true

  @Parameter(title: "Song", requestValueDialog: "What do you want to hear?")
  var song: String

  func perform() async throws -> some IntentResult {
    await Siri.play(song)
    return .result()
  }
}

@available(iOS 16.0, *)
struct KashouShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: PlaySongIntent(),
      phrases: [
        "Play music on \(.applicationName)",
        "Play a song on \(.applicationName)",
        "Play something on \(.applicationName)",
      ],
      shortTitle: "Play a song",
      systemImageName: "music.note"
    )
  }
}

#if canImport(MediaIntents)
@available(iOS 27.0, *)
@AppEntity(schema: .audio.artist)
struct ArtistEntity {
  static let defaultQuery = ArtistQuery()
  let id: String
  var name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(stringLiteral: name) }

  struct ArtistQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [ArtistEntity] { [] }
    func entities(matching string: String) async throws -> [ArtistEntity] { [] }
  }
}

@available(iOS 27.0, *)
@AppEntity(schema: .audio.album)
struct AlbumEntity {
  static let defaultQuery = AlbumQuery()
  let id: String
  var title: String
  var artistName: String
  var artists: [ArtistEntity]
  var universalProductCode: String?
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(stringLiteral: title) }

  struct AlbumQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AlbumEntity] { [] }
  }
}

@available(iOS 27.0, *)
@AppEntity(schema: .audio.song)
struct SongEntity {
  static let defaultQuery = SongQuery()
  let id: String
  var title: String
  var artistName: String
  var composerName: String?
  var albumTitle: String?
  var artists: [ArtistEntity]
  var album: AlbumEntity?
  var composers: [ArtistEntity]
  var internationalStandardRecordingCode: String?
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(stringLiteral: title) }

  init(_ query: String) {
    id = query
    title = query
    artistName = ""
    artists = []
    composers = []
  }

  struct SongQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [SongEntity] { identifiers.map(SongEntity.init) }
    func entities(matching string: String) async throws -> [SongEntity] { [SongEntity(string)] }
  }
}

@available(iOS 27.0, *)
@AppEntity(schema: .audio.warmupAudioQueueResult)
struct WarmupAudioQueueResult {
  static let defaultQuery = WarmupQuery()
  let id: String
  var displayRepresentation: DisplayRepresentation { "Queue" }

  struct WarmupQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [WarmupAudioQueueResult] { [] }
    func entities(matching string: String) async throws -> [WarmupAudioQueueResult] { [] }
  }
}

@available(iOS 27.0, *)
@AppEnum(schema: .audio.playbackAttributes)
enum PlaybackAttributes: String {
  case shuffle
  case `repeat`

  static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
    .shuffle: "Shuffle",
    .`repeat`: "Repeat",
  ]
}

@available(iOS 27.0, *)
@AppEnum(schema: .audio.queueInsertionLocation)
enum QueueInsertionLocation: String {
  case next
  case tail

  static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
    .next: "Play Next",
    .tail: "Play Last",
  ]
}

@available(iOS 27.0, *)
@UnionValue
enum AudioItem {
  case song(SongEntity)
  case artist(ArtistEntity)
}

@available(iOS 27.0, *)
struct AudioItemQuery: IntentValueQuery {
  func values(for input: AudioSearch) async throws -> [AudioItem] {
    switch input.criteria {
    case .searchQuery(let query): return [.song(SongEntity(query))]
    default: return [.song(SongEntity(""))]
    }
  }
}

@available(iOS 27.0, *)
@AppIntent(schema: .audio.playAudio)
struct PlayAudioIntent: AudioPlaybackIntent {
  static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

  var audioEntity: AudioItem
  var playbackAttributes: Set<PlaybackAttributes>
  var warmupAudioQueueResult: WarmupAudioQueueResult?
  var queueLocation: QueueInsertionLocation?

  func perform() async throws -> some IntentResult {
    if await !Siri.ready { try await continueInForeground(alwaysConfirm: false) }
    switch audioEntity {
    case .song(let song): await Siri.play(song.id)
    case .artist(let artist): await Siri.play(artist.name)
    }
    return .result()
  }
}
#endif
