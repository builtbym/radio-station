import Foundation

/// ============================================================
///  EDIT THIS FILE BEFORE YOU BUILD.
///  Everything that points the app at your station lives here.
/// ============================================================
enum Config {
    /// >>> CHANGE THIS: your AzuraCast base URL, https, no trailing slash.
    /// It must be the hostname your TLS certificate covers, not a bare IP.
    static let serverURL = "https://YOUR_SERVER"

    /// Your station's short name, as shown in AzuraCast under
    /// Station > Profile (it is the part of the stream URL after /listen/).
    static let stationShortName = "YOUR_STATION"

    /// The numeric station id AzuraCast assigned. A single-station install is 1.
    static let stationID = 1

    /// The stream mount. AzuraCast's default is radio.mp3.
    static let mount = "radio.mp3"

    /// The name shown on screen, on the lock screen and in Control Center.
    static let displayName = "Radio"

    // Derived values. You should not need to touch these.
    static let streamURL = URL(string: "\(serverURL)/listen/\(stationShortName)/\(mount)")!
    static let nowPlayingURL = URL(string: "\(serverURL)/api/nowplaying/\(stationID)")!
    static var serverHost: String { URL(string: serverURL)?.host ?? serverURL }
}
