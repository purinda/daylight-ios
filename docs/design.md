# Daylight for iPhone and iPad: design

Draft for approval, 21 December 2026. The screens and a clickable
prototype are in the design canvas linked from the README. This document
records what was decided, what is assumed and how the app is built.

## 1. What it is

A client-only app that opens the desktop of a Mac you have paired with,
from anywhere, using the direct connection the Daylight Mac client already
uses over the internet:

1. Sign in with Apple lists the Macs on your account that are hosting.
2. The app sends a wake request, signed with this device's pairing key,
   through the account directory.
3. Both devices meet at the coordinator's UDP rendezvous, then open an
   encrypted QUIC link straight to each other. TLS 1.3 pins both pairing
   identities. The coordinator never carries the desktop, input,
   clipboard or files.
4. The Mac's per-device permissions apply to every connection. A listing
   in the directory grants nothing.

The app never hosts, and it does not connect to Sunshine or Linux
computers.

## 2. Decisions

Agreed with Purinda on 21 December 2026.

| | Decision | Consequence |
|---|---|---|
| D1 | Client code lives in a new shared repository, `daylight-kit`, used by this app and later by the Mac app. | One copy of the direct protocol. The Mac app keeps its own copy until a separate, agreed migration. |
| D2 | Sign in with Apple uses the native iOS sheet. | The coordinator needs a native token route that accepts the iOS app's identifier. See section 6. |
| D3 | App Store distribution. The app and kit contain only Nerdstorm's own code plus permissively licensed libraries. | Nothing from moonlight-common-c, Sunshine or other third-party GPL code. Pairing, input encoding and media handling are written for the kit. The licence for the kit and app is Purinda's call before release. |
| D4 | First release: the core desktop plus clipboard and files. | iPhone and iPad. Pair, sign in, list Macs, connect, see and hear the desktop, control it by touch, keyboard and pointer, share text and files. |

## 3. Assumptions

Each of these is a default the work proceeds on. Please correct any that
are wrong.

| | Assumption |
|---|---|
| A1 | iOS and iPadOS 17 or later, matching the Mac app's macOS 14 floor. The kit supports macOS 14 too, so the Mac app can adopt it. |
| A2 | Bundle identifier `app.daylight.ios`, display name Daylight, same Apple team as the Mac app. Sign in with Apple is grouped with the primary App ID `app.daylight.mac`, so both apps see one account. |
| A3 | One universal app. Lists and settings follow the system's portrait and landscape layouts. The desktop prefers landscape on iPhone and follows the device on iPad. |
| A4 | Pairing stays local, exactly as on the Mac: the device shows a four-digit PIN and the Mac's owner enters it in Daylight's pairing request, then chooses Pair & Allow or Pair Only. |
| A5 | The device's pairing identity is an RSA-2048 key and self-signed certificate, made on the device and kept in its Keychain. It never leaves the device or syncs to iCloud. |
| A6 | The account session is a per-device bearer token in a non-synchronising Keychain item, as on the Mac. |
| A7 | Only one desktop at a time. The session ends when the app moves to the background. Returning offers Reconnect. |
| A8 | The Mac draws the pointer in the picture. The app does not draw its own pointer in the first release. |
| A9 | Stereo audio. Opus decoding uses the system's decoder unless testing shows it can't conceal lost packets well enough, in which case libopus (BSD licence) is bundled. |
| A10 | Mac-to-iPhone clipboard text arrives automatically. iPhone-to-Mac text goes only when the user taps Paste to Mac, which uses the system paste button and so never triggers the paste permission prompt. |
| A11 | Received files are saved to On My iPhone › Daylight › Received, visible in the Files app. Sending uses the system document picker. Files are limited to 8 GB, as on the Mac. |
| A12 | No analytics, advertising or third-party SDKs. Logs never contain tokens, keys, PINs, clipboard text or file names. |
| A13 | The Mac's sound plays like a video app's: it keeps playing with the silent switch on and pauses other audio. Sound in Settings turns it off. |

## 4. Journeys

Exact wording is in the canvas. "Studio Mac" stands for the Mac's name.

### 4.1 First run

1. Welcome explains the three steps and offers Sign in with Apple.
2. After sign-in, Macs lists every Mac on the account that is hosting,
   plus any Mac already paired with this device.
3. A Mac that is online but not paired shows "Not paired". Choosing it
   starts pairing.

### 4.2 Pair once on the same network

1. Pair with Studio Mac explains that pairing happens once, on the same
   Wi-Fi. The device's name on the Mac defaults to "iPhone" or "iPad" and
   can be changed. iOS asks once for local network access.
2. The app looks for Studio Mac with Bonjour. If the Mac does not
   advertise itself, Enter Mac's Address takes an IP address.
