# GameStream

The client for computers running Sunshine or another GameStream host
(`docs/design.md`, D6 and D7). It has no UI, and the app reaches it through
the same services as a Daylight Mac's own connection.

It isn't in the app yet. Ready so far: the library, and reading what a
host says about itself, which tells a Daylight Mac from another host.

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
