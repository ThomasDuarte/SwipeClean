//
//  AssetVideoPlayerView.swift
//  SwipeClean
//
//  Autoplaying, looping video preview for a video card: an `AVPlayer` driven
//  through a bare `AVPlayerLayer` (no AVKit chrome) plus a custom scrub bar.
//

import AVFoundation
import SwiftUI

/// Video counterpart to `AssetImageView`.
///
/// Only the top card of the stack should ever be `isActive` — the peeking
/// "next" card stays on its poster frame so no second player is decoding in
/// the background. `dragTranslation` lets the enclosing swipe gesture pause
/// playback the instant a decision starts, and resume it if the drag is
/// cancelled back to zero.
struct AssetVideoPlayerView: View {
    let asset: MediaAsset
    var isActive: Bool
    var dragTranslation: CGFloat = 0

    /// Persisted across cards and app launches, so the user mutes/unmutes once
    /// instead of having to redo it on every video card.
    @AppStorage("isVideoMuted") private var isMuted = false

    @State private var player: AVPlayer?
    @State private var duration: Double = 0
    @State private var currentTime: Double = 0
    @State private var isScrubbing = false
    @State private var timeObserverToken: Any?
    @State private var endObserver: NSObjectProtocol?

    /// Drag distance past which the swipe gesture counts as "started".
    private let pauseDeadzone: CGFloat = 4

    var body: some View {
        ZStack(alignment: .bottom) {
            if let player {
                VideoPlayerLayerView(player: player)
            } else {
                AssetImageView(asset: asset)
            }

            if duration > 0 {
                scrubBar
            }
        }
        .background(Color.black)
        .overlay(alignment: .topTrailing) { muteButton.padding(12) }
        .task(id: asset.id) {
            // Always tear down the previous asset's player first: this view's
            // tree position is reused across swipes (the peeking "next" slot
            // never disappears), so `.onDisappear` alone would leave a stale
            // player/observer pair alive when `asset` changes underneath it —
            // which previously let the same cached `AVPlayerItem` end up
            // attached to two `AVPlayer`s at once and crash.
            tearDown()
            guard isActive else { return }
            await setUpPlayer()
        }
        .onDisappear { tearDown() }
        .onChange(of: isActive) { _, active in
            guard !isScrubbing else { return }
            guard active else { player?.pause(); return }
            if player != nil {
                player?.play()
            } else {
                Task { await setUpPlayer() }
            }
        }
        .onChange(of: dragTranslation) { _, value in
            guard isActive, !isScrubbing else { return }
            if abs(value) > pauseDeadzone {
                player?.pause()
            } else {
                player?.play()
            }
        }
        .onChange(of: isMuted) { _, muted in
            player?.isMuted = muted
        }
    }

    private var muteButton: some View {
        Button {
            isMuted.toggle()
        } label: {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.45), in: Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Scrub bar

    private var scrubFraction: Double {
        duration > 0 ? min(max(currentTime / duration, 0), 1) : 0
    }

    /// Hit area is taller than the visible track so scrubbing stays easy to
    /// grab; `.highPriorityGesture` makes this win over the card's own swipe
    /// gesture, which would otherwise consume the same horizontal drag.
    private var scrubBar: some View {
        GeometryReader { barProxy in
            VStack {
                Spacer()
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25))
                    Capsule().fill(.white)
                        .frame(width: barProxy.size.width * scrubFraction)
                }
                .frame(height: 4)
                Spacer()
            }
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isScrubbing = true
                        player?.pause()
                        let fraction = min(max(value.location.x / barProxy.size.width, 0), 1)
                        currentTime = fraction * duration
                    }
                    .onEnded { value in
                        let fraction = min(max(value.location.x / barProxy.size.width, 0), 1)
                        seek(to: fraction * duration)
                    }
            )
        }
        .frame(height: 28)
        .padding(.horizontal, 16)
        .padding(.bottom, 64)
    }

    private func seek(to time: Double) {
        guard let player else { isScrubbing = false; return }
        let target = CMTime(seconds: time, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
            Task { @MainActor in
                isScrubbing = false
                if isActive { player.play() }
            }
        }
    }

    // MARK: - Lifecycle

    private func setUpPlayer() async {
        guard let item = await PhotoLibraryService.shared.playerItem(for: asset) else { return }

        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .none
        newPlayer.isMuted = isMuted
        duration = asset.duration
        player = newPlayer

        timeObserverToken = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { time in
            guard !isScrubbing else { return }
            currentTime = time.seconds
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            currentTime = 0
            newPlayer.seek(to: .zero)
            if isActive { newPlayer.play() }
        }

        if isActive {
            newPlayer.play()
        }
    }

    private func tearDown() {
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        player?.pause()
        player = nil
        timeObserverToken = nil
        endObserver = nil
    }
}
