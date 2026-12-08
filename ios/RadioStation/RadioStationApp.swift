import SwiftUI

@main
struct RadioStationApp: App {

    @StateObject private var store = NowPlayingStore()
    @StateObject private var player = RadioPlayer()
    @StateObject private var artwork = ArtworkLoader()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(player)
                .environmentObject(artwork)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {

    @EnvironmentObject private var store: NowPlayingStore
    @EnvironmentObject private var player: RadioPlayer
    @EnvironmentObject private var artwork: ArtworkLoader
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Group {
                switch store.phase {
                case .loading:
                    LoadingView()
                case .live:
                    PlayerView()
                case .offline:
                    // A failed poll means this phone cannot reach the API, not
                    // that the station is off the air. Swapping the player out
                    // for the offline screen took the pause button away in the
                    // middle of a drive, which is the worst moment to lose it.
                    // Keep the player whenever the listener is trying to
                    // listen; it already degrades to the station name and
                    // reports its own connection state.
                    if player.wantsPlayback {
                        PlayerView()
                    } else {
                        OfflineView()
                    }
                }
            }
            .background(Theme.ground.ignoresSafeArea())
        }
        .task {
            player.prepare()
            player.bind(store: store, artwork: artwork)
            store.startPolling()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.startPolling()
                // If the stream died while the app was suspended, nothing
                // else will restart it.
                player.resumeIfNeeded()
            case .background:
                // Keep polling while audio is wanted. Stopping it here was
                // wrong: with UIBackgroundModes audio the app stays alive
                // while playing, and the lock screen and a car's display
                // need the track to keep changing. Paused and backgrounded,
                // iOS suspends the app and the timer stops by itself.
                if !player.wantsPlayback {
                    store.stopPolling()
                }
            default:
                break
            }
        }
        .onChange(of: player.wantsPlayback) { _, wants in
            if wants {
                store.startPolling()
            } else if scenePhase != .active {
                store.stopPolling()
            }
        }
    }
}

/// First launch, before the first poll returns. The mockup has no loading
/// artboard, so this is deliberately the station chrome and nothing else.
struct LoadingView: View {
    var body: some View {
        ZStack {
            StationBackground(tint: Theme.defaultTint, stops: Theme.playerStops)

            VStack(spacing: 18) {
                Text(Config.displayName)
                    .font(.system(size: 22, weight: .semibold).width(.condensed))
                    .tracking(4.4)
                    .foregroundStyle(Color.white.opacity(0.92))

                ProgressView()
                    .tint(Color.white.opacity(0.5))
            }
        }
        .accessibilityLabel("Connecting to \(Config.displayName)")
    }
}
