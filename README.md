<h1 align="center">
  <img src="Daylight/Resources/Assets.xcassets/DaylightIcon.imageset/DaylightIcon.png" alt="" width="60" height="60" valign="middle"> Daylight for iPhone and iPad
</h1>

<p align="center">
  Check on a build from your iPhone or finish a presentation on your iPad.<br>
  Pair with your Mac once, then reach it over Wi-Fi or mobile data.
</p>

<h3 align="center">
  <a href="https://apps.apple.com/app/id6851637783">App Store</a>
  · <a href="https://daylight-rd.app/">Download for Mac</a>
</h3>

<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#connect-from-iphone">iPhone</a> ·
  <a href="#connect-from-ipad">iPad</a> ·
  <a href="#connect-over-the-internet">Internet access</a> ·
  <a href="#share-text-and-files">Files</a> ·
  <a href="#connect-to-sunshine">Sunshine</a> ·
  <a href="#building">Build from source</a>
</p>

<p align="center">
  <a href="docs/screenshots/iphone-desktop.jpg"><img src="docs/screenshots/iphone-desktop.jpg" width="100%" alt="A Mac desktop on iPhone in landscape, with the Daylight toolbar open for typing, moving the pointer and sharing files."></a>
  <br><sub>Daylight on iPhone in landscape. Screenshots use sample computers and files.</sub>
</p>

## Get started

Your Mac hosts the desktop. Your iPhone or iPad controls it. **Pair on the same
local network first.** You can connect on that network without an account,
even if your Mac uses Ethernet and your mobile device uses Wi-Fi.

