## Signing with a Developer ID

Koru can be signed with an Apple Developer ID and notarized, so macOS opens a download without
"Open Anyway" and Apple can grant what it only gives to known developers, such as passkeys.
**Today it's off**: releases are signed ad hoc, exactly as before, until
`security/developer-id.txt` says `on`.

### How a release is signed when it's on

1. The macOS build makes the ad-hoc `Koru.zip` and `Koru.dmg`, with no secret, as today.
2. `developer-id.yml` signs that app inside out with the Developer ID, sends it to Apple, staples
   Apple's ticket, and puts the signed app in the disk image, which is notarized too. This job
   runs only `scripts/developer-id/` and Apple's tools, nothing from the build.
3. `sign.yml` makes the update signature of the result, and it's published.

If Apple refuses the zip or doesn't answer, nothing is published: a release never falls back to
ad hoc. A disk image that fails leaves the release with the zip alone. Every binary carries the
same team, so `disable-library-validation` goes away.

### People who already have Koru

Sparkle trusts an update for its EdDSA signature, which doesn't change, so the ad-hoc Koru people
have can install the first signed one. `developer-id-rehearsal.yml` proves it on each change to
these scripts, with a throwaway certificate: the published Koru updates itself to the signed
build, opens, keeps its tabs and writes in the same storage, and going back to the ad-hoc build
works too. The trial run repeats the move with the real certificate.

macOS may ask once more for camera, microphone, location or a saved proxy password: it ties those
to the signature. From then on the signature stays the same across updates.

### Turning it on

1. The account's holder runs `scripts/developer-id/setup.sh` on their Mac. It makes the
   certificate's key there and packs everything into one secret, `DEVELOPER_ID_KEYS`, for the
   `release` environment.
2. Run the "Developer ID" workflow by hand on main. It signs and notarizes the newest build,
   checks Gatekeeper and the move from ad hoc, and publishes nothing.
3. One pull request sets `security/developer-id.txt` to `on`. With the first signed stable build,
   a second one removes the cask's quarantine step and the "Open Anyway" steps from the website.

The certificate lasts five years; the membership has to be active to notarize.

### Passkeys

They need `com.apple.developer.web-browser.public-key-credential`, which Apple grants by request
to the account's holder. Once granted:

1. Make a Developer ID provisioning profile for `com.saissaken.koru` with it, and run
   `setup.sh PROFILE` to add it to the secret.
2. Add the entitlement, with its reason, to `security/entitlements.txt`.

`sign.sh` asks for the entitlement only when the profile grants it, since macOS refuses to open an
app that claims one it doesn't have. The app reads its own signature: with the entitlement, the
script that tells sites there are no passkeys and the notice both turn off (`passkeysWork`).
Signing in to a real site with one still has to be checked on a Mac.
