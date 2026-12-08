import AVFoundation
import Combine
import MediaPlayer
import Network
import SwiftUI
import UIKit

/// Plays the station's Icecast stream and owns everything the system needs to keep
/// that audio alive behind a locked screen: the audio session, the now playing
/// info center entry and the remote command handlers.
///
/// A live stream has no position, so every seek related remote command is
/// disabled and `MPNowPlayingInfoPropertyIsLiveStream` is set. Pausing tears
/// the player item down rather than holding a buffer, and playing builds a
/// fresh one, so resuming always joins the stream at the live edge instead of
/// replaying stale audio.
/// Audio session calls are synchronous and blocking. On the main thread
/// `setActive` trips the AVAudioSession hang risk diagnostic, so all session
/// work happens here instead. The async `activate(options:)` API would be
/// tidier but is iOS 27 only, and this app targets iOS 17.
private let audioSessionQueue = DispatchQueue(label: "radiostation.audio-session")

@MainActor
final class RadioPlayer: ObservableObject {

    enum Status: Equatable {
        case idle
        case connecting
        case playing
        case paused
        case failed
    }

    @Published private(set) var status: Status = .idle

    private let streamURL = Config.streamURL
    private let player = AVPlayer()

    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var notificationTokens: [NSObjectProtocol] = []

    /// Whether the listener wants audio. Distinct from whether audio is
    /// currently flowing, which is what drives automatic reconnection.
    /// Published because the metadata poll has to keep running while the
    /// screen is locked, and that decision depends on this, not on whether
    /// the app happens to be in the foreground.
    @Published private(set) var wantsPlayback = false
    private var hasFailed = false
    private var retryTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var retryAttempt = 0
    private var didPrepare = false

    private var cancellables = Set<AnyCancellable>()
    private let pathMonitor = NWPathMonitor()
    private var pathWasSatisfied = true
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var metaTitle = Config.displayName
    private var metaArtist = ""
    private var metaAlbum = ""
    private var metaArtwork: UIImage?

    /// How long playback may sit in anything other than `.playing` while the
    /// listener wants audio, before the item is torn down and rebuilt. This
    /// covers a failed connection AND a mid-drive stall, which is the case
    /// that previously hung forever: a stalled AVPlayer waits on a dead
    /// socket indefinitely and never posts a failure notification.
    private let stallTimeout: UInt64 = 5

    /// AVPlayer can report `.playing` on a dead socket, with its clock frozen
    /// and no stall notification ever posted. That is the state that could
    /// only be cleared by force quitting the app. This samples the player
    /// clock and rebuilds the item when it stops advancing.
    private var livenessTask: Task<Void, Never>?
    private var lastPlayheadSeconds: Double = -1
    private var lastAdvanceAt: Date = .distantPast
    private let deadAirTimeout: TimeInterval = 6

    /// Asked of every item. A live Icecast feed only ever sends the mount's
    /// burst buffer plus real time, so this is an upper bound rather than a
    /// promise: at the current 64 KB burst there is only about 3 seconds to be
    /// had. It costs nothing and takes effect the moment that burst is raised.
    private let maxBufferDuration: TimeInterval = 30

    /// Keeps a run of stalls from becoming a rebuild storm.
    private var lastRebuildAt: Date = .distantPast
    private let minRebuildInterval: TimeInterval = 2

    // MARK: - Setup

    func prepare() {
        guard !didPrepare else { return }
        didPrepare = true

        activateSession()
        configureRemoteCommands()
        observePlayer()
        observeNotifications()
        observeNetwork()
        pushNowPlayingInfo()
    }

