# 0001. Native frameworks only

- Status: Accepted
- Date: 2026-12-08

## Context

Rokuon plays, records and converts audio. A bundled ffmpeg would widen the format list, but it brings licence duties (even an audio-only LGPL build), a larger app, native binaries to build, sign and notarise, and code nobody on the project wrote. macOS already decodes the common formats and, through AVFoundation, encodes WAV, AIFF, AAC, Apple Lossless and FLAC.

## Decision

The product depends on Apple frameworks only (SwiftUI, AVFoundation, Foundation and so on). There are no third-party Swift packages and no bundled binaries. The Poppins font files are resources under the SIL Open Font License 1.1, not code dependencies, and build and CI tools (XcodeGen, `swift format`, GitHub Actions) are not product dependencies. Adding a dependency needs a new ADR that supersedes this one.

## Consequences

- Formats are limited to what macOS decodes (no WMA, for example) and encodes (no MP3, Ogg or Opus export in v1). MP3 export is the first thing a bundled audio-only ffmpeg would add later, under its own ADR.
- There is nothing to update, audit or relicense, and notarisation stays simple.
- When the SDK makes something awkward, contributors write the small helper instead of reaching for a package.
