# Releasing Rokuon

A release is a zip of the app, signed with a Developer ID certificate and notarised by Apple, so that Gatekeeper opens it without a warning. Rokuon is not sandboxed and does not go through the Mac App Store ([ADR 0003](adr/0003-not-sandboxed.md), spec section 6). `scripts/release.sh` builds, signs, notarises and zips the app. You tag and publish the result yourself.

> **Not exercised yet.** Only the checks at the start of `scripts/release.sh` (the version, the tools, a clean tree and `Local.xcconfig`) and an ad-hoc Release build (`make release-build`) have been run. The signing, export, notarisation and stapling steps, and the Gatekeeper check after them, have never been run by anyone: they were written from Apple's documentation and the tools' help text, without a Developer ID certificate or notary credentials at hand. Expect to fix something on the first real release, read the output of every step instead of trusting the last line, and correct this page with what you learn.

## One-time setup

### 1. A Developer ID Application certificate

You need a paid Apple Developer Program membership. In Xcode, open Settings > Accounts, select your team, choose Manage Certificates, click **+** and add **Developer ID Application**. If your role cannot create one, the account holder has to. Check that it is in your login keychain:

```sh
security find-identity -v -p codesigning
```

One of the lines should name a `Developer ID Application` identity.

### 2. Signing settings

Copy the example and put your own team id in it. The example holds the placeholder `ABCDE12345`; your team id is shown under Membership details at developer.apple.com/account.

```sh
cp App/Config/Local.xcconfig.example App/Config/Local.xcconfig
```

The file must set these three lines (`Developer ID Application` needs `CODE_SIGN_STYLE = Manual`; see [Signing](../CONTRIBUTING.md#signing) in CONTRIBUTING.md):

```
DEVELOPMENT_TEAM = ABCDE12345
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Developer ID Application
```

`Local.xcconfig` is git-ignored. While it exists, every build uses it, including `make app`, so comment the three lines out (or switch to the development lines in the example) when you go back to everyday work. `scripts/release.sh` reads the last active assignment of each of the three settings and refuses to run unless they are `Manual`, `Developer ID Application` and a team id of ten capital letters and digits that is not the placeholder. It does not read conditional lines such as `CODE_SIGN_IDENTITY[sdk=macosx*] = ...`, which Xcode would apply on top of the plain ones, so keep those out of the file. `make release-build` ignores the file and signs ad-hoc.

### 3. Notary credentials

Create an app-specific password at account.apple.com (Sign-In and Security > App-Specific Passwords), then store a notarytool profile:

```sh
xcrun notarytool store-credentials rokuon-notary --apple-id you@example.com --team-id ABCDE12345
```

It asks for the app-specific password, checks the credentials with Apple and saves them in your login keychain under the name `rokuon-notary`, which is the profile the script submits with. To use another name, set `NOTARY_PROFILE` when you run the script. Never use your Apple ID password here.

## Making a release

1. Check out the commit you want to release. The working tree must be clean, or the script stops. Run `make lint && make build && make test && make app` first.
2. Run the script with the version, written as three numbers:

   ```sh
   scripts/release.sh 0.1.0
   ```

   `BUILD_NUMBER=2 scripts/release.sh 0.1.1` sets the build number (`CFBundleVersion`, default 1). It takes several minutes, most of them waiting for Apple. Each step prints a line that starts with `==>`, and a step that fails stops the script and is named in the message.
3. When it finishes, `dist/Rokuon-0.1.0.zip` exists and its SHA-256 is printed.
4. Try the zip on another Mac, or download it again from where you put it, unzip it and open the app. Gatekeeper should open it without a warning. Also check that recording still asks for microphone access and records, because a release runs with the hardened runtime, which needs the `audio-input` entitlement. The ad-hoc Release build from `make release-build` keeps the hardened runtime too, so you can try recording with it before the first real release.
5. Tag and publish. The script never does either:

   ```sh
   git tag -a v0.1.0 -m "Rokuon 0.1.0"
   git push origin v0.1.0
   ```

   Then create a release for the tag on GitHub, attach the zip and put its SHA-256 in the notes.

The version number goes to `xcodebuild` on the command line and is written to no file, so the checkout stays clean. When local builds should show the new number too, change `MARKETING_VERSION` in `App/project.yml`, run `make project` and commit the generated files with it.

## What the script does

1. Checks its arguments, that the tools exist, that the working tree is clean, and that `App/Config/Local.xcconfig` is set up for Developer ID. It also stops when `dist/Rokuon-<version>.zip` already exists, as a file, a folder or a link, even a link that points nowhere.
2. Archives the Release configuration for the "Any Mac" destination, so for both Intel and Apple silicon, with `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` set on the command line, into `build/release/Rokuon.xcarchive`. The build's derived data goes to `build/release/DerivedData`, so the shared `~/Library/Developer/Xcode/DerivedData` is left alone.
3. Exports the archive, signed with the Developer ID certificate, to `build/release/export/Rokuon.app`, using an `ExportOptions.plist` that it writes to `build/release/ExportOptions.plist`.
4. Zips the app with `ditto` and submits it with `xcrun notarytool submit --keychain-profile rokuon-notary --wait`. The script goes on only when the printed status is `Accepted` and `notarytool` exited with 0. Anything else stops it, and when Apple rejected the app it prints the command that shows why.
5. Staples the ticket to the app with `xcrun stapler staple` and validates it.
6. Checks the result with `spctl -a -vv` and `codesign --verify --deep --strict`.
7. Zips the stapled app to `build/release/Rokuon-<version>.zip`, moves it to `dist/Rokuon-<version>.zip` only if that name is still free, and prints its SHA-256. A zip already in `dist/` is never replaced, even one that appeared while the script was running.

`build/release/` is cleared at the start of every run. Both `build/` and `dist/` are git-ignored.

## If something fails

- **"conflicting provisioning settings".** `CODE_SIGN_STYLE` and `CODE_SIGN_IDENTITY` in `Local.xcconfig` do not go together. Use the pairing above.
- **No signing certificate "Developer ID Application" found.** The certificate is not in your login keychain, or it belongs to another team than `DEVELOPMENT_TEAM`. Check with `security find-identity -v -p codesigning`.
- **Apple did not accept the app.** Run the `xcrun notarytool log <submission id> --keychain-profile rokuon-notary` command the script prints. A binary that is not signed with the hardened runtime and a secure timestamp is the usual cause.
- **notarytool stopped before Apple gave a result.** Its own message, printed just above the script's, says why. The usual causes are a keychain profile that does not exist or was stored with the wrong password (repeat step 3 of the one-time setup, or set `NOTARY_PROFILE`) and no connection.
- **notarytool printed `Accepted` but exited with an error.** The script does not trust the word alone, so it stops before stapling. Read the message above the script's, then run the script again.
- **The zip already exists.** `dist/Rokuon-<version>.zip` is never replaced. Move the old file away or release another version. If the script says it could not put the zip there at the end, the finished, notarised zip is still at `build/release/Rokuon-<version>.zip`. Do not run the script again, because the next run clears `build/release/` and notarises from the start. Move away whatever now sits at `dist/Rokuon-<version>.zip`, then put the finished zip there yourself with `mv -n build/release/Rokuon-<version>.zip dist/` (`-n` replaces nothing).
- **The script stops at a check.** The message says what to do. Nothing was built yet.
