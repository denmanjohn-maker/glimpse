# Glimpse

Search meets an image gallery slideshow.

Glimpse is a SwiftUI app for **macOS and iPad**. You type a search term, it fetches
**Google Images** or **Bing Images** results, and plays them as a full screen slideshow.

## Install (Mac)

1. Download `Glimpse-<version>.dmg` from the
   [latest release](https://github.com/denmanjohn-maker/glimpse/releases/latest).
2. Open it and drag **Glimpse** to **Applications**.
3. Open Glimpse, press <kbd>⌘,</kbd> and paste your SerpApi key (below).

Requires macOS 14 or later. Releases are universal (Apple silicon and Intel). If a release
says it is not notarized, macOS will ask for confirmation the first time: System Settings →
Privacy & Security → Open Anyway.

## Search key

Glimpse gets its results from [SerpApi](https://serpapi.com), which returns the real Google
Images and Bing Images result pages as JSON. One key covers both engines.

1. Create an account at serpapi.com and copy the key from
   [serpapi.com/manage-api-key](https://serpapi.com/manage-api-key).
2. Paste it in Settings (gear button on iPad, <kbd>⌘,</kbd> on macOS). It is stored in the Keychain.

A search costs one SerpApi credit per page of results: one per ~100 Google images and
one per ~150 Bing images. The result count defaults to 100 and can be raised to 1,000 in
Settings (about 10 credits for Google, 7 for Bing). The legacy Google CSE provider is
capped at 100 results by Google. Switching the engine re-runs the search.

Why not the search engines' own APIs? Microsoft retired the Bing Search APIs in August 2025,
and Google has closed the Custom Search JSON API to new customers and switches it off on
January 1, 2027. If you still have a Custom Search key, the **Google CSE (legacy)** provider
keeps working until then.

## SafeSearch

Settings → **SafeSearch** is passed straight to the search engine:

| Setting | Google Images | Bing Images |
| --- | --- | --- |
| **Off** (default) | `safe=off` | `safeSearch=off` |
| Moderate | `safe=active` | `safeSearch=moderate` |
| Strict | `safe=active` | `safeSearch=strict` |

With **Off**, nothing is filtered and results can include adult images. Glimpse adds no
filtering of its own. An engine can still apply filtering it enforces for your country or
network regardless of this setting.

## Search history and Incognito

* The chevron at the right of the search box lists past searches, newest first, with the
  engine each one ran on. Picking one runs it again on that engine.
* Pinned searches stay at the top and are never dropped. Pin, unpin or remove entries from
  the same menu; **Clear History…** keeps pinned searches unless you choose to clear all.
* Only searches that found images are remembered. Settings → **History** sets how many
  (default 50, up to 200). On the Mac the **History** menu lists them too, and
  <kbd>⌘F</kbd> jumps to the search box.
* **Incognito** (chevron menu, Settings, or <kbd>⇧⌘N</kbd> on the Mac) stops recording and
  hides the history. It stays on, also after a relaunch, until you turn it off. Glimpse's
  slideshow images are only ever cached in memory; thumbnails and search responses cached by
  the system are deleted when Incognito is turned off (or at launch if it was left on). The
  search engine and SerpApi still receive the search.

## Saving and sharing images

Right-click (or long-press on iPad) a thumbnail, or use the **…** button in the slideshow:
**Save Image…** downloads the full-size original, **Copy Image**, **Copy Image Address**,
**Share…**, and **Open Source Page**.

## Using the slideshow

* Click a thumbnail to start the slideshow at that image, or use the play toolbar button.
* On the Mac the slideshow takes the window full screen and restores it when you close.
* ← / → or swipe to move, ↑ / ↓ change the seconds per image, space plays or pauses, esc closes.
* The controls at the top set the seconds per image and the transition (None, Fade, Slide,
  Zoom, Blur, Ken Burns, Random) while the slideshow plays. Both are also in Settings.
* Controls fade out while playing; move the pointer or tap to bring them back. They include
  shuffle and a button that opens the page the image came from.
* The next image is downloaded ahead of time, and a slide's timer starts when its image is
  on screen. Images that fail to load are skipped.
* Seconds per image, shuffle, loop and the number of results are in Settings.

On the Mac, the **Slideshow** menu in the menu bar has the same controls: Transition,
Seconds per Image (<kbd>⌘]</kbd> longer, <kbd>⌘[</kbd> shorter), Shuffle, Loop and
Show on Second Display. They work before and during a slideshow.

## AirPlay and second displays

Glimpse shows the slideshow full screen, without controls, on a second display while you
keep the controls on your Mac or iPad. An AirPlay destination counts as a display once
Screen Mirroring is on; Apple offers apps no way to start AirPlay for still images themselves.

* **Mac:** Control Center → Screen Mirroring → choose the Apple TV or AirPlay display (set it
  to *Use As Separate Display* to keep your Mac's own screen free). In the slideshow, click
  the AirPlay button and pick that display. A wired monitor or projector works the same way.
  Glimpse reuses the display for the next slideshow until you choose *Stop Showing*.
* **iPad:** Control Center → Screen Mirroring → choose the destination. Glimpse takes over
  that screen automatically whenever it is the app in front.

## Building from source

Requirements: Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```sh
make xcode   # generate App/Glimpse.xcodeproj and open it
make app     # or: build an ad-hoc signed Mac app into build/
make test    # unit tests for the core package
```

In Xcode pick the **Glimpse** scheme and run on **My Mac** or an iPad simulator. To run on
an iPad, set your development team under *Signing & Capabilities*. The iPad app is not part
of the GitHub releases.

Releases are cut by pushing a version tag; see [RELEASING.md](RELEASING.md).

## Project layout

```
Package.swift                  Swift package for the platform independent core
Sources/GlimpseCore/           Search providers, models and slideshow state (no UI)
  ImageSearchProvider.swift      protocol, errors, SafeSearch, provider factory
  SerpApiImageSearchProvider.swift  Google Images / Bing Images through SerpApi
  GoogleImageSearchProvider.swift   Google Custom Search JSON API (legacy)
  HTTPClient.swift               small HTTP abstraction (URLSession in the app, stubs in tests)
  Slideshow.swift                slideshow state: next/previous/play/pause/loop/shuffle
  SearchHistory.swift            recent/pinned searches: dedupe, limit, pin, clear
Tests/GlimpseCoreTests/        Unit tests
App/project.yml                XcodeGen spec for the multiplatform (macOS + iPad) app
App/Glimpse/                   SwiftUI app: search grid, slideshow, settings
scripts/                       signing, notarization and version helpers
.github/workflows/             CI and the tag-driven Mac release
```

New backends can be added by conforming to `ImageSearchProvider`. Only HTTPS image URLs are
used, so the app needs no App Transport Security exceptions.
