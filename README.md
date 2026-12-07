# CallBar

A native macOS menu bar app: enter or paste a number and hand a regular call to the system calling app through iPhone.

## MVP

- Phone icon in the menu bar and a compact popover.
- Enter a number without adding it to Contacts; paste normally with ⌘V.
- Remove spaces, parentheses, and hyphens while preserving a leading plus sign and zeros.
- Call through iPhone button, Enter to start, and Esc to close.
- Setup instructions for iPhone calls and clear input errors.

CallBar sends the number to the phone link handler registered with macOS. macOS handles the call, confirmation, and connection to iPhone. Successful delivery of a number does not mean the other person answered.

## Requirements

- macOS 13 or later.
- For development and packaging: Xcode 15+ with Swift 5.9+.
- For regular calls: iPhone with Calls on Other Devices configured. Confirm it works in a system app before testing CallBar.

## Build and run

~~~sh
git clone https://github.com/Andriikym/callbar.git
cd callbar
swift test --parallel
./scripts/build-app.sh
open "dist/$(uname -m)/CallBar.app"
~~~

You can open Package.swift in Xcode. To run the menu bar app, use the built CallBar.app bundle. The script applies a local ad hoc signature; public distribution with Developer ID and notarization is a separate step.

GitHub Actions runs the Swift tests on Apple Silicon. Pushes to `main` and manual workflow runs also build, verify, and upload separate Apple Silicon and Intel ZIPs. To build for a specific architecture locally, pass `arm64` or `x86_64` to `./scripts/build-app.sh`. On Linux, only the independent CallBarCore module and its tests are available.

## Try the packaged MVP

The actual UI and a call through iPhone still need hands-on acceptance.

1. Open a successful run of the [CI workflow](https://github.com/Andriikym/callbar/actions/workflows/ci.yml) that was started manually or triggered by a push to `main`.
2. Download the `CallBar-macOS-arm64` artifact for Apple Silicon or `CallBar-macOS-x86_64` for Intel. GitHub may require you to sign in.
3. Extract the downloaded artifact, then extract the enclosed ZIP.
4. Open CallBar.app and use the phone icon in the menu bar.

The archive contains a development build with an ad hoc signature, not a notarized distribution build. If macOS blocks it, use the source-build instructions above or review the app in System Settings → Privacy & Security. CI artifacts are retained for 14 days; build from source or rerun the workflow after they expire.

## Documentation

- [Implementation plan and future releases](docs/implementation-plan.md)
- [Architecture and technical decisions](docs/architecture.md)
- [Pull request checks and Codex review setup](docs/pull-request-checks.md)
- [Manual testing on a real Mac and iPhone](docs/manual-testing.md)
- [Verified build and current checkpoint](docs/verification.md)

## Reorder Favorites

In Favorites, hover a row and drag its grip. The row follows the pointer and an insertion line shows where it will land. CallBar remembers the order across restarts. New favorites appear at the top.

## Privacy

The packaged app uses App Sandbox. It stores Favorites (names, numbers, and their display order) and up to 100 recent call attempts in `~/Library/Containers/com.andriikym.callbar/Data/Library/Application Support/CallBar/`. Each attempt records the dialed number, request time, and the result of handing the number to the calling app. Failed handoffs are included. You can remove individual attempts or choose **Clear Recents**. These controls affect only CallBar’s history.

The Dialer draft stays in memory. CallBar sends no analytics, keeps numbers out of diagnostic logs, and requests no access to Contacts or the microphone. It reads the clipboard only when you paste.

Favorites and Recents use separate versioned JSON files. CallBar preserves an unreadable or unsupported file and shows a recovery message for that list. See the [on-disk format](docs/storage-format.md) for compatibility details.
