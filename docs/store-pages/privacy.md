# Daylight Remote Desktop privacy

Nerdstorm Pty Ltd provides Daylight for iPhone and iPad. You can use it
on your local network without an account.

## When you connect locally

Daylight uses Local Network access to discover your Macs, pair with the
Mac you select and open a session. Nearby devices can see local discovery
information such as the Mac's advertised name. Your Mac receives a device
identifier and pairing credentials so it can recognise your device later.

The desktop picture travels from your Mac to your iPhone or iPad. Your
keyboard and pointer input travels back to the Mac. This traffic uses a
direct encrypted connection between your devices. Our account service
doesn't receive the desktop picture or the keys you type.

Your device keeps its identity and local pairings in the Keychain. It
remembers picture settings for each Mac. To remove a saved Mac and its
settings from this device, open Daylight settings, choose the Mac and
tap **Forget**. To revoke access on the Mac, open **Host This Mac** →
**Paired Devices** and choose **Forget Device**. You can also turn off
Daylight's Local Network access in your device's privacy settings.

## If you sign in with Apple

Signing in lets Daylight request a list of Macs hosting on your account.
Apple authenticates you and provides an identifier. Daylight doesn't
request your name or email address. We use a derived account identifier
to associate devices with the same account. Apple handles sign-in under
its [privacy policy](https://www.apple.com/legal/privacy/).

Your device saves a session credential in the Keychain. Our service keeps
the derived account identifier, a session number, a one-way digest of the
credential and timestamps to check sign-ins and expire sessions. A session
lasts up to 30 days. We remove the account record when the last session
ends. Hosting Macs refresh a temporary directory entry with their name and
device identifier. Listings expire after 30 seconds without a refresh.

Our service and the infrastructure that handles its HTTPS requests can
see connection information such as your IP address. We use account
information to authenticate your devices and provide the directory.
Our service monitors request counts, response times and errors to
diagnose problems. Daylight for iPhone and iPad has no advertising or
tracking SDKs.

## Sign out or delete your account

- Choose **Sign Out** in Daylight settings to remove the session from this
  device. If the account service can't be reached, the server session may
  remain valid until it expires.
- Choose **Delete Account** and confirm with Apple to remove the account
  and end its sessions on all devices. If the result is uncertain, reopen
  Daylight while online and check the account status.

Both actions keep local pairings. Remove them separately on each device
if you want to stop local access.

## Questions and requests

Email [hello@nerdstorm.com.au](mailto:hello@nerdstorm.com.au) to ask
Nerdstorm about access to your data, corrections or deletion. If you
contact support, we receive your email address and whatever you include
in the message. Please leave out credentials and private desktop content.
