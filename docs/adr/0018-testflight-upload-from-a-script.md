# 0018. TestFlight builds are archived and uploaded by a local script

- **Status**: Accepted
- **Date**: 2026-12-29

## Context

Up to 0.3.0 every build was archived and uploaded by hand in the Xcode Organizer, because an upload from the terminal had
failed on 2026-10-12 with "No Accounts". The owner's kv4p HT app has been uploading from the terminal since November; the
account error it hit first came from Xcode settings that were a link into an old backup. With that repaired, a signed export
of the 0.3.0 archive also worked here (2026-12-29), without an API key.

## Decision

- `Scripts/release-testflight.sh` archives the pushed `main`, checks that the iPhone app, the Watch app and the complication
  carry the same version, build number and commit, asks, uploads with `xcodebuild -exportArchive`, asks again and then
  pushes the tag and creates the GitHub Release.
- **Signing uses the Apple account signed in to Xcode.** No App Store Connect API key: a team key reaches every app of the
  account and would have to be stored and protected on the Mac.
- **"What to Test" and the tester groups stay manual** in App Store Connect; they would need the API key. The script writes the
  text to a file for pasting.
- **The version commit and the tests stay separate steps** before the script. It only reminds of the tests.
- Not fastlane (a Ruby toolchain, see ADR 0011) and not CI (the signing account would have to leave this Mac).

## Consequences

- A release needs one command and two confirmations; the archive still shows up in the Organizer, with its symbols.
- Without a terminal, `CONFIRM_UPLOAD` and `CONFIRM_PUBLISH` must name the exact version and build. A coding agent sets them only
  after the owner has approved that upload or that release.
- When the Xcode login expires, the upload fails; sign in again under Xcode › Settings › Accounts.
- The upload itself is first used for the next build. Until then only the signed export is proven here; the Organizer remains
  the fallback.
