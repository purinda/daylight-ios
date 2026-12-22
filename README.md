# Daylight for iPhone and iPad

A client-only Daylight app. It opens the desktop of a Mac you have paired
with. On the same Wi-Fi it needs no account: it finds the Mac, pairs once
with a PIN and connects straight to it. Signing in with Apple is optional
and only adds connections over the public internet, using the same direct
connection as the Daylight Mac client: a signed wake request through your
account's directory, a UDP rendezvous, then an encrypted QUIC link
straight to the Mac. The coordinator never carries the desktop, input,
clipboard or files.

The app does not host. A Mac running Daylight with hosting turned on is
the only thing it connects to.

## Status

The design and screens are approved. The app finds and pairs with Macs on
this network through the kit. In a build that names Daylight's account
service (see Building), it also signs in with Apple, lists the Macs on the
account and deletes the account, through the kit. That hasn't been tried
with Apple or a real service yet. Connections and sharing are still
stand-ins, so for now Connect always ends in an alert, and so does Sign in
with Apple in a build that names no service.

- [docs/design.md](docs/design.md): decisions, assumptions, journeys,
  architecture, changes needed elsewhere, risks and milestones.
- Screens and clickable prototype (private to Purinda until shared):
  https://claude.ai/artifact/WA5Gm4P4ztwvLMxs8rWMee
- The protocol and media code lives in the sibling repository
  `daylight-kit`, referenced as a local package until both are on GitHub.

## Building

Open `Daylight.xcodeproj` in Xcode 16 or later. Its folders are
synchronized, so files added to `Daylight/` or `DaylightTests/` need no
project edits. The app runs on iOS and iPadOS 18 or later, but only iOS
27.3 has been tested. To build and test from the command line:

```
xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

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
whole app on them. Scenarios, tests and previews never use the network or
the app's pairings. To render every scenario's screens to PNG files, in
light and dark and at a large text size, for comparing with the canvas:

```
TEST_RUNNER_DAYLIGHT_RENDER_DIR=/path/to/folder xcodebuild test \
  -project Daylight.xcodeproj -scheme Daylight \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:DaylightTests/ScreenRenders
```

The app icon is cropped from the Mac app's icon:

```
swift scripts/app-icon.swift ../daylight/Packaging/Daylight.icns \
  Daylight/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

## How it relates to the Mac app

- Pairing happens once, with the iPhone or iPad on the same network as the
  Mac. The Mac's owner approves it there, and the Mac's per-device
  permissions apply to every later connection.
- On the same network, a paired Mac connects with no account.
- Signing in with Apple, from Settings, lists the Macs on your account that
  are hosting, so paired Macs connect from anywhere, as long as both
  networks allow UDP. A listing grants no access: the pairing keys prove
  each side's identity.
