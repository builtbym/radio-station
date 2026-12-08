import SwiftUI

/// Recently played, from History.dc.html. Driven by the `song_history` array.
struct HistoryView: View {

    @EnvironmentObject private var store: NowPlayingStore
    @EnvironmentObject private var artwork: ArtworkLoader
    @Environment(\.dismiss) private var dismiss

    @ScaledMetric(relativeTo: .title) private var headerSize: CGFloat = 28
    @ScaledMetric(relativeTo: .footnote) private var subtitleSize: CGFloat = 13

    var body: some View {
        ZStack {
            StationBackground(tint: artwork.tint, stops: Theme.historyStops)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // The back control lives in the content, not the toolbar.
                    // On the iPhone Duo's 951 point inner screen both
                    // .topBarLeading and .navigation put it at the FAR RIGHT
                    // of the bar, beside the status cluster. In the content
                    // its position is deterministic at any width.
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .frame(width: 44, height: 44)
                            .background(
                                Circle().fill(Color.white.opacity(0.12))
                            )
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("Back to player")
                    .padding(.leading, Theme.gutter - 6)
                    .padding(.bottom, 10)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently played")
                            .font(.system(size: headerSize, weight: .bold))
                            .tracking(-0.56)
                            .foregroundStyle(.white)

                        Text(subtitle)
                            .font(.system(size: subtitleSize, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.52))
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 14)

                    if store.history.isEmpty {
                        emptyState
                    } else {
                        ForEach(store.history) { entry in
                            HistoryRow(entry: entry)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .navigationBarBackButtonHidden(true)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var subtitle: String {
        let tracks = store.history.count
        let playlists = store.playlistCount
        let trackWord = tracks == 1 ? "track" : "tracks"
        let playlistWord = playlists == 1 ? "playlist" : "playlists"
        return "\(tracks) \(trackWord) \u{00B7} \(playlists) \(playlistWord)"
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing played yet")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.8))
            Text("Tracks appear here once the station has played them.")
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.52))
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 24)
    }
}

private struct HistoryRow: View {
    let entry: QueueEntry

    @ScaledMetric(relativeTo: .subheadline) private var titleSize: CGFloat = 15
    @ScaledMetric(relativeTo: .footnote)    private var artistSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption)     private var tagSize: CGFloat = 12

    @Environment(\.dynamicTypeSize) private var typeSize

    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: stacked ? .top : .center, spacing: 13) {
            ArtworkThumbnail(url: entry.song?.artURL, side: 48, corner: 8, glyph: 19)

            VStack(alignment: .leading, spacing: stacked ? 5 : 3) {
                Text(entry.song?.displayTitle ?? "Unknown")
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(stacked ? 3 : 1)

                // One line at normal sizes. At accessibility sizes the tag
                // and the timestamp are fixedSize, so sharing a row crushed
                // the artist down to a character or two: stack instead.
                if stacked {
                    Text(entry.song?.displayArtist ?? "")
                        .font(.system(size: artistSize))
                        .foregroundStyle(Color.white.opacity(0.58))
                        .lineLimit(2)

                    HStack(spacing: 7) {
                        if let playlist = entry.playlist, !playlist.isEmpty {
                            Text(playlist)
                                .font(.system(size: tagSize, weight: .semibold))
                                .foregroundStyle(Theme.playlistTint(playlist))

                            Circle()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: 3, height: 3)
                        }

                        Text(TimeFormat.ago(entry.playedAtDate))
                            .font(.system(size: tagSize, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.46))
                    }
                } else {
                    HStack(spacing: 7) {
                        Text(entry.song?.displayArtist ?? "")
                            .font(.system(size: artistSize))
                            .foregroundStyle(Color.white.opacity(0.58))
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if let playlist = entry.playlist, !playlist.isEmpty {
                            Circle()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: 3, height: 3)

                            Text(playlist)
                                .font(.system(size: tagSize, weight: .semibold))
                                .foregroundStyle(Theme.playlistTint(playlist))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            if !stacked {
                Spacer(minLength: 8)

                Text(TimeFormat.ago(entry.playedAtDate))
                    .font(.system(size: tagSize, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.46))
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}
