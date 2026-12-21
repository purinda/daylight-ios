# Daylight for iPhone and iPad

A client-only Daylight app. It opens the desktop of a Mac you have paired
with, over the public internet, using the same direct connection as the
Daylight Mac client: a signed wake request through your account's
directory, a UDP rendezvous, then an encrypted QUIC link straight to the
Mac. The coordinator never carries the desktop, input, clipboard or files.

The app does not host. A Mac running Daylight with hosting turned on is
the only thing it connects to.

## Status

Design, awaiting approval. No app code is written until the screens are
agreed.

- [docs/design.md](docs/design.md): decisions, assumptions, journeys,
  architecture, changes needed elsewhere, risks and milestones.
- Screens and clickable prototype (private to Purinda until shared):
  https://claude.ai/artifact/WA5Gm4P4ztwvLMxs8rWMee
- The protocol and media code lives in the sibling repository
  `daylight-kit`, referenced as a local package until both are on GitHub.

## How it relates to the Mac app

- Pairing happens once, with the iPhone or iPad on the same network as the
  Mac. The Mac's owner approves it there, and the Mac's per-device
  permissions apply to every later connection.
- Signing in with Apple lists the Macs on your account that are hosting.
  A listing grants no access: the pairing keys prove each side's identity.
- Connections then work from anywhere, as long as both networks allow UDP.