1. **On your Mac**, [download Daylight](https://daylight-rd.app/).
   Unzip it and move **Daylight** to **Applications**. You need an Apple silicon
   Mac running macOS 14 or later.
2. Open **Host This Mac**, choose the starting screen if you have several,
   turn on **Show on Local Network** and click **Start Hosting**. Allow screen
   recording and keyboard and mouse control when prompted. If macOS restarts
   Daylight, click **Start Hosting** again.
3. **On your iPhone or iPad**, [install Daylight](https://apps.apple.com/app/id6851637783)
   on iOS or iPadOS 18 or later. Open the app, tap **Continue** and allow
   **Local Network** access. Follow the [iPhone](#connect-from-iphone) or
   [iPad](#connect-from-ipad) steps below. Each device needs its own pairing.

Reopen the guide in **Settings → Setup Guide**. It starts on **Local network**.
Tap **Share download link** to send the Mac download page to another device.
**Over the internet** walks you through sign-in after pairing. Switching tabs
doesn’t sign you in or start discovery.

## Connect from iPhone

<p align="center">
  <a href="docs/screenshots/iphone-discover.jpg"><img src="docs/screenshots/iphone-discover.jpg" width="30%" alt="Daylight finds Studio Mac under On this network and offers Pair."></a>
  &nbsp;
  <a href="docs/screenshots/iphone-pair.jpg"><img src="docs/screenshots/iphone-pair.jpg" width="30%" alt="The iPhone shows the four-digit PIN to enter on Studio Mac."></a>
  &nbsp;
  <a href="docs/screenshots/iphone-internet.jpg"><img src="docs/screenshots/iphone-internet.jpg" width="30%" alt="Away from home, Studio Mac appears online under On your account with a Connect button."></a>
</p>

1. [Start hosting on your Mac](#get-started). On your iPhone, find it under **On this network**.
   Tap **Pair**, then **Continue**. A four-digit PIN appears on your iPhone.
2. On the Mac, check the device name and enter the PIN within 90 seconds.
   Review access and click **Pair & Allow**.
3. Tap **Connect Now** on your iPhone. Next time, tap **Connect** beside the
   Mac. If you want to [set up internet access](#connect-over-the-internet)
   first, tap **Done** instead.

Tap the handle at the top of the screen to reveal the toolbar. In **Trackpad**
mode, slide one finger to move the pointer and tap to click. Switch to
**Touch** to tap exactly where you want to click. In either mode, drag with
two fingers to scroll or tap with two fingers to right-click. Tap **Keyboard**
to type or **Controls** to see the gestures.

## Connect from iPad

<p align="center">
  <a href="docs/screenshots/ipad-displays.jpg"><img src="docs/screenshots/ipad-displays.jpg" width="49%" alt="The Display menu on iPad lets you choose between two monitors connected to the Mac."></a>
  &nbsp;
  <a href="docs/screenshots/ipad-files.jpg"><img src="docs/screenshots/ipad-files.jpg" width="45%" alt="Clipboard and Files on iPad shows a transfer in progress and a PDF saved on the Mac."></a>
</p>

1. [Start hosting on your Mac](#get-started). On the iPad, tap **Pair** beside
   your Mac under **On this network**, then **Continue**.
2. Enter the iPad’s four-digit PIN on the Mac within 90 seconds. Review
   access and click **Pair & Allow**.
3. Tap **Connect Now** on your iPad. To [set up internet access](#connect-over-the-internet)
   first, tap **Done** and open **Settings**.

Use touch or connect a keyboard and trackpad. A mouse or trackpad moves the
Mac pointer directly in either touch mode. iPadOS keeps ⌘Tab for switching
apps and ⌘Space for search.

Tap the handle at the top to open the toolbar. If your Mac offers more than
one screen, tap **Display** to switch without disconnecting. To take a
document with you, [send it to your iPad](#share-text-and-files) before you
disconnect.

## Connect over the internet

**Pair at home before you leave.** Keep your Mac awake with Daylight open
and hosting turned on.

1. On your Mac, click **Sign in with Apple** in Daylight’s sidebar.
2. On your iPhone or iPad, open Daylight’s **Settings**. Under **Connect from
   anywhere**, tap **Sign in with Apple**. Use the same Apple Account on
   both devices.
3. Test on mobile data or another Wi-Fi network. For a Wi-Fi-only iPad,
   try a phone’s hotspot. Find the Mac under **On your account** and tap
   **Connect**. While you’re at home, it may appear only under **On this network**.

Daylight uses your account to help your paired devices find each other.
The encrypted connection carries your screen, sound, input, clipboard and
files directly between the devices. The coordinator never relays that traffic.
[See how the connection works](https://github.com/purinda/daylight/blob/main/docs/direct-connections.md#how-a-client-device-reaches-a-mac).

## Share text and files

<p align="center">
  <a href="docs/screenshots/iphone-files.jpg"><img src="docs/screenshots/iphone-files.jpg" width="78%" alt="Clipboard and Files on iPhone shows a PDF sent to Studio Mac and the folder where it was saved."></a>
</p>

Open **Clipboard & Files** in the session toolbar. When sharing is enabled,
text you copy on your Mac is ready to paste on the connected iPhone or iPad. To send text back, copy
it on your device and tap **Paste** in **Clipboard & Files**.

Send files up to 8 GB each. On iPhone or iPad, tap **Send a File…** and
choose the file. On your Mac, use **Host This Mac → Send File…** to send
a file the other way. On your iPhone or iPad, tap **Show** to preview a
received file or find it later in **Files**.

| Receiving device | Where to find the file |
| --- | --- |
| iPhone | **Files → Browse → On My iPhone → Daylight → Received** |
| iPad | **Files → Browse → On My iPad → Daylight → Received** |
| Mac | **Finder → Downloads → Daylight** |

Once the file is saved, Daylight shows the destination folder on the sending
device. To change what each device can send and receive, open **Host This
Mac → Paired Devices…** on the Mac.

## Connect to Sunshine

On the same trusted local network, you can also control a computer running
[Sunshine](https://github.com/SunshineStream/Sunshine). Start Sunshine
with an app named **Desktop**. In Daylight, tap **Pair** beside the computer,
then **Continue**. Enter the PIN on Sunshine’s **PIN** page within five minutes.
After pairing, tap **Connect Now**.

Sunshine supports video, sound, keyboard and pointer input. Connecting over
the internet through your Daylight account, switching displays and using
**Clipboard & Files** require a Mac hosting with Daylight. For the in-app
instructions, tap **Using Sunshine instead?** in the local setup guide.

## Troubleshooting

- **The computer is missing.** Check that both devices are on the same
  network. If Daylight shows **Open Settings**, allow **Local Network**
  access there. Otherwise tap **Enter Address…**, enter the hostname or
  local IP address and tap **Pair**. On a Mac, find the address under
  **Host This Mac**.
- **The PIN expired.** Leave hosting on and tap **Pair** again for a new PIN.
- **The Mac is online but won’t connect.** Check that you paired locally and
  signed in to Daylight on both devices with the same Apple Account. Some
  networks block direct connections. Try another network. Your pairing stays
  saved. For help, open **Settings → Setup Guide → Over the internet → Can’t connect?**
- **A sharing option is missing.** Check the device’s access in **Paired Devices…**
  on the Mac. A failed file transfer leaves the desktop connected.

[Support](https://daylight-rd.app/support/) · [Privacy policy](https://daylight-rd.app/privacy/)

## Last screen thumbnails

By default, the computer list shows a small image of the last screen you
viewed on this device. It can reveal sensitive information to anyone who
sees the list. The image stays in the device’s protected cache. Daylight
never uploads it to the account service or syncs it to other devices.

In **Settings**, select the computer under **Paired Macs** or **Paired computers**
and turn off **Remember Last Screen** to delete the thumbnail and stop saving it.
Turning it back on saves a new picture after your next session. Forgetting or
replacing a pairing clears its previous image. If the cache is purged, the
original landscape returns until the next session.

## Streaming details

- **Picture and pointer.** On compatible Macs, the app draws the pointer locally.
  In Trackpad mode, a zoomed view follows the pointer when the host reports
  its position. Otherwise pinch to zoom is available in Touch mode.
  Local sessions can request up to 120 fps when the display, power mode,
  temperature, resolution and bitrate allow. Internet sessions, 4K and
  Sunshine have a 60 fps ceiling.
- **Displays.** On both iPhone and iPad, the Mac sets the starting screen
  for each connection. Switching pauses input briefly and resets zoom.
  If a switch fails, the previous display stays active. The menu only
  appears when the host offers multiple screens.
- **Sound.** The app applies the sound setting when a session starts.
  Stereo playback begins after the first picture if the host allows it.
  A call pauses playback. Unplugging headphones keeps sound off until
  they reconnect or you start a new session. The desktop stays usable
  if audio cannot start.

The [Sunshine tests](#test-against-sunshine) cover discovery, pairing,
video up to 4K, stereo audio, input and reconnection from the simulator to
a Linux host. Check sustained playback and controls on physical hardware.

Build with the Daylight account origin to enable Sign in with Apple, account
discovery and account deletion. Without an origin, local pairing and streaming
still work. See the [design notes](docs/design.md) for the architecture and milestones.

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

The [Mac app](https://github.com/purinda/daylight) hosts the desktop.
The iPhone and iPad app uses [DaylightKit](https://github.com/purinda/daylight-kit)
to connect. The Mac remembers which permissions its owner granted each device
during pairing and applies them on every connection.

On the local network, paired devices connect without the account service.
For internet connections, the account directory helps the devices exchange
a signed request and reply. They use STUN to find their public endpoints
and open an encrypted QUIC connection directly over IPv4 UDP. The pairing
keys authenticate each device. An account listing alone grants no access.
If a network blocks the connection, you can retry without pairing again.

## Provenance

Record every file adapted from elsewhere here, for the licence review. The
kit's README has its own table.

| App file | Adapted from | Note |
|---|---|---|
| `Daylight/Live/AccountMacsList.swift` | The Daylight Mac app's `Sources/DaylightDiscovery/AccountHostList.swift` | Nerdstorm's own code, for asking for the account's Macs again every ten seconds and reporting only changes. |
| `Daylight/Live/LaunchRequest+Picture.swift` | The Daylight host's `DirectMediaConfiguration.swift`, `DirectBitrate.swift`, `DirectDesktop.swift` and `admitDirect` in `HostRuntime.swift`, and the Mac client's `Sources/Daylight/VideoPreferences.swift`, at commit 453704f | Nerdstorm's own code, for what a Mac does with the bitrates it's asked for: a manual bitrate is its megabits times 1,000, the first target and the ceiling are sent equal, and the Mac keeps both within 1 to 150 Mbps. The rule for Automatic is the app's own: the Mac client's is in `AutomaticBitrate.swift`, which imports third-party code and wasn't opened. |
| `Daylight/Live/PointerMessages.swift` | The Daylight host's `Sources/DaylightHosting/MacInput.swift` at commit 453704f | Nerdstorm's own code, for which way the Mac scrolls for a positive amount along each axis, and that it moves and scrolls by whole points. |
