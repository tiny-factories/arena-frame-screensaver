# Are.na Frame Screensaver (macOS)

A native macOS screen saver (`.saver`) that pulls **image blocks** from an [Are.na](https://www.are.na) channel—similar in spirit to [Are.na Frame](https://www.are.na/editorial/introducing-are-na-frame-an-open-source-e-ink-display-for-channels), but for your Mac’s lock screen.

## Requirements

- macOS 13 (Ventura) or later  
- Xcode 15+ (for building)

## Build

From the repository root (shared scheme, predictable output via `SYMROOT`):

```bash
xcodebuild -project ArenaFrameScreensaver.xcodeproj -scheme ArenaFrameScreensaver -configuration Release SYMROOT="$(pwd)/build" ONLY_ACTIVE_ARCH=NO build
```

Release output (Xcode builds a **`.saver`** bundle, not a `.screensaver` file):

`build/Release/ArenaFrameScreensaver.saver`

Debug build:

```bash
xcodebuild -project ArenaFrameScreensaver.xcodeproj -scheme ArenaFrameScreensaver -configuration Debug SYMROOT="$(pwd)/build" build
```

Debug output: `build/Debug/ArenaFrameScreensaver.saver`

If you omit `SYMROOT`, Xcode places the product under its default `DerivedData` path.

## Install

Copy the `.saver` into your user Screen Savers folder:

```bash
cp -R build/Release/ArenaFrameScreensaver.saver ~/Library/Screen\ Savers/
```

Then open **System Settings → Screen Saver**, pick **ArenaFrameScreensaver**, and use **Options…** to configure.

## Options

- **Channel slug or URL** — Use the channel slug from the URL (`are.na/username/channel-slug` → enter `channel-slug`, or paste the full URL; the saver uses the last path segment, which matches the Are.na API).  
- **Access token** — Optional. Required for private or restricted content. Create a personal access token under [Are.na account settings](https://www.are.na/settings) (or an OAuth app). Stored in the **Keychain**, not in plain defaults.  
- **Seconds per image** — Dwell time before crossfading to the next image (preview in System Settings uses at most 4 seconds).  
- **Shuffle** — Randomize order each time the channel list is loaded.  
- **Show caption** — Block title overlaid at the bottom when available.  
- **Image quality** — Maps to Are.na CDN variants (small / medium / original).

Images are cached under `~/Library/Application Support/ArenaFrameScreensaver/Cache/` for faster repeats and limited offline use after the first download.

## API

The saver uses Are.na **HTTP API v3**: `GET https://api.are.na/v3/channels/{slug}/contents` with pagination. Reference: [Are.na Developers](https://www.are.na/developers) and `https://api.are.na/v3/openapi.json`.

## Gatekeeper and distribution

- **Personal use**: Ad-hoc–signed local builds are usually enough. If macOS blocks the saver, right-click the `.saver` in Finder and choose **Open**, or allow it under **Privacy & Security**.  
- **Sharing widely**: Use an Apple Developer **Developer ID** identity, sign the bundle, and **notarize** it so others can install without extra steps.

## GitHub Releases

Pushing a version tag builds a universal Release bundle in CI and attaches **`ArenaFrameScreensaver-macos.zip`** (contains `ArenaFrameScreensaver.saver`) to the GitHub release.

```bash
git tag v1.0.0
git push origin v1.0.0
```

Unzip the asset, then copy the `.saver` into `~/Library/Screen Savers/`.

## Project layout

- [`ArenaFrameScreensaver/ArenaFrameScreensaverView.swift`](ArenaFrameScreensaver/ArenaFrameScreensaverView.swift) — `ScreenSaverView` subclass, slideshow, crossfade.  
- [`ArenaFrameScreensaver/ArenaClient.swift`](ArenaFrameScreensaver/ArenaClient.swift) — V3 client and image URL selection.  
- [`ArenaFrameScreensaver/ImageCache.swift`](ArenaFrameScreensaver/ImageCache.swift) — Memory + disk image cache.  
- [`ArenaFrameScreensaver/AppSettings.swift`](ArenaFrameScreensaver/AppSettings.swift) — `ScreenSaverDefaults` keys.  
- [`ArenaFrameScreensaver/KeychainHelper.swift`](ArenaFrameScreensaver/KeychainHelper.swift) — Optional bearer token storage.  
- [`ArenaFrameScreensaver/ConfigureSheetController.swift`](ArenaFrameScreensaver/ConfigureSheetController.swift) — Options window.

## License

See [LICENSE](LICENSE) (MIT).
