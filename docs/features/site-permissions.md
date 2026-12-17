## Site permissions

- Sites ask before using the camera, microphone or location (location on macOS 27 and later) or
  showing notifications. Screen sharing, pop-ups, autoplay, JavaScript and
  [clean links](clean-links.md) have a choice per site too (below).
  Koru shows a sheet on the page: **Allow** or **Don't Allow**, with **Remember for this website**
  on by default. A choice that isn't remembered lasts until Koru quits. Return answers **Don't
  Allow**: a page can ask while you're typing in it, so allowing takes a click.
- **Quiet prompts.** A site that asks for your location or to send notifications without you
  clicking or typing in it first (in the last 5 seconds) gets no sheet: a small crossed-out bell
  or location icon waits by the address. Click it (or ⌘T **Review Permission Request**,
  `permissions.reviewRequest`) to answer; the page gets the answer then. Choosing in Settings ›
  Websites answers it too. Leaving the site or closing the tab answers no. The camera, the
  microphone and screen sharing always ask, since a site needs them only when you start something.
- Choices belong to the profile. Settings › Websites lists the current site and every site with a
  choice, each with Ask, Allow or Block (Default, Allow or Block for pop-ups and autoplay). ⌘T
  **Allow Camera on example.com** (`permissions.set`) and **Reset Permissions for This Site**
  (`permissions.reset`) do the same.
- A page that isn't on screen, like an agent's background tab, is never asked: it's refused unless
  you allowed the site. Agents can list permissions but not change them.
- Blocking the camera or microphone stops it at once on that site's open tabs.
- Screen sharing (`getDisplayMedia`) shows macOS's own picker, where you choose a screen or a
  window, or cancel. Which screen isn't remembered, like in Safari. Block a site in Settings ›
  Websites (`permissions.set screen-sharing`) and it can't ask. Tabs nobody sees (agents) can't
  share.
- **Pop-ups** (`permissions.set popups`): by default a page opens a window only right after a
  click. Allow lets a site open them later too, like a sign-in window after a slow load. Block
  opens none, even after a click; links you click that open a new tab still work.
- **Pop-up blocked.** When a page tries to open a pop-up and Koru keeps it closed, a small window
  icon shows by the address. Click it to open the pop-up in a new tab, or to always allow pop-ups
  on that site; ⌘T **Open Blocked Pop-up** (`permissions.openBlockedPopUp`) opens the newest. The
  list keeps the last 5 web addresses per tab and clears when the tab goes to another site. A
  pop-up opened this way has no `window.opener`: for a sign-in window, allow the site's pop-ups and
  try again.
- **File uploads** show only the files the page's file input accepts (`accept="image/*,.pdf"`),
  like Safari. If Koru can't read one of the types, every file shows.
- **Autoplay** (`permissions.set autoplay`): by default video can start by itself only muted;
  sound waits for a click. Allow lets a site play sound by itself, Block stops any video until you
  click. Pop-up and autoplay choices count from the site's next load.
- **JavaScript** (`site.javascript`, or `permissions.set javascript`): on for every site until you
  turn it off for one, from the lock, Settings › Websites or ⌘T **Turn JavaScript Off or On for
  This Site**. Koru reloads the page at once. Only the site's own scripts stop: Koru's ad blocker,
  reading and agent tools keep working.
- Sites that ask for a password before the page (HTTP sign-in: routers, NAS, intranets) get a
  sheet with user name and password, kept until Koru quits. It warns when the connection isn't
  secure.
- Sites that ask for a certificate from this Mac (smart cards, some banks, government and company
  sign-in) get a sheet listing the Keychain's certificates the site accepts. The one you pick is
  sent to that site until Koru quits. **Don't Send** lets the site decide without one. Tabs nobody
  sees (agents) never send one.
- **Passkeys and security keys** need an Apple entitlement Koru doesn't have yet. Until then Koru
  tells sites it has no passkey support, like a Mac without Touch ID, so they offer your password
  first. If a site asks for a passkey anyway and it fails, a notice says why.
