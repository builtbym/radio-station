import Foundation
import SwiftUI

/// Polls the station's now-playing endpoint every 15 seconds while the app is
/// in the foreground. `stopPolling` is called when the app backgrounds, which
/// is both a battery matter and the behaviour iOS expects: the timer would be
/// suspended anyway, and the lock screen keeps showing the last poll.
@MainActor
final class NowPlayingStore: ObservableObject {

    enum Phase {
        case loading
        case live
        case offline
    }

    @Published private(set) var nowPlaying: QueueEntry?
    @Published private(set) var playingNext: QueueEntry?
    @Published private(set) var history: [QueueEntry] = []
    @Published private(set) var listeners: Int?
    @Published private(set) var stationOnline = true
    @Published private(set) var lastSuccess: Date?
    @Published private(set) var isRetrying = false

    /// Elapsed seconds as of the last poll, with the moment it was taken, so
    /// the progress meter can advance between polls instead of jumping.
    @Published private(set) var elapsedAtPoll: Int = 0
    @Published private(set) var polledAt: Date = .now
    @Published private(set) var trackDuration: Int = 0

    private var hasLoadedOnce = false
    private var consecutiveFailures = 0
    private var pollTask: Task<Void, Never>?

    /// How far a poll can fail before the offline screen takes over. One
    /// dropped request on a phone is normal and should not flip the UI.
    private let failureTolerance = 2

    static let pollInterval: UInt64 = 15
    private let endpoint = Config.nowPlayingURL

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    var phase: Phase {
        // Keep showing the loading screen until the tolerance is used up.
        // Checking for zero failures here instead meant that a cold launch
        // with one slow or failed request fell straight through to .live and
        // showed an empty player for the whole gap before the second attempt.
        if !hasLoadedOnce && consecutiveFailures < failureTolerance { return .loading }
        if consecutiveFailures >= failureTolerance { return .offline }
        if hasLoadedOnce && !stationOnline { return .offline }
        return .live
    }

    var playlistCount: Int {
        Set(history.compactMap { $0.playlist }).count
    }

    /// Elapsed seconds interpolated forward from the last poll.
    func elapsed(at date: Date) -> Int {
        guard trackDuration > 0 else { return 0 }
        let drift = Int(date.timeIntervalSince(polledAt))
        return min(max(elapsedAtPoll + drift, 0), trackDuration)
    }

    // MARK: - Polling

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: Self.pollInterval * 1_000_000_000)
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    var isPolling: Bool { pollTask != nil }

    /// A manual retry, used by the Try again button on the offline screen.
    func retryNow() async {
        isRetrying = true
        await refresh()
        isRetrying = false
    }

    func refresh() async {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]

        var request = URLRequest(url: components.url!)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }

            let decoded = try decoder.decode(NowPlayingResponse.self, from: data)
            apply(decoded)
            consecutiveFailures = 0
            hasLoadedOnce = true
            lastSuccess = Date()
        } catch {
            if !(error is CancellationError) {
                consecutiveFailures += 1
            }
        }
    }

    private func apply(_ response: NowPlayingResponse) {
        stationOnline = response.isOnline ?? true
        listeners = response.listeners?.current
        nowPlaying = response.nowPlaying
        playingNext = response.playingNext
        history = response.songHistory ?? []

        trackDuration = response.nowPlaying?.durationSeconds ?? 0
        elapsedAtPoll = response.nowPlaying?.elapsedSeconds ?? 0
        polledAt = Date()
    }
}

/// Formats a mm:ss timecode, and the terse relative times the history rows use.
enum TimeFormat {

    static func clock(_ seconds: Int) -> String {
        guard seconds >= 0 else { return "0:00" }
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    static func ago(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return "" }
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) hr" }
        return "\(hours / 24) d"
    }

    /// The longer phrasing the offline screen uses in a sentence.
    static func agoPhrase(_ date: Date?, now: Date = .now) -> String? {
        guard let date else { return nil }
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "less than a minute ago" }
        let minutes = seconds / 60
        if minutes == 1 { return "1 minute ago" }
        if minutes < 60 { return "\(minutes) minutes ago" }
        let hours = minutes / 60
        if hours == 1 { return "1 hour ago" }
        if hours < 24 { return "\(hours) hours ago" }
        return "more than a day ago"
    }
}
