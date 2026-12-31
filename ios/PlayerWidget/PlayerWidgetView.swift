import SwiftUI
import WidgetKit

struct PlayerEntry: TimelineEntry {
  var date = Date()
  var song = NowPlaying()
  var art: UIImage?
}

struct PlayerProvider: TimelineProvider {
  private var entry: PlayerEntry {
    PlayerEntry(song: .load(), art: NowPlaying.art.flatMap { UIImage(contentsOfFile: $0.path) })
  }

  func placeholder(in context: Context) -> PlayerEntry { PlayerEntry() }

  func getSnapshot(in context: Context, completion: @escaping (PlayerEntry) -> Void) { completion(entry) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PlayerEntry>) -> Void) {
    completion(Timeline(entries: [entry], policy: .never))
  }
}

struct PlayerWidgetView: View {
  let entry: PlayerEntry
  let wide: Bool

  private var song: NowPlaying { entry.song }

  var body: some View {
    Group {
      if wide {
        HStack(spacing: 16) {
          cover.aspectRatio(1, contentMode: .fit)
          VStack(alignment: .leading, spacing: 0) {
            names
            Spacer(minLength: 8)
            HStack {
              button("previous", "backward.fill", "Previous", size: 20)
              Spacer()
              toggle(size: 48)
              Spacer()
              button("next", "forward.fill", "Next", size: 20)
            }
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top) {
            cover.frame(width: 68, height: 68)
            Spacer(minLength: 8)
            toggle(size: 40)
          }
          Spacer(minLength: 8)
          names
        }
      }
    }
    .foregroundStyle(.white)
  }

  private var names: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(song.title ?? "Kashou").font(.headline).lineLimit(wide ? 2 : 1)
      Text(song.title == nil ? "Tap to pick a song" : song.artist ?? "")
        .font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var cover: some View {
    ZStack {
      Color.white.opacity(0.14)
      if let art = entry.art {
        fullColor(Image(uiImage: art).resizable()).scaledToFill()
      } else {
        Image(systemName: "music.note").font(.title2).foregroundStyle(.white.opacity(0.7))
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func fullColor(_ image: Image) -> some View {
    if #available(iOS 18.0, *) { image.widgetAccentedRenderingMode(.fullColor) } else { image }
  }

  private func toggle(size: CGFloat) -> some View {
    button("toggle", song.playing ? "pause.fill" : "play.fill", song.playing ? "Pause" : "Play", size: size * 0.42)
      .frame(width: size, height: size)
      .background(.white.opacity(0.18), in: Circle())
  }

  @ViewBuilder
  private func button(_ name: String, _ icon: String, _ label: String, size: CGFloat) -> some View {
    let image = Image(systemName: icon).font(.system(size: size, weight: .semibold))
      .frame(minWidth: 40, minHeight: 40).contentShape(Rectangle())
    if #available(iOS 17.0, *) {
      Button(intent: PressIntent(name)) { image }.buttonStyle(.plain).accessibilityLabel(label)
    } else {
      image.accessibilityHidden(true)
    }
  }
}

struct PlayerWidgetRoot: View {
  @Environment(\.widgetFamily) private var family
  let entry: PlayerEntry

  private var background: some View {
    let c = entry.song.color
    let color = Color(red: c[0], green: c[1], blue: c[2])
    return LinearGradient(colors: [color, color.opacity(0.75)], startPoint: .top, endPoint: .bottom)
      .background(.black)
  }

  var body: some View {
    let view = PlayerWidgetView(entry: entry, wide: family != .systemSmall)
    if #available(iOS 17.0, *) {
      view.containerBackground(for: .widget) { background }
    } else {
      view.padding(16).background(background)
    }
  }
}

@main
struct PlayerWidgetBundle: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: NowPlaying.kind, provider: PlayerProvider()) { PlayerWidgetRoot(entry: $0) }
      .configurationDisplayName("Now playing")
      .description("See and control the song that is playing.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}
