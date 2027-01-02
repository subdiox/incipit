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

Try the sample comic on the sign-in screen without a server. To read your own
comics, [set up Incipit](../README.md#quick-start-with-docker-compose) in a
browser, then sign in with the same account and the server's root URL.
For a server running on your Mac, use `http://127.0.0.1:8080` in Simulator.

Tap a cover to read or press and hold for details, favorites, and shelves.
Reading progress syncs with the web reader.

## Development

The [Duo script](scripts/duo) creates and reuses an iPhone Duo simulator.
Install a compatible simulator runtime first.

```sh
./ios/scripts/duo reader   # Open the sample comic
./ios/scripts/duo test     # Run unit and UI tests (requires jq)
```

Use semantic IDs such as `book.read` and `reading.finished` in the
[string catalog](Incipit/Localizable.xcstrings). Reuse web IDs for the same
meaning. Run `npm --prefix web run test:i18n` to check both clients.

## Privacy and sample artwork

Read the [iOS privacy policy](PRIVACY.md) for details about local storage and server connections.

The offline sample and store screenshots feature [*Pepper&Carrot*](https://www.peppercarrot.com/en/about/index.html)
© David Revoy. The comic, translations and cover art are licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The MIT license covers the code.

The app pairs the original [2018](https://www.peppercarrot.com/0_sources/0ther/artworks/hi-res/2018-11-22_vertical-cover-book-three_by-David-Revoy.jpg)
and [2016](https://www.peppercarrot.com/0_sources/0ther/artworks/hi-res/2016-02-24_vertical-cover_remake_by-David-Revoy.jpg)
cover illustrations with selected story pages, all reproduced without image edits.

- [#26, Books Are Great](https://www.peppercarrot.com/en/webcomic/ep26_Books-Are-Great.html)
  (2018, pages 1–6). Craig Maloney helped with the script and proofread the English edition with CalimeroTeknik.
- [#1, The Potion of Flight](https://www.peppercarrot.com/en/webcomic/ep01_Potion-of-Flight.html)
  (2014, pages 1–3). Amireeti and Alex Gryson proofread the English edition.

The Japanese editions of [#26](https://www.peppercarrot.com/ja/webcomic/ep26_Books-Are-Great.html)
and [#1](https://www.peppercarrot.com/ja/webcomic/ep01_Potion-of-Flight.html)
were translated by guruguru with contributions from Hồ Nhựt Châu.
All other app languages use the English edition.
