## Window and sidebar

- The page fills the window as a rounded card. No toolbar and no title bar strip, in a window or
  in full screen.
- The sidebar's top row sits beside the window buttons, like Arc: sidebar toggle on the left;
  back, forward and reload on the right. With the sidebar on the right, the window buttons move
  into it. Only that row drags the window; dragging elsewhere in the sidebar doesn't.
- Below it: the address, favorites, **New Tab** (always visible, above the list), the tabs and the
  profile switcher.
- ⌘S shows or hides it (`sidebar.toggle`). Settings › Appearance puts it on the left or right
  (`sidebar.switchSide`; in right-to-left languages see [right-to-left](right-to-left.md)). With the sidebar hidden, the window buttons hide too; push the pointer
  to that edge and rest there a moment (150 ms; never while a mouse button is held) and the
  sidebar, with the buttons, floats over the page with a shadow. It goes away when you move well
  past it, leave the window, press Esc or click the page. Pointer moves are watched for this only
  while the sidebar is hidden.
- ⌘Q asks before quitting, with "Don't ask again" (Settings › General, `settings.confirmQuit`).
  Quitting from the Dock, at logout or for an update doesn't ask.
- Two-finger swipe goes back and forward; Settings › General turns it off (`settings.swipeNavigation`).
- Drag the sidebar's inner edge to make it wider or narrower (200 to 420 points); it stops
  lightly at the default 240, and a double-click on the edge goes back to it (`sidebar.setWidth`).
  The page follows on the same frame; the width is saved when you let go.
- Drop links, text or files on the sidebar to open them in new tabs: a link opens its page, a file
  opens in Koru, text is searched. The sidebar lights up while something is over it. Up to 10 at once.
- In the ⌘Q prompt, ⌘Q again quits, like Safari; Return quits too and Escape cancels.
- Menus show only what can run now: Back and Forward follow the page, split view items need a
  split, Tab 1–8 need that many tabs. Profiles › Profile 1–9 show each profile's name, with a
  checkmark on the active one. View › Show Sidebar / Hide Sidebar says what it will do.
- History menu: Back, Forward, Reopen Closed Tab (⇧⌘T) and Clear History…, which asks first.
  Tabs menu: Copy Link (⇧⌘C).
- Help › Search Commands… opens the command bar; macOS adds its menu search field to Help.
- Window › Bring All to Front. View › Stop Loading (while a page loads) and Site Information.
- About Koru shows the build number once, with the copyright and license.
- The Dock icon's menu has New Tab and each profile by name (the active one checked); picking one
  runs the same command as the menu bar.
- Two fingers sideways on the sidebar switch to the next or previous profile, like Arc's spaces.
  The favorites and tabs follow the fingers with the other profile sliding in beside them; the
  address and the profile icons stay where they are. Letting
  go past about a quarter of the width, or with a flick, switches, and less springs back. The
  trackpad taps once when letting go would switch. At the first or last profile it stretches and
  springs back. Vertical scrolling never switches. ⌥⌘→ and ⌥⌘← do the same
  (`profiles.next`, `profiles.previous`). With Reduce Motion it switches without sliding.
