// Copyright 2026 The Music Browser Authors. MPL-2.0.

import AVKit
import BraveUI
import Data
import DesignSystem
import Playlist
import Strings
import SwiftUI

/// Fair Music Browser v3 "Sleeve": Now Playing. A wash of the artwork's colour over the paper,
/// the cover standing in front of its record, the title in serif, the scrubber, the transport
/// around a round play key, and Up next as a card at the bottom. Replaces Brave's
/// `PlaybackControlsView` in `MediaContentView`; `artwork` is Brave's video surface + sleeve.
struct FairNowPlayingView<Artwork: View>: View {
  @ObservedObject var model: PlayerModel
  var selectedItem: PlaylistItem
  var onUpNext: () -> Void
  var artwork: Artwork

  @ObservedObject private var status = FairLibraryStatus.shared
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.colorScheme) private var colorScheme
  @StateObject private var washLoader = MediaThumbnailLoader()
  @State private var washColor: Color?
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

  /// The cover is 87% of the width between the 24 pt margins (its record peeks out to the
  /// right), shrinking (to 160 pt at least) so the transport stays on screen at large text sizes;
  /// past that the page scrolls.
  private func coverSide(in size: CGSize) -> CGFloat {
    let width = max(0, size.width - 48) * 0.87
    guard controlsHeight > 0 else { return width }
    let fittingHeight = size.height - controlsHeight - 24
    return min(width, max(160, fittingHeight))
  }

  var body: some View {
    GeometryReader { proxy in
      let side = coverSide(in: proxy.size)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          cover(side: side)
            .padding(.top, 12)
          // Keep the transport in place when the next title wraps to two lines.
          Spacer(minLength: 0)
          controls
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { controlsHeight = $0 }
        }
        .frame(minHeight: proxy.size.height)
        .padding(.horizontal, 24)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background(alignment: .top) {
      // The wash: the artwork's average colour fading into the paper.
      if let washColor {
        RadialGradient(
          colors: [washColor.opacity(colorScheme == .dark ? 0.45 : 0.32), .clear],
          center: UnitPoint(x: 0.5, y: 0.05),
          startRadius: 0,
          endRadius: 520
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
      }
    }
    .task(id: selectedItem.id) {
      washColor = nil
      guard let assetURL = URL(string: selectedItem.mediaSrc),
        let pageURL = URL(string: selectedItem.pageSrc)
      else { return }
      try? await washLoader.loadThumbnail(assetURL: assetURL, pageURL: pageURL)
      if let image = washLoader.image, let average = FairArtwork.averageColor(of: image) {
        withAnimation(.easeOut(duration: 0.4)) { washColor = Color(uiColor: average) }
      }
    }
  }

  /// The cover with its record half out of the sleeve on the right.
  private func cover(side: CGFloat) -> some View {
    ZStack(alignment: .leading) {
      FairRecord(isSpinning: model.isPlaying, labelScale: 0.34) {
        FairItemSleeve(item: selectedItem)
      }
      .frame(width: side * 0.95, height: side * 0.95)
      .offset(x: side * 0.25)
      Color.black
        .frame(width: side, height: side)
        .overlay { artwork.id(selectedItem.id) }
        .clipShape(.rect(cornerRadius: 3))
        .shadow(
          color: Color(red: 0.12, green: 0.06, blue: 0.02).opacity(0.5),
          radius: 16,
          x: 8,
          y: 14
        )
    }
    // The record is drawn past the cover's frame (an offset), into the right margin.
    .frame(width: side, height: side, alignment: .leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var controls: some View {
    let parts = FairTitle.split(selectedItem.name)
    return VStack(alignment: .leading, spacing: 0) {
      Text(parts.title)
        .fairSerif(32, relativeTo: .largeTitle)
        .foregroundStyle(FairSleeveTheme.ink)
        .lineLimit(2)
        .truncationMode(.tail)
        .multilineTextAlignment(.leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, 24)
      if let name = parts.name {
        Text(name)
          .font(.body)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
          .padding(.top, 4)
      }
      keepLine
        .padding(.top, 8)
      FairNowPlayingScrubber(model: model)
        .padding(.top, 20)
      FairTransportControls(
        model: model,
        isPlayDisabled: status.needsInternet(selectedItem)
      )
      .padding(.top, 16)
      FairUpNextCard(model: model, onShowAll: onUpNext)
        .padding(.top, 20)
        .padding(.horizontal, -24)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Only when the song isn't simply kept: keeping, needs internet, or not kept (try again).
  @ViewBuilder private var keepLine: some View {
    if status.needsInternet(selectedItem) {
      Text(Strings.FairMusicUI.needsInternet)
        .fairFont(.bodyCompact01)
        .foregroundStyle(FairSleeveTheme.inkSecondary)
    } else {
      switch status.keepState(for: selectedItem) {
      case .kept:
        EmptyView()
      case .keeping(let fraction):
        FairNumberText(
          String(
            format: Strings.FairMusicUI.keeping,
            fraction.formatted(.percent.precision(.fractionLength(0)))
          ),
          token: .bodyCompact01
        )
        .foregroundStyle(FairSleeveTheme.inkSecondary)
      case .failed, .notKept:
        Button {
          status.retry(selectedItem)
        } label: {
          Text(Strings.FairMusicUI.notKeptTryAgain)
            .fairFont(.bodyCompact01)
            .foregroundStyle(FairSleeveTheme.accent)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      }
    }
  }
}

/// Fair Music Browser v3: the next songs in the queue on a raised card, with the sleep timer and
/// AirPlay beside its heading. The grabber and heading open the whole queue.
private struct FairUpNextCard: View {
  @ObservedObject var model: PlayerModel
  var onShowAll: () -> Void

  @State private var routePickerControl: UIControl?

  private static var visibleCount: Int { 3 }

  private var nextItems: [PlaylistItem] {
    guard let selectedItemID = model.selectedItemID,
      let index = model.itemQueue.firstIndex(of: selectedItemID)
    else { return [] }
    return model.itemQueue[(index + 1)...]
      .prefix(Self.visibleCount)
      .compactMap { PlaylistItem.getItem(id: $0) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: onShowAll) {
        Capsule()
          .fill(FairSleeveTheme.line)
          .frame(width: 36, height: 5)
          .frame(maxWidth: .infinity, minHeight: 20)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Strings.FairMusicUI.upNext)
      HStack(spacing: 4) {
        Button(action: onShowAll) {
          Text(Strings.FairMusicUI.upNext)
            .fairSerif(19, relativeTo: .title3)
            .foregroundStyle(FairSleeveTheme.ink)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        Spacer()
        FairSleepTimerMenu(model: model)
        Button {
          routePickerControl?.sendActions(for: .touchUpInside)
        } label: {
          Image(systemName: "airplayaudio")
            .font(.system(size: 20))
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.FairMusicUI.airPlay)
        .background {
          RoutePickerView.Representable(control: $routePickerControl)
            .opacity(0)
            .accessibilityHidden(true)
        }
      }
      .foregroundStyle(FairSleeveTheme.inkSecondary)
      ForEach(nextItems) { item in
        let parts = FairTitle.split(item.name)
        Button {
          model.selectedItemID = item.id
          Task { await model.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true) }
        } label: {
          HStack(spacing: 12) {
            FairItemSleeve(item: item)
              .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
              Text(parts.title)
                .fairSerif(16)
                .foregroundStyle(FairSleeveTheme.ink)
                .lineLimit(1)
              if let name = parts.name {
                Text(name)
                  .font(.footnote)
                  .foregroundStyle(FairSleeveTheme.inkSecondary)
                  .lineLimit(1)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.duration.isFinite, item.duration > 0,
              item.duration < .greatestFiniteMagnitude
            {
              FairNumberText(Duration.seconds(item.duration).formatted(.timestamp), token: .label01)
                .foregroundStyle(FairSleeveTheme.inkSecondary)
            }
          }
          .padding(.vertical, 6)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
      }
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
        .fill(FairSleeveTheme.raised)
        .shadow(color: Color(red: 0.16, green: 0.09, blue: 0.03).opacity(0.18), radius: 15, y: -6)
        .ignoresSafeArea(edges: .bottom)
    }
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
      .foregroundStyle(FairSleeveTheme.inkSecondary)
      .accessibilityHidden(true)
    }
    .tint(FairSleeveTheme.ink)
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

/// Fair Music Browser v3: shuffle, previous, the round play key, next, repeat. Media controls keep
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
            model.isShuffleEnabled ? FairSleeveTheme.accent : FairSleeveTheme.inkSecondary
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
        glyph("backward.fill", size: 40)
      }
      .accessibilityLabel(Strings.Playlist.accessibilityPreviousItem)
      Spacer(minLength: 4)
      Button {
        model.isPlaying.toggle()
      } label: {
        ZStack {
          Circle()
            .fill(FairSleeveTheme.ink)
            .shadow(
              color: Color(red: 0.12, green: 0.06, blue: 0.02).opacity(0.35),
              radius: 10,
              y: 8
            )
          if model.isLoadingStreamingURL {
            ProgressView()
              .progressViewStyle(.circular)
              .tint(FairSleeveTheme.paper)
          } else {
            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
              .font(.system(size: 30))
              .foregroundStyle(FairSleeveTheme.paper)
          }
        }
        .frame(width: 76, height: 76)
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
        glyph("forward.fill", size: 40)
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
            model.repeatMode == .none ? FairSleeveTheme.inkSecondary : FairSleeveTheme.accent
          )
      } primaryAction: {
        model.repeatMode.cycle()
      }
      .accessibilityLabel(repeatModeLabel)
    }
    .buttonStyle(.plain)
    .foregroundStyle(FairSleeveTheme.ink)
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

/// Fair Music Browser v3: the sleep timer as a moon beside "Up next"; the countdown shows next
/// to it while a timer runs.
private struct FairSleepTimerMenu: View {
  @ObservedObject var model: PlayerModel

  var body: some View {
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
      HStack(spacing: 4) {
        Image(systemName: model.sleepTimerCondition != nil ? "moon.fill" : "moon")
          .font(.system(size: 19))
        let now = Date.now
        if case .date(let fireDate) = model.sleepTimerCondition, fireDate >= now {
          Text(timerInterval: now...fireDate, countsDown: true)
            .monospacedDigit()
            .font(.system(.caption, design: .monospaced))
        }
      }
      .foregroundStyle(
        model.sleepTimerCondition != nil ? FairSleeveTheme.accent : FairSleeveTheme.inkSecondary
      )
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(.rect)
    }
    .menuOrder(.fixed)
    .accessibilityLabel(Strings.FairMusicUI.sleepTimer)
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

  /// Where the queue comes from: a mix, Kept lately, a playlist or All songs.
  private var queueTitle: String {
    if let customQueueTitle = model.customQueueTitle { return customQueueTitle }
    let folder = PlaylistFolder.getFolder(uuid: model.selectedFolderID)
    if folder == nil || folder?.uuid == PlaylistFolder.savedFolderUUID {
      return Strings.FairMusicUI.allSongs
    }
    return folder?.title ?? Strings.FairMusicUI.allSongs
  }

  var body: some View {
    HStack(spacing: 0) {
      Button(action: onClose) {
        Image(systemName: "chevron.down")
          .font(.system(size: 22, weight: .regular))
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .accessibilityLabel(Strings.FairMusicUI.playerClose)
      Spacer(minLength: 8)
      VStack(spacing: 1) {
        Text(Strings.FairMusicUI.playingFrom.uppercased())
          .font(.system(size: 10, weight: .semibold))
          .tracking(1.4)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
        Text(queueTitle)
          .fairSerif(15)
          .foregroundStyle(FairSleeveTheme.ink)
      }
      .lineLimit(1)
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      moreMenu
    }
    .buttonStyle(.plain)
    .foregroundStyle(FairSleeveTheme.ink)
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
