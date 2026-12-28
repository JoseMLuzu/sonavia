# Sonavia

Wingman is a universal SwiftUI music player with vinyl, cassette and CD presentations. Both devices can browse and play the bundled record collection independently. The iPad presents a full-screen animated turntable, and the iPhone can also control that turntable over the local network.

The project targets iOS and iPadOS 16.2 using Swift 5 language mode and APIs available in Swift 5.7 and the 16.2 SDK. Xcode 14.2 runs on macOS Monterey 12.5 or later within its supported macOS versions. The app includes twelve original demo records, fifteen short synthesized WAV tracks, and original cover art. It requires no account, package dependency, internet service, or paid Apple Developer Program membership to run.

## Run in Xcode

1. Open `Wingman.xcodeproj` and select the **Wingman** scheme.
2. Select a simulator with iOS 16.2 or newer, such as iPhone 14 or iPad (10th generation), and press Run (⌘R).
3. To try both roles, run on each simulator in turn. After installation, launch Wingman from each simulated Home Screen so both apps are running at once. On the iPad, rotate to landscape using Simulator's Device menu.

Simulator is useful for layout and basic interaction. Bonjour discovery may differ with the runtime and host network, so use two real devices for the local-network permission and disconnection checks.

## Install on your own devices with a free Personal Team

1. In Xcode, open **Settings (Preferences in Xcode 14) → Accounts** and sign in with your Apple Account.
2. Select the Wingman target, open **Signing & Capabilities**, enable **Automatically manage signing**, and choose your **Personal Team**. Change `com.wingman.prototype` to a unique bundle identifier if Xcode reports a conflict.
3. Connect your iPhone and iPad to the Mac and trust the computer on each device. Enable **Developer Mode** in Settings → Privacy & Security when prompted (a restart and confirmation may be required).
4. Select each device as the run destination and press ⌘R. If iOS asks you to trust your development certificate, follow its instructions in Settings.
5. Free provisioning typically expires after seven days. Rebuild and reinstall through Xcode when it expires.

Use Xcode 14.2 with compatible devices running iOS/iPadOS 16.2. For newer physical devices, use an Xcode release that supports their installed operating systems.

