import Foundation

/// Decoded from AzuraCast's /api/nowplaying/<station id> endpoint (see Config.swift).
/// The decoder uses `.convertFromSnakeCase`, so `song_history` maps to
/// `songHistory`, `sh_id` to `shId` and so on.
struct NowPlayingResponse: Decodable {
    let isOnline: Bool?
    let listeners: Listeners?
    let nowPlaying: QueueEntry?
    let playingNext: QueueEntry?
    let songHistory: [QueueEntry]?
}

struct Listeners: Decodable {
    let current: Int?
}

struct Song: Decodable, Equatable {
    let title: String?
    let artist: String?
    let album: String?
    let art: String?

    var artURL: URL? {
        guard let art, !art.isEmpty else { return nil }
        return URL(string: art)
    }

    /// Title with a usable fallback. The station always sends one, but an
    /// empty string would otherwise leave a blank line on the player.
    var displayTitle: String {
        let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? Config.displayName : t
    }

    var displayArtist: String {
        (artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayAlbum: String {
        (album ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// One entry in now_playing, playing_next or song_history. Note that
/// `playlist` sits on the entry, not on the song.
///
/// The number fields are `Double?` on purpose, not `Int?`. The station sends
/// `now_playing.duration` as a whole number but `playing_next.duration` as a
/// float, for example 267.07200215633, and a single fractional number decoded
/// into an `Int` fails the whole response with
/// "Number 267.07200215633 is not representable in Swift", not just that one
/// field. `Double?` accepts both forms, so use `durationSeconds` and
/// `elapsedSeconds` for display.
struct QueueEntry: Decodable, Equatable, Identifiable {
    let shId: Int?
    let playedAt: Double?
    let duration: Double?
    let elapsed: Double?
    let playlist: String?
    let song: Song?

    var id: String { "\(shId ?? 0)-\(Int(playedAt ?? 0))" }

    var durationSeconds: Int { Int((duration ?? 0).rounded()) }

    var elapsedSeconds: Int { Int((elapsed ?? 0).rounded()) }

    var playedAtDate: Date? {
        guard let playedAt, playedAt > 0 else { return nil }
        return Date(timeIntervalSince1970: playedAt)
    }
}
