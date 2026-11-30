# Submitting the iPad app to the App Store

This is the checklist for getting Glimpse for iPad through App Review. The app-side work
is already in the project:

* **Privacy manifest** `App/Glimpse/PrivacyInfo.xcprivacy`
* **Export compliance key** `ITSAppUsesNonExemptEncryption = NO`
* **SafeSearch** is Strict by default on iPad, with an 18+ confirmation to turn it Off
* **Onboarding screen** when no search key is set
* **Privacy Policy and Support links** under Settings → About
* **Legacy Google CSE provider** hidden on iPad
* **TestFlight upload workflow**

What follows is the part done in App Store Connect.

## 1. One-time setup

1. **Publish the website.** In GitHub, go to Settings → Pages → *Build and deployment*,
   choose *Deploy from a branch*, then **main** and **/docs**. After a minute these work:
   * <https://denmanjohn-maker.github.io/glimpse/>
   * <https://denmanjohn-maker.github.io/glimpse/privacy.html> (Privacy Policy URL)
   * <https://denmanjohn-maker.github.io/glimpse/support.html> (Support URL)
2. **Register the bundle ID.** At developer.apple.com go to Certificates, IDs & Profiles →
   Identifiers → `+` → App IDs → App. Use the explicit ID `com.jdenman.glimpse`. No
   capabilities are needed. (Automatic signing also registers it on the first upload.)
3. **Create the app record.** In App Store Connect go to Apps → `+` → New App and enter:
   * Platform **iOS**
   * Name **Glimpse** (if it's taken, try e.g. *Glimpse – Image Slideshow*)
   * Primary language English (U.S.)
   * Bundle ID `com.jdenman.glimpse`
   * SKU `glimpse-ipad`
   * Full access
4. **Set up the API key for uploads.** The **App Store (iPad)** workflow reuses the
   `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_API_KEY_P8` secrets. The key
   must have the **Admin** role, because cloud signing creates the distribution certificate
   and profile with it. See [RELEASING.md](RELEASING.md#ipad-testflight-and-the-app-store).

## 2. Upload a build

Push a version tag, or run **Actions → App Store (iPad) → Run workflow**. The build shows up
under TestFlight after Apple processes it, which usually takes 5–30 minutes. Install it on an
iPad with TestFlight and try it once before you submit.

To upload from a Mac instead, run `make xcode`. In Xcode, choose *Any iOS Device* →
Product → Archive → Distribute App → App Store Connect.

## 3. App information

| Field | Value |
| --- | --- |
| Subtitle | Image search slideshows |
| Category | Primary **Photo & Video** · Secondary **Entertainment** |
| Privacy Policy URL | `https://denmanjohn-maker.github.io/glimpse/privacy.html` |
| Support URL | `https://denmanjohn-maker.github.io/glimpse/support.html` |
| Marketing URL | `https://denmanjohn-maker.github.io/glimpse/` |
| Copyright | 2026 *your name* |
| Price | Free |
| Keywords | `image search,slideshow,photo,airplay,apple tv,wallpaper,pictures,gallery,bing,inspiration` |

**Promotional text:**
> Turn any image search into a full-screen slideshow, and send it to your Apple TV.

**Description:**
> Glimpse turns image search into a slideshow. Type a search term, and Glimpse fetches
> Google Images or Bing Images results and plays them full screen.
>
> • Up to 1,000 results per search
> • Fade, slide, zoom, blur and Ken Burns transitions, with adjustable timing, shuffle and loop
> • Show the slideshow on an Apple TV or external display while the controls stay on your iPad
> • Search history with pinned searches, plus an Incognito mode that records nothing
> • Save, copy and share images, or open the page they came from
> • No accounts, ads or analytics
>
> Glimpse gets its results from SerpApi. Create a SerpApi account (a free plan is
> available) and paste your API key in Settings. SafeSearch is set to Strict by default.

Don't use "Google" or "Bing" in the app name, subtitle or keywords. That's a trademark issue
under Guideline 5.2.1. The description may say which engines Glimpse searches.

## 4. Age rating

Answer the questionnaire as follows:

* **Unrestricted web access: Yes.** Results come from the open web. This is what sets the
  rating, and it makes the app **18+**.
* Everything else (violence, sexual content, gambling and the rest): **None**. The app
  itself contains none of it.
* Parental controls: No. Age assurance: No. User-generated content and messaging: No.
  Advertising: No.

## 5. App Privacy ("nutrition label")

This has to match `PrivacyInfo.xcprivacy`.

* **Data collection:** Yes, the app collects data.
* **Search History.** Purpose: App Functionality. Linked to the user: **Yes**. Used for
  tracking: **No**. Search terms go to SerpApi, a third-party partner, together with the
  user's own SerpApi API key, and SerpApi keeps searches in its archive for that account.
  Apple counts data a partner links to an account as linked, even though Glimpse has no
  accounts of its own.
* Nothing else is collected.

## 6. Screenshots

Use the 13-inch iPad size, **2064 × 2752** (portrait) or **2752 × 2064** (landscape). App
Store Connect scales those down for smaller iPads. Take 3 to 10 screenshots in the iPad Pro
13-inch simulator (⌘S saves one). For example:

1. A results grid for a scenic search (e.g. "northern lights")
2. The slideshow mid-transition
3. The slideshow controls with the transition picker open
4. The search history menu
5. Settings

Use harmless searches only: no people, brands or copyrighted artwork in focus.

## 7. Notes for App Review

The reviewer needs a working key, because without one the app can only show the onboarding
screen. Create a separate SerpApi key for the review, so you can revoke it afterwards, and
check it has searches left. Paste this into **App Review Information → Notes**:

> Glimpse is an image search slideshow app. Results come from SerpApi
> (serpapi.com), a search API that returns Google Images and Bing Images results. Users
> enter their own SerpApi API key; nothing is purchased in the app.
>
> To test, use this review key: <PASTE KEY>
> 1. Tap the gear button (top left) → SerpApi → API Key, paste the key, tap Done.
> 2. Search for e.g. "northern lights" and tap a thumbnail to start the slideshow.
> 3. Swipe to move between images; the top controls change timing and transition.
> 4. AirPlay: with Screen Mirroring to an Apple TV on, the slideshow appears on the TV
>    and the iPad keeps the controls.
>
> SafeSearch is Strict by default. Turning it Off (Settings → SafeSearch) requires
> confirming the user is 18 or older; the app is rated 18+ for unrestricted web access.
> The app has no accounts, so no sign-in or account deletion applies.

Leave *Sign-in required* unchecked.

## 8. Likely review questions and answers

* **3.1.1, "links to purchase outside the app".** The app links to SerpApi's key page, not
  to a pricing page. SerpApi is a third-party API account, like an email server or an AI
  API key. It doesn't unlock content or features in Glimpse. If the reviewer objects, remove
  the *Get a key* links (in `SettingsView.swift` and `SearchView.swift`) and keep only the
  explanatory text.
* **5.2.2, third-party content.** Glimpse shows search results the way a browser does. Each
  image links to its source page through *Open Source Page*. If asked, explain that the app
  uses SerpApi under its terms and doesn't host any images.
* **1.1 / 1.4, objectionable content.** Results are filtered by default (Strict), the app is
  rated 18+, and turning off filtering requires an age confirmation. If Apple still rejects
  it, the fallback is to remove *Off* from the iPad build by filtering `SafeSearch.allCases`
  in `SettingsView`.
* **2.1, completeness.** Make sure the review key works and has credits on the day you submit.