3. The app shows a four-digit PIN. On the Mac, Daylight asks to pair the
   device. The owner enters the PIN and chooses Pair & Allow.
4. Studio Mac is paired. Connect Now opens the desktop.

If the device is not on the Mac's network, the search times out with
advice to join the same Wi-Fi or enter the Mac's address.

### 4.3 Connect

1. Choosing a ready Mac shows "Connecting to Studio Mac over the
   internet…", then "Opening Desktop on Studio Mac…". Cancel stops at any
   point. The whole attempt has the same 12-second deadline as the Mac.
2. The desktop appears. A failure explains what to check, using the same
   advice as the Mac client (section 4.6).

### 4.4 Desktop

- Trackpad mode (default): one finger moves the pointer, tap clicks, a
  two-finger tap right-clicks, a two-finger drag scrolls, double-tap and
  hold then drag selects or moves, and pinch zooms the local view.
- Touch mode: tap where you want to click, touch and hold to right-click.
- The keyboard button shows the system keyboard with a row of Esc, Tab,
  Control, Option, Command, arrow and function keys. Modifiers latch for
  the next key.
- Hardware keyboards, trackpads and mice work on iPhone and iPad. On iPad
  the pointer is captured while the desktop is in front, so it moves the
  Mac's pointer directly. iOS keeps a few shortcuts, such as Command-Tab
  and Command-Space, for itself.
- A small toolbar holds Keyboard, Pointer mode, Clipboard & Files,
  Touch Controls and Disconnect. It hides after a few seconds.

### 4.5 Clipboard and files

Clipboard & Files shows what Studio Mac allows for this device, using the
same four directions as the Mac. Text copied on the Mac is ready to paste
on the device. Paste to Mac sends the device's text. Send a File opens the
document picker. Transfers show progress and can be cancelled. When
sharing is off, the sheet says so and explains where to change it.

### 4.6 Ending and recovery

| Reason | Title | Message | Actions |
|---|---|---|---|
| Not online | Couldn't connect to Studio Mac | Check that Studio Mac is hosting and both devices are online on the same account. | Try Again, OK |
| Busy | Couldn't connect to Studio Mac | Another device is connected. Wait for it to disconnect and try again. | OK |
| Blocked | Couldn't connect to Studio Mac | On Studio Mac, open Paired Devices and check Allow Connections for this iPhone. | OK |
| Incompatible | Couldn't connect to Studio Mac | Update Daylight on Studio Mac and this iPhone, then try again. | OK |
| Unsupported | Couldn't connect to Studio Mac | Studio Mac can't show this picture size or frame rate. Choose Automatic in Settings, then try again. | OK |
| No path | Couldn't connect to Studio Mac | Check that Studio Mac is still hosting. If the problem continues, try another network. | Try Again, OK |
| Ended by host | Session ended | Studio Mac ended the session. | Reconnect, OK |
| Revoked | Session ended | On Studio Mac, open Paired Devices and check Allow Connections for this iPhone. | OK |
| Host stopped | Session ended | Check that Studio Mac is hosting and both devices are online on the same account. | OK |
| Lost, timed out, media or protocol failure | Connection lost | Check that Studio Mac is still hosting. If the problem continues, try another network. | Reconnect, OK |
| Moved to background | Disconnected | Daylight disconnected from Studio Mac while it was in the background. | Reconnect, OK |
| Session expired | (Welcome) | Your session has expired. Sign in with Apple to find Macs on your account. | Sign in with Apple |

### 4.7 Settings and account

Settings holds the account (Sign Out, Delete Account), paired Macs
(Forget), desktop preferences (pointer mode, picture quality, frame rate,
sound) and the device's name on Macs.

Delete Account is required by App Review for apps that create accounts.
It asks the user to confirm with Sign in with Apple, then deletes the
account for every device and revokes Daylight's Apple tokens. Pairings
stay on each device until forgotten there.

## 5. Architecture

### 5.1 Repositories

| Repository | Role |
|---|---|
| `daylight-ios` (this one) | The app: SwiftUI screens, the desktop view, Keychain access groups, entitlements and App Store packaging. |
| `daylight-kit` | Swift package for iOS 17 and macOS 14. Every protocol and media piece the client needs, with no UI. Referenced here as a local package at `../daylight-kit` until both repositories are on GitHub. |
| `daylight` | The Mac app and host. Unchanged by this work. It can adopt the kit later, in a separate agreed change. |
| `daylight-coordinator` | Needs the changes in section 6. |

### 5.2 Kit modules

