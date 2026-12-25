# Releasing Folio

Folio updates itself with [Sparkle](https://sparkle-project.org). It reads `appcast.xml` from the latest GitHub release, and installs a download only when its EdDSA signature matches the `SUPublicEDKey` in the app. A build without that key has no update feature: no menu item, no settings and no check.

## Once

Three keys are needed: a Developer ID Application certificate with its private key, an App Store Connect API key for notarization, and the key that signs updates. `Scripts/signing_keys.py` keeps them in one Bitwarden note named "Folio signing keys". It needs the [Bitwarden CLI](https://bitwarden.com/help/cli/).

1. Make a team API key in App Store Connect, under Users and Access > Integrations. Download the `.p8` file, which Apple offers only once, and copy the issuer ID.
2. Save the keys. The script offers to make the update key if this Mac has none.

   ```sh
   python3 Scripts/signing_keys.py save --api-key ~/Downloads/AuthKey_XXXX.p8 --issuer <issuer ID>
   ```

3. Store the notarization login on this Mac too, by running `restore` as below.
4. Add the public key, which `.build/artifacts/sparkle/Sparkle/bin/generate_keys -p` prints, to `Resources/Info.plist` as `SUPublicEDKey`. Without the private key, installed copies cannot be updated any more.

## On another Mac

Install Xcode and the Bitwarden CLI, run `bw login`, and then in a copy of this repository:

```sh
swift package --disable-keychain resolve
python3 Scripts/signing_keys.py restore
```

This puts the certificate and the update key in the login keychain and makes the notarization profile `folio`.

## Each release

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`. Sparkle compares `CFBundleVersion`.
2. Write the changes in `Docs/Releases/<version>.md`. The update window shows them.
3. Build, notarize and sign:

   ```sh
   FOLIO_IDENTITY="Developer ID Application: …" FOLIO_NOTARY=folio Scripts/release.sh
   ```

4. Open the app in `dist/updates/<version>/Folio.zip` on another Mac or user account, then run the `gh release create` command that the script prints. Both `Folio.zip` and `appcast.xml` must be in the release.

If SwiftPM stops without output while it downloads Sparkle, it is waiting for access to the login keychain. `swift package --disable-keychain resolve` downloads without it.
