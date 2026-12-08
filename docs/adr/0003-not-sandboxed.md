# 0003. Not sandboxed

- Status: Accepted
- Date: 2026-12-08

## Context

Converting writes the output next to its source file, and the list remembers arbitrary files across launches. Both fight the App Sandbox, which only reaches files the user picked and keeps that access through security-scoped bookmarks. The Mac App Store is the one place that requires the sandbox, and it is not a target.

## Decision

The app is not sandboxed (`ENABLE_APP_SANDBOX = NO`). It requests the hardened runtime with the `com.apple.security.device.audio-input` entitlement and is distributed outside the Mac App Store, signed with a Developer ID identity and notarised.

## Consequences

- The app can write wherever the user can, so "user files are sacred" is enforced by code and tests rather than by the operating system.
- It cannot go to the Mac App Store without rework.
- Xcode drops the hardened runtime for ad-hoc signed Debug builds ("Disabling hardened runtime with ad-hoc codesigning"), so `make app` does not show a problem that exists only under it, such as a missing entitlement. An ad-hoc Release build (`make release-build`, flags `adhoc,runtime`) and Developer ID builds keep it.
- Forcing the runtime onto an ad-hoc Debug build with `--options=runtime` breaks launch (library validation rejects the separately signed debug dylib) unless `ENABLE_DEBUG_DYLIB = NO`.
