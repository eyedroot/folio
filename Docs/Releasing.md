# Releasing Folio

Folio updates itself with [Sparkle](https://sparkle-project.org). It reads `appcast.xml` from the latest GitHub release, and installs a download only when its EdDSA signature matches the `SUPublicEDKey` in the app. A build without that key has no update feature: no menu item, no settings and no check.

## Once

1. Install a Developer ID Application certificate with its private key in the login keychain.
2. Make a team API key in App Store Connect, under Users and Access > Integrations, and store it for notarization. Apple offers the `.p8` file only once.

   ```sh
   xcrun notarytool store-credentials folio --key <AuthKey.p8> --key-id <key ID> --issuer <issuer ID>
   ```

3. Make the key that signs updates. The private key goes to the login keychain, and the command prints the public one.

   ```sh
   .build/artifacts/sparkle/Sparkle/bin/generate_keys
   ```

4. Add the public key to `Resources/Info.plist` as `SUPublicEDKey`.

Keep a copy of the three private keys in a safe place outside the repository. Without the update key, installed copies cannot be updated any more. On another Mac, import the certificate, repeat step 2, and import the update key with `generate_keys -f <file>`.

## Each release

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, and set `MCPServer.version` to the same version. Sparkle compares `CFBundleVersion`. `make smoke` fails when the two versions differ.
2. Write the changes in `Docs/Releases/<version>.md`. The update window shows them.
3. Build, notarize and sign:

   ```sh
   FOLIO_IDENTITY="Developer ID Application: …" FOLIO_NOTARY=folio Scripts/release.sh
   ```

4. Open the app in `dist/updates/<version>/Folio.zip` on another Mac or user account, then run the `gh release create` command that the script prints. Both `Folio.zip` and `appcast.xml` must be in the release.

If SwiftPM stops without output while it downloads Sparkle, it is waiting for access to the login keychain. `swift package --disable-keychain resolve` downloads without it.
