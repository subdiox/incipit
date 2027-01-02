# Incipit for iOS

Incipit is a native book and comic reader for iPhone and iPad, built with SwiftUI and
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

Incipit includes no books. Select **Import from Files** to copy books from
your device or iCloud Drive. You can also open a supported file in Incipit
from another app. Local favorites and reading positions work offline.

- Open CBZ, ZIP, CBR, RAR, PDF and DRM-free EPUB files. EPUB uses Core Text
  for horizontal and Japanese vertical text, ruby and pagination. The reader
  follows the spine and places illustrations on separate pages. Custom CSS,
  scripted content and complex fixed layouts may render differently.
- Connect to SMB with a share URL such as `smb://nas.local/Books`, or enter
  a WebDAV directory URL. Opening a file saves a local copy.
- Browse comics and sync reading progress on Komga or Kavita.
- [Set up Incipit](../README.md#quick-start-with-docker-compose) to use
  Calibre, shelves, favorites and web reading history across devices.
  In Simulator use `http://127.0.0.1:8080` for a server on your Mac.

Tap the title at the top of the library to switch between saved servers and
local books. The selected library reopens on launch. To remove a connection,
select it and sign out from the switcher.

The app uses [libarchive-swift](https://github.com/kmworks/libarchive-swift)
and [SMBClient](https://github.com/kishikawakatsumi/SMBClient).
See [third-party licenses](Incipit/Licenses.txt).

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
