//
//  NowPlayingExpandedNotchView.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 4/14/26.
//

import SwiftUI
internal import AppKit

struct NowPlayingExpandedNotchView: View {
    @Environment(\.notchScale) var scale
    @Environment(\.isNotchlessScreen) var isNotchlessScreen
    @Environment(\.locale) private var locale
    
    @ObservedObject var nowPlayingViewModel: NowPlayingViewModel
    @ObservedObject var settings: MediaAndFilesSettingsStore
    @ObservedObject var applicationSettings: ApplicationSettingsStore
    
    let onOpenPlaybackSource: @MainActor () -> Void
    
    @State private var scrubProgress: CGFloat?
    @State private var hasAppeared = false
    private let detailedPresentationSource = "nowPlaying.notch.expanded"
    
    private var resolvedSnapshot: NowPlayingSnapshot {
        nowPlayingViewModel.snapshot ?? NowPlayingSnapshot(
            title: locale.dn("notch.nowPlaying.nothingPlaying", fallback: "Nothing Playing"),
            artist: locale.dn("notch.nowPlaying.startPlayback", fallback: "Start playback to see live metadata"),
            album: "Nothing Playing",
            duration: 0,
            elapsedTime: 0,
            playbackRate: 0,
            artworkData: nil,
            refreshedAt: .now
        )
    }
    
    var body: some View {
        let snapshot = resolvedSnapshot

        return TimelineView(.periodic(from: .now, by: progressTick(for: snapshot))) { context in
            timelineContent(snapshot: snapshot, at: context.date)
        }
        .onAppear {
            nowPlayingViewModel.setDetailedPresentationActive(
                true,
                source: detailedPresentationSource
            )
            hasAppeared = true
        }
        .onDisappear {
            nowPlayingViewModel.setDetailedPresentationActive(
                false,
                source: detailedPresentationSource
            )
            hasAppeared = false
        }
    }

