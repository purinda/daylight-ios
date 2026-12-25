# GameStream

The client for computers running Sunshine or another GameStream host
(`docs/design.md`, D6 and D7). It has no UI, and the app reaches it through
the same services as a Daylight Mac's own connection.

It reads what a host says about itself, which tells a Daylight Mac from
another host, pairs with a PIN, checks that a paired computer is still the
same one, and opens its desktop: picture, stereo sound, pointer, keys and
text. One desktop is open at a time, since the library keeps its state in
globals. `DesktopStreams` starts each only once the one before has ended.

The [LAN tests](../README.md#test-against-sunshine) have verified discovery,
pairing, video, stereo audio, input and reconnects from the simulator to
Sunshine on Linux. The package tests use stand-ins.

Each pairing has a key and certificate of its own, and pins the computer's
certificate. This device shows its certificate only to a computer that has
proved it's the right one.

## Building

    ./GameStream/prepare-core.sh

builds the streaming library into `GameStream/build`, which isn't committed.
It needs Xcode and CMake, and takes about a minute on Apple silicon. It
does nothing when the library is up to date. Then, from this folder:

    swift test

## Licences

The library is moonlight-common-c, under GPL-3.0 with an exception that
allows app stores as long as the source is also available under the GPL
without a store's terms. An app that contains this module has to meet that.

| Part | Licence |
|---|---|
| moonlight-common-c | GPL-3.0, with the App Store Distribution Exception |
| ENet, nanors, Expat | MIT |
| Opus | BSD |
| OpenSSL | Apache-2.0 |

`prepare-core.sh` pins each one's version and checksum, the same as the
Daylight Mac app's, and leaves the licences the app must show in
`GameStream/build/licenses`.

Nothing here may move to `daylight-kit`, and whoever writes the kit doesn't
read this module or the library.

## Provenance

| File | Adapted from |
|---|---|
| `prepare-core.sh` | The Daylight Mac app's `Scripts/prepare-dependencies.sh` |
| `HostReply.swift`, `HostInfo.swift` | The Daylight Mac app's `SunshineResponse.swift` |
| `HostRequest.swift`, `HTTPReply.swift` | The Daylight Mac app's `SunshineHTTP.swift` |
| `ClientCredentials.swift` | The Daylight Mac app's `PairingStore.swift` |
| `PairingHandshake.swift`, `GameStreamClient.swift` | The Daylight Mac app's `PairingHandshake.swift` and `SunshineSessionClient.swift` |
| `VideoAccessUnit.swift` | The Daylight Mac app's own picture parser, in `DaylightDesktop` |
| `HostKey.swift` | The key tables in the Daylight Mac app's `Keyboard.swift` and `PasteKey.swift` |
| `StandInHost.swift`, `LoopbackServer.swift` in the tests | The Daylight Mac app's `SunshineFixture.swift` and `LoopbackServer.swift` |
