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

    /// KVO on the item's load status: a corrupt/unreadable video still hands back
    /// an `AVPlayerItem`, but its status flips to `.failed`. We watch it so we can
    /// fall back to the poster instead of showing a permanently black card.
    @State private var statusObserver: NSKeyValueObservation?
    /// `true` once the item failed to load — drives the poster fallback.
    @State private var loadFailed = false

    /// Whether playback is paused *because of* an in-progress swipe. Tracking it
    /// means we pause/resume only on the deadzone transition (not on every drag
    /// tick), and only resume what the drag itself paused.
    @State private var pausedByDrag = false
    /// Guards `setUpPlayer()` so a second `AVPlayer` is never built for this card
    /// while one is mid-setup — that would orphan the first player and its
    /// observers (a leak), even though items themselves are now per-player.
    @State private var isSettingUp = false

    /// Drag distance past which the swipe gesture counts as "started".
    private let pauseDeadzone: CGFloat = 4

    var body: some View {
        ZStack(alignment: .bottom) {
            if let player, !loadFailed {
                VideoPlayerLayerView(player: player)
            } else {
                // Poster frame: shown while loading, and as the fallback for a
                // video that failed to load (still swipeable).
                AssetImageView(asset: asset)
            }

            if duration > 0, !loadFailed {
                scrubBar
            }
        }
        .background(Color.black)
        .overlay(alignment: .topTrailing) { muteButton.padding(12) }
        .task(id: asset.id) {
            // Always tear down the previous asset's player first: this view's
            // tree position is reused across swipes (the peeking "next" slot
            // never disappears), so `.onDisappear` alone would leave a stale
            // player/observer pair alive when `asset` changes underneath it.
            tearDown()
            loadFailed = false
            guard isActive else { return }
            await setUpPlayer()
        }
        .onDisappear { tearDown() }
        .onChange(of: isActive) { _, active in
            guard !isScrubbing else { return }
            guard active else { player?.pause(); return }
            pausedByDrag = false
            if player != nil {
                player?.play()
            } else if !isSettingUp, !loadFailed {
                Task { await setUpPlayer() }
            }
        }
        .onChange(of: dragTranslation) { _, value in
            guard isActive, !isScrubbing, let player else { return }
            let dragging = abs(value) > pauseDeadzone
            // Act only on the transition: pause once when the drag starts,
            // resume once if it is cancelled back inside the deadzone.
            if dragging, !pausedByDrag {
                pausedByDrag = true
                player.pause()
            } else if !dragging, pausedByDrag {
                pausedByDrag = false
                player.play()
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
        guard duration > 0 else { return 0 }
        let fraction = currentTime / duration
        // `currentTime` can briefly be NaN/±inf on a stalled or odd asset;
        // feeding that into a frame width crashes CoreGraphics, so clamp it.
        return fraction.isFinite ? min(max(fraction, 0), 1) : 0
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
                        guard barProxy.size.width > 0 else { return }
                        let fraction = min(max(value.location.x / barProxy.size.width, 0), 1)
                        currentTime = fraction * duration
                    }
                    .onEnded { value in
                        guard barProxy.size.width > 0 else { isScrubbing = false; return }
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
        guard let player, time.isFinite else { isScrubbing = false; return }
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
        // Never build a second player for this card on top of an existing one (or
        // while one is mid-setup): it would orphan the first player and its
        // observers.
        guard !isSettingUp, player == nil else { return }
        isSettingUp = true
        defer { isSettingUp = false }

        guard let item = await PhotoLibraryService.shared.playerItem(for: asset) else {
            loadFailed = true
            return
        }

        // The card may have been swiped away (or torn down) while we awaited the
        // item on a slow/iCloud video. Bail rather than attach a player to a card
        // that is gone — that would leak the player and its periodic observer.
        guard !Task.isCancelled, isActive, player == nil else { return }

        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .none
        newPlayer.isMuted = isMuted
        duration = asset.duration.isFinite ? asset.duration : 0
        player = newPlayer

        // `.initial` as well as `.new` so the status is evaluated immediately on
        // attach, not only on a later change — a quickly-failing item still falls
        // back to the poster instead of showing a permanently black card.
        statusObserver = item.observe(\.status, options: [.initial, .new]) { item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in
                loadFailed = true
                tearDown()
            }
        }

        timeObserverToken = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { time in
            guard !isScrubbing else { return }
            let seconds = time.seconds
            if seconds.isFinite { currentTime = seconds }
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
        statusObserver?.invalidate()
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        player?.pause()
        // Detach the item from the player explicitly so its decode resources are
        // released promptly, rather than waiting for the player to deallocate.
        player?.replaceCurrentItem(with: nil)
        player = nil
        statusObserver = nil
        timeObserverToken = nil
        endObserver = nil
        pausedByDrag = false
    }
}
