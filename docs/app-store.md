# Daylight for iPhone and iPad

## Version 1.1.1 (7)

### What’s new

Send a file to your Mac and Daylight now shows you
exactly where to find it in Finder.

Heading out? The Setup Guide walks you through pairing at home
and connecting over the internet. Open Settings → Setup Guide and choose
Over the internet to try it before you leave.

## Version 1.1 (5)

### What’s new

Switch between displays on your Mac without leaving your session. Tap
Display in the toolbar to pick another screen. Update your Mac to
Daylight 1.5 or later for this feature and a more responsive pointer.

Your computer list now shows where you left off. Each thumbnail stays on
this device. To clear one and stop saving it, select the computer in
Settings and turn off Remember Last Screen.

New to Daylight? The setup guide walks you through downloading Daylight
for Mac, starting a host and pairing your devices. Reopen it anytime in
Settings.

### App privacy for this release

Keep User ID linked to the account for app functionality. Declare Coarse
Location and Product Interaction for analytics, both unlinked and without
tracking. The coordinator keeps aggregate country counts and estimated
daily active account totals in memory for up to seven days. The country
comes from the network edge. Daylight requests no location permission.

### Submission checks

- Check the production account origin and build number on both the
  archive and exported app. The [source revisions](../README.md#app-store-source)
  identify the matching app and library.
- The Sunshine client still bundles OpenSSL. Review the same standard
  encryption declaration and storefront exclusions as build 3 before
  submission.
- Verify the public Mac download supports display switching before release.

## Original App Store Connect draft

This English (Australia) copy describes the original draft for build 1.
Review the wording against the final feature set before submission.

| Field | Value |
| --- | --- |
| Name | Daylight Remote Desktop |
| Apple ID | [6851637783](https://appstoreconnect.apple.com/apps/6851637783/distribution/ios/version/inflight) |
| Provider | Nerdstorm Pty Ltd |
| Subtitle | Control your Mac over Wi-Fi |
| Category | Utilities |
| Bundle ID | `org.nerdstorm.daylight.ios` |
| SKU | `daylight-ios` |
| Version | 1.0 |
| First build | 1, processed and attached with manual release |
| Price | US$1.99 with automatic local prices, including A$2.99 |
| Availability | 175 storefronts on release |
| Privacy URL | [Daylight Privacy Policy](https://daylight-rd.app/privacy/) |
| Support URL | [Daylight Support](https://daylight-rd.app/support/) |
| Marketing URL | [Daylight](https://daylight-rd.app/) |
| Keywords | remote,desktop,computer,screen,trackpad,keyboard,mouse,control,local,network |
| Copyright | 2026 Nerdstorm Pty Ltd |

### Promotional text

Pair your iPhone or iPad with your Mac once. Next time, tap your Mac to open its desktop on the same network.

### Description

Check a long-running task, edit a document or pick up where you left off on
your Mac from another room. Daylight brings your Mac’s desktop to your
iPhone or iPad over your local network.

Use your screen like a trackpad to move the pointer, or switch to Touch
mode and tap where you want to click. Scroll with two fingers and bring
up the keyboard when you need to type. On iPad, you can also use a mouse
or trackpad.

To get started, open Daylight on your Apple silicon Mac and turn on
hosting. Connect your devices to the same network, choose your Mac and
enter the PIN on the Mac. The Mac owner decides which devices can
connect and control the desktop.

Your devices exchange the desktop picture and controls directly over
an encrypted connection. You can pair and connect locally without
creating an account.

Requires iOS or iPadOS 18 or later and a compatible version of Daylight
running on an Apple silicon Mac. The Mac must be awake and hosting.

### Proposed listing for the full feature set

This replaces the draft above once every claim in it is true of the build
being submitted. Purinda hasn't approved the wording yet. The table after
it says what each claim still needs.

| Field | Proposed | Why |
| --- | --- | --- |
| Subtitle | Your Mac on iPhone and iPad | "Over Wi-Fi" would leave out internet connections. |
| Keywords | computer,screen,trackpad,keyboard,mouse,control,clipboard,files,network,internet,stream,sound | Leaves out the words in the app's name, which are searched anyway. Apple doesn't allow other apps' names here, so not Sunshine. |

Promotional text:

```text
Open your Mac’s desktop on your iPhone or iPad. Pair once on the same network, then connect there without an account, or over the internet with Sign in with Apple.
```

Description:

```text
Daylight opens your Mac’s desktop on your iPhone or iPad. Check a long-running task, edit a document or pick up where you left off, from another room or another network.

PAIR ONCE
On the same network, choose your Mac in Daylight and enter a four-digit PIN on the Mac. Next time, tap Connect. You don’t need an account on your own network.

CONNECT OVER THE INTERNET
Sign in with Apple in Daylight on both devices, using the same Apple Account. When you’re on another network, a paired Mac that’s hosting appears under On your account.

TOUCH, TYPE AND ZOOM
• Slide one finger to move the pointer as you would on a trackpad, or switch to Touch and tap where you want to click.
• Scroll with two fingers, and pinch to zoom in.
• Type with the on-screen keyboard, which adds Esc, Tab, arrow and function keys and the Mac’s modifier keys. You can also use a hardware keyboard.
• On iPad, use a mouse or trackpad.

SEE AND HEAR YOUR MAC
Choose a resolution from 720p to 4K for each Mac. Its sound plays in stereo on your iPhone or iPad, and you can turn that off in Settings.

SHARE TEXT AND FILES
Copy text on your Mac and paste it on your iPhone or iPad, or send text back. Send files of up to 8 GB either way. Files from the Mac are saved in the Files app, under Daylight → Received.

THE MAC’S OWNER DECIDES
Each paired device has its own permissions on the Mac to connect, control the desktop and share text or files. The owner can turn them off or forget the device at any time.

DIRECT AND ENCRYPTED
The picture, sound, your input, your clipboard and your files travel straight between your device and your Mac over an encrypted connection. They never pass through our servers. Daylight has no advertising or tracking.

COMPUTERS RUNNING SUNSHINE
Daylight also opens the desktop of a computer running Sunshine on the same network, with sound. Internet connections and Clipboard & Files work only with a Mac. Sunshine is a separate project, and Daylight isn’t affiliated with it.

WHAT YOU NEED
• An iPhone or iPad with iOS or iPadOS 18 or later.
• An Apple silicon Mac with macOS 14 or later, running the current version of Daylight for Mac from daylight-rd.app. Leave the Mac awake with Daylight hosting.
• For internet connections, networks that let your devices connect directly over UDP. Some mobile, office and hotel networks don’t.

Daylight is open source under the GPL-3.0 licence.
```

| Claim | What it needs first |
| --- | --- |
| Internet connections | A test from a real device on another network, with Sign in with Apple and the deployed account service. |
| Pinch to zoom | A released Mac app that says where its pointer is, and a test with a real Mac. Without that Mac app, a pinch in Trackpad mode does nothing. |
| Mouse and trackpad on iPad | A test on a real iPad. |
| A Mac's sound | Verify stereo playback with a physical device and a Mac sending sound. The test host sends silence. |
| 4K | A test on a real device. |
| Clipboard and files | A test between a real device and a real Mac, in all four directions. |
| Sunshine | The simulator passed the Linux host checks. Keep this section and the release on hold until the signed build passes on a physical device. |
| The Mac app | A public version newer than 1.3.0. Version 1.3.0 can't serve this app, and isn't notarised, so macOS may warn people who open it. |
| daylight-rd.app | That newer version being its download. The site itself is live. |
| Open source | This app's source and the kit's being public under GPL-3.0 (design D7). |

## Review notes for the full feature set

Paste this into Notes under App Review Information, with the three parts in
square brackets filled in. Notes can hold 4,000 bytes. Leave **Sign-in
required** off, since the app works without an account and its only sign-in
is Sign in with Apple. Contact details go in App Store Connect, never here.

```text
Daylight is a remote desktop client. It shows the whole desktop of a computer that its owner has paired with the app, as a generic mirror of that computer. It isn't a client for particular software or a cloud service. It has no store and no in-app purchases.

YOU NEED
- An Apple silicon Mac with macOS 14 or later, running Daylight for Mac [version]: [download link]
- An iPhone or iPad on the same network as the Mac
Steps 1 to 5 need no account. A recording of all the steps on real devices: [recording link]

1. SET UP THE MAC
Open Daylight, choose Host This Mac, then Start Hosting. Allow screen recording, and keyboard and mouse control. If macOS asks you to reopen Daylight, do that and start hosting again.

2. PAIR
On the iPhone or iPad, open Daylight, tap Continue and allow Local Network access, which it uses to find the Mac. Tap Pair beside the Mac, then Continue. Check that the request on the Mac names the device shown on the iPhone or iPad. Within 90 seconds, enter the four-digit PIN on the Mac and choose Pair & Allow. Tap Connect Now.

3. CONTROL THE DESKTOP
Slide one finger to move the pointer and tap to click. Drag with two fingers to scroll. Pinch to zoom. Tap Keyboard to type in a blank TextEdit document. Controls in the toolbar lists every gesture. Sound from the Mac plays on the iPhone or iPad.

4. SHARE TEXT AND FILES
On the Mac, check in Host This Mac > Paired Devices that the device may share text and files. Copy new text on the Mac, then paste it in Notes on the device. To send text back, copy it, tap Clipboard & Files in Daylight and use the system paste button. Send a File saves a file in Downloads > Daylight on the Mac. Files sent from the Mac are saved in the Files app, under Daylight > Received.

5. RECONNECT
Tap Disconnect, then Connect. No PIN is needed.

6. CONNECT OVER THE INTERNET (OPTIONAL)
Sign in with Apple in Daylight on the Mac and in Settings on the iPhone, with the same Apple Account. There's no other user name or password. Leave the Mac hosting and turn off Wi-Fi on the iPhone. The Mac appears under On your account. Tap Connect. The devices connect directly over UDP, so this step fails on a network that blocks it.

7. DELETE THE ACCOUNT
In Settings, tap Delete Account and confirm with Apple. This ends the account's sessions on every device. Pairings stay, so the Mac still works on the same network.

COMPUTERS RUNNING SUNSHINE
The app also opens the desktop of a computer running Sunshine, separate open-source software, on the same network. The recording shows this.

LICENCES
Settings > Licences lists the open-source software in the app and links to its source code.
```

Apple's guideline 4.2.7 holds clients that mirror "specific software or
services" to a local network. The first paragraph of the notes says why
Daylight isn't one of those, because it also connects over the internet.

Before pasting it, follow every step on the distribution build, with the
Mac app a reviewer will download:

- Confirm step 4 against that Mac app, including what a newly paired
  device may share before anyone changes it, and how to send it a file.
- Make the recording on real devices, with sample files and a desktop that
  shows nothing private. Include the internet step from another network
  and a Sunshine computer, which a reviewer may not be able to set up.
- Keep the account service and the Mac download available during review.
- Use a separate Apple Account to test deletion.

## App Store screenshots

The artwork uses the app's own screens with sample Macs, the demo desktop
and a fictional PIN. It shows the local workflow. It is not evidence of
a live connection or measured picture quality.

Run the existing `DaylightTests/ScreenRenders` tests separately on an
approved large iPhone and 13-inch iPad simulator. The following command
assumes the two devices already exist. Set `PHONE_ID` and `PAD_ID` to
their UDIDs. Do not use a real customer's desktop, device names or PIN.

```sh
out="$PWD/build/AppStore/1.0-1"
for device in phone pad; do
  if [ "$device" = phone ]; then id="${PHONE_ID:?}"; else id="${PAD_ID:?}"; fi
  mkdir -p "$out/Images-$device"
  TEST_RUNNER_DAYLIGHT_RENDER_DIR="$out/Images-$device" \
  TEST_RUNNER_DAYLIGHT_RENDER_SCENARIOS=paired,desktop,touchControls,macFound,pairPIN,macDetailManual,pictureResolution \
  xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
    -destination "platform=iOS Simulator,id=$id" -parallel-testing-enabled NO \
    -only-testing:DaylightTests/ScreenRenders || exit 1
done
swift scripts/store-screens.swift "$out"
```

The script expects 1320 × 2868 on iPhone (landscape for the desktop)
and 2064 × 2752 on iPad. It typesets the medium iPhone panels separately
from the same captures. In Media Manager for this version, use the
following folders under `AppStoreScreenshots` in numerical file order.

| Display | Folder | Output | Listing |
| --- | --- | --- | --- |
| iPhone with Dynamic Island, medium | `iPhone-medium` | 1206 × 2622 | Required |
| iPad, 13-inch | `iPad` | 2064 × 2752 | Required |
| iPhone with Dynamic Island, large | `iPhone` | 1320 × 2868 | Optional |

Check the marked sizes in Media Manager on each release. Review the crops
after any change to the app, the simulator OS or the typography. Confirm
the features still match the selected release build, especially the
toolbar and the resolution choices. See Apple's [screenshot sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
and [metadata guidelines](https://developer.apple.com/app-store/review/guidelines/#accurate-metadata).

### Internet and file sharing concepts

The local mockups replace the first two panels with the wider reach of
internet streaming and a two-way file transfer. Build 1 supports neither
feature. Keep these panels out of App Store Connect until both work on
real devices and the screenshots match the shipping UI.

After the regular captures, run the `sharing` demo on the existing iPhone
18 Pro. Both layouts show an enlarged detail of its shared Files card over
the corresponding device's desktop. The example files are fictional.

```sh
mkdir -p "$out/Screens"
TEST_RUNNER_DAYLIGHT_RENDER_DIR="$out/Screens" \
TEST_RUNNER_DAYLIGHT_RENDER_SCENARIOS=sharing \
xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -parallel-testing-enabled NO -only-testing:DaylightTests/ScreenRenders
swift scripts/store-screens.swift "$out" --concepts
```

Only the two new panels per device go in `MarketingConcepts`. The pairing
and picture panels stay the same.

## Submission status for 1.0 (1)

Apple's **Add for Review** check found no screenshot errors with the pairing
and picture panels in the required iPhone and iPad slots. Put the first two
panels ahead of them once the release scope is confirmed. Do not mix live
and proposed features in the store record.

The version remains in **Prepare for Submission**. The draft status follows.

- **App Information** needs the publisher's content rights declaration and
  age rating questionnaire.
- **App Privacy** has the policy URL above. An admin still needs to publish
  the disclosure. The draft lists User ID for App Functionality, linked to
  identity, with no tracking. Verify that against the deployed services.
- **Pricing and Availability** has the US base price and automatic local
  equivalents saved. All 175 storefronts showed Available on App Release.
  Check paid-app agreements and review distribution of the iOS build on
  Apple silicon Macs and Apple Vision Pro. There is a native Mac app.
- **App Review Information** needs a contact's first and last name, phone
  number and email. Keep the personal details in App Store Connect.

The development Mac host and iOS app passed both [interoperability tests](../README.md#test-against-the-mac-host).
They exercised video, input, clipboard and file transfers over LAN and
over a simulated internet with two translating routers on loopback.
The public coordinator returned 204 for health and 200 for a native
sign-in challenge. A physical off-LAN test with Apple sign-in remains.

The [public 1.3.0 Mac download](https://github.com/purinda/daylight/releases/tag/v1.3.0)
lacks the local direct connection. Build 1 also predates the Mac card touch fix in `d15d0eb`. Retest the exact replacement build before
review. The toolbar layout tests passed on iPhone 18 Pro, but the separate
`DesktopToolbarScreenTests` could not read the controls' accessibility
group. Verify the group, labels and actions on a device using VoiceOver.

## Website and privacy

The [privacy policy](https://daylight-rd.app/privacy/) and the
[support page](https://daylight-rd.app/support/) are maintained in the
website's own repository, and only there. Settings links to both.

The store record has these addresses since 25 December 2026. Builds 1 and 2
use the first account server address, which is gone, and build 1 links to a
policy page that is gone too. Submit a newer build.

- Confirm that the support inbox is monitored. Link the tested Mac download
  from the support page. Test both pages without a login on iPhone and iPad.
- Check the deployed account service, HTTPS gateway and any third-party
  processors against the policy. Document who handles personal information,
  their safeguards, retention periods for logs and support mail, and how
  to request erasure. Check the [privacy answers](https://developer.apple.com/app-store/app-privacy-details/)
  against the final policy and the exact binary.
- Retest the Settings links in the signed build. See [Apple's review guidelines](https://developer.apple.com/app-store/review/guidelines/),
  sections 1.5 and 5.1.1. Use the published HTTPS URLs in the store record.

## Release checks

- The Mac host must support the local direct connection introduced after
  Mac version 1.3.0. Verify the publicly downloadable host before linking it.
- Pinch to zoom in Trackpad mode requires a Mac that reports its pointer
  position. Verify this with the shipping host. Mac version 1.3.0 and
  Sunshine do not provide the pointer position.
- Verify Apple sign-in, sign-out, deletion, local network denial and recovery,
  pairing and streaming on physical devices. Check the toolbar with VoiceOver.
- Recheck the screenshot sets against the final iPhone and iPad screens.
- Verify the support and privacy URLs, in-app privacy access, App Privacy
  responses, age rating, availability, pricing and review contact details.
  Build 1 uses only Apple-provided encryption. Revisit the approved export
  compliance answer whenever the app's encryption or dependencies change.
  The development-signed 1.0 (2) build includes the concurrent GameStream
  work. The arm64 executable contains OpenSSL EVP symbols. Check the
  final archive against [Apple's encryption guidance](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)
  before answering for a replacement build. Check third-party notices,
  source distribution requirements and the policy's scope as well.
  Check the deployed service and its providers against the privacy disclosure.
- Settings → Licences lists third-party software. Check the notices against
  the libraries in the final build. Review the source and history of both
  the app and kit before making their release sources available under
  GPL-3.0 (design D7). Both repositories are still private.
- The iPhone 18 Pro simulator paired with Sunshine on Linux, reconnected
  after a server restart and decoded H.264 up to 4K. The host received
  absolute and relative pointer movement and left Shift down and up.
  The simulator decoded nonzero stereo samples from a test tone and
  received no audio frames with host audio disabled. These short runs
  do not verify sustained 4K at 60 fps or audible playback on hardware.
- Build with `DAYLIGHT_ACCOUNT_ORIGIN=https://api.daylight-rd.app` and
  a new build number. Check the origin in the archived app before uploading.
  Keep automatic release off until the Mac download and support pages are
  available.

### Checks on the signed build

Record the iOS and Mac builds, device models and networks for each run.
Use a dedicated test account for deletion. Never include sign-in codes,
tokens, clipboard contents or personal files in the test report.

- [ ] Open a Mac over Wi-Fi with Sound on and off. Check stereo playback,
  interruption by a call, headphone removal and reconnecting.
- [ ] Pair with a Sunshine host on the LAN. Verify sustained 4K at 60 fps,
  audible stereo playback, pointer, keyboard and reconnect after disconnect.
- [ ] Pair locally, sign in on both devices and switch the phone to cellular.
  Open the Mac, send a file and copy text each way. Check recovery when the
  network drops and bitrate changes when bandwidth falls.
- [ ] Sign out, sign in again and delete the test account. Check that every
  device loses account access and local pairings still work.
- [ ] Revoke access from Apple Account settings on a separate run. Verify
  that the coordinator invalidates existing sessions. Exercise unavailable
  token handling with the coordinator's test service.
