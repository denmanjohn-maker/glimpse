# glimpse
Search meets an image gallery sildeshow

Glimpse is a SwiftUI app for **iPad and macOS**. You type an image search term, it searches
**Google** or **Bing** for images, and plays the results as a full screen slideshow.

## Project layout

```
Package.swift                  Swift package for the platform independent core
Sources/GlimpseCore/           Search providers, models and slideshow state (no UI)
  ImageSearchProvider.swift    `ImageSearchProvider` protocol, errors, provider factory
  GoogleImageSearchProvider.swift  Google Custom Search JSON API (searchType=image)
  BingImageSearchProvider.swift    Bing Image Search v7 API
  HTTPClient.swift             Small HTTP abstraction (URLSession in the app, stubs in tests)
  Slideshow.swift              Slideshow state: next/previous/play/pause/looping
Tests/GlimpseCoreTests/        Unit tests (run on macOS and Linux)
App/project.yml                XcodeGen spec for the multiplatform (iPad + macOS) app
App/Glimpse/                   SwiftUI app: search grid, slideshow, settings
```

## Getting started

Requirements: Xcode 15 or later, iPadOS 17 / macOS 14 or later, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd App
xcodegen generate
open Glimpse.xcodeproj
```

Pick the **Glimpse** scheme and run on an iPad simulator or on **My Mac**. Set your
development team under *Signing & Capabilities* to run on a device.

## Search provider credentials

Enter credentials in the app's Settings (gear button on iPad, <kbd>⌘,</kbd> on macOS).
They are stored in the Keychain.

* **Google** – an API key for the
  [Custom Search JSON API](https://developers.google.com/custom-search/v1/overview) and
  the ID (`cx`) of a Programmable Search Engine with *Image search* enabled. The API
  returns at most 10 results per request and fewer than 100 per query; Glimpse pages through them.
* **Bing** – a Bing Search v7 subscription key (sent in the `Ocp-Apim-Subscription-Key`
  header). Microsoft retired the public Bing Search APIs in August 2025, so this provider
  only works with existing keys or a compatible endpoint
  (`BingImageSearchProvider(subscriptionKey:endpoint:)`).

New backends can be added by conforming to `ImageSearchProvider`.

Only HTTPS image URLs are used, so the app needs no App Transport Security exceptions.

## Using the slideshow

* Tap a thumbnail to start the slideshow at that image, or use the play toolbar button.
* Tap to show or hide controls; swipe or use ← / → to move; space plays or pauses; esc closes.
* Images that fail to load are skipped automatically.
* The time per image, number of results and safe search are configurable in Settings.

## Running the tests

```sh
swift test
```
