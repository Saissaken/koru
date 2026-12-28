## Chrome extensions

- Optional feature, on by default (Settings › Features, `features.toggle extensions`). Needs
  macOS 15.4, which is what Koru needs anyway. WebKit runs them (`WKWebExtensionController`),
  Manifest V2 and V3.
- **Install** (`extensions.install`): a Chrome Web Store link or id, or a folder, a .zip or a
  .crx. Folders and zips aren't signed, so they need **extension developer mode**
  (`extensions.developerMode`, a switch in Settings › Extensions), off by default. In ⌘T, **Install Extension…** on a Web Store page installs that extension; elsewhere it
  opens a file picker. On a Web Store extension page, an **Add to Koru** button next to "Add to
  Chrome" runs the same install for that page's extension (a script in the feature's own script
  world, so the page can't see it or click it for you). Settings › Extensions has a field for a Web Store link, **Install from
  File…** and **Open Chrome Web Store**.
- Before an extension is added, Koru asks, saying which sites it can read and change, what
  else it uses and what it may ask for later. What it asked for is granted then. Optional
  permissions and sites wait: when the extension asks, Koru asks you on the window, and only
  what its manifest declared can be allowed. What you allow is remembered for that profile, so
  you aren't asked again after a restart, until the extension gives it back or is removed. Nobody is asked in a profile that isn't on screen
  (like the agents' one), so it's refused there.
- **Site access** (`extensions.siteAccess`, a menu under each extension in Settings), as in
  Chrome: **on all sites** it asks for (the default), **on click** (no site until you use it on
  a page, from ⌘T or its shortcut; then that site for an hour), or **on specific sites** you
  list (and their subdomains), where it asks for them. Changing it reloads the extension.
  Kept in `Preferences.json`.
- An extension installed from one place can't be replaced by a package from another with the
  same id (a zip with a copied `key`): remove it first.
- Extensions may open or load only web pages, `about:blank` and their own pages, not `file:`
  or `data:` addresses.
- Packages are checked like Chrome does: a .crx must be signed by its developer's key, and one
  from the Web Store also by the store's key, and its id must be the one asked for. Zips are
  read by Koru itself and refused if a name could escape the folder, or holds a link. A folder
  holding a symbolic link is refused too: the extension could serve what the link points to,
  outside its folder, as its own file.
- While no extension is on, pages run without an extension controller, so they load as fast as
  before. A web view takes the controller only when it's made, so installing or turning on an
  extension makes the open pages of the profile on screen again (like a reload, keeping their Back
  list), which starts the extension at once. Pages holding typed text or playing media, and
  agents' pages, are left alone: they get it once they sleep and wake, or are reopened.
- Installed once, for every profile. Each profile has its own controller, so an extension's
  storage, sign-ins and data stay in that profile. Removing it deletes its data in every profile.
- **Use** (`extensions.use`): ⌘T, type the extension's name, and its popup opens at the top of
  the page, as from Chrome's toolbar button. No permanent toolbar buttons.
- **Shortcuts** (`extensions.command`): the keyboard shortcuts in an extension's manifest
  (`commands`) work in the window, after Koru's own shortcuts: a key Koru already uses stays
  Koru's, and so do typing, the keys of Koru's menus and the ones every Mac app keeps for ⌘
  (⌘C, ⌘V, ⌘Q, ⌘W, ⌘Z…). Such a command runs only from ⌘T. In ⌘T each command is listed as
  "Extension: what it does (shortcut)"; Settings › Extensions and `extensions.list` show them.
- **Right-click menu**: items an extension adds to a page's menu (`chrome.contextMenus`) are
  added by WebKit, on sites the extension may read or with `activeTab`.
- **Turn on or off** (`extensions.toggle`), **Remove** (`extensions.remove`) and **Extension
  Settings** (`extensions.options`, its own settings page in a new tab), from ⌘T or Settings.
- Agents can list extensions (`extensions.list`) but not install, use or remove them.
- Extensions see the profile's tabs: they can open, select, reload and close them, and
  `chrome.tabs` events follow the sidebar.
- Files live in the app's folder under `Features/extensions/Packages/<id>/`, the list in
  `Features/extensions/Extensions.json`. Installing the same Web Store extension or file again
  updates it and keeps whether it's on.
- **Updates** (`extensions.checkUpdates`, also once a day on its own): Koru asks the Chrome Web
  Store's update service, as Chrome does, for newer versions of the extensions installed from it,
  giving the Chrome version its user agent claims. A newer one is checked like an install (the
  developer's and the store's signatures, the same id) and replaces the old one in place, so it
  keeps its data, whether it's on and what you allowed. A check never installs an older version
  than the one installed, whatever the store sends. An update that asks for more permissions
  or sites waits for you: the daily check leaves it and says so in Settings › Extensions;
  `extensions.checkUpdates` asks you. Extensions from a file or folder aren't updated: install
  them again.
- Checked on every build: [EXTENSIONS.md](../EXTENSIONS.md) lists them.
- **Native messaging** (an extension talking to a Mac app, like 1Password's or Bitwarden's
  unlock with the app): not possible. WebKit hands an extension's native messages to Koru itself
  (`WKWebExtensionControllerDelegate`, `sendMessage` and `connectUsingMessagePort`), not to
  Chrome-style native messaging hosts. Reaching those would mean Koru starting the password
  manager's helper program, which the App Sandbox forbids, and those helpers only answer the
  browsers their developers trust. Sign in inside the extension instead.
