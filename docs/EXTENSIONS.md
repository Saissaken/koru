# Supported extensions

Koru runs Chrome extensions with WebKit's extension engine ([features/extensions.md](features/extensions.md)).
Most Manifest V2 and V3 extensions work. The ones below are checked on every Mac build: CI installs
each from the Chrome Web Store, checks its signature, starts it and flags the run with a warning if one doesn't run
(`-ExtensionCheck YES`, list in `Packages/BrowserCore/Sources/BrowserCore/SupportedExtensions.swift`).

| Extension | Chrome Web Store id | Notes |
|---|---|---|
| [uBlock Origin Lite](https://chromewebstore.google.com/detail/ddkjiahejlhfcafbddmgiahcphecmpfh) | `ddkjiahejlhfcafbddmgiahcphecmpfh` | – |
| [Dark Reader](https://chromewebstore.google.com/detail/eimadpbcbfnmbkopoojfekhnkhdbieeh) | `eimadpbcbfnmbkopoojfekhnkhdbieeh` | – |
| [1Password](https://chromewebstore.google.com/detail/aeblfdkhhhdcdjpifhhbdiojplfjncoa) | `aeblfdkhhhdcdjpifhhbdiojplfjncoa` | Unlocking with the 1Password app (native messaging) isn't supported yet; sign in in the extension. |
| [Bitwarden](https://chromewebstore.google.com/detail/nngceckbapebfimnlniiiahkandclblb) | `nngceckbapebfimnlniiiahkandclblb` | – |
| [Grammarly](https://chromewebstore.google.com/detail/kbfnbcaeplbcioakkpcpgfkobkghlhen) | `kbfnbcaeplbcioakkpcpgfkobkghlhen` | – |
| [React Developer Tools](https://chromewebstore.google.com/detail/fmkadmapgofadopljbjfkapdkoienihi) | `fmkadmapgofadopljbjfkapdkoienihi` | Its DevTools panels need Web Inspector panels, which WebKit doesn't offer extensions. |
| [Vimium](https://chromewebstore.google.com/detail/dbepggeogbaibhgnhhndojpepiihcmeb) | `dbepggeogbaibhgnhhndojpepiihcmeb` | – |
| [Raindrop.io](https://chromewebstore.google.com/detail/ldgfbffkinooeloadekpmfoklnobpien) | `ldgfbffkinooeloadekpmfoklnobpien` | – |
| [Google Translate](https://chromewebstore.google.com/detail/aapbdbdomjkkjkaonfhkkikfgjllcleb) | `aapbdbdomjkkjkaonfhkkikfgjllcleb` | – |

## What doesn't work yet

- Unlocking a password manager with its Mac app (native messaging): WebKit sends an extension's
  native messages to Koru, not to the password manager's helper, and the sandbox doesn't let
  Koru start that helper ([why](features/extensions.md)).
- DevTools panels (`devtools_page`).

To add an extension to the list, add it to `SupportedExtensions.tested` and to this table in the same PR.
