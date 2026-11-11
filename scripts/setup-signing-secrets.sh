#!/usr/bin/env bash
# Store the signing and notarization secrets the Release workflow needs.
#
# Run once, on a Mac that has your "Developer ID Application" certificate
# installed and your App Store Connect API key (.p8) downloaded:
#
#   scripts/setup-signing-secrets.sh
#
# It exports the certificate to a temporary .p12, encodes it and the .p8,
# and stores all six secrets on the GitHub repository with the GitHub CLI.
# macOS will ask you to allow access to the certificate's private key.
# Nothing is committed, and the temporary files are deleted on exit.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/signing-common.sh
. scripts/signing-common.sh

[ "$(uname)" = Darwin ] || die "run this on the Mac that has the certificate"

tmp=$(mktemp -d)
cleanup() { rm -rf "$tmp"; }
trap cleanup EXIT

# 1. GitHub CLI, logged in, pointing at this repository.
if ! command -v gh >/dev/null; then
  note "Installing the GitHub CLI"
  command -v brew >/dev/null || die "Homebrew is needed to install gh: https://brew.sh"
  brew install gh
fi
if ! gh auth status >/dev/null 2>&1; then
  note "Signing in to GitHub (a browser window will open)"
  gh auth login --hostname github.com --git-protocol https --web
fi
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
note "Repository: $repo"

# 2. Certificate and API key.
find_developer_id_identity
resolve_asc_api_key

# 3. Export the certificate with its private key.
echo
echo "Exporting \"$IDENTITY_NAME\" from your login keychain."
echo "macOS will show one or more dialogs asking to allow access; enter your login"
echo "password and click Allow (or Always Allow) for each."
echo
p12_password=$(openssl rand -base64 24)
# `security export` cannot pick one identity: it writes every identity in the
# keychain. Those must not all end up in a GitHub secret, so the export goes
# into a throwaway keychain, everything except the selected Developer ID
# identity is deleted from it, and only what is left is exported again.
security export -k "$HOME/Library/Keychains/login.keychain-db" -t identities -f pkcs12 \
  -P "$p12_password" -o "$tmp/all.p12"

# Print the SHA-1 hash of each identity in a keychain, once.
identity_hashes() { # identity_hashes <keychain>
  security find-identity "$1" | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) .*/\1/p' | sort -u
}
# Create an unlocked throwaway keychain and import a .p12 into it.
import_into_temp_keychain() { # import_into_temp_keychain <keychain> <p12>
  local password
  password=$(openssl rand -hex 16)
  security create-keychain -p "$password" "$1"
  security set-keychain-settings "$1"
  security unlock-keychain -p "$password" "$1"
  security import "$2" -k "$1" -P "$p12_password" -A > /dev/null
}

filter_keychain="$tmp/filter.keychain-db"
import_into_temp_keychain "$filter_keychain" "$tmp/all.p12"
rm -f "$tmp/all.p12"
for hash in $(identity_hashes "$filter_keychain"); do
  [ "$hash" = "$IDENTITY_HASH" ] || security delete-identity -Z "$hash" "$filter_keychain" > /dev/null
done
security export -k "$filter_keychain" -t identities -f pkcs12 -P "$p12_password" -o "$tmp/cert.p12"
security delete-keychain "$filter_keychain"

# Verify the way the workflow will use it: import into a second throwaway
# keychain and check it holds the selected identity and nothing else. (The
# bundled openssl is LibreSSL and cannot read the PKCS#12 format that recent
# macOS versions export.)
verify_keychain="$tmp/verify.keychain-db"
import_into_temp_keychain "$verify_keychain" "$tmp/cert.p12"
exported=$(identity_hashes "$verify_keychain")
security find-identity -v -p codesigning "$verify_keychain"
security delete-keychain "$verify_keychain"
[ -n "$exported" ] || die "the exported .p12 contains no identity.
If macOS asked to allow access to the private key and you clicked Deny, run this
script again and click Allow."
[ "$exported" = "$IDENTITY_HASH" ] || die "the .p12 to upload should contain only
$IDENTITY_NAME ($IDENTITY_HASH)
but contains these identities:
$exported
Nothing was uploaded."
note "The .p12 contains only $IDENTITY_NAME"

# 4. Store the secrets.
note "Storing secrets on $repo"
gh secret set MACOS_CERTIFICATE_P12      --repo "$repo" --body "$(base64 -i "$tmp/cert.p12")"
gh secret set MACOS_CERTIFICATE_PASSWORD --repo "$repo" --body "$p12_password"
gh secret set APPLE_TEAM_ID              --repo "$repo" --body "$TEAM_ID"
gh secret set ASC_KEY_ID                 --repo "$repo" --body "$ASC_KEY_ID"
gh secret set ASC_ISSUER_ID              --repo "$repo" --body "$ASC_ISSUER_ID"
gh secret set ASC_API_KEY_P8             --repo "$repo" --body "$(base64 -i "$ASC_API_KEY_PATH")"

echo
gh secret list --repo "$repo"
echo
note "Done. The next tag you push (see RELEASING.md) will be signed and notarized."
note "For a notarized build on this Mac right now: scripts/build-notarized-app.sh --install"
