# Daylight for iPhone and iPad

## App Store Connect draft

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
| Privacy URL | [Daylight Privacy Policy](https://nerdstorm.com.au/daylight/privacy) |
| Support URL | [Nerdstorm Technical Support](https://nerdstorm.com.au/#contact) |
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

### Proposed description for the replacement build

Control your Mac from the next room or across the globe. Pair once on
the same Wi-Fi network. You can work locally without an account. For
internet access, sign in with Apple on both devices using the same account.

Move the pointer like a trackpad or tap where you want to click. Scroll with
two fingers and bring up the keyboard to type. Open Clipboard & Files to
paste text to the Mac or send a document. When the Mac allows it, new text
copied there appears on this device and incoming files appear in Files
under Daylight → Received.

You'll need a compatible version of Daylight running on an awake Apple
silicon Mac with hosting turned on. The Mac owner chooses which devices
can connect, control the desktop and share files or text. Internet
connections need networks that allow direct UDP traffic between devices.

## Review notes to finish before submission

Provide a working download link for the tested Mac host and a contact
for App Review. Test the following steps on the distribution build.

1. On an Apple silicon Mac, open Daylight and select Host This Mac.
   Choose Start Hosting. Allow screen recording and keyboard and mouse
   control in macOS. Return to Daylight and start hosting again if prompted.
2. Join the same local network on the iPhone or iPad. Open Daylight,
   tap Continue and grant Local Network access. No account is needed.
3. Choose the Mac and continue to the PIN. Enter the PIN on the Mac and
   choose Pair & Allow. Open the desktop from the iPhone or iPad.
4. Move the pointer, scroll, open the keyboard and type in a blank
   TextEdit document. Disconnect, then reconnect without another PIN.
5. For the replacement build, copy new text on the Mac and paste it in
   Notes on the device. Use the system paste button in Clipboard & Files
   to send text back. Send a file in each direction. Check Downloads →
   Daylight on the Mac and Daylight → Received in Files.
6. Sign in with Apple on both devices using the same account. Leave the
   Mac hosting, disconnect the session, then switch the iPhone to cellular.
   Open the already paired Mac from the account list. Repeat steps 4 and
   5, then disconnect. No PIN should be needed.
7. Use a dedicated review account for deletion testing. Deleting the
   account ends its sessions on every device.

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
- **App Privacy** has the live policy URL saved. An admin still needs to
  publish the disclosure. The draft lists User ID for App Functionality, linked to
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

The [published privacy policy](https://nerdstorm.com.au/daylight/privacy)
is maintained in Nerdstorm/website. The local [policy draft](store-pages/privacy.md)
is historical. Settings links to the published policy and existing support
form. The [dedicated support page](store-pages/support.md) remains a draft.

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
- The Daylight desktop path leaves sound on the Mac. Trackpad mode also
  advertises pinch to zoom, which works only with a Mac that says where its
  pointer is, and so not with Mac version 1.3.0 or a computer running
  Sunshine. Reconcile these screens with the shipping features before review.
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
- From `8352e54` on, the app links moonlight-common-c. Its app store
  exception needs this app's source, and the kit's, to be public under
  GPL-3.0 (design D7), and the app to show third-party licences. Neither
  is done, so don't release a build made from there until both are.
- From `8352e54` on, the app also lists and pairs with computers running
  Sunshine, and from `6ccaa84` on it opens their desktops. That has been
  tested only against stand-ins. Before submitting, test pairing, picture,
  sound, input and reconnecting with a real Sunshine computer, and 4K at 60
  pictures a second on a real device.
- Test the exact release build with its production account origin. Each
  uploaded revision needs a new build number. Keep automatic release off
  until the Mac download and support pages are available.
