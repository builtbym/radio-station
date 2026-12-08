# 8. Build and install the iPhone app

A native SwiftUI player for your station: play/pause, AirPlay, now playing with
cover art, recently played, and an offline screen. It is a live stream, so
there is no seek, skip or previous. It keeps playing in the background, on the
lock screen and in Control Center, which is the reason to have an app instead
of the browser player.

Requires a Mac with Xcode (iOS 17 deployment target).

## Point it at your station

Everything is in one file,
[`ios/RadioStation/Config.swift`](../ios/RadioStation/Config.swift):

```swift
static let serverURL = "https://YOUR_SERVER"     // >>> CHANGE THIS
static let stationShortName = "YOUR_STATION"
static let stationID = 1
static let displayName = "Radio"
```

The URL must be `https` and the hostname your certificate covers. The app
reads `/api/nowplaying/<stationID>` and plays
`/listen/<stationShortName>/radio.mp3`.

## Build from the command line (no device, checks it compiles)

```bash
cd ios
xcodebuild -project RadioStation.xcodeproj -scheme RadioStation \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

If `xcodebuild` refuses to run, Xcode's license and first-launch setup have not
been done yet. Run once: `sudo xcodebuild -license accept` and
`sudo xcodebuild -runFirstLaunch`.

## Install on your iPhone

1. Change `PRODUCT_BUNDLE_IDENTIFIER` (`com.example.radiostation`) to an
   identifier of your own and set `DEVELOPMENT_TEAM` to your Apple team ID,
   either in Xcode's Signing settings for the target or on the command line.
2. Open `ios/RadioStation.xcodeproj` in Xcode once so it can fetch a
   provisioning profile. The command line cannot do this: Xcode holds the
   Apple ID session, so `xcodebuild` alone reports "No Accounts".
3. Connect the phone and run the RadioStation scheme to it from Xcode, or build
   for `generic/platform=iOS` and install with
   `xcrun devicectl device install app --device <device id> <path to .app>`.

A free Apple ID gives a profile that expires after 7 days; a paid developer
account lasts a year.

## Two traps already handled in the code

- **Every number in AzuraCast's API can arrive as a float.** The same payload
  can carry `duration: 343` for the current song and `267.07` for the next.
  One fractional value in an `Int` field fails the *whole* decode, and the app
  would show "offline" forever against a healthy station. All numeric fields
  are decoded as `Double`.
- **Audio session work stays off the main thread.** Activating
  `AVAudioSession` on the main thread risks a hang; it runs on a serial queue,
  and interruption recovery waits for it.
