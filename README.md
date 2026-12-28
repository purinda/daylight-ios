# Daylight for iPhone and iPad

A client-only Daylight app. It opens the desktop of a Mac you have paired
with. On the same Wi-Fi it needs no account: it finds the Mac, pairs once
with a PIN and connects straight to it. Signing in with Apple is optional
and only adds connections over the public internet, using the same direct
connection as the Daylight Mac client: a signed wake request through your
account's directory, a UDP rendezvous, then an encrypted QUIC link
straight to the Mac. The coordinator never carries the desktop, input,
clipboard or files.

The app does not host. It connects to Macs running Daylight with hosting
turned on, and on the same network to computers running Sunshine.

## Setup and last screen thumbnails

On first launch and in **Settings → Setup Guide**, **Local network** opens
first. It covers downloading Daylight for Mac, starting hosting and pairing
without an account. **Share download link** sends the Mac download page to
another device. **Using Sunshine instead?** opens local Sunshine instructions.

**Over the internet** explains how to sign in with the same Apple Account
in Daylight on both devices after pairing locally. Keep your Mac awake and
hosting. To test before leaving, switch to mobile data or another Wi-Fi
network, then tap **Connect** under **On your account**. On your home
network, the same Mac may appear only under **On this network**.

Switching tabs or opening help doesn’t start sign-in or discovery. On
first launch, discovery starts when you tap **Continue**.

By default, each paired computer shows a small image of the last display
viewed on this iPhone or iPad. Anyone who can see the computer list on
this device may see sensitive content. The image stays in the device’s
protected cache. Daylight never uploads it to the account service or syncs
it to your other devices.

In **Settings → Paired Macs**, select the computer and turn off **Remember
Last Screen** to delete the thumbnail and stop saving it. Turning the switch
back on saves a new picture after your next session. Forgetting or replacing
a pairing clears its previous image. If the cache is purged, the original
landscape returns until the next session.

## Status

The design and screens are approved. The app finds and pairs with Macs on
this network through the kit, and Connect opens a paired Mac's desktop
over the kit's direct connection, with no account. The desktop screen
shows the Mac's picture as it arrives. What the on-screen keyboard types
reaches the Mac, and so do the keys of a keyboard joined to the device.
Touches on the picture drive the Mac's pointer in both pointer modes, as
Touch Controls describes them. In Trackpad mode a pinched view follows the
Mac's pointer, which needs a Mac that says where its pointer is. For any
other computer, a pinch does nothing in that mode. On iPad a mouse or
trackpad joined to the device drives the Mac directly.

When the Mac offers several displays, open **Display** on the desktop
toolbar to choose one. The Mac sets the starting screen for each new
connection. Input pauses during the handoff and zoom resets to show
the new display. A failed change leaves the previous display selected.
Older hosts, Sunshine and single-display Macs keep the existing toolbar.

Sound in Settings applies when opening a desktop. A Mac streams stereo
audio over the same direct connection when allowed by its owner. Audio
starts after the first picture. A call pauses playback, and unplugging
headphones keeps the stream quiet until headphones reconnect or a new
desktop opens. The desktop stays usable if sound cannot start.

Computers running Sunshine open in the same desktop screen, with their
sound but without Clipboard & Files. The simulator has discovered a Linux
Sunshine host through Bonjour and by address, paired, streamed video up
to 4K, decoded stereo sound, sent pointer and keyboard input and reconnected.
Sustained playback and controls still need testing on a physical device.

Away from home, sign in on both ends after local pairing. Daylight uses the
account directory and STUN to reach an online Mac over IPv4 UDP. Some
routers and mobile networks block this. No stream passes through the
directory. An unsuccessful attempt leaves the pairing available for retry.

The Mac owner controls four sharing directions per device. New text copied
on the Mac goes to the iPhone or iPad clipboard on that device only. Use
the system paste button to send text to the Mac. Choose Send a File to
upload. After the Mac confirms the save, Daylight shows the folder
under the sent file, **Finder → Downloads → Daylight**. To find a file
sent from the Mac, open **Files → Browse → On My iPhone** or **On My iPad**,
then **Daylight → Received**. Files appear only after verification.
A failed sharing stream leaves the desktop connected.