    /// Configures and activates the session off the main thread. `completion`
    /// runs on the main actor only once the session is actually active, so a
    /// caller that wants to start playing cannot race the activation.
    private nonisolated func activateSession(
        then completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        audioSessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            do {
                // .longFormAudio is the correct policy for a radio app and is
                // what lets AirPlay 2 speakers appear in the route picker.
                try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
                try session.setActive(true)
            } catch {
                // Falling back to the plain category still gives background audio.
                try? session.setCategory(.playback)
                try? session.setActive(true)
            }
            if let completion {
                Task { @MainActor in completion() }
            }
        }
    }

    private func observePlayer() {
        timeControlObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.syncStatus()
            }
        }
    }

    private func observeNotifications() {
        let center = NotificationCenter.default

        notificationTokens.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: AVAudioSession.sharedInstance(),
                queue: .main
            ) { [weak self] note in
                Task { @MainActor in
                    self?.handleInterruption(note)
                }
            }
        )

        notificationTokens.append(
            center.addObserver(
                forName: AVPlayerItem.failedToPlayToEndTimeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleFailure()
                }
            }
        )

        notificationTokens.append(
            center.addObserver(
                forName: AVPlayerItem.playbackStalledNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.wantsPlayback else { return }
                    self.status = .connecting
                    self.pushNowPlayingInfo()
                    // A stalled live stream is a dead socket far more often
                    // than a slow one, and there is no buffer to wait for.
                    // Rejoining now costs one small request. Waiting out the
                    // watchdog costs seconds of silence in the car.
                    self.rebuildNow()
                }
            }
        )

        notificationTokens.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: AVAudioSession.sharedInstance(),
                queue: .main
            ) { [weak self] note in
                Task { @MainActor in
                    self?.handleRouteChange(note)
                }
            }
        )

        notificationTokens.append(
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.activateSession { [weak self] in
                        guard let self, self.wantsPlayback else { return }
                        self.startFreshItem()
                    }
                }
            }
        )
    }

    // MARK: - Transport

    func play() {
        wantsPlayback = true
        retryTask?.cancel()
        retryAttempt = 0
        startFreshItem()
    }

    func pause() {
        wantsPlayback = false
        retryTask?.cancel()
        cancelWatchdog()
        cancelLiveness()
        endBackgroundTask()
        hasFailed = false
        player.pause()
        // Release the item so the stream stops downloading while paused.
        itemStatusObservation = nil
        player.replaceCurrentItem(with: nil)
        status = .paused
        pushNowPlayingInfo()
    }

    /// Called when the app returns to the foreground.
    ///
    /// This is the case none of the timers can cover. If the connection dies
    /// while the screen is locked, audio stops, and iOS then suspends the
    /// app, which freezes the watchdog, the retry task and the network
    /// monitor alike. On resume the player is still marked as wanting audio
    /// but nothing is playing and nothing is scheduled, which is why the only
    /// way out used to be force quitting the app. Rejoin immediately instead.
    func resumeIfNeeded() {
        guard wantsPlayback else { return }
        // `.playing` is not proof of audio. If the clock has not moved within
        // the dead air window, which is also what a spell of suspension looks
        // like, rejoin rather than trusting the status.
        if status == .playing, Date().timeIntervalSince(lastAdvanceAt) < deadAirTimeout {
            return
        }
        retryTask?.cancel()
        retryAttempt = 0
        startFreshItem()
    }

    func toggle() {
        switch status {
        case .playing, .connecting:
            pause()
        case .idle, .paused, .failed:
            play()
        }
    }

    private func startFreshItem() {
        hasFailed = false
        lastRebuildAt = Date()

        let item = AVPlayerItem(url: streamURL)
        item.preferredForwardBufferDuration = maxBufferDuration
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            Task { @MainActor in
                guard let self else { return }
                if observed.status == .failed {
                    self.handleFailure()
                }
            }
        }

        player.replaceCurrentItem(with: item)
        player.play()
        status = .connecting
        pushNowPlayingInfo()
        armWatchdog()
        armLiveness()
    }

    /// Tears the item down and rejoins at once, throttled so a burst of stalls
    /// cannot spin. Used wherever waiting is pointless.
    private func rebuildNow() {
        guard wantsPlayback else { return }
        guard Date().timeIntervalSince(lastRebuildAt) >= minRebuildInterval else { return }
        retryTask?.cancel()
        startFreshItem()
    }

    // MARK: - Metadata wiring

    /// Subscribes the lock screen to the store, once, for the life of the
    /// process.
    ///
    /// This used to be three SwiftUI view modifiers on RootView. SwiftUI does
    /// not reliably run view updates while the app is backgrounded, so with
    /// the screen locked the track could change, the poll could fetch it, and
    /// nothing would ever reach MPNowPlayingInfoCenter. That is what left a
    /// stale title on the lock screen and on a car display over Bluetooth.
    /// Combine subscriptions owned by this object do not care whether a view
    /// is being redrawn.
    func bind(store: NowPlayingStore, artwork: ArtworkLoader) {
        guard cancellables.isEmpty else { return }

        store.$nowPlaying
            .removeDuplicates()
            .sink { [weak self] entry in
                guard let self else { return }
                let song = entry?.song
                self.apply(
                    title: song?.displayTitle ?? Config.displayName,
                    artist: song?.displayArtist ?? "",
                    album: song?.displayAlbum ?? ""
                )
            }
            .store(in: &cancellables)

        store.$nowPlaying
            .map { $0?.song?.artURL }
            .removeDuplicates()
            .sink { [weak artwork] url in
                Task { @MainActor in
                    await artwork?.load(url)
                }
            }
            .store(in: &cancellables)

        artwork.$image
            .removeDuplicates()
            .sink { [weak self] image in
                self?.apply(artwork: image)
            }
            .store(in: &cancellables)
    }

    // MARK: - Stall watchdog

    /// Arms a single timer that fires if playback is still not running after
    /// `stallTimeout`. Re-armed on every transition away from `.playing`, so
    /// it covers a dead connection at startup and a stall mid-drive alike.
    private func armWatchdog() {
        watchdogTask?.cancel()
        guard wantsPlayback else { return }

        beginBackgroundTask()

        let timeout = stallTimeout
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: timeout * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.wantsPlayback, self.status != .playing else { return }
                self.handleFailure()
            }
        }
    }

    /// Samples the player clock every two seconds while audio is wanted. A
    /// live stream's clock advances in real time, so a frozen clock while the
    /// player still claims `.playing` means the socket is dead.
    private func armLiveness() {
        livenessTask?.cancel()
        guard wantsPlayback else { return }
        lastPlayheadSeconds = -1
        lastAdvanceAt = Date()

        livenessTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2 * 1_000_000_000)
                if Task.isCancelled { return }
                await MainActor.run {
                    self?.checkLiveness()
                }
            }
        }
    }

    private func cancelLiveness() {
        livenessTask?.cancel()
        livenessTask = nil
    }

    private func checkLiveness() {
        guard wantsPlayback else {
            cancelLiveness()
            return
        }
        guard status == .playing else { return }

        let now = Date()
        let seconds = player.currentTime().seconds
        guard seconds.isFinite else { return }

        if seconds > lastPlayheadSeconds + 0.25 {
            lastPlayheadSeconds = seconds
            lastAdvanceAt = now
            return
        }

        if now.timeIntervalSince(lastAdvanceAt) >= deadAirTimeout {
            status = .connecting
            pushNowPlayingInfo()
            rebuildNow()
        }
    }

    /// Getting into the car is a route change, and so is getting out of it.
    /// Neither was handled, so a Bluetooth handover could leave the player
    /// paused with nothing scheduled to recover it.
    private func handleRouteChange(_ note: Notification) {
        guard
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
        else { return }

        switch reason {
        case .oldDeviceUnavailable:
            // Headphones out, or the car's Bluetooth gone. Stopping is what a
            // listener expects and it keeps audio off the handset speaker.
            if wantsPlayback { pause() }
        case .newDeviceAvailable, .categoryChange, .override, .routeConfigurationChange:
            guard wantsPlayback, status != .playing else { break }
            activateSession { [weak self] in
                self?.rebuildNow()
            }
        default:
            break
        }
    }

    private func cancelWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = nil
    }

    /// Buys a little extra running time while reconnecting with the screen
    /// locked. iOS suspends an app whose audio has stopped, so this widens
    /// the window; it does not remove the limit.
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "radiostation.reconnect") { [weak self] in
            Task { @MainActor in self?.endBackgroundTask() }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Network

    /// Coming out of a tunnel should rejoin the stream at once rather than
    /// waiting out whatever is left of the backoff.
    private func observeNetwork() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                let regained = satisfied && !self.pathWasSatisfied
                self.pathWasSatisfied = satisfied
                guard regained, self.wantsPlayback, self.status != .playing else { return }
                self.retryTask?.cancel()
                self.retryAttempt = 0
                self.startFreshItem()
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "radiostation.network"))
    }

    private func syncStatus() {
        guard !hasFailed else { return }

        switch player.timeControlStatus {
        case .playing:
            cancelWatchdog()
            endBackgroundTask()
            retryAttempt = 0
            status = .playing
        case .waitingToPlayAtSpecifiedRate:
            status = .connecting
            armWatchdog()
        case .paused:
            if wantsPlayback {
                status = .connecting
                armWatchdog()
            } else {
                status = (status == .idle) ? .idle : .paused
            }
        @unknown default:
            break
        }

        pushNowPlayingInfo()
    }

    private func handleFailure() {
        guard wantsPlayback else { return }
        hasFailed = true
        cancelWatchdog()
        status = .failed
        pushNowPlayingInfo()
        scheduleRetry()
    }

    /// Reconnects on its own, which is what the offline screen promises.
    private func scheduleRetry() {
        retryTask?.cancel()
        // Tight backoff on purpose. This is a radio in a car: 30 seconds of
        // silence after coming out of a dead spot is a long time, and the
        // requests are tiny. It retries forever rather than giving up.
        retryAttempt = min(retryAttempt + 1, 4)
        let delays: [UInt64] = [3, 5, 8, 10]
        let delay = delays[min(retryAttempt - 1, delays.count - 1)]

        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.wantsPlayback else { return }
                self.startFreshItem()
            }
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }

        switch type {
        case .began:
            player.pause()
            status = .connecting
            pushNowPlayingInfo()
        case .ended:
            // Both branches of the old shouldResume check did the same thing.
            // If the listener had the stream running before the interruption,
            // rejoin the live edge once the session is active again.
            guard wantsPlayback else { break }
            activateSession { [weak self] in
                guard let self, self.wantsPlayback else { return }
                self.startFreshItem()
            }
        @unknown default:
            break
        }
    }

    // MARK: - Lock screen and Control Center

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { _ in
            Task { @MainActor in RadioPlayer.shared?.play() }
            return .success
        }
        center.pauseCommand.addTarget { _ in
            Task { @MainActor in RadioPlayer.shared?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in RadioPlayer.shared?.toggle() }
            return .success
        }

        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true

        // A live stream cannot be scrubbed or skipped.
        center.changePlaybackPositionCommand.isEnabled = false
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        center.changeShuffleModeCommand.isEnabled = false
        center.changeRepeatModeCommand.isEnabled = false

        RadioPlayer.shared = self
    }

    /// The remote command targets are registered once for the process, so they
    /// reach the player through this reference rather than capturing it.
    @MainActor private static weak var shared: RadioPlayer?

    func apply(title: String, artist: String, album: String) {
        metaTitle = title
        metaArtist = artist
        metaAlbum = album
        pushNowPlayingInfo()
    }

    func apply(artwork: UIImage?) {
        metaArtwork = artwork
        pushNowPlayingInfo()
    }

    private func pushNowPlayingInfo() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: metaTitle,
            MPMediaItemPropertyArtist: metaArtist.isEmpty ? Config.displayName : metaArtist,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: status == .playing ? 1.0 : 0.0
        ]

        if !metaAlbum.isEmpty {
            info[MPMediaItemPropertyAlbumTitle] = metaAlbum
        }

        if let artwork = metaArtwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }

        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info

        switch status {
        case .playing:
            center.playbackState = .playing
        case .connecting:
            center.playbackState = .playing
        case .paused:
            center.playbackState = .paused
        case .idle:
            center.playbackState = .stopped
        case .failed:
            center.playbackState = .interrupted
        }
    }
}
