import SwiftUI

/// Shown when the station API cannot be reached or reports itself offline,
/// from Offline.dc.html.
struct OfflineView: View {

    @EnvironmentObject private var store: NowPlayingStore
    @EnvironmentObject private var player: RadioPlayer
    @EnvironmentObject private var artwork: ArtworkLoader

    @ScaledMetric(relativeTo: .caption2) private var microSize: CGFloat = 11

    var body: some View {
        ZStack {
            StationBackground(tint: artwork.tint, stops: Theme.offlineStops)

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 4)

                Spacer(minLength: 0)

                centrepiece
                    .padding(.horizontal, 34)

                Spacer(minLength: 0)

                lastPlayed
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(Config.displayName)
                .font(.system(size: 16, weight: .semibold).width(.condensed))
                .tracking(3.2)
                .foregroundStyle(Color.white.opacity(0.92))
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Circle()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: 6, height: 6)
                Text("OFFLINE")
                    .font(.system(size: microSize, weight: .semibold))
                    .tracking(0.77)
                    .foregroundStyle(.white)
            }
            .padding(.leading, 9)
            .padding(.trailing, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.14)))
            .accessibilityElement(children: .combine)
        }
    }

    private var centrepiece: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .fill(Color.white.opacity(0.09))
                .frame(width: 74, height: 74)
                .overlay {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 31, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .accessibilityHidden(true)

            Text("Can't reach the stream")
                .font(.system(size: 23, weight: .bold))
                .tracking(-0.41)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.top, 24)

            Text(bodyText)
                .font(.system(size: 15))
                .foregroundStyle(Color.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 10)

            Text(retryLine)
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.46))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.top, 14)

            Button {
                Task {
                    await store.retryNow()
                    player.play()
                }
            } label: {
                Text(store.isRetrying ? "Reconnecting..." : "Try again")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ground)
                    .padding(.horizontal, 30)
                    .frame(minHeight: 50)
                    .background(Capsule().fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .disabled(store.isRetrying)
            .padding(.top, 28)

            NavigationLink {
                HistoryView()
            } label: {
                HStack(spacing: 6) {
                    Text("Recently played")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.72))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .padding(.top, 8)
        }
    }

    private var bodyText: String {
        var text = "No connection to \(Config.serverHost)."
        if let phrase = TimeFormat.agoPhrase(store.nowPlaying?.playedAtDate) {
            text += " The last track played \(phrase)."
        }
        return text
    }

    private var retryLine: String {
        store.isRetrying
            ? "Reconnecting now."
            : "Retrying automatically every \(NowPlayingStore.pollInterval) seconds. Playback resumes on its own."
    }

    @ViewBuilder
    private var lastPlayed: some View {
        if let song = store.nowPlaying?.song {
            HStack(spacing: 12) {
                ArtworkThumbnail(url: song.artURL, side: 38, corner: 9, glyph: 17)

                VStack(alignment: .leading, spacing: 2) {
                    Text("LAST PLAYED")
                        .font(.system(size: microSize, weight: .semibold))
                        .tracking(0.88)
                        .foregroundStyle(Color.white.opacity(0.56))

                    Text(line(song))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.leading, 11)
            .padding(.trailing, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            )
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ song: Song) -> String {
        let artist = song.displayArtist
        let title = song.displayTitle
        return artist.isEmpty ? title : "\(artist) \u{00B7} \(title)"
    }
}
