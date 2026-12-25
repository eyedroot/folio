#!/bin/bash
# Builds a signed and notarized Folio.zip and the appcast that Sparkle reads. Publishes nothing.
#
# FOLIO_IDENTITY  Developer ID Application identity in the keychain
# FOLIO_NOTARY    profile made with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."
: "${FOLIO_IDENTITY:?Set FOLIO_IDENTITY to a Developer ID Application identity}"
: "${FOLIO_NOTARY:?Set FOLIO_NOTARY to a notarytool profile}"
plist=Resources/Info.plist
plutil -extract SUPublicEDKey raw "$plist" > /dev/null || {
  echo "Info.plist has no SUPublicEDKey. See Docs/Releasing.md." >&2
  exit 1
}
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
notes="Docs/Releases/$version.md"
[ -f "$notes" ] || { echo "Write the release notes in $notes first." >&2; exit 1; }

Scripts/bundle.sh release
app=dist/release/Folio.app
out="dist/updates/$version"
rm -rf "$out"
mkdir -p "$out"
ditto -c -k --keepParent "$app" "$out/Folio.zip"
xcrun notarytool submit "$out/Folio.zip" --keychain-profile "$FOLIO_NOTARY" --wait
xcrun stapler staple "$app"
rm "$out/Folio.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$out/Folio.zip"
spctl --assess --type execute --verbose "$app"
cp "$notes" "$out/Folio.md"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --embed-release-notes \
  --download-url-prefix "https://github.com/eyedroot/folio/releases/download/v$version/" "$out"
echo
echo "Check $out, then publish it with:"
echo "gh release create v$version $out/Folio.zip $out/appcast.xml --title 'Folio $version' --notes-file $notes"
