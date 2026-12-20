// Copyright 2026 The Music Browser Authors. MPL-2.0.

import AVKit
import BraveUI
import Data
import DesignSystem
import Playlist
import Strings
import SwiftUI

/// Fair Music Browser v2: Now Playing (DESIGN 4.5, `05-now-playing.png`, always dark). The
/// artwork square on a framed `layer01` tile, the title and name, the keep line, the scrubber,
/// five transport controls around an 80 pt play key, and a labelled row. Replaces Brave's
/// `PlaybackControlsView` in `MediaContentView`; `artwork` is Brave's video surface + sleeve.
struct FairNowPlayingView<Artwork: View>: View {
  @ObservedObject var model: PlayerModel
  var selectedItem: PlaylistItem
  var onUpNext: () -> Void
  var artwork: Artwork

  @ObservedObject private var status = FairLibraryStatus.shared
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.openTabURL) private var openTabURL
  @State private var controlsHeight: CGFloat = 0

  init(
    model: PlayerModel,
    selectedItem: PlaylistItem,
    onUpNext: @escaping () -> Void,
    @ViewBuilder artwork: () -> Artwork
  ) {
    self.model = model
    self.selectedItem = selectedItem
    self.onUpNext = onUpNext
    self.artwork = artwork()
  }

  /// Full width between the 16 pt margins, shrinking (to 160 pt at least) so the transport
  /// stays on screen at large text sizes; past that the page scrolls.
  private func artworkSide(in size: CGSize) -> CGFloat {
    let width = max(0, size.width - 32)
    guard controlsHeight > 0 else { return width }
    let fittingHeight = size.height - controlsHeight - 8
    return min(width, max(160, fittingHeight))
  }

  var body: some View {
    GeometryReader { proxy in
      let side = artworkSide(in: proxy.size)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Color(braveSystemName: .containerBackground)
            .frame(width: side, height: side)
            .overlay { artwork.id(selectedItem.id) }
            .clipped()
            // The square always has an edge, even for all-black artwork.
            .overlay {
              Rectangle().strokeBorder(Color(braveSystemName: .dividerSubtle), lineWidth: 1)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
          // Keep the transport in place when the next title wraps to two lines.
          Spacer(minLength: 0)
          controls
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { controlsHeight = $0 }
        }
        .frame(minHeight: proxy.size.height)
        .padding(.horizontal, 16)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  private var controls: some View {
    let parts = FairTitle.split(selectedItem.name)
    return VStack(alignment: .leading, spacing: 0) {
      Text(parts.title)
        .fairFont(.heading04)
        .fontWeight(.semibold)
        .foregroundStyle(Color(braveSystemName: .textPrimary))
        .lineLimit(2)
        .truncationMode(.tail)
        .multilineTextAlignment(.leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, 20)
      if let name = parts.name {
        Text(name)
          .fairFont(.body02)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
          .padding(.top, 4)
      }
      keepLine
        .padding(.top, 12)
      FairNowPlayingScrubber(model: model)
        .padding(.top, 20)
      FairTransportControls(
        model: model,
        isPlayDisabled: status.needsInternet(selectedItem)
      )
      .padding(.top, 12)
      FairPlayerLabelledRow(model: model, onUpNext: onUpNext)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var keepLine: some View {
    if status.needsInternet(selectedItem) {
      Text(Strings.FairMusicUI.needsInternet)
        .fairFont(.bodyCompact01)
        .foregroundStyle(Color(braveSystemName: .textSecondary))
    } else {
      switch status.keepState(for: selectedItem) {
      case .kept:
        if let pageURL = URL(string: selectedItem.pageSrc), let host = pageURL.host() {
          Button {
            openTabURL(pageURL)
          } label: {
            HStack(spacing: 8) {
              Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color(braveSystemName: .systemfeedbackSuccessIcon))
              Text(String(format: Strings.FairMusicUI.keptFrom, Self.displayHost(host)))
                .multilineTextAlignment(.leading)
              Image(systemName: "arrow.up.right")
                .imageScale(.small)
                .accessibilityHidden(true)
            }
            .fairFont(.bodyCompact01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
            .frame(minHeight: 44)
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
        }
      case .keeping(let fraction):
        FairNumberText(
          String(
            format: Strings.FairMusicUI.keeping,
            fraction.formatted(.percent.precision(.fractionLength(0)))
          ),
          token: .bodyCompact01
        )
        .foregroundStyle(Color(braveSystemName: .textSecondary))
      case .failed, .notKept:
        Button {
          status.retry(selectedItem)
        } label: {
          Text(Strings.FairMusicUI.notKeptTryAgain)
            .fairFont(.bodyCompact01)
            .foregroundStyle(Color(braveSystemName: .systemfeedbackErrorText))
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private static func displayHost(_ host: String) -> String {
    host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }
}

/// Fair Music Browser v2: Carbon slider look over Brave's `MediaScrubber`, with the times in mono
/// ("0:41" and "−1:30").
private struct FairNowPlayingScrubber: View {
  @ObservedObject var model: PlayerModel

  @State private var currentTime: TimeInterval = 0
  @State private var isScrubbing: Bool = false
  @State private var resumePlayingAfterScrub: Bool = false

  private var displayedTime: TimeInterval {
    isScrubbing ? model.currentTime : currentTime
  }

  private var remainingText: String {
    switch model.duration {
    case .seconds(let duration):
      return Duration.seconds(displayedTime - duration).formatted(.timestamp)
        .replacingOccurrences(of: "-", with: "−")
    case .indefinite:
      return Strings.Playlist.liveIndicator
    case .unknown:
      return ""
    }
  }

  var body: some View {
    MediaScrubber(
      currentTime: Binding(
        get: { displayedTime },
        set: { newValue in
          Task { await model.seek(to: newValue, accurately: true) }
        }
      ),
      duration: model.duration,
      isScrubbing: $isScrubbing
    ) {
      HStack {
        FairNumberText(Duration.seconds(displayedTime).formatted(.timestamp), token: .label01)
        Spacer()
        FairNumberText(remainingText, token: .label01)
      }
      .foregroundStyle(Color(braveSystemName: .textSecondary))
      .accessibilityHidden(true)
    }
    .tint(Color(braveSystemName: .iconInteractive))
    .onChange(of: isScrubbing) { _, newValue in
      if newValue {
        resumePlayingAfterScrub = model.isPlaying
        model.pause()
      } else if resumePlayingAfterScrub {
        model.play()
      }
    }
    .task(id: model.isPlayerInForeground, priority: .low) {
      if !model.isPlayerInForeground { return }
      currentTime = model.currentTime
      for await time in model.currentTimeStream {
        currentTime = time
      }
    }
  }
}

/// Fair Music Browser v2: shuffle, previous, the play key, next, repeat. Media controls keep
/// their direction in RTL (HIG), so this row is always laid out left to right.
private struct FairTransportControls: View {
  @ObservedObject var model: PlayerModel
  var isPlayDisabled: Bool

  var body: some View {
    HStack(spacing: 0) {
      Button {
        model.isShuffleEnabled.toggle()
      } label: {
        glyph("shuffle", size: 26)
          .foregroundStyle(
            model.isShuffleEnabled
              ? Color(braveSystemName: .iconInteractive) : Color(braveSystemName: .textSecondary)
          )
      }
      .accessibilityLabel(
        model.isShuffleEnabled
          ? Strings.Playlist.accessibilityShuffleModeOn : Strings.Playlist.accessibilityShuffleModeOff
      )
      Spacer(minLength: 4)
      Button {
        Task { await model.playPreviousItem() }
      } label: {
        glyph("backward.end.fill", size: 40)
      }
      .accessibilityLabel(Strings.Playlist.accessibilityPreviousItem)
      Spacer(minLength: 4)
      Button {
        model.isPlaying.toggle()
      } label: {
        ZStack {
          Rectangle().fill(Color(braveSystemName: .textPrimary))
          if model.isLoadingStreamingURL {
            ProgressView()
              .progressViewStyle(.circular)
              .tint(Color(braveSystemName: .schemesInverseOnSurface))
          } else {
            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
              .font(.system(size: 34))
              .foregroundStyle(Color(braveSystemName: .schemesInverseOnSurface))
          }
        }
        .frame(width: 80, height: 80)
        .opacity(isPlayDisabled ? 0.4 : 1)
      }
      .disabled(isPlayDisabled)
      .accessibilityLabel(
        model.isPlaying ? Strings.Playlist.accessibilityPause : Strings.Playlist.accessibilityPlay
      )
      .accessibilityAddTraits(!model.isPlaying ? .startsMediaSession : [])
      Spacer(minLength: 4)
      Button {
        Task { await model.playNextItem() }
      } label: {
        glyph("forward.end.fill", size: 40)
      }
      .disabled(!model.canPlayNextItem)
      .accessibilityLabel(Strings.Playlist.accessibilityNextItem)
      Spacer(minLength: 4)
      Menu {
        Picker("", selection: $model.repeatMode) {
          Text(Strings.Playlist.repeatModeOptionNone).tag(PlayerModel.RepeatMode.none)
          Text(Strings.Playlist.repeatModeOptionOne).tag(PlayerModel.RepeatMode.one)
          Text(Strings.Playlist.repeatModeOptionAll).tag(PlayerModel.RepeatMode.all)
        }
      } label: {
        glyph(model.repeatMode == .one ? "repeat.1" : "repeat", size: 26)
          .foregroundStyle(
            model.repeatMode == .none
              ? Color(braveSystemName: .textSecondary) : Color(braveSystemName: .iconInteractive)
          )
      } primaryAction: {
        model.repeatMode.cycle()
      }
      .accessibilityLabel(repeatModeLabel)
    }
    .buttonStyle(.plain)
    .foregroundStyle(Color(braveSystemName: .textPrimary))
    .environment(\.layoutDirection, .leftToRight)
  }

  private var repeatModeLabel: String {
    switch model.repeatMode {
    case .none: return Strings.Playlist.accessibilityRepeatModeOff
    case .one: return Strings.Playlist.accessibilityRepeatModeOne
    case .all: return Strings.Playlist.accessibilityRepeatModeAll
    }
  }

  private func glyph(_ systemName: String, size: CGFloat) -> some View {
    Image(systemName: systemName)
      .font(.system(size: size * 0.75))
      .frame(width: max(48, size + 8), height: 48)
      .contentShape(.rect)
  }
}

/// Fair Music Browser v2: Sleep timer, AirPlay and Up next, each an icon over a caption so no
/// glyph is unexplained. At accessibility sizes it wraps to two rows.
private struct FairPlayerLabelledRow: View {
  @ObservedObject var model: PlayerModel
  var onUpNext: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var routePickerControl: UIControl?

  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
        items
      }
    } else {
      HStack(alignment: .top, spacing: 0) {
        items
      }
    }
  }

  @ViewBuilder private var items: some View {
    sleepTimer
    Button {
      routePickerControl?.sendActions(for: .touchUpInside)
    } label: {
      labelled(systemImage: "airplayaudio") {
        Text(Strings.FairMusicUI.airPlay)
      }
    }
    .buttonStyle(.plain)
    .background {
      RoutePickerView.Representable(control: $routePickerControl)
        .opacity(0)
        .accessibilityHidden(true)
    }
    Button(action: onUpNext) {
      labelled(systemImage: "list.bullet") {
        Text(Strings.FairMusicUI.upNext)
      }
    }
    .buttonStyle(.plain)
  }

  private var sleepTimer: some View {
    Menu {
      Section {
        ForEach([600.0, 1200.0, 1800.0, 3600.0], id: \.self) { seconds in
          Button {
            withAnimation(.snappy) {
              model.sleepTimerCondition = .date(.now.addingTimeInterval(seconds))
            }
          } label: {
            Text(
              Duration.seconds(seconds),
              format: .units(allowed: [.hours, .minutes], width: .wide, maximumUnitCount: 1)
            )
          }
        }
        Button {
          withAnimation(.snappy) {
            model.sleepTimerCondition = .itemPlaybackCompletion
          }
        } label: {
          Text(Strings.Playlist.sleepTimerEndOfItem)
        }
      } header: {
        Text(Strings.Playlist.sleepTimerStopPlaybackAfter)
      }
      if model.sleepTimerCondition != nil {
        Divider()
        Button(Strings.Playlist.sleepTimerCancelTimer) {
          withAnimation(.snappy) {
            model.sleepTimerCondition = nil
          }
        }
      }
    } label: {
      labelled(systemImage: "moon", isOn: model.sleepTimerCondition != nil) {
        let now = Date.now
        if case .date(let fireDate) = model.sleepTimerCondition, fireDate >= now {
          Text(timerInterval: now...fireDate, countsDown: true)
            .monospacedDigit()
            .font(.system(.caption, design: .monospaced))
        } else {
          Text(Strings.FairMusicUI.sleepTimer)
        }
      }
    }
    .menuOrder(.fixed)
  }

  private func labelled<Caption: View>(
    systemImage: String,
    isOn: Bool = false,
    @ViewBuilder caption: () -> Caption
  ) -> some View {
    VStack(spacing: 6) {
      Image(systemName: systemImage)
        .font(.system(size: 22))
        .accessibilityHidden(true)
      caption()
        .fairFont(.label01)
        .multilineTextAlignment(.center)
    }
    .foregroundStyle(
      isOn ? Color(braveSystemName: .iconInteractive) : Color(braveSystemName: .textSecondary)
    )
    .frame(maxWidth: .infinity, minHeight: 56)
    .contentShape(.rect)
  }
}

/// Fair Music Browser v2: Now Playing's top bar, in the player's toolbar slot: collapse chevron,
/// "All music" over "2 of 212", and More (speed, full screen for video, share, open page, delete).
struct FairNowPlayingBar: View {
  @ObservedObject var model: PlayerModel
  var selectedItem: PlaylistItem
  var onClose: () -> Void

  @Environment(\.openTabURL) private var openTabURL
  @Environment(\.toggleFullScreen) private var toggleFullScreen

  private var folderTitle: String {
    let folder = PlaylistFolder.getFolder(uuid: model.selectedFolderID)
    if folder == nil || folder?.uuid == PlaylistFolder.savedFolderUUID {
      return Strings.FairMusicUI.allMusic
    }
    return folder?.title ?? Strings.FairMusicUI.allMusic
  }

  private var positionText: String? {
    guard let index = model.itemQueue.firstIndex(of: selectedItem.id) else { return nil }
    return String(
      format: Strings.FairMusicUI.playerPosition,
      (index + 1).formatted(),
      model.itemQueue.count.formatted()
    )
  }

  var body: some View {
    HStack(spacing: 0) {
      Button(action: onClose) {
        Image(systemName: "chevron.down")
          .font(.system(size: 20, weight: .regular))
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .accessibilityLabel(Strings.FairMusicUI.playerClose)
      Spacer(minLength: 8)
      VStack(spacing: 0) {
        Text(folderTitle)
          .fairFont(.label01)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
        if let positionText {
          FairNumberText(positionText, token: .label01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
        }
      }
      .lineLimit(1)
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      moreMenu
    }
    .buttonStyle(.plain)
    .foregroundStyle(Color(braveSystemName: .textPrimary))
  }

  private var moreMenu: some View {
    Menu {
      Picker(selection: $model.playbackSpeed) {
        ForEach(PlayerModel.PlaybackSpeed.supportedSpeeds) { speed in
          Text(verbatim: "\(speed.rate.formatted())×").tag(speed)
        }
      } label: {
        Label(Strings.FairMusicUI.playbackSpeed, systemImage: "gauge.with.dots.needle.33percent")
      }
      .pickerStyle(.menu)
      .disabled(model.duration.isIndefinite)
      if selectedItem.mimeType.hasPrefix("video") {
        Button {
          withAnimation(.snappy(duration: 0.3, extraBounce: 0.1)) {
            toggleFullScreen()
          }
        } label: {
          Label(Strings.FairMusicUI.fullScreen, systemImage: "arrow.up.left.and.arrow.down.right")
        }
      }
      if let pageURL = URL(string: selectedItem.pageSrc) {
        ShareLink(item: pageURL) {
          Label(Strings.FairMusicUI.share, systemImage: "square.and.arrow.up")
        }
        Button {
          openTabURL(pageURL)
        } label: {
          Label(Strings.FairMusicUI.openPage, systemImage: "safari")
        }
      }
      Divider()
      Button(role: .destructive) {
        let item = selectedItem
        Task {
          await PlaylistManager.shared.delete(item: .init(item: item))
          if model.selectedItemID == item.id {
            model.selectedItemID = nil
          }
        }
      } label: {
        Label(Strings.FairMusicUI.delete, systemImage: "trash")
      }
    } label: {
      Image(systemName: "ellipsis")
        .font(.system(size: 20))
        .frame(width: 44, height: 44)
        .contentShape(.rect)
    }
    .accessibilityLabel(Strings.FairMusicUI.more)
  }
}
