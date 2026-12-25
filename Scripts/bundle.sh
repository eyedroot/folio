#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration=${1:-release}
case "$configuration" in
  release|debug) ;;
  *) echo "Usage: Scripts/bundle.sh [debug|release]" >&2; exit 2 ;;
esac
jobs=${FOLIO_JOBS:-2}
swift build -c "$configuration" -j "$jobs"
bin="$(swift build -c "$configuration" --show-bin-path)"
bundle="dist/$configuration/Folio.app"
contents="$bundle/Contents"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$contents/Resources"
cp Resources/Info.plist "$contents/Info.plist"
install -m 755 "$bin/Folio" "$contents/MacOS/Folio"
install -m 755 "$bin/folio-cli" "$contents/Helpers/folio"
picker="$contents/Helpers/FolioPicker.app"
mkdir -p "$picker/Contents/MacOS" "$picker/Contents/Resources"
install -m 755 "$bin/FolioPicker" "$picker/Contents/MacOS/FolioPicker"
cp Resources/Info.plist "$picker/Contents/Info.plist"
plutil -replace CFBundleExecutable -string FolioPicker "$picker/Contents/Info.plist"
plutil -replace CFBundleName -string FolioPicker "$picker/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string 'Folio File Selection' "$picker/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string app.eyedroot.Folio.Picker "$picker/Contents/Info.plist"
plutil -insert LSUIElement -bool YES "$picker/Contents/Info.plist"
# macOS offers a language for the app, and uses it for its own menus, only with a folder for it.
languages=Sources/FolioStrings/Languages
localize() {
  local resources=$1 code=$2 name=$3 folder="$1/$2.lproj"
  mkdir -p "$folder"
  text() {
    local line
    line=$(grep -F "\"$1\" = " "$languages/$code.strings" 2>/dev/null) || line="\"$1\" = \"$1\";"
    printf '%s\n' "${line#*\" = }"
  }
  {
    for key in NSDocumentsFolderUsageDescription NSDesktopFolderUsageDescription; do
      printf '"%s" = ' "$key"
      text "Folio reads and saves the Markdown notes in the vault you choose."
    done
    printf '"NSDownloadsFolderUsageDescription" = '
    text "Folio imports the notes and attachments you choose."
    if [ -n "$name" ]; then
      printf '"CFBundleDisplayName" = '
      text "$name"
    fi
  } > "$folder/InfoPlist.strings"
  plutil -lint -s "$folder/InfoPlist.strings"
}
for code in en $(basename -s .strings "$languages"/*.strings); do
  localize "$contents/Resources" "$code" ""
  localize "$picker/Contents/Resources" "$code" "Folio File Selection"
done
cp Resources/Folio-Mint.icns "$picker/Contents/Resources/"
codesign --force --sign - "$picker"
cp Resources/Folio-Mint.icns "$contents/Resources/"
ditto "$bin/Folio_FolioApp.bundle" "$contents/Resources/Folio_FolioApp.bundle"
ditto "$bin/Folio_FolioStrings.bundle" "$contents/Resources/Folio_FolioStrings.bundle"
rm -f "$contents/Resources/Folio.icns" "$contents/Resources/Folio-H.icns"
cat .build/checkouts/swift-markdown/{LICENSE,NOTICE}.txt .build/checkouts/swift-cmark/COPYING .build/checkouts/ZIPFoundation/LICENSE Sources/FolioApp/Mermaid/{LICENSE,THIRD_PARTY_NOTICES} > "$contents/Resources/ThirdPartyNotices.txt"
codesign --force --sign - --identifier app.eyedroot.Folio.cli "$contents/Helpers/folio"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
# Finder can keep using a previous icon when only files inside the bundle change.
touch "$bundle"
echo "$PWD/$bundle"
