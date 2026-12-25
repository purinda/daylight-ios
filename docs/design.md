# Daylight for iPhone and iPad: design

Status on 22 December 2026:

- The design and its screens are approved, and the app's screens are
  built. Finding and pairing with Macs use the kit. The account,
  connections and sharing are still stand-ins.
- Section 6 says where each change outside this repository stands.
- Sunshine and other GameStream computers are in scope (D6), and use
  Moonlight's library (D7). Purinda approved their screens on 24 December
  2026.
- The app's source will be public under GPL-3.0 by its release (D7).

The screens and a clickable prototype are in the design canvas linked
from the README. This document records what was decided, what is assumed
and how the app is built.

## 1. What it is

A client-only app that opens the desktop of a Mac you have paired with.

On the same Wi-Fi it needs no account:

1. The app finds Macs that are hosting with Bonjour, through the
   `_nvstream._tcp` service they already advertise.
2. Pairing happens once, with a PIN entered on the Mac.
3. The app connects straight to the Mac over the local network with the
   direct connection's encrypted QUIC link. TLS 1.3 pins both pairing
   identities. This needs the Mac host change in C3.

Signing in with Apple is optional. It only adds connections over the
internet, using the direct connection the Daylight Mac client already
uses:

1. The account lists the Macs on your account that are hosting.
2. The app sends a wake request, signed with this device's pairing key,
   through the account directory.
3. Both devices meet at the coordinator's UDP rendezvous, then open the
   same encrypted QUIC link straight to each other. The coordinator never
   carries the desktop, input, clipboard or files.

The Mac's per-device permissions apply to every connection. Neither a
Bonjour advertisement nor a listing in the directory grants anything.

The app never hosts. It also connects to computers running Sunshine
or another GameStream host on the same network, without Clipboard & Files
(D6).

## 2. Decisions

D1 to D5 were agreed with Purinda on 21 December 2026, D6 on 22 December
and D7 on 24 December.

| | Decision | Consequence |
|---|---|---|
| D1 | Client code lives in a new shared repository, `daylight-kit`, used by this app and later by the Mac app. | One copy of the direct protocol. The Mac app keeps its own copy until a separate, agreed migration. |
| D2 | Sign-in is optional. On the same network the app finds, pairs with and connects to Macs without an account. Sign in with Apple, in Settings, only adds connections over the internet, and uses the native iOS sheet. | Changed in the first screen review. Connecting on the same network without an account needs C3. Sign-in needs a native token route for the iOS app (C1). |
| D3 | App Store distribution. The app and kit contain only Nerdstorm's own code plus permissively licensed libraries. | D7 makes one exception, in the app only. The kit still has nothing from moonlight-common-c, Sunshine or other third-party GPL code: pairing, input encoding and media handling are written for it. |
| D4 | First release: the core desktop plus clipboard and files. | iPhone and iPad. Find and pair Macs on the same network, connect, see and hear the desktop, control it by touch, keyboard and pointer, share text and files, and optionally sign in to connect over the internet. |
| D5 | The app uses the Mac app's design language: the Daylight icon, the Alpine Dawn artwork for each Mac, and the Mac's colours, type and wording. | Requested in the first screen review. The app's look follows `docs/mockups/daylight.css` and the computer picker in the Mac app. |
| D6 | The app also connects to computers running Sunshine or another GameStream host, without Clipboard & Files. | They have no direct link, so they need a GameStream client (D7), and work only on the same network. |
| D7 | The GameStream client uses moonlight-common-c, the library the Mac app uses, and the app's source is made public under GPL-3.0 by its release. | The library's licence has allowed app stores since 26 September 2026, if the source is also available under the GPL without a store's terms. The app and the kit it contains must both be public by then, under terms that allow this. The client is a module of its own in this repository, so it can be replaced, and the kit never depends on it. |

## 3. Assumptions

Each of these is a default the work proceeds on. Please correct any that
are wrong.

