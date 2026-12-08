import SwiftUI

/// The now playing screen.
struct PlayerView: View {

    @EnvironmentObject private var store: NowPlayingStore
    @EnvironmentObject private var player: RadioPlayer
    @EnvironmentObject private var artwork: ArtworkLoader

    // Dynamic Type. The mockup's pixel sizes are the base, and these scale
    // from there, which is why the artwork below is allowed to shrink.
    @ScaledMetric(relativeTo: .title2)   private var titleSize: CGFloat = 26
    @ScaledMetric(relativeTo: .largeTitle) private var bigTitleSize: CGFloat = 40
    @ScaledMetric(relativeTo: .body)     private var artistSize: CGFloat = 16
    @ScaledMetric(relativeTo: .footnote) private var playlistSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption2) private var microSize: CGFloat = 11
    @ScaledMetric(relativeTo: .subheadline) private var wordmarkSize: CGFloat = 16
    @ScaledMetric(relativeTo: .footnote) private var upNextSize: CGFloat = 13
    // The typographic (no artwork) branch needs to scale too, or it ends up
    // with a scaled title above unscaled artist and album lines.
    @ScaledMetric(relativeTo: .subheadline) private var typoPlaylistSize: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var typoArtistSize: CGFloat = 17
    @ScaledMetric(relativeTo: .footnote) private var typoAlbumSize: CGFloat = 14

    private var song: Song? { store.nowPlaying?.song }
    private var playlist: String? { store.nowPlaying?.playlist }

    var body: some View {
        GeometryReader { geo in
            // The Duo's inner screen is 951 points wide and only 669 tall, so
            // width, not size class, is what the layout turns on. Phones and
            // the Duo's 466 point outer screen stay on the single column.
            let wide = geo.size.width > 700

            ZStack {
                StationBackground(tint: artwork.tint, stops: Theme.playerStops)

                if wide {
                    twoColumn
                } else {
                    singleColumn
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    // MARK: - Layouts

    private var singleColumn: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 4)

            if artwork.phase.wantsArtworkLayout {
                artworkSquare
                    // 326 is a cap, not a demand: with layoutPriority(0) the
                    // square shrinks on a short screen. The bottom padding is
                    // the actual fix for the Duo, where the artwork and the
                    // title were touching because a Spacer can collapse to
                    // nothing but a padding cannot.
                    .frame(maxWidth: 326, maxHeight: 326)
                    .padding(.top, 22)
                    .padding(.bottom, 18)
                    .layoutPriority(0)
            }

            Spacer(minLength: 0)

            trackText
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.gutter)
                .layoutPriority(1)

            Spacer(minLength: 0)

            progressMeter
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 12)
                .layoutPriority(1)

            transport
                .padding(.top, 22)
                .layoutPriority(1)

            upNext
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 6)
                .layoutPriority(1)
        }
    }

    /// Artwork beside the text and controls, the way Apple Music and Spotify
    /// lay a now playing screen out in landscape.
    private var twoColumn: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 4)

            HStack(alignment: .center, spacing: 30) {
                if artwork.phase.wantsArtworkLayout {
                    artworkSquare
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .layoutPriority(0)
                }

                // One flexible gap above and one below, so the whole block
                // centres against the artwork. Fixed gaps in between: an
                // earlier version used Spacers here too and they shared out
                // the leftover height, which opened a void between the
                // artist line and the progress meter.
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)

                    trackText
                        .frame(maxWidth: .infinity, alignment: .leading)

                    progressMeter
                        .padding(.top, 26)

                    transport
                        .frame(maxWidth: .infinity)
                        .padding(.top, 22)

                    upNext
                        .padding(.top, 24)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 440)
                .layoutPriority(1)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 16)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 0) {
            Text(Config.displayName)
                .font(.system(size: wordmarkSize, weight: .semibold).width(.condensed))
                .tracking(3.2)
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
                Text(statusLabel)
                    .font(.system(size: microSize, weight: .semibold))
                    .tracking(0.77)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
            }
            .layoutPriority(1)
            .padding(.leading, 9)
            .padding(.trailing, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.16)))
            .accessibilityElement(children: .combine)
        }
    }

    private var statusLabel: String {
        switch player.status {
        case .playing:    return "LIVE"
        case .connecting: return "CONNECTING"
        case .failed:     return "RECONNECTING"
        case .paused, .idle: return "PAUSED"
        }
    }

    private var statusColor: Color {
        player.status == .playing ? Theme.accent : Color.white.opacity(0.6)
    }

    // MARK: - Artwork

    private var artworkSquare: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white.opacity(0.08))
            .overlay {
                if let image = artwork.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    VinylMark(size: 58, color: Color.white.opacity(0.22))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.58), radius: 27, x: 0, y: 22)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel(
                artwork.image == nil ? "Artwork loading" : "Album artwork"
            )
    }

    // MARK: - Track text

    @ViewBuilder
    private var trackText: some View {
        if artwork.phase.wantsArtworkLayout {
            VStack(alignment: .leading, spacing: 6) {
                Text(song?.displayTitle ?? Config.displayName)
                    .font(.system(size: titleSize, weight: .bold))
                    .tracking(-0.31)
                    .foregroundStyle(.white)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(song?.displayArtist ?? "")
                        .font(.system(size: artistSize, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.64))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if playlist != nil {
                        Circle()
                            .fill(Color.white.opacity(0.32))
                            .frame(width: 3, height: 3)

                        Text(playlist ?? "")
                            .font(.system(size: playlistSize, weight: .semibold))
                            .foregroundStyle(Theme.playlistTint(playlist))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        } else {
            // The typographic state. This is also where a failed artwork load
            // lands, so a broken image never leaves an empty frame behind.
            VStack(alignment: .leading, spacing: 12) {
                if let playlist {
                    Text("\(playlist) rotation")
                        .font(.system(size: typoPlaylistSize, weight: .semibold))
                        .foregroundStyle(Theme.playlistTint(playlist))
                }

                Text(song?.displayTitle ?? Config.displayName)
                    .font(.system(size: bigTitleSize, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(.white)
                    .lineLimit(3)

                if let artist = song?.displayArtist, !artist.isEmpty {
                    Text(artist)
                        .font(.system(size: typoArtistSize, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.64))
                        .lineLimit(1)
                }

                if let album = song?.displayAlbum, !album.isEmpty {
                    Text(album)
                        .font(.system(size: typoAlbumSize))
                        .foregroundStyle(Color.white.opacity(0.42))
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - Progress

    private var progressMeter: some View {
        // Track position, not a scrubber. A live stream cannot seek, so this
        // has no gesture attached and the lock screen hides its scrubber too.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = store.elapsed(at: context.date)
            let duration = store.trackDuration
            let fraction = duration > 0 ? min(max(Double(elapsed) / Double(duration), 0), 1) : 0
            let connecting = player.status == .connecting || player.status == .failed

            VStack(spacing: 7) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.2))
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: geo.size.width * (connecting ? 0 : fraction))
                    }
                }
                .frame(height: 4)

                HStack(spacing: 0) {
                    Text(connecting ? "Connecting" : TimeFormat.clock(elapsed))
                    Spacer(minLength: 8)
                    Text(connecting || duration <= 0 ? "" : TimeFormat.clock(duration))
                }
                .font(.system(size: microSize, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.52))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Track position")
            .accessibilityValue(
                duration > 0
                    ? "\(TimeFormat.clock(elapsed)) of \(TimeFormat.clock(duration))"
                    : "Live"
            )
        }
        .frame(height: 4 + 7 + microSize + 4)
    }

    // MARK: - Transport

    private var transport: some View {
        HStack(spacing: 42) {
            NavigationLink {
                HistoryView()
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 23, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Recently played")

            Button {
                player.toggle()
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.accent)
                        .shadow(color: .black.opacity(0.42), radius: 14, x: 0, y: 10)

                    switch player.status {
                    case .playing:
                        Image(systemName: "pause.fill")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(Theme.ground)
                    case .connecting, .failed:
                        ConnectingArc(size: 28)
                    case .paused, .idle:
                        Image(systemName: "play.fill")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(Theme.ground)
                            .offset(x: 2)
                    }
                }
                .frame(width: 72, height: 72)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playButtonLabel)

            AirPlayRouteButton()
                .frame(width: 48, height: 48)
                .accessibilityLabel("AirPlay")
        }
    }

    private var playButtonLabel: String {
        switch player.status {
        case .playing:    return "Pause"
        case .connecting: return "Connecting"
        case .failed:     return "Reconnecting"
        case .paused, .idle: return "Play"
        }
    }

    // MARK: - Up next

    @ViewBuilder
    private var upNext: some View {
        if let next = store.playingNext?.song {
            HStack(spacing: 12) {
                ArtworkThumbnail(url: next.artURL, side: 38, corner: 9, glyph: 17)

                VStack(alignment: .leading, spacing: 2) {
                    Text("UP NEXT")
                        .font(.system(size: microSize, weight: .semibold))
                        .tracking(0.88)
                        .foregroundStyle(Color.white.opacity(0.56))

                    Text(nextLine(next))
                        .font(.system(size: upNextSize, weight: .medium))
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

    private func nextLine(_ song: Song) -> String {
        let artist = song.displayArtist
        let title = song.displayTitle
        return artist.isEmpty ? title : "\(artist) \u{00B7} \(title)"
    }
}