    private func timelineContent(snapshot: NowPlayingSnapshot, at date: Date) -> some View {
        let elapsedTime = nowPlayingViewModel.snapshot != nil ? nowPlayingViewModel.elapsedTime(at: date) : snapshot.elapsedTime
        let progress = progressValue(elapsedTime: elapsedTime, duration: snapshot.duration)
        let displayedProgress = min(max(scrubProgress ?? progress, 0), 1)
        let displayedElapsedTime = snapshot.duration > 0 ? TimeInterval(displayedProgress) * snapshot.duration : elapsedTime
        let appearance = settings.nowPlayingAppearanceOptions

        return HStack(alignment: .top, spacing: 14) {
            artworkSection(snapshot: snapshot)
                .modifier(NowPlayingStaggeredEntrance(index: 0, isVisible: hasAppeared))

            VStack(alignment: .leading, spacing: 0) {
                headerSection(snapshot: snapshot)
                    .modifier(NowPlayingStaggeredEntrance(index: 1, isVisible: hasAppeared))

                Spacer(minLength: 0)

                NotchTimelineBar(
                    progress: displayedProgress,
                    displayedElapsedTime: displayedElapsedTime,
                    duration: snapshot.duration,
                    isInteractive: snapshot.duration > 0,
                    onScrubChanged: { newProgress in
                        scrubProgress = newProgress
                    },
                    onScrubEnded: { newProgress in
                        nowPlayingViewModel.seek(to: snapshot.duration * TimeInterval(newProgress))
                        scrubProgress = nil
                    }
                )
                .modifier(NowPlayingStaggeredEntrance(index: 2, isVisible: hasAppeared))

                Spacer(minLength: 0)

                controlsSection(snapshot: snapshot, appearance: appearance)
                    .modifier(NowPlayingStaggeredEntrance(index: 3, isVisible: hasAppeared))
            }
            .frame(height: 96)
        }
        .padding(.horizontal, isNotchlessScreen ? 16 : 22)
        .padding(.bottom, isNotchlessScreen ? 22 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder
    private func artworkSection(snapshot: NowPlayingSnapshot) -> some View {
        Button(action: {
            openPlaybackSource()
        }) {
            ArtworkView(
                nowPlayingViewModel: nowPlayingViewModel,
                width: 84,
                height: 84,
                cornerRadius: 12,
                usesFlipAnimation: true
            )
            .overlay(alignment: .bottomTrailing) {
                PlaybackSourceBadge(
                    bundleIdentifier: snapshot.playbackSource?.preferredBundleIdentifier
                )
                .offset(x: 6, y: 5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlaybackSourceButtonStyle())
        .disabled(!nowPlayingViewModel.canOpenPlaybackSource)
    }

    @ViewBuilder
    private func headerSection(snapshot: NowPlayingSnapshot) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: {
                openPlaybackSource()
            }) {
                VStack(alignment: .leading, spacing: 1) {
                    MarqueeText(
                        .constant(displayTitle(for: snapshot)),
                        font: .system(size: 14, weight: .semibold),
                        nsFont: .headline,
                        textColor: .white,
                        backgroundColor: .clear,
                        minDuration: 2.0,
                        frameWidth: 170
                    )

                    MarqueeText(
                        .constant(displayArtist(for: snapshot)),
                        font: .system(size: 12, weight: .regular),
                        nsFont: .subheadline,
                        textColor: .white.opacity(0.5),
                        backgroundColor: .clear,
                        minDuration: 3.0,
                        frameWidth: 170
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PlaybackSourceButtonStyle())
            .disabled(!nowPlayingViewModel.canOpenPlaybackSource)

            Spacer(minLength: 0)

            LightweightNowPlayingEqualizerView(
                isPlaying: snapshot.isPlaying,
                colors: [
                    nowPlayingViewModel.artworkPalette.equalizerHighlightColor,
                    nowPlayingViewModel.artworkPalette.equalizerBaseColor
                ],
                barHeight: 15,
                barWidth: 2
            )
            .frame(width: 16, height: 14)
        }
    }

    @ViewBuilder
    private func controlsSection(snapshot: NowPlayingSnapshot, appearance: NowPlayingAppearanceOptions) -> some View {
        ZStack {
            HStack(spacing: 12) {
                PlayerControlButton(
                    systemImage: "backward.fill",
                    fontSize: 16,
                    width: 30,
                    height: 28,
                    feedbackStyle: .backward
                ) {
                    nowPlayingViewModel.previousTrack()
                }

                PlayerControlButton(
                    systemImage: snapshot.isPlaying ? "pause.fill" : "play.fill",
                    fontSize: 20,
                    width: 34,
                    height: 30,
                    feedbackStyle: .playPause
                ) {
                    nowPlayingViewModel.togglePlayPause()
                }

                PlayerControlButton(
                    systemImage: "forward.fill",
                    fontSize: 16,
                    width: 30,
                    height: 28,
                    feedbackStyle: .forward
                ) {
                    nowPlayingViewModel.nextTrack()
                }
            }

            HStack {
                if appearance.showsFavoriteButton {
                    FavoriteTrackButton(
                        nowPlayingViewModel: nowPlayingViewModel,
                        width: 28,
                        height: 28,
                        fontSize: 14
                    )
                }

                Spacer()

                if appearance.showsOutputDeviceButton {
                    AudioOutputRoutePickerButton(
                        nowPlayingViewModel: nowPlayingViewModel,
                        width: 28,
                        height: 28,
                        fontSize: 14
                    )
                }
            }
        }
    }

    private func displayTitle(for snapshot: NowPlayingSnapshot) -> String {
        snapshot.title.trimmed.isEmpty ? locale.dn("notch.nowPlaying.unknownTrack", fallback: "Unknown Track") : snapshot.title
    }
    
    private func displayArtist(for snapshot: NowPlayingSnapshot) -> String {
        snapshot.artist.trimmed.isEmpty ? locale.dn("notch.nowPlaying.unknownArtist", fallback: "Unknown Artist") : snapshot.artist
    }
    
    private func displayAlbum(for snapshot: NowPlayingSnapshot) -> String {
        snapshot.album.trimmed.isEmpty ? locale.dn("notch.nowPlaying.unknownAlbum", fallback: "Unknown Album") : snapshot.album
    }
    
    private func progressValue(elapsedTime: TimeInterval, duration: TimeInterval) -> CGFloat {
        guard duration > 0 else { return 0 }
        return min(max(CGFloat(elapsedTime / duration), 0), 1)
    }
    
    private func formattedTime(_ time: TimeInterval) -> String {
        guard time.isFinite else { return "--:--" }
        
        let totalSeconds = max(0, Int(time.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func playbackStatusColor(for snapshot: NowPlayingSnapshot) -> Color {
        if nowPlayingViewModel.snapshot == nil {
            return .white.opacity(0.48)
        }
        
        return snapshot.isPlaying ?
        Color(red: 0.97, green: 0.73, blue: 0.32) :
            .white.opacity(0.48)
    }

    private func progressTick(for snapshot: NowPlayingSnapshot) -> TimeInterval {
        snapshot.isPlaying ? 0.25 : 30.0
    }

    private func openPlaybackSource() {
        guard nowPlayingViewModel.canOpenPlaybackSource else { return }
        nowPlayingViewModel.openPlaybackSource()
        if !applicationSettings.isCloseAtFocusLiveActivityEnabled {
            onOpenPlaybackSource()
        }
    }
}

// MARK: - Components

/// Thin scrub bar with elapsed and remaining time underneath. Grows with a spring on hover or drag.
private struct NotchTimelineBar: View {
    @Environment(\.onScrubbingChanged) private var onScrubbingChanged

    let progress: CGFloat
    let displayedElapsedTime: TimeInterval
    let duration: TimeInterval
    let isInteractive: Bool
    let onScrubChanged: (CGFloat) -> Void
    let onScrubEnded: (CGFloat) -> Void

    @State private var isScrubbing = false
    @State private var isHovering = false

    private var isActive: Bool { isScrubbing || isHovering }

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                let resolvedProgress = min(max(progress, 0), 1)
                let trackHeight: CGFloat = isActive ? 7 : 4

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.18))
                        .frame(height: trackHeight)

                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(isActive ? 0.95 : 0.8))
                        .frame(width: max(proxy.size.width * resolvedProgress, 0), height: trackHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .onHover { hovering in
                    guard isInteractive else { return }
                    isHovering = hovering
                    if !isScrubbing {
                        onScrubbingChanged(hovering)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isInteractive else { return }
                            isScrubbing = true
                            onScrubbingChanged(true)
                            onScrubChanged(progress(at: value.location.x, in: proxy.size.width))
                        }
                        .onEnded { value in
                            guard isInteractive else { return }
                            isScrubbing = false
                            onScrubEnded(progress(at: value.location.x, in: proxy.size.width))
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                onScrubbingChanged(isHovering)
                            }
                        }
                )
            }
            .frame(height: 10)

            HStack {
                Text(formattedTime(displayedElapsedTime))

                Spacer()

                Text(remainingText)
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Color.white.opacity(isActive ? 0.85 : 0.5))
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isActive)
        .onDisappear {
            onScrubbingChanged(false)
        }
    }

