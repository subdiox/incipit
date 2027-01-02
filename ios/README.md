# Incipit for iOS

Incipit is a native CBZ reader for iPhone and iPad, built with SwiftUI and
UIKit. It switches between single pages and two-page spreads as you rotate
your device or unfold an iPhone Duo. Pinch to zoom across both pages.

## Build and run

Requires Xcode 27.1+ and iOS 26+. From the repository root, install XcodeGen
and generate the project.

```sh
brew install xcodegen
./ios/scripts/duo project
open ios/Incipit.xcodeproj
```

Select the **Incipit** scheme and run it on a simulator. For a physical device,
select your team under **Signing & Capabilities**.

Edit [project.yml](project.yml) to change build settings, then regenerate the
project. Keep generated Xcode projects and workspaces out of Git.
On Xcode Cloud, the [post-clone script](ci_scripts/ci_post_clone.sh) generates
the project automatically.

## Start reading

Incipit includes no books. To start reading, [set up Incipit](../README.md#quick-start-with-docker-compose) in a
browser, then sign in with the same account and the server's root URL.
For a server running on your Mac, use `http://127.0.0.1:8080` in Simulator.

Tap a cover to read or press and hold for details, favorites, and shelves.
Reading progress syncs with the web reader.

## Development

The [Duo script](scripts/duo) creates and reuses an iPhone Duo simulator.
Install a compatible simulator runtime first.

```sh
./ios/scripts/duo reader   # Preview gestures with numbered simulator test pages
./ios/scripts/duo test     # Run unit and UI tests (requires jq)
```

Use semantic IDs such as `book.read` and `reading.finished` in the
[string catalog](Incipit/Localizable.xcstrings). Reuse web IDs for the same
meaning. Run `npm --prefix web run test:i18n` to check both clients.

## Privacy

Read the [iOS privacy policy](PRIVACY.md) for details about local storage and server connections.
