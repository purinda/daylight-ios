# Daylight for iPhone and iPad

## App Store Connect draft

This English (Australia) copy covers the local connection in the current
build. Review the wording against the final feature set before submission.

| Field | Value |
| --- | --- |
| Name | Daylight |
| Alternative if unavailable | Daylight Remote Desktop |
| Subtitle | Control your Mac over Wi-Fi |
| Category | Utilities |
| Bundle ID | `org.nerdstorm.daylight.ios` |
| SKU | `daylight-ios` |
| Version | 1.0 |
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
5. To test the optional account, use Sign in with Apple in Settings.
   Use a dedicated review account for deletion testing. Deleting the
   account ends its sessions on every device.

## Release checks

- The Mac host must support the local direct connection introduced after
  Mac version 1.3.0. Verify the publicly downloadable host before linking it.
- The current app advertises internet access and offers sound and sharing.
  The live client accepts only local connections and requests neither sound
  nor sharing. Reconcile the screens with the shipping features before review.
- Verify Apple sign-in, sign-out, deletion, local network denial and recovery,
  pairing and streaming on physical devices. Check the toolbar with VoiceOver.
- Supply real iPhone and iPad screenshots of the shipping app. Use a clean
  desktop and remove any private device names or documents from the scene.
- Verify the support and privacy URLs, in-app privacy access, App Privacy
  responses, age rating, availability, pricing and encryption questionnaire.
  Check the deployed service and its providers against the privacy disclosure.
- Test the exact release build with its production account origin. Each
  uploaded revision needs a new build number. Keep automatic release off
  until the Mac download and support pages are available.