    private var remainingText: String {
        guard duration > 0 else { return "--:--" }
        return "-" + formattedTime(max(duration - displayedElapsedTime, 0))
    }

    private func progress(at locationX: CGFloat, in width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        return min(max(locationX / width, 0), 1)
    }

    private func formattedTime(_ time: TimeInterval) -> String {
        guard time.isFinite else { return "--:--" }

        let totalSeconds = max(0, Int(time.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }

        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// Small icon of the app that is playing, shown on the artwork corner.
private struct PlaybackSourceBadge: View {
    let bundleIdentifier: String?

    @State private var icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: icon != nil)
        .task(id: bundleIdentifier) {
            icon = Self.loadIcon(for: bundleIdentifier)
        }
    }

    private static func loadIcon(for bundleIdentifier: String?) -> NSImage? {
        guard let bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }

        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

/// Apple-style staggered spring entrance: each section rises, scales up and unblurs slightly after the previous one.
private struct NowPlayingStaggeredEntrance: ViewModifier {
    let index: Int
    let isVisible: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .scaleEffect(isVisible ? 1 : 0.9, anchor: .bottom)
            .offset(y: isVisible ? 0 : 10)
            .blur(radius: isVisible ? 0 : 4)
            .animation(
                .spring(response: 0.5, dampingFraction: 0.68).delay(Double(index) * 0.05),
                value: isVisible
            )
    }
}