| Module | Responsibility | Source of behaviour |
|---|---|---|
| `DaylightWire` | Byte reading and writing, shared errors. | New. |
| `DaylightIdentity` | Device key, self-signed certificate, RSA-PSS signatures with per-purpose contexts, pair ID. | The Mac's `DirectPeerIdentity`. Key and certificate creation, which the Mac does through moonlight-common-c, is written for the kit. |
| `DaylightPairing` | Bonjour search for `_nvstream._tcp`, the PIN pairing exchange with the Mac host, server certificate pinning. | Written for the kit against the Daylight host's pairing routes. The Mac client pairs through moonlight-common-c, which D3 rules out. |
| `DaylightAccount` | Native Apple sign-in exchange, session storage, the host directory, signed wake requests, account deletion. | The Mac's `AccountDiscovery` and `DirectWake`. |
| `DaylightDirect` | Rendezvous, signed claims, QUIC with pinned TLS 1.3, the control protocol, keep-alive and endings. | The Mac's `DirectRendezvous`, `DirectTransport`, `DirectControl` and `DirectClientSession`. |
| `DaylightMedia` | Video reassembly and parity repair, VideoToolbox decoding, audio repair, Opus decoding and playback, keyframe requests, adaptive bitrate feedback. | The Mac's direct media receivers, with the parity code written for the kit. |
| `DaylightInput` | Input payloads for pointer, buttons, scroll, keys and text, plus keyboard mapping from iOS key codes. | Written for the kit against the Daylight host's input decoder. |
| `DaylightSharing` | The clipboard and file protocol on the connection's extra stream. | The Mac's sharing protocol. |

Each module is tested on its own with synthetic fixtures. Network tests
use loopback only.

### 5.3 App structure

- SwiftUI with Observation. One `AppModel` owns the account, the paired
  Macs and the current desktop. Screens read state and send intents.
- The desktop is a UIKit view: an `AVSampleBufferDisplayLayer` for the
  picture, gesture recognisers for touch, `UIKeyInput` for text and
  `UIPointerInteraction` with pointer capture on iPad.
- Audio uses an `AVAudioSession` in the playback category (A13) and
  releases it when the session ends.

### 5.4 Security and privacy

- The pairing key and account session live in this device's Keychain,
  readable only after first unlock, never synchronised.
- App Transport Security stays on. The directory is HTTPS only.
- Local network access is used only while pairing. The usage text says
  so.
- Paste to Mac uses the system paste button. The app never reads the
  clipboard in the background.
- The privacy label declares the account identifier only. No tracking.

## 6. Changes needed outside this repository

These need Purinda's approval before any work starts.

| | Change | Why |
|---|---|---|
| C1 | Coordinator: a native Sign in with Apple route. The app asks for a one-use nonce, runs the native sheet with it, and sends the authorisation code. The coordinator exchanges the code with the iOS identifier as client ID, checks the identity token's issuer, audience and nonce, and issues a device session as today. | D2. The web flow's callback and Services ID stay unchanged for the Mac. |
| C2 | Coordinator: account deletion. After a fresh Sign in with Apple, delete every session and listing for the account and revoke Daylight's Apple tokens. | App Review guideline 5.1.1(v). |
| C3 | Direct protocol: local candidates. Each side also offers its local network address, so a device on the same Wi-Fi as the Mac connects without relying on the router to loop traffic back. Affects the Mac host, the Mac client and the rendezvous frames. | Many home routers don't loop traffic back to their own public address. Without this, connecting at home may fail. |
| C4 | Apple Developer: the iOS App ID with Sign in with Apple grouped with `app.daylight.mac`, and the coordinator's key enabled for it. | D2, A2. |

## 7. Risks

| Risk | Mitigation |
|---|---|
| Some mobile and corporate networks block direct UDP connections. There is no relay. | Clear advice to try another network. Measure success rates in testing. A relay would be a separate product decision. |
| Same-network connections depend on the router looping traffic back. | C3. |
| App Review needs a Mac to test with. | A demo video and review notes. Optionally a review Mac reachable over the internet. |
| Code provenance for D3. | The kit is written fresh against the Daylight host's behaviour. Purinda confirms the licence and provenance before release. |
| Video at high resolutions on older iPhones. | Picture quality defaults to Automatic, which sizes the stream to the device. HEVC only where hardware decodes it. |

## 8. Milestones

Each milestone is a set of focused commits with tests.

1. Kit foundation: package, wire helpers, identity and signatures.
2. Account: directory client, wake requests, session storage. Native
   sign-in once C1 exists.
3. Pairing: Bonjour search and the PIN exchange, tested against a
   synthetic host.
4. Direct link: rendezvous, claims, QUIC, control protocol, tested on
   loopback against the coordinator.
5. Media: video and audio receive, repair and decode.
6. Input encoding and keyboard mapping.
7. The app's screens, once this design is approved.
8. Clipboard and files.
9. TestFlight build, privacy details and App Review notes.