| | Assumption |
|---|---|
| A1 | iOS and iPadOS 18 or later. The kit also supports macOS 14, the Mac app's floor, so the Mac app can adopt it. |
| A2 | Display name Daylight. The bundle identifier is `org.nerdstorm.daylight.ios` (C4), as `app.daylight.ios` wasn't available. Same Apple team as the Mac app. Sign in with Apple is grouped with the primary App ID `app.daylight.mac`, so both apps see one account. |
| A3 | One universal app. Lists and settings follow the system's portrait and landscape layouts. The desktop prefers landscape on iPhone and follows the device on iPad. |
| A4 | Pairing stays local, exactly as on the Mac: the device shows a four-digit PIN and the Mac's owner enters it in Daylight's pairing request, then chooses Pair & Allow or Pair Only. |
| A5 | The device's pairing identity is an RSA-2048 key and self-signed certificate, made on the device and kept in its Keychain. It never leaves the device or syncs to iCloud. |
| A6 | When signed in, the account session is a per-device bearer token in a non-synchronising Keychain item, as on the Mac. |
| A7 | Only one desktop at a time. The session ends when the app moves to the background. Returning offers Reconnect. |
| A8 | On a Mac that supports separate cursor updates, the device draws the pointer above the picture. Older hosts, view-only sessions and Sunshine keep the pointer in the video. |
| A9 | Stereo audio. Opus decoding uses the system's decoder unless testing shows it can't conceal lost packets well enough, in which case libopus (BSD licence) is bundled. |
| A10 | Mac-to-iPhone clipboard text arrives automatically. iPhone-to-Mac text goes only when the user taps Paste to Mac, which uses the system paste button and so never triggers the paste permission prompt. |
| A11 | Received files are saved to On My iPhone › Daylight › Received, visible in the Files app. Sending uses the system document picker. Files are limited to 8 GB, as on the Mac. |
| A12 | No analytics, advertising or third-party SDKs. Logs never contain tokens, keys, PINs, clipboard text or file names. |
| A13 | The Mac's sound plays like a video app's: it keeps playing with the silent switch on and pauses other audio. Sound in Settings turns it off. |
| A14 | iOS asks for Local Network access when the app first looks for Macs, right after Welcome. The usage text is "Daylight finds your Macs on this Wi-Fi so you can pair and connect without an account." |
| A15 | A Mac that is both on this network and on the account is listed once, under On This Network, matched by its pairing identity, and connects locally. |

## 4. Journeys

Exact wording is in the canvas. "Studio Mac" stands for the Mac's name.

### 4.1 First run

1. Welcome shows the Daylight icon and artwork and explains three things:
   Macs nearby appear on their own, pairing happens once, and signing in
   from Settings optionally connects from anywhere. Continue goes on.
   There is no sign-in step.
2. iOS asks for Local Network access (A14). Without it, the app explains
   that it needs Local Network access and offers Open Settings.
3. Macs on the same network that are hosting appear under On This
   Network, each on a card with the Alpine Dawn artwork. One that is not
   paired shows "Not paired" and a Pair button. Computers running
   Sunshine (D6) appear among them, on the same cards.
4. If none is found, Nothing Found says what to check and offers Try
   Again and Enter Address.

### 4.2 Pair once on the same network

1. Pair explains that pairing happens once, on the same Wi-Fi.
2. The app looks for Studio Mac with Bonjour. If it isn't listed, for
   example because Show on Local Network is off on the Mac, Enter
   Address takes its hostname or IP address. Daylight on the Mac shows
   the address in Host This Mac's Network row.
3. The app shows a four-digit PIN and the name the Mac shows for this
   device, such as Device 1A2B3C4D. On the Mac, Daylight asks "Pair Device
   1A2B3C4D?". The owner enters the PIN and chooses Pair & Allow, or
   Decline if the Mac names a different device.

   The Mac names every device from its pairing certificate: "Device"
   and the first four bytes of the certificate's SHA-256 in hex. It never
   shows a name the device sends, because nothing authenticates that
   name. The app sends none and shows the Mac's name instead, here and in
   Settings, so the owner can match the request and find the device in
   Paired Devices.
4. Studio Mac is paired. It connects whenever both are on the same
   Wi-Fi, and signing in from Settings adds connections from anywhere.
   Connect Now opens the desktop.

If the device is not on the Mac's network, the search times out with
advice to join the same Wi-Fi or enter the Mac's address.

If pairing fails, one alert says what went wrong. Try Again starts over
with a new PIN, and OK returns to Macs. Leaving the screen cancels
pairing with no alert.