Apple references: [Xcode version requirements](https://developer.apple.com/xcode/system-requirements/) and [Personal Team provisioning](https://developer.apple.com/help/account/basics/about-your-developer-account/).

## Choose your format

Choose **Vinyl**, **Cassette**, or **CD** on first launch. The format selector in Library and Collection reopens the picker. Each device remembers its choice, and all three presentations use the same catalog, pinned records, listening history and playback queue. Changing format during a song preserves the current audio position.

On iPhone, tap the artwork or title in the mini-player to open the player for any format. Use the music-note button to switch to the standard player. On iPad, tap **Turntable**, **Tape deck**, or **CD player** to open the active mechanism. Cassette hubs and CD artwork move with actual playback, and the deck buttons control the audio. Eject stops playback and clears the current virtual media. The CD lid can be opened and closed while listening. Cassette sides are virtual groups of tracks.

In CD mode, the equipment menu switches between **Vertical** and **Top-loading** and remembers the choice on each device. The slim vertical magazine holds six discs per page in both orientations. On iPhone, use the arrows to browse other discs. On iPad, choose a record from Library or the paired iPhone. When the vertical player is visible on the playback device, audio prepares while the carriage moves. A new disc starts after the spindle seats. Changing tracks on the same disc requires no new movement. Leaving the player releases the wait, and Reduce Motion bypasses it.

On iPad, the Artwork mode button opens a framed, full-screen artwork display with a single back arrow, available for every format. Use the CD player button to open the interactive changer. The background uses the cover colors and reacts to local output levels. Return to Library for playback controls. The ellipsis beside **CD player** opens equipment, shuffle, repeat, eject and connection settings. A paired iPhone can control playback while the artwork remains on screen.

In landscape on iPad, choose **Room** in the Vertical player for a dim display focused on the changer. Tap the background to show or hide playback controls. Choose **Exit Room** when the controls are visible to return to the regular player.

When the iPhone controls an approved iPad, the device indicator shows the receiver's confirmed format. Format requests use the existing encrypted connection. Older builds can still receive playback commands, with format synchronization and remote eject available when both devices have updated.

## Your personal shelf

On iPhone, the vinyl home screen features the first three pinned albums under **On display**. Tap the play button on the featured sleeve for instant playback. Long-press a cover or use the pin in album details to change what appears on display. Tap the pencil to reorder pinned records. Pause a track to see **Continue listening**, earlier plays and pinned favorites. The phone remembers pins, order, and the last opened album. Recently Played starts empty and updates from the current playback device. Use **Collection** to browse all albums, change density with a pinch or the layout menu, and search by title, artist, or song. Use **Search** for matching albums and individual songs. Tap a song to play it directly. Install the same build on both devices for track selection and the expanded catalog.

Tap a sleeve to see its larger cover and track list. **Play on Turntable** sends the selection through the existing connection. A short vinyl cue plays after the command is sent, while the loading, playing and paused indicators use the iPad's returned playback state. Reduce Motion suppresses the visual cue.

## Playback modes

On iPhone, use the playback destination button in the Library header or at the top of an album. **This iPhone** plays music locally, including without Wi-Fi. Selecting an iPad pauses local playback and switches the controls to the iPad. Returning to This iPhone preserves the paused local selection and leaves the iPad playing independently.

On iPad, the Library opens with four sleeves across each shelf in landscape, a selected album and track list on the right, and playback controls at the bottom. Tap a cover to select it or tap a song to start playback. In portrait, tapping a cover opens the album detail. Tap **Turntable** to see the rotating record, then **Library** to return to the collection. Local iPad commands and iPhone remote commands share the same playback state and listening history.

## Test the two-device flow

Connect both devices to the same Wi-Fi network, with peer-to-peer traffic allowed.

1. Open Wingman on the iPad and allow Local Network access. Tap **Turntable** and open the iPad menu to check for **Ready for iPhone**.
2. Open Wingman on the iPhone, tap the playback destination button, allow Local Network access, and select the iPad. Open a record and tap **Play on Turntable**. Tapping a numbered song queues that specific track instead. Tap the device icon again to change the playback destination.
3. For the first pairing, compare the six-digit codes on both screens. Tap **Codes match** on the iPhone and **Approve** on the iPad only when they match. This remembers the peer identity on each device. If you selected the iPad before choosing a record, tap **Play on Turntable**.
4. Open **Turntable** on the iPad if the library is visible. Check that the record enters the platter, its label rotates, the tonearm moves into place, and audio plays on the iPad. On the iPhone, check the real track name and progress.
5. On the iPad, drag the slider to seek within the current song or tap Previous to return to the prior song. Previous restarts the first song when it is already selected. Confirm that the iPhone follows each change. Tap pause, play, and next on the iPhone. Verify the iPad responds and the mini-player reflects the iPad's actual state. Let the first track end to verify automatic advance, then let the final track end.
6. Tap Play on Turntable for two different albums in rapid succession. The latest selection should play.
7. During playback, lock the iPhone or disable its Wi-Fi for several seconds. The iPad should keep playing until the record ends. Restore Wi-Fi and unlock the iPhone. The iPhone should reconnect automatically, retrieve the current track and elapsed time, and resume control.
8. Test **Decline** at first pairing and confirm that the iPhone cannot control playback until approved. On the iPad, use its settings menu to forget the paired phone. On the iPhone, open Turntables and use **Forget pairing** if you need to reset its saved peer identity as well.
9. Disable Wingman's Local Network permission on each physical device, reopen the app, and verify the access message. Re-enable the permission in Settings → Privacy & Security → Local Network and retry.
10. Enable Reduce Motion in Accessibility settings and check that record movement and rotation are suppressed while playback still works.

The demo tracks are 16–18 seconds long. Choose a new record before testing a longer disconnect, or expect playback to finish naturally.

## Project structure

- `App` – universal entry point and Info.plist
- `Features/Library` – iPhone catalog, record detail, device selection and mini-player
- `Features/Turntable` – iPad playback surface
- `Features/Shared` – artwork, color and transport components
- `Music` – `AlbumCatalog` and `RecordPlayer` interfaces, bundled catalog and AVFoundation player
- `Connection` – Bonjour discovery, framed Codable TCP messages, session security and controller/host state
- `Models` – album, track and playback data
- `Resources/Demo` – local JSON catalog, WAV files and PNG covers

In remote mode, the iPad owns playback. Network framework advertises and discovers `_wingman._tcp`; the devices use CryptoKit P-256 key agreement, HKDF and authenticated AES-GCM messages with per-session keys and sequence numbers. An installation's private key lives in Keychain. First-use pairing checks a shared code with human approval and remembers the public identity keys. The iPad accepts playback commands only after approval, and allows one active controller at a time. Heartbeats detect lost connections without changing the playback state.

To introduce MusicKit in the future, implement the catalog and player interfaces and keep the command/state exchange independent of the music backend.

## Verification

A generic iOS Simulator build and a generic unsigned iOS device build can be run without a signing team. The lightweight checks in `Checks` validate the actual built catalog resources and CryptoKit message exchange on macOS. After building the app, run from the project directory (replace the app path with the built product shown in Xcode):

```sh
xcrun swiftc -swift-version 5 \
  Wingman/Models/Album.swift Wingman/Models/Playback.swift Wingman/Models/MediaFormat.swift \
  Wingman/Music/Catalog.swift Wingman/Connection/SessionSecurity.swift \
  Wingman/Features/Library/ShelfStore.swift \
  Checks/PrototypeChecks.swift -o /tmp/wingman-checks
/tmp/wingman-checks /path/to/Wingman.app
```

These checks cover audio decoding, shelf order and last browsed record persistence, album queue order, catalog reconciliation, format persistence, encrypted format requests and confirmations, legacy handshake decoding, matching confirmation codes, command/state round trips, tampering, replay rejection and fresh connection keys. Complete the physical-device checklist above to verify discovery, permission prompts, live playback, UI behavior, approval and reconnection.

The satin gallery was built with Xcode 27.2 for iOS 16.2 or later. Simulator UI checks covered pinning, removing, reordering, restoring after launch, searching by song, pinching to change density, jumping through the alphabetical index, and returning from a record to the same list position. Paired iPhone and iPad simulators played the selected second track, paused, reconnected after the remote relaunched, and resumed. The signed app launched on an iPhone 15 and iPad Air (5th generation). Physical playback and reconnection still need a manual check because the iPhone's free-profile app limit prevented installing the UI test runner. Xcode 14.2 itself was not available for testing.