On compatible Macs, the iPhone or iPad draws the remote pointer locally.
A local session can request up to 120 fps when the display, power mode,
temperature, resolution and bitrate allow. Internet sessions, 4K and
Sunshine keep a 60 fps ceiling.

Build with the Daylight account origin to enable Sign in with Apple,
account discovery and account deletion. Without an origin, local pairing
and streaming still work.

See the [design notes](docs/design.md) for user journeys, architecture,
assumptions and milestones.

## App Store source

Daylight is available under the [GNU General Public License, version 3](LICENSE),
with the App Store Distribution Exception. Third-party components retain
[their own licences](Daylight/Resources/Licences).

Version 1.1.1 (7) uses [the app code at `f66157e`](https://github.com/purinda/daylight-ios/tree/f66157ebe5a35b58fcae01eda61a339a1154d8cd)
with `MARKETING_VERSION=1.1.1`, `CURRENT_PROJECT_VERSION=7` and
[DaylightKit at `70c8cb8`](https://github.com/purinda/daylight-kit/tree/70c8cb8e455d5f0b83e0bd9e4eb87ec8a4231018).

Version 1.1.1 (6) uses [the app code at `ec492f9`](https://github.com/purinda/daylight-ios/tree/ec492f98a1eaf887287c876326ebd0947cbd2148)
with `MARKETING_VERSION=1.1.1`, `CURRENT_PROJECT_VERSION=6` and
[DaylightKit at `9cddff7`](https://github.com/purinda/daylight-kit/tree/9cddff7c6ef69cf554a82bc35ef54efcad133c33).

Version 1.1 (5) uses [the app code at `7bae722`](https://github.com/purinda/daylight-ios/tree/7bae722168a9cf9024d88fbc2981f2baae89e731)
with `MARKETING_VERSION=1.1`, `CURRENT_PROJECT_VERSION=5` and
[DaylightKit at `9cddff7`](https://github.com/purinda/daylight-kit/tree/9cddff7c6ef69cf554a82bc35ef54efcad133c33).

Version 1.0 (3) uses the app code at `173594a` and
[DaylightKit at `e92ac67`](https://github.com/purinda/daylight-kit/tree/e92ac67854424c3b820fa2065352c446439b09c4).
Keep the `daylight-ios` and `daylight-kit` directories beside each other.
[GameStream/prepare-core.sh](GameStream/prepare-core.sh) pins the sources
and checksums of the native dependencies for Sunshine. These builds use
`DAYLIGHT_ACCOUNT_ORIGIN=https://api.daylight-rd.app` and the Release
configuration without diagnostic or reference-stream flags.

## Building

Build the streaming library for Sunshine computers first, once, and again
when `GameStream/prepare-core.sh` changes. It needs CMake (see
[GameStream/README.md](GameStream/README.md)):

```
./GameStream/prepare-core.sh
```

Then open `Daylight.xcodeproj` in Xcode 16 or later. Its folders are
synchronized, so files added to `Daylight/` or `DaylightTests/` need no
project edits. The app runs on iOS and iPadOS 18 or later, but only iOS
27.3 has been tested. To build and test from the command line:

```
xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -parallel-testing-enabled NO
```

The setup guide, toolbar and display menu tests use the simulator’s
accessibility tree. If they time out waiting for controls, check that
accessibility and accessibility automation are enabled in the simulator.

Signing in needs the address of Daylight's account service, which this
repository leaves out. A build names it in the `DAYLIGHT_ACCOUNT_ORIGIN`
build setting, as `https://` and a host name with nothing after it, and a
build for a device names its team the same way:

```
xcodebuild build -project Daylight.xcodeproj -scheme Daylight \
  DAYLIGHT_ACCOUNT_ORIGIN=https://account.example DEVELOPMENT_TEAM=ABCDE12345
```

In an `.xcconfig` file `//` starts a comment, so the address is written
`https:/$()/account.example` there. Without an address, or with one
written any other way, the app has no account: Sign in with Apple ends in
"Couldn't sign in", nothing is contacted, and Macs on this network work as
before. The app's Sign in with Apple entitlement is in
`Daylight/Resources/Daylight.entitlements`.

The app looks for real Macs on this network, and keeps its pairings in the
Keychain. A debug build launched with `-scenario` and a name from
`Daylight/Fakes/Scenario.swift`, such as `-scenario away`, opens in one of
the canvas's states on sample Macs instead, and `-scenario demo` runs the
whole app on them. Scenarios and previews use sample data. The opt-in
host tests below make network connections with their own pairings.
To render every scenario's screens to PNG files, in light and dark and
at a large text size, for comparing with the canvas:

```
TEST_RUNNER_DAYLIGHT_RENDER_DIR=/path/to/folder xcodebuild test \
  -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -parallel-testing-enabled NO \
  -only-testing:DaylightTests/ScreenRenders
```

### Test against Sunshine

Use a Sunshine host you control with the default ports and a Desktop
entry. Run these commands on a private terminal. Replace `linux.local`
with its Bonjour name or LAN IPv4 address.

```sh
./scripts/test-sunshine.sh bonjour linux.local
./scripts/test-sunshine.sh probe linux.local
./scripts/test-sunshine.sh pair linux.local
./scripts/test-sunshine.sh check linux.local
./scripts/test-sunshine.sh stream linux.local 1080p
```

Bonjour checks the automatic list with no saved addresses. Probe checks
the address entered manually. Both match the server ID. Pair prints a
one-time PIN if needed. Enter it in Sunshine for **Daylight iOS Test**.
The simulator saves this test pairing separately in its Keychain. Check
uses the saved certificate and exercises discovery again. To revoke test
access, remove just that device in Sunshine.

To check expiry separately, run `./scripts/test-sunshine.sh expire linux.local`
on an idle host and leave the request unanswered for five minutes.
The test uses a fresh identity, checks the expiry error and verifies that
the same host still answers. It keeps the saved test pairing intact.

The stream test opens Desktop twice. It counts decoded video and stereo
audio frames in memory, disconnects and reconnects with sound off through
the app's connection service. It saves no pictures or sound. Use `720p`,
`1080p`, `1440p` or `2160p`. This checks the negotiated size and continued
delivery. Test sustained frame rate and audible playback on hardware.

By default the test requires at least one second of decoded stereo audio,
even when the desktop is silent. For a specific host setup, append one of
these options to `stream` or `input` after the resolution.

- `--expect-audio-signal` also requires nonzero samples. Play a test tone
  on the host's captured output during the first stream.
- `--host-audio-disabled` requires zero decoded audio frames. Use it only
  when Sunshine has `stream_audio = disabled`. The client still requests
  sound, so this checks the host's setting.

For a separate input check, focus an input test window on an idle host.
Run `./scripts/test-sunshine.sh input linux.local` and verify a move to
the centre, a small relative move, then left Shift down and up. This
mode sends no text or clicks. Only the host can confirm receipt.

### Test against the Mac host

Use the sibling Daylight checkout with its host dependencies prepared.
Run the two modes in sequence on the existing simulator. The script
creates a fresh folder under `build` and removes only the synthetic test
fixtures. The desktop is generated noise. The test uses private
pasteboards, synthetic input and an isolated account with a temporary
test Keychain item. It never injects input into the real desktop.

```
(cd ../daylight && swift test --scratch-path .build/daylight-host-swift --filter OtherClientTests)
DAYLIGHT_OTHER_CLIENT_DESTINATION=iPhone ./scripts/test-host.sh lan
DAYLIGHT_OTHER_CLIENT_DESTINATION=iPhone ./scripts/test-host.sh internet
```

Both modes pair by PIN, open a desktop, draw its video, negotiate audio,
send input, exchange Unicode text and files in both directions, verify the
bytes, check the receiving folder shown by the updated Mac host and
disconnect. The Mac fixture sends silence. The test checks
audio session activation and release. Check audible playback separately.
Internet mode also runs account sign-in against a test server, a signed
invitation and answer, loopback STUN, and two simulated routers that
translate ports and require outbound traffic before a packet can enter.
It cannot establish whether a particular carrier or home network works.

For a manual LAN test without sharing, give both processes the same empty
folder using an absolute path without `..` or symlinks.

```
# In ../daylight, once its tests are built:
DAYLIGHT_OTHER_CLIENT=/path/to/empty/folder xcrun xctest \
  -XCTest DaylightHostingTests.OtherClientTests \
  .build/daylight-host-swift/debug/DaylightHostingTests.xctest

# Here, while that runs:
TEST_RUNNER_DAYLIGHT_OTHER_CLIENT=/path/to/empty/folder xcodebuild test \
  -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -parallel-testing-enabled NO \
  -only-testing:DaylightTests/RealHostConnectionTests
```

It draws that desktop's picture as the desktop screen does, and leaves a
screenshot of it in the folder as `picture.png`. The made-up desktop is
faint noise, so the picture is an even grey.

The app icon is cropped from the Mac app's icon:

```
swift scripts/app-icon.swift ../daylight/Packaging/Daylight.icns \
  Daylight/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

### Local disconnect diagnostics

For an instrumented device build, add
`'OTHER_SWIFT_FLAGS=$(inherited) -DDAYLIGHT_SESSION_DIAGNOSTICS'` to
`xcodebuild` for the app and local DaylightKit packages. Ordinary builds
omit the recorder. The flag changes neither connection settings nor the
messages shown on screen.

After a test, unlock the paired device and use Xcode or
`xcrun devicectl device copy from` with the Daylight app data container.
Read these two files in `Library/Caches` and join by the random
`attemptID` generated for each attempt.

- `Daylight-connection-events.json` holds up to 192 app events, including
  the connection route, changes to the system's preferred network,
  scene transitions, local stop paths and session callbacks. Times are
  Unix milliseconds. An alert may be queued before the app is active or
  while another sheet is open. `alertOffered` records when SwiftUI can
  present it. It cannot prove the user saw it. The alert uses the same
  localised wording with a placeholder for the computer's name.
- `Daylight-session-diagnostics.json` holds up to 16 direct playback
  endings, including the final control and media state and roughly six
  seconds of packet and decoder history. Attempts that fail before
  playback can have only app events. See the DaylightKit README for
  counter definitions.

Both files stay on the device, are capped at 64 KiB each and may be
purged by iOS. They exclude addresses, account identifiers, screen
content, user input and shared data. The system path describes iOS
connectivity and cannot establish which cellular radio was in use.

## How it relates to the Mac app

- Pairing happens once, with the iPhone or iPad on the same network as the
  Mac. The Mac's owner approves it there, and the Mac's per-device
  permissions apply to every later connection.
- On the same network, a paired Mac connects with no account.
- Signing in with Apple, from Settings, lists the Macs on your account that
  are hosting, so paired Macs connect from anywhere, as long as both
  networks allow UDP. A listing grants no access: the pairing keys prove
  each side's identity.

## Provenance

Record every file adapted from elsewhere here, for the licence review. The
kit's README has its own table.

| App file | Adapted from | Note |
|---|---|---|
| `Daylight/Live/AccountMacsList.swift` | The Daylight Mac app's `Sources/DaylightDiscovery/AccountHostList.swift` | Nerdstorm's own code, for asking for the account's Macs again every ten seconds and reporting only changes. |
| `Daylight/Live/LaunchRequest+Picture.swift` | The Daylight host's `DirectMediaConfiguration.swift`, `DirectBitrate.swift`, `DirectDesktop.swift` and `admitDirect` in `HostRuntime.swift`, and the Mac client's `Sources/Daylight/VideoPreferences.swift`, at commit 453704f | Nerdstorm's own code, for what a Mac does with the bitrates it's asked for: a manual bitrate is its megabits times 1,000, the first target and the ceiling are sent equal, and the Mac keeps both within 1 to 150 Mbps. The rule for Automatic is the app's own: the Mac client's is in `AutomaticBitrate.swift`, which imports third-party code and wasn't opened. |
| `Daylight/Live/PointerMessages.swift` | The Daylight host's `Sources/DaylightHosting/MacInput.swift` at commit 453704f | Nerdstorm's own code, for which way the Mac scrolls for a positive amount along each axis, and that it moves and scrolls by whole points. |
