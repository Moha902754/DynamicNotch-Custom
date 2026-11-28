//
//  NowPlayingMinimalNotchView.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 4/14/26.
//

import SwiftUI

struct NowPlayingMinimalNotchView: View {
    @Environment(\.notchScale) var scale
    @Environment(\.isNotchlessScreen) var isNotchlessScreen
    
    @ObservedObject var nowPlayingViewModel: NowPlayingViewModel
    @ObservedObject var settings: MediaAndFilesSettingsStore
    
    private var resolvedSnapshot: NowPlayingSnapshot {
        nowPlayingViewModel.snapshot ?? NowPlayingSnapshot(
            title: "Nothing Playing",
            artist: "Nothing artists",
            album: "",
            duration: 0,
            elapsedTime: 0,
            playbackRate: 0,
            artworkData: nil,
            refreshedAt: .now
        )
    }
    
    var body: some View {
        let snapshot = resolvedSnapshot
        HStack {
            ArtworkView(
                nowPlayingViewModel: nowPlayingViewModel,
                width: isNotchlessScreen ? 18 : 20,
                height: isNotchlessScreen ? 18 : 20,
                cornerRadius: 6,
                usesFlipAnimation: true
            )
            
            Spacer()
            
            LightweightNowPlayingEqualizerView(
                isPlaying: snapshot.isPlaying,
                colors: [
                    nowPlayingViewModel.artworkPalette.equalizerHighlightColor,
                    nowPlayingViewModel.artworkPalette.equalizerBaseColor
                ],
                barHeight: isNotchlessScreen ? 16 : 18,
                barWidth: 2.1
            )
            .frame(width: 18, height: 18)
        }
        .padding(.leading, isNotchlessScreen ? 8.scaled(by: scale) : 18.scaled(by: scale))
        .padding(.trailing, isNotchlessScreen ? 12.scaled(by: scale) : 20.scaled(by: scale))
    }
}