| Reason | Title | Message |
|---|---|---|
| Declined on the Mac | Couldn't pair with Studio Mac | Studio Mac declined the request. |
| PIN expired (the Mac's request lasts 90 seconds) | Couldn't pair with Studio Mac | The PIN expired before Studio Mac confirmed it. Try again for a new PIN. |
| Wrong PIN entered on the Mac | Couldn't pair with Studio Mac | The PIN entered on Studio Mac didn't match. Try again for a new PIN. |
| Mac stopped answering | Couldn't pair with Studio Mac | Check that Studio Mac is still hosting and on the same Wi-Fi as this iPhone, then try again. |
| Mac couldn't be verified | Couldn't pair with Studio Mac | Studio Mac couldn't be verified. Pair only on a network you trust, such as your home Wi-Fi. |
| Mac is pairing with another device | Couldn't pair with Studio Mac | Studio Mac is already pairing with another device. Try again in a moment. |
| This device couldn't finish | Couldn't pair with Studio Mac | This iPhone couldn't finish pairing. Try again. |
| Nothing answers at an entered address | Nothing Found at 192.168.1.20 | Check the address. On a Mac, Daylight must be open with Host This Mac turned on. On another computer, Sunshine must be running. |

`DaylightPairing` reports each case as its own error. Where the protocol
can't tell two cases apart, they share one message instead of guessing.

A computer running Sunshine is paired with the other way round: its owner
signs in to Sunshine's own web page, on the port after the one for
requests, and enters the PIN there. Pair's steps say so, with the page's
address. Sunshine keeps a request for 5 minutes. It lists this device as
"Daylight on iPhone" or "Daylight on iPad" where it lists those asking.

| Reason | Message for a computer running Sunshine |
|---|---|
| PIN expired | The PIN expired before it was entered in Sunshine. Try again for a new PIN. |
| Wrong PIN entered in Sunshine | The PIN entered in Sunshine didn't match. Try again for a new PIN. |
| Computer stopped answering | Check that Sunshine is running on Linux PC and that it's on the same Wi-Fi as this iPhone, then try again. |
| It's a Mac whose Daylight is older than this app can tell from Sunshine | Update Daylight on Linux PC and this iPhone, then try again. |

The rest are the same as a Mac's. Each pairing with a computer running
Sunshine has a key of its own, and they are kept in a Keychain record
apart from this device's identity. A computer that gives a paired Mac's ID
is always treated as that Mac, so it can't be paired with as anything
else.

### 4.3 Connect

1. On the same network, Connect on a paired Mac shows "Connecting…" on
   the Mac's card. The app connects straight to the Mac, with no account
   (C3).
2. Signed in, Macs also lists On Your Account: paired Macs that are
   hosting elsewhere. Connect reaches them over the internet through the
   coordinator's rendezvous. Signed out, a paired Mac that is not on this
   network shows "Not on this network", with a line pointing to Settings.
3. Cancel stops at any point. The whole attempt has the same 12-second
   deadline as the Mac.
4. The desktop appears. A failure explains what to check, using the same
   advice as the Mac client (section 4.6).
5. A computer running Sunshine connects only on the same network, whatever
   the account lists. It has 35 seconds, since it may have to wake a
   display. The app asks for the application named Desktop, and returns to
   it if it's already running. It never closes another application.

### 4.4 Desktop

Daylight draws a local cursor only after the Mac confirms that it left the
cursor out of the picture. The cursor follows the whole points sent to the
Mac as soon as a finger moves past the 10-point tap guard. The Mac reports
its current position, shape and the last input it processed. The device
applies any later moves to that position, so a delayed report doesn't undo
a newer movement. Both the cursor and the desktop use the same zoom and
letterboxing. Standard pointer shapes are supported. A custom pointer may
appear as an arrow.

- Trackpad mode (default): one finger moves the pointer, tap clicks, a
  two-finger tap right-clicks, a two-finger drag scrolls, double-tap and
  hold then drag selects or moves, and pinch zooms the local view.
- Touch mode: tap where you want to click, a two-finger tap right-clicks, a
  two-finger drag scrolls, touch and hold then move drags, and pinch zooms
  the local view. Pinch back to see the whole desktop.
- The keyboard button shows the system keyboard with a row of Esc, Tab,
  Control, Option, Shift, Command, arrow and function keys. Modifiers latch
  for the next key. fn swaps the arrows for F1 to F12. Keys are 48 points
  wide and 6 apart, or 44 and 4 where they don't all fit with the arrows
  showing, and take taps over the row's full 48 points.
- Hardware keyboards work on iPhone and iPad. iOS keeps a few shortcuts,
  such as Command-Tab and Command-Space, for itself.
- On iPad a mouse or trackpad works the Mac directly, in the same way in
  both pointer modes except that a pinch on the trackpad zooms the local
  view, about the pointer, only in Touch mode. Over the picture, the Mac's
  pointer goes where the mouse is, and iPad's own arrow hides. Past the
  picture's edge the Mac's pointer stops at that edge, and comes back when
  the mouse does. The arrow shows there and over the toolbar, sheets and
  alerts.
- The mouse's left, right, middle, Back and Forward buttons go down and up
  on the Mac as they do on the mouse, and a drag goes on along the
  picture's edge until its button comes up. A wheel or two fingers on the
  trackpad scroll what the mouse points at, the way round set in iPad's
  Settings, and stop when they do. A button that goes down on the black
  beside the picture does nothing, nor does a scroll there.
- A finger in Trackpad mode goes on from where the mouse left the pointer.
  On iPhone, where iOS offers a pointer only through AssistiveTouch, the
  app does nothing special for a mouse.
- No mouse button stays down on the Mac. When a sheet opens, the app leaves
  the front, the pointer mode changes, a finger touches the desktop or the
  session ends, every button comes up, and the rest of that drag does
  nothing.
- The iPad's pointer isn't captured. That needs the app's window made in
  UIKit, which hasn't been approved.
- A small toolbar holds Keyboard, Pointer mode, Clipboard & Files,
  Touch Controls and Disconnect. It hides after a few seconds, leaving a
  grabber that brings it back.
- Each toolbar button has its name under its symbol. Where the toolbar
  doesn't fit that way, as in a narrow iPad window, it shows its symbols
  alone, on buttons 48 points wide and 48 tall, or 44 wide where those
  don't fit. The pointer button then shows an arrow for Trackpad and a
  tapping finger for Touch. VoiceOver reads the same names either way, and
  at the accessibility text sizes, touching and holding a button shows its
  name in large type.

- For a computer running Sunshine the toolbar has no Clipboard & Files,
  and the key row has ctrl, alt, ⇧ and win in place of the Mac's
  modifiers.
- Text for such a computer is typed as the keys of a US keyboard, and only
  what that lacks as text. A computer set to another layout therefore types
  some signs wrongly. Sunshine on Linux enters other text through a
  shortcut that not every app takes.
- On a keyboard joined to this device, Command is that computer's Windows
  key. It goes down only with another key, since alone it opens a menu.
- That computer's sound pauses when headphones are unplugged, until others
  are connected or a desktop is opened again.

### 4.5 Clipboard and files

Clipboard & Files shows what Studio Mac allows for this device, using the
same four directions as the Mac. Text copied on the Mac is ready to paste
on the device. Paste to Mac sends the device's text. Send a File opens the
document picker. Transfers show progress and can be cancelled. When
sharing is off, the sheet says so and explains where to change it.

Without permissions to show, a message takes the cards' place. Files
from earlier in the session stay under it, except while checking:

| State | Message | Actions |
|---|---|---|
| The Mac hasn't said what it allows | Checking permissions with Studio Mac… | |
| The Mac allows nothing | Sharing is off for this iPhone. Change access in Paired Devices on Studio Mac. | |
| Sharing can't be reached | Couldn't reach sharing on Studio Mac. Check the connection and try again. Your desktop is still connected. | Try Again |
| Sharing stopped | Sharing stopped. The desktop stays connected. Reconnect to share again. | |

When the Mac allows only some directions, the sheet says "Studio Mac
allows some sharing for this iPhone. Change access for this iPhone in
Paired Devices on Studio Mac." Clipboard and Files each show if either of
their directions is allowed, and say what isn't:

| Not allowed | Message |
|---|---|
| Text from the Mac | Text you copy on Studio Mac stays on Studio Mac. |
| Text to the Mac | Studio Mac doesn't accept text from this iPhone. |
| Files to the Mac | Studio Mac doesn't accept files from this iPhone. If files from the Mac are allowed, "Files from Studio Mac are saved in Files." comes first. |

A file in the list says how it is doing:

| State | Sending | Receiving |
|---|---|---|
| On its way | Sending · 62% | Receiving · 62% |
| Arrived | Sent to Studio Mac | Received · Saved in Files |
| Failed | Couldn't send. Send it again. | Couldn't receive. Send it again from Studio Mac. |
| Declined | Declined by Studio Mac | |
| Cancelled | Cancelled | Cancelled |

### 4.6 Ending and recovery

| Reason | Title | Message | Actions |
|---|---|---|---|
| Not found on this network | Couldn't connect to Studio Mac | Check that Studio Mac is still hosting and on the same Wi-Fi as this iPhone, then try again. | Try Again, OK |
| On this network, but no answer | Couldn't connect to Studio Mac | Studio Mac is on this network, but it didn't answer. On Studio Mac, open Paired Devices and check Allow Connections for this iPhone, then make sure Daylight is up to date. | Try Again, OK |
| Not online (internet) | Couldn't connect to Studio Mac | Check that Studio Mac is hosting and both devices are online on the same account. | Try Again, OK |
| Busy | Couldn't connect to Studio Mac | Another device is connected. Wait for it to disconnect and try again. | OK |
| Blocked | Couldn't connect to Studio Mac | On Studio Mac, open Paired Devices and check Allow Connections for this iPhone. | OK |
| Incompatible | Couldn't connect to Studio Mac | Update Daylight on Studio Mac and this iPhone, then try again. | OK |
| Unsupported | Couldn't connect to Studio Mac | Choose a supported resolution and bitrate for Studio Mac in Settings. | OK |
| No path | Couldn't connect to Studio Mac | Check that Studio Mac is still hosting. If the problem continues, try another network. | Try Again, OK |
| Ended by host | Session ended | Studio Mac ended the session. | Reconnect, OK |
| Revoked | Session ended | On Studio Mac, open Paired Devices and check Allow Connections for this iPhone. | OK |
| Host stopped | Session ended | Check that Studio Mac is hosting and both devices are online on the same account. | OK |
| Lost, timed out, media or protocol failure | Connection lost | Check that Studio Mac is still hosting. If the problem continues, try another network. | Reconnect, OK |
| Moved to background | Disconnected | Daylight disconnected from Studio Mac while it was in the background. | Reconnect, OK |
| Session expired | (inline, On Your Account) | Your session has expired. Sign in with Apple to find Macs on your account. | Sign in with Apple |
| Account list unavailable | (inline, On Your Account) | Can't load Macs on your account. Check your internet connection, then try again. | Try Again |
| Sign in with Apple didn't work | Couldn't sign in | Check your internet connection, then try again. Macs on this network still work. | OK |
| Deleting the account couldn't be sent, or was refused | Couldn't delete your account | Check your internet connection, then try again. | OK |
| Deleting the account confirmed with a different Apple Account | Couldn't delete your account | You confirmed with a different Apple Account, so nothing was deleted. To delete your Daylight account, confirm with the Apple Account you used to sign in to Daylight on this iPhone. | OK |
| Deleting the account from a device that is no longer signed in | Couldn't delete your account | This iPhone is no longer signed in. If you already deleted your account on another device, there's nothing more to do. Otherwise, sign in again, then delete it. | OK |
| The answer to a deletion was lost, and nobody can tell what became of it | Couldn't confirm your account was deleted | The connection was lost before Daylight got an answer, so your account may already be deleted. Daylight will check again the next time it's open and online. | OK |
| The answer to a deletion was lost, and the account is still there | Couldn't delete your account | The connection was lost before your account could be deleted. To try again, choose Delete Account… in Daylight Settings. | OK |
| The answer to a deletion was lost, and a later check finds the account gone | Your account was deleted | This iPhone is signed out. Pairings stay, so Macs on the same Wi-Fi still work. | OK |
| Forgetting a Mac didn't work | Couldn't forget Studio Mac | Studio Mac is still paired with this iPhone. Try again, or restart this iPhone if it keeps happening. | Try Again, OK |
| Local Network off, signed out | Local Network Is Off | Daylight needs Local Network access to find and pair with your Macs. Turn on Local Network for Daylight in Settings. | Open Settings |
| Local Network off, signed in | Local Network Is Off (inline, On This Network) | Turn on Local Network for Daylight in Settings to find and pair with Macs on this Wi-Fi. | Open Settings |

For a computer running Sunshine:

| Reason | Title | Message | Actions |
|---|---|---|---|
| Not found on this network | Couldn't connect to Linux PC | Check that Sunshine is running on Linux PC and that it's on the same Wi-Fi as this iPhone, then try again. | Try Again, OK |
| Another application is running | Couldn't connect to Linux PC | Another app is running in Sunshine on Linux PC. Close it there, then try again. | Try Again, OK |
| The desktop didn't start | Couldn't connect to Linux PC | Sunshine couldn't start the desktop. Check that Linux PC's display is on and that Sunshine's Applications has one named Desktop. | Try Again, OK |
| This device was removed there | Couldn't connect to Linux PC | Linux PC no longer accepts this iPhone. Forget Linux PC in Settings, then pair with it again. | OK |
| Lost | Connection lost | Check that Sunshine is running on Linux PC and that it's on the same Wi-Fi as this iPhone, then try again. | Reconnect, OK |

Account problems never block Macs on this network: they keep working
while the On Your Account section shows the problem. In the same way,
Macs on the account still connect over the internet while Local Network
is off.

An alert about the account shows over whichever screen is open, because a
deletion can end after the person has left Settings. It waits for an alert
or a desktop sheet that is already up. If there is something newer to tell
while an account alert is up, that shows once the first is answered.

### 4.7 Settings and account

Settings opens from the gear on Macs. Signed out, Connect From Anywhere
offers Sign in with Apple and says the same Wi-Fi works without an
account. Signed in, it shows the Apple Account, Sign Out and Delete
Account. Settings also lists paired Macs, the desktop preferences
(pointer mode and sound) and, read-only, the name Macs show for this
device.

Choosing a paired Mac opens its settings, as in the Mac app:

- Picture: Resolution is 720p HD, 1080p Full HD, 1440p QHD or 4K UHD
  (2160p), with 1080p Full HD by default. Bitrate is Automatic by
  default, or Manual in whole Mbps from 5 to 150. The device saves
  resolution and bitrate for each Mac. Daylight chooses the frame rate
  at each connection. The summary shows the target, for example
  "1920 × 1080 · Up to 120 fps · Automatic" or
  "1920 × 1080 · 60 fps · Automatic".
  - A local Daylight connection can request up to 120 fps on a 120 Hz
    display at 720p, 1080p or 1440p. Manual needs at least the Automatic
    bitrate for that size (9, 20 or 36 Mbps respectively). The app never
    increases a manual bitrate to reach a higher frame rate.
  - Sunshine, internet connections, 4K, lower bitrate settings, Low Power
    Mode and serious or critical thermal pressure keep the 60 fps target.
  - The host display, available bandwidth and device refresh rate can
    reduce the actual frame rate. Daylight shows the first decoded frame
    immediately, then takes the newest available frame on each display
    refresh. When several frames arrive together, it skips the older ones.
- Forget Studio Mac… asks "Forget Studio Mac?", then removes its pairing
  and picture settings from this device. Paired Devices on the Mac stay
  unchanged. If the pairing can't be removed, both stay, and so does the
  Mac's page, under an alert that says so.

The Mac app's Match Mac Display and Custom sizes, and its Sharpening
setting, are left out on iPhone.

Licences, at the end of Settings, shows Daylight's own licence and source
code, then the software the app includes with each licence in full. The
texts are in `Daylight/Resources/Licences` exactly as published. A test
compares them with the versions `GameStream/prepare-core.sh` builds.

Signing out keeps pairings, so Macs on the same Wi-Fi still work.
From tapping Delete until the deletion ends, Sign Out and Delete Account
are dimmed.

Delete Account is required by App Review for apps that create accounts.
It asks the user to confirm with Sign in with Apple, then deletes the
account for every device and revokes Daylight's Apple tokens. Pairings
stay on each device until forgotten there. If they confirm with an Apple
Account other than the one this device is signed in with, nothing is
deleted, and they stay signed in and can try again.

Once Apple's sheet has confirmed, Apple Account reads "Deleting…", and the
line below says "Deleting your account can take over a minute. You can keep
using Daylight." If the deletion works, this device is signed out with no
alert, unless the person left Daylight meanwhile.

The answer to a deletion can be lost although the account is gone. The
session ends with its account, so checking the session tells. `daylight-kit`
checks it until 75 seconds after the deletion was sent, when any deletion
has finished or failed. It notes that the deletion is unconfirmed before
sending it, so closing the app loses nothing. The app decides when to check
and what to show:

| While a deletion is unconfirmed | What Daylight does |
|---|---|
| Settings | Shows "Signed in", with the line "Your account may already be deleted. Daylight will check when this iPhone is online. Signing out keeps your pairings, and Macs on the same Wi-Fi still work." |
| Daylight becomes active, or its network comes back or changes | Checks, one check at a time. If the network comes back during a check that doesn't find out, it checks once more. |
| A check finds the account gone, or still there | Shows the alert for it (section 4.6). Gone signs this device out. |
| A check can't find out | Shows nothing new. |
| A check finds that the session has passed its own expiry date | Shows that the session has expired, and forgets the deletion, since an expired session can't tell. |
| The account's list says that the session has ended | Checks, rather than saying that the session has expired. If the check can't find out, the list reads as one that can't be loaded. |
| Delete Account…, then Delete | Checks before Apple's sheet, with "Deleting…" showing. The sheet opens only if the account is still there. If nobody can tell, the alert says so again. |
| Sign Out | Signs out and forgets the deletion. A check that is running changes nothing. |

### 4.8 When Daylight can't start

Daylight can't start without this iPhone's pairing record: its key and its
paired Macs. When the record can't be read or made, a screen in place of
Macs says why. Daylight tries again on Try Again and each time it comes to
the front, and never changes the record by itself.

| Reason | Title | Message | Action |
|---|---|---|---|
| Not unlocked since a restart | Unlock This iPhone | This iPhone hasn't been unlocked since it restarted, so Daylight can't read its paired Macs yet. Unlock it, then open Daylight again. | Try Again |
| The Keychain refuses | Couldn't Read Your Paired Macs | Your pairings haven't been changed. Try again, or restart this iPhone if it keeps happening. | Try Again |
| Damaged record | Your Paired Macs Can't Be Read | This iPhone's record of its paired Macs is damaged. Daylight hasn't changed it. To use Daylight, start again with no paired Macs. You'll need to pair every Mac with this iPhone again. | Start Again… |
| No key on the first launch, or the Keychain won't keep it | Couldn't Set Up Daylight | This iPhone couldn't make the key it pairs with. Try again, or restart this iPhone if it keeps happening. | Try Again |

Start Again… asks "Start again with no paired Macs?" first: "This
permanently removes this iPhone's pairings. You'll need to pair every Mac
again, and each will show this iPhone under a new name. You can remove the
old one in Paired Devices on the Mac." It then removes the damaged record
and makes a new key. If the record can't be removed, "Couldn't start again"
says that nothing has changed, with Try Again and OK. A record that can be
read is never removed this way.

### 4.9 A Mac that can't be verified

A computer on this network can say it's a paired Mac without proving it.
The Mac may have removed this iPhone in Paired Devices, or it may be a
different computer. The app can't tell which, so it blames neither, and it
names the Mac as this iPhone knows it, never as the computer says. Only a
computer that Bonjour finds is shown this way. One at an entered address
isn't found, as in section 4.2.

On This Network lists it as a row, after any Macs: "Studio Mac", "Not
verified" and Pair Again. Studio Mac isn't listed under Other Paired Macs
meanwhile. Because anyone can claim a Mac's ID, the row never changes,
moves or hides anything under On Your Account:

| On Your Account | Pair Again | Line under the row |
|---|---|---|
| Studio Mac is online | Grey, so that Connect stands out | This computer says it's Studio Mac, but it couldn't be verified. The Studio Mac on your account is listed below. |
| Studio Mac isn't online | Blue | The same |
| The list can't be loaded, or the session has expired | Blue | |
| Signed out, or Studio Mac isn't on the account | Blue | |

With more than one such row, the line is "These computers couldn't be
verified. The Macs on your account are listed below."

Pair Again opens Pair with a first step of its own:

- "This computer says it's Studio Mac, but it couldn't be verified with
  this iPhone's pairing."
- "That can happen if this iPhone was removed from Paired Devices on Studio
  Mac, or if this is a different computer. Pair again only if you know it's
  Studio Mac."
- The usual three steps.
- "This iPhone keeps its current pairing until the new one is finished."
- If Studio Mac is on the account, whose connections use the same pairing:
  "If this turns out to be a different computer, you'll need to pair with
  Studio Mac again to connect to it on your account."

The PIN, the failures and the last step are as in section 4.2. The request
goes to the computer that was chosen, even if another answers meanwhile.

## 5. Architecture

### 5.1 Repositories

| Repository | Role |
|---|---|
| `daylight-ios` (this one) | The app: SwiftUI screens, the desktop view, Keychain access groups, entitlements and App Store packaging. |
| `daylight-kit` | Swift package for iOS 18 and macOS 14. Every protocol and media piece the client needs, with no UI. Referenced here as a local package at `../daylight-kit` until both repositories are on GitHub. |
| `daylight` | The Mac app and host. Its host needs C3 for connections on the same network; nothing else changes. The Mac app can adopt the kit later, in a separate agreed change. |
| `daylight-coordinator` | Needs the changes in section 6. |

### 5.2 Kit modules

| Module | Responsibility | Source of behaviour |
|---|---|---|
| `DaylightWire` | Byte reading and writing, shared errors. | New. |
| `DaylightIdentity` | Device key, self-signed certificate, RSA-PSS signatures with per-purpose contexts, pair ID. | The Mac's `DirectPeerIdentity`. Key and certificate creation, which the Mac does through moonlight-common-c, is written for the kit. |
| `DaylightPairing` | Bonjour search for `_nvstream._tcp`, which also leads to the Mac's local direct connections (C3), the PIN pairing exchange with the Mac host, server certificate pinning. | Written for the kit against the Daylight host's pairing routes. The Mac client pairs through moonlight-common-c, which D3 keeps out of the kit. |
| `DaylightAccount` | Native Apple sign-in exchange, session storage, the host directory, signed wake requests, account deletion. | The Mac's `AccountDiscovery` and `DirectWake`. |
| `DaylightDirect` | Local connections to a paired Mac, asked for on UDP port 47989 (C3), rendezvous through the coordinator when signed in, signed claims, QUIC with pinned TLS 1.3, the control protocol, keep-alive and endings. | The Mac's `DirectRendezvous`, `DirectTransport`, `DirectControl` and `DirectClientSession`. |
| `DaylightMedia` | Video reassembly and parity repair, VideoToolbox decoding, audio repair, Opus decoding and playback, keyframe requests, adaptive bitrate feedback. | The Mac's direct media receivers. Lost packets are rebuilt by nanors, the MIT-licensed library the Mac uses. |
| `DaylightInput` | Input payloads for pointer, buttons, scroll, keys and text, plus keyboard mapping from iOS key codes. | Written for the kit against the Daylight host's input decoder. |
| `DaylightSharing` | The clipboard and file protocol on the connection's extra stream. | The Mac's sharing protocol. |

Each module is tested on its own with synthetic fixtures. Network tests
use loopback only.

Sunshine and other GameStream computers use none of these for pairing or
the desktop. Their client is a module in this repository, built on
moonlight-common-c (D7), and the app reaches both through the same
pairing and connection services.

### 5.3 App structure

- SwiftUI with Observation. One `AppModel` owns the account, the paired
  Macs and the current desktop. Screens read state and send intents.
- The desktop is a UIKit view: an `AVSampleBufferDisplayLayer` for the
  picture, a view that reads its touches for the pointer, `UIKeyInput` for
  text and, on iPad, gesture recognisers for a mouse and a
  `UIPointerInteraction` that hides iPad's arrow.
- Audio uses an `AVAudioSession` in the playback category (A13) and
  releases it when the session ends.

### 5.4 Security and privacy

- The pairing key and account session live in this device's Keychain,
  readable only after first unlock, never synchronised.
- App Transport Security stays on. The directory is HTTPS only.
- Local network access is used only to find, pair with and connect to
  Macs on the same network. The usage text says so.
- Paste to Mac uses the system paste button. The app never reads the
  clipboard in the background.
- The privacy label declares the account identifier, collected only if
  the user signs in. No tracking.

## 6. Changes needed outside this repository

Where each stands on 22 December 2026.

| | Change | Why | Status |
|---|---|---|---|
| C1 | Coordinator: a native Sign in with Apple route. The app asks for a one-use nonce, runs the native sheet with it, and sends the authorisation code. The coordinator exchanges the code with the iOS identifier as client ID, checks the identity token's issuer, audience and nonce, and issues a device session as today. | D2. The web flow's callback and Services ID stay unchanged for the Mac. | Built, and live on the coordinator since 23 December 2026. |
| C2 | Coordinator: account deletion. After a fresh Sign in with Apple, delete every session and listing for the account and revoke Daylight's Apple tokens. | App Review guideline 5.1.1(v). | Built, and live on the coordinator since 23 December 2026. |
| C3 | Mac host: local direct connections with no account. While hosting, the Mac hears connection requests on UDP port 47989, the number of its GameStream HTTP port. There is no new Bonjour service: the app finds the Mac through `_nvstream._tcp`, or by its address, and sends its signed wake request to that port. The host checks the signature, pair ID, nonce and 60-second window exactly as on the internet path, and drops anything else with no reply. It then listens for that device alone for six seconds on a new port, which its signed answer names, and the device opens the same pinned QUIC link there, with no coordinator, rendezvous or account. A signed-in device on the same network uses this path too. The Mac client can adopt it later. | D2: without it, the iPhone can't connect on the same network unless it signs in, and then only where the router loops traffic back to its own public address. The alternative, a GameStream client written for the kit, would add a second protocol stack and provenance risk under D3. D6 now needs that client for other computers, but Daylight Macs don't depend on it. | Built on the Mac's local branch `feature/local-direct`. Tested only on loopback, and not merged. |
| C4 | Apple Developer: the iOS App ID with Sign in with Apple grouped with `app.daylight.mac`, and the coordinator's key enabled for it. | D2, A2. | `org.nerdstorm.daylight.ios` was registered and grouped on 22 December 2026. The live coordinator has had it as `app_id` since 23 December 2026. |

## 7. Risks

| Risk | Mitigation |
|---|---|
| Some mobile and corporate networks block direct UDP connections. There is no relay. | Clear advice to try another network. Measure success rates in testing. A relay would be a separate product decision. |
| Connecting on the same network without an account needs C3 in the Mac host, which has been tested only on loopback. | Test it between real devices, and release a Mac app that has it before this app. The app can't connect to a Mac without it on the same network. |
| Local Network access is declined. | Nothing works without it, so Welcome says what it is for, and the app explains how to turn it on with Open Settings. |
| App Review needs a Mac to test with. | A demo video and review notes. Optionally a review Mac reachable over the internet. |
| Code provenance for D3. | The kit is written fresh against the Daylight host's behaviour. Whoever writes the kit doesn't read moonlight-common-c, and whoever writes the GameStream module (D7) doesn't write the kit. Purinda confirms the licences and provenance before release. |
| Video at high resolutions on older iPhones. | Resolution defaults to 1080p Full HD and bitrate to Automatic, as on the Mac. HEVC only where hardware decodes it. |

## 8. Milestones

Each milestone is a set of focused commits with tests.

1. Kit foundation: package, wire helpers, identity and signatures.
2. Account: directory client, wake requests, session storage. Native
   sign-in once C1 exists.
3. Pairing: Bonjour search and the PIN exchange, tested against a
   synthetic host.
4. Direct link: local connections (C3), then rendezvous, claims, QUIC
   and the control protocol, tested on loopback against a synthetic host
   and the coordinator.
5. Media: video and audio receive, repair and decode.
6. Input encoding and keyboard mapping.
7. The app's screens.
8. Clipboard and files.
9. Sunshine and other GameStream computers (D6): their screens, once
   approved, then pairing, then the desktop.
10. TestFlight build, privacy details, App Review notes, and the app's
    and the kit's source made public (D7).
