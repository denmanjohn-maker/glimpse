# Releasing

1. Pick the version, e.g. `0.2.0`, and set it in `App/project.yml` → `MARKETING_VERSION` (also bump `CURRENT_PROJECT_VERSION`).
2. Check: `scripts/check-version.sh`
3. Merge to `main` once CI is green.
4. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`

The **Release** workflow then runs the tests, builds a universal (arm64 + x86_64) Mac app, and publishes a GitHub release with:

- `Glimpse-<version>.dmg` (open it, drag Glimpse to Applications)
- `Glimpse-<version>.zip`
- `SHA256SUMS`

Release notes are auto-generated from merged PRs. Tags with a suffix (`v0.2.0-rc1`) are marked pre-release; the suffix is not part of the app version, so `v0.2.0-rc1` and `v0.2.0` both need `MARKETING_VERSION: "0.2.0"`. The workflow fails early if the tag's version doesn't match `MARKETING_VERSION`.

The iPad app is not part of the GitHub release. The same tag also starts the **App Store (iPad)** workflow, which uploads the iPad build to TestFlight (see below).

## Signing and notarization

When the secrets below are set, the Release workflow signs the app and the disk image with a Developer ID certificate, submits both to Apple's notary service, and staples the tickets, so downloads open without Gatekeeper warnings. Without them it falls back to ad-hoc signing, and the release notes say so.

These are the same six secrets MacDiskSleuth uses, with the same values. GitHub secrets belong to one repository and cannot be read back or copied between repositories, so they have to be stored on this repository once.

**Fastest path:** on a Mac that has the certificate installed and the `.p8` key downloaded, run `scripts/setup-signing-secrets.sh` from a checkout of this repository. It exports the certificate, encodes both files and stores all six secrets with the GitHub CLI. To get a notarized build on that Mac right away, run `scripts/build-notarized-app.sh --install`.

To set them by hand instead, add these under **Settings → Secrets and variables → Actions** on the repository:

| Secret | Value |
| --- | --- |
| `MACOS_CERTIFICATE_P12` | base64 of your **Developer ID Application** certificate exported as `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | the password you chose when exporting the `.p12` |
| `APPLE_TEAM_ID` | your 10-character Team ID |
| `ASC_KEY_ID` | App Store Connect API key ID |
| `ASC_ISSUER_ID` | App Store Connect issuer ID |
| `ASC_API_KEY_P8` | base64 of the `AuthKey_<KEY_ID>.p8` file |

How to get them:

1. **Certificate.** In Keychain Access, find `Developer ID Application: <name> (<TEAMID>)` under *My Certificates*, right-click → *Export*, choose `.p12`, and set a password. Then `base64 -i cert.p12 | pbcopy` and paste.
2. **API key.** In App Store Connect go to *Users and Access → Integrations → Team Keys*, generate a key with the *Developer* role, and download the `.p8` (it can be downloaded only once). Note the Key ID and the Issuer ID shown on that page. Then `base64 -i AuthKey_<KEY_ID>.p8 | pbcopy` and paste.

Never commit the `.p12` or `.p8`. Only the workflow's temporary keychain sees them, and it is deleted at the end of the job.

## iPad: TestFlight and the App Store

The **App Store (iPad)** workflow (`.github/workflows/appstore.yml`) archives the iPad app and uploads it to App Store Connect. It runs on every version tag, and on demand from **Actions → App Store (iPad) → Run workflow**. It uses the same `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_API_KEY_P8` secrets as the Mac release. If they are missing, it skips the upload and says so.

* **Xcode 26.** App Store Connect only accepts builds made with Xcode 26 or later, so the workflow selects the newest Xcode 26 on the `macos-15` runner.
* **The key needs the Admin role.** Xcode's cloud signing uses the API key to create the Apple Distribution certificate and the App Store provisioning profile. A *Developer* role key can notarize the Mac app, but it can't do this. Either change the key's role, or generate a second key with *Admin* and store that in the `ASC_*` secrets. The Admin key notarizes too.
* **The app record must exist first.** See [APPSTORE.md](APPSTORE.md).
* **Build numbers.** The build number is `CURRENT_PROJECT_VERSION.<run number>.<attempt>` (e.g. `5.12.1`), so neither a new run nor a re-run of the same one clashes with a build App Store Connect has already seen. Bump `MARKETING_VERSION` for each App Store release.

Submitting a build for review is done by hand in App Store Connect. Everything you need is in [APPSTORE.md](APPSTORE.md).
