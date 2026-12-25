# Releasing Folio

Folio updates itself with [Sparkle](https://sparkle-project.org). It reads `appcast.xml` from the latest GitHub release, and installs a download only when its EdDSA signature matches the `SUPublicEDKey` in the app. A build without that key has no update feature: no menu item, no settings and no check.

## Once

1. Make the signing key. The private key goes to the login keychain, and the command prints the public one.

   ```sh
   .build/artifacts/sparkle/Sparkle/bin/generate_keys
   ```

2. Add the public key to `Resources/Info.plist` as `SUPublicEDKey`.
3. Keep a copy of the private key somewhere safe: `generate_keys -x <file>` writes it to a file. Without the key, installed copies cannot be updated any more.
4. Store the notarization login in the keychain.

   ```sh
   xcrun notarytool store-credentials folio
   ```

## Each release

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`. Sparkle compares `CFBundleVersion`.
2. Write the changes in `Docs/Releases/<version>.md`. The update window shows them.
3. Build, notarize and sign:

   ```sh
   FOLIO_IDENTITY="Developer ID Application: …" FOLIO_NOTARY=folio Scripts/release.sh
   ```

4. Open the app in `dist/updates/<version>/Folio.zip` on another Mac or user account, then run the `gh release create` command that the script prints. Both `Folio.zip` and `appcast.xml` must be in the release.

If SwiftPM stops without output while it downloads Sparkle, it is waiting for access to the login keychain. `swift package --disable-keychain resolve` downloads without it.
