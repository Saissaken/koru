# Release notes

Short and for people. Every change someone would notice gets one line under **Unreleased**,
starting with **New**, **Improved** or **Fixed**. Every build has one number, which is its
version (Koru 21, Koru 22…); when a build ships, the release moves its lines under that number.
Koru shows these lines after an update; the website will use them too.

## Unreleased

## 407
_2027-01-02_

## 406
_2027-01-02_

## 405
_2027-01-01_

## 404
_2027-01-01_

- Fixed: dragging in a long sidebar with folders shows the exact place where the tab lands.

## 403
_2026-12-31_

## 402
_2026-12-31_

- Fixed: A page could stay stuck loading after choosing which browser a site sees, or after Koru removed tracking parameters from a link.

## 401
_2026-12-30_

## 400
_2026-12-30_

## 399
_2026-12-30_

## 398
_2026-12-30_

- Improved: Drag a whole folder, even an empty one, to any place in the sidebar. The sidebar as icons drags the same way.

## 397
_2026-12-30_

- Improved: Drag a whole folder, even an empty one, to any place in the sidebar. The sidebar as icons drags the same way.

## 396
_2026-12-30_

- Improved: Drag a tab anywhere in the sidebar: favorites, pinned tabs, folders and open tabs. A slot shows exactly where it will land, long lists scroll by themselves and Esc cancels.

## 395
_2026-12-30_

- Fixed: Pinned tabs use all the free height in the sidebar and scroll only when they no longer fit.

## 394
_2026-12-30_

- Fixed: Pinned tabs use all the free height in the sidebar and scroll only when they no longer fit.

## 393
_2026-12-30_

- Fixed: A pinned tab shows its ✕ only while it's open.

## 392
_2026-12-30_

## 391
_2026-12-29_

## 390
_2026-12-28_

- Fixed: Deleting a profile also deletes the saved copies of its sleeping tabs' pages.

## 389
_2026-12-28_

- Fixed: A Markdown file could hide a javascript: link behind an invisible character; the file viewer now drops it.
- Fixed: An extension's shortcut can no longer take ⌘C, ⌘V, ⌘Q, ⌘W or another key that macOS or a menu uses.
- Fixed: An extension folder holding a symbolic link is no longer installed.
- Fixed: An extension update never installs an older version.
- Fixed: Site icons of a profile with a proxy now load through that proxy.
- Fixed: Live folders read at most 5 MB of a feed, and skip feeds that declare XML entities.

## 388
_2026-12-28_

- Fixed: When an agent is about to pay or sign in, Return no longer answers Send, Koru asks about one form at a time and waits a minute after a no.
- Fixed: Agents now ask before paying with card fields hosted by a payment provider, and before sending sign-in or checkout boxes built without a form.
- Fixed: Fill Form from My Card fills only fields you can see, so a page can't hide fields to get more of your card.
- Fixed: A Markdown file could hide a javascript: link behind an invisible character; the file viewer now drops it.
- Fixed: An extension's shortcut can no longer take ⌘C, ⌘V, ⌘Q, ⌘W or another key that macOS or a menu uses.
- Fixed: An extension folder holding a symbolic link is no longer installed.
- Fixed: An extension update never installs an older version.
- Fixed: Site icons of a profile with a proxy now load through that proxy.
- Fixed: Live folders read at most 5 MB of a feed, and skip feeds that declare XML entities.

## 386
_2026-12-28_

- Fixed: When an agent is about to pay or sign in, Return no longer answers Send, Koru asks about one form at a time and waits a minute after a no.
- Fixed: Agents now ask before paying with card fields hosted by a payment provider, and before sending sign-in or checkout boxes built without a form.
- Fixed: Fill Form from My Card fills only fields you can see, so a page can't hide fields to get more of your card.

## 385
_2026-12-28_

## 384
_2026-12-28_

- Fixed: Keyboard shortcuts like ⌘[, ⌘], ⌘\, ⌘= and ⌘1–⌘9 work on Spanish, Latin American, German and French keyboards.

## 383
_2026-12-27_

## 382
_2026-12-27_

## 381
_2026-12-26_

## 380
_2026-12-25_

- Fixed: The notice about a background tab using a lot of energy names the page by its title, not only its address.

## 379
_2026-12-25_

- Fixed: The notice about a background tab using a lot of energy names the page by its title, not only its address.

## 378
_2026-12-25_

## 377
_2026-12-24_

## 376
_2026-12-24_

## 375
_2026-12-24_

## 374
_2026-12-24_

- Improved: The Koru.dmg download is now signed with Sigstore too, like Koru.zip, so you can check where it came from.

## 373
_2026-12-23_

## 372
_2026-12-23_

## 371
_2026-12-22_

- Fixed: Reopening Koru no longer shows an agent's tab in a window that had no tab selected.

## 370
_2026-12-22_

- Fixed: An agent's new tab no longer takes over a window that had no tab open.

## 369
_2026-12-22_

## 368
_2026-12-22_

- Fixed: Tabs and folders you had pinned in Arc now arrive pinned, above the line and in their folders. Clean Up and the Archive never touch them.
- Fixed: If you already imported from Arc, your pinned tabs are pinned again and the ones Clean Up closed come back.
- New: Folders can hold pinned tabs above the line.
- Fixed: A favorite's name no longer shows behind the tiles below it.
- Fixed: Imported tabs show their site's icon in more cases, and black icons can be seen on the dark sidebar.

## 367
_2026-12-22_

- Fixed: Tabs and folders you had pinned in Arc now arrive pinned, above the line and in their folders. Clean Up and the Archive never touch them.
- Fixed: If you already imported from Arc, your pinned tabs are pinned again and the ones Clean Up closed come back.
- New: Folders can hold pinned tabs above the line.
- Fixed: A favorite's name no longer shows behind the tiles below it.
- Fixed: Imported tabs show their site's icon in more cases, and black icons can be seen on the dark sidebar.

## 366
_2026-12-22_

- Improved: Koru downloads as a disk image now. Open it and drag Koru to Applications.
- Fixed: With six or more profiles, the sidebar was cut off at its edges and its button hid under the window buttons. The profile icons now take more rows instead.
- Fixed: Swiping between profiles with many tabs no longer pushes the address and the profile icons off the window.
- New: Markdown, JSON, CSV and code files open formatted in a tab, with a Raw button to see the text.

## 364
_2026-12-22_

- Improved: Pages open and respond faster with cookie banner rejection on.
- Improved: Koru downloads as a disk image now. Open it and drag Koru to Applications.

## 363
_2026-12-22_

- Improved: Pages open and respond faster with cookie banner rejection on.

## 362
_2026-12-22_

- Fixed: What's New could show the same lines again right after you closed it.

## 361
_2026-12-22_

## 360
_2026-12-22_

- New: Koru speaks Greek and Malay.

## 359
_2026-12-22_

- New: Koru speaks Croatian, Slovak and Hungarian.

## 358
_2026-12-22_

- New: Koru speaks Catalan, Portuguese (Portugal) and Romanian.

## 357
_2026-12-22_

- New: Change a profile's icon from ⌘T ("Profile Icon").

## 356
_2026-12-22_

## 355
_2026-12-22_

- Improved: Pinned tabs drag onto another window too, Back and Forward in a window behind list that window's own pages, and an update's confetti plays in every window.

## 354
_2026-12-22_

- New: Once every profile has a window, ⌘N opens a second window on the profile in front, with its own selected tab and split.

## 353
_2026-12-22_

## 352
_2026-12-22_

- Fixed: In Arabic and Hebrew, folder and Archive arrows in the sidebar point the right way.

## 351
_2026-12-22_

- Fixed: In Arabic and Hebrew, folder and Archive arrows in the sidebar point the right way.

## 349
_2026-12-22_

## 348
_2026-12-22_

- New: Koru speaks Hindi, Thai, Vietnamese and Indonesian.

## 347
_2026-12-22_

## 346
_2026-12-22_

- New: Koru speaks Arabic and Hebrew, laid out right to left.

## 345
_2026-12-22_

## 344
_2026-12-22_

- Improved: Pages with many frames load with a little less work.
- New: Koru speaks Czech.
- Improved: A tab whose title keeps changing, like a chat's unread count, redraws only its own row in the sidebar.

## 342
_2026-12-22_

- Improved: Pages with many frames load with a little less work.

## 341
_2026-12-22_

- Improved: The ad blocker prepares its lists in the background, and allowing ads on a site is quicker.

## 340
_2026-12-22_

## 339
_2026-12-22_

- New: Koru speaks Swedish, Danish, Norwegian and Finnish.

## 338
_2026-12-22_

- New: Koru speaks Traditional Chinese, Polish, Turkish and Ukrainian.
- Improved: The sidebar's spinners stop while nobody can see them, and Koru stops watching the pointer while the sidebar is shown, which saves battery.

## 337
_2026-12-22_

- Improved: The sidebar's spinners stop while nobody can see them, and Koru stops watching the pointer while the sidebar is shown, which saves battery.

## 336
_2026-12-22_

- Improved: Fast downloads wake Koru far less often while they run, which saves battery.
- Improved: The Koru download is smaller.

## 335
_2026-12-22_

- Improved: Fast downloads wake Koru far less often while they run, which saves battery.

## 333
_2026-12-22_

- Improved: Messages that explain why something can't run, download states, new windows and Reset Koru are translated into all 11 languages.
- Fixed: A newly installed extension starts right away and runs in the tabs already open, without opening a new page.

## 332
_2026-12-22_

- Fixed: A newly installed extension starts right away and runs in the tabs already open, without opening a new page.

## 331
_2026-12-22_

## 330
_2026-12-22_

- Fixed: Going back to the previous version waits for the current one to quit before it opens your profiles.

## 329
_2026-12-22_

## 328
_2026-12-22_

## 327
_2026-12-22_

- New: Drag a tab onto another window to move it there, or ⌘T Move Tab to Other Window.

## 326
_2026-12-22_

- New: More than one window. ⌘N opens a window on another profile, each with its own tabs and page, and Koru opens them again at the next launch.

## 324
_2026-12-22_

## 323
_2026-12-22_

## 322
_2026-12-22_

- New: Reset Koru. Settings › General › Reset Koru… deletes everything and opens Koru like a new install. It asks first, and your update channel stays.

## 321
_2026-12-22_

## 317
_2026-12-22_

## 316
_2026-12-22_

- Improved: Putting many tabs to sleep at once no longer makes the window stutter.

## 315
_2026-12-22_

- Improved: Download sizes and progress use your language's number format, and the reasons a command can't run can be translated.

## 314
_2026-12-22_

## 313
_2026-12-22_

- Improved: Everything in Koru is translated into all 11 languages, including Library, folders, archived tabs, profile locking and Settings.

## 311
_2026-12-22_

## 310
_2026-12-22_

- Fixed: an agent reading a page that waits for a dialog is told to answer it, instead of getting an empty page.
- Fixed: page.network gives the page's own HTTP status again once it has loaded.
- Improved: Over 200 more parts of Koru, like the welcome tour, Reader and page summaries, are translated into all 11 languages.
- Fixed: the badge that says a call was stopped now shows on pages whose connection waits forever.

## 309
_2026-12-22_

- Fixed: an agent reading a page that waits for a dialog is told to answer it, instead of getting an empty page.
- Fixed: page.network gives the page's own HTTP status again once it has loaded.
- Fixed: the badge that says a call was stopped now shows on pages whose connection waits forever.

## 308
_2026-12-22_

## 307
_2026-12-22_

## 306
_2026-12-22_

- Fixed: The Task Manager's Memory column shows each tab's memory instead of a dash.
- Fixed: Typing "webrtc" in ⌘T shows Allow WebRTC on This Site first again, ahead of commands that only name the current page.

## 305
_2026-12-22_

- Fixed: Typing "webrtc" in ⌘T shows Allow WebRTC on This Site first again, ahead of commands that only name the current page.

## 304
_2026-12-22_

## 303
_2026-12-22_

## 302
_2026-12-22_

## 301
_2026-12-22_

## 300
_2026-12-22_

- Fixed: Search by meaning covers a profile restored from a backup right away, without restarting Koru.

## 298
_2026-12-22_

## 297
_2026-12-22_

## 296
_2026-12-22_

## 295
_2026-12-22_

- Improved: While a page loads, only its loading bar and its own tab redraw, not the whole sidebar and window.

## 294
_2026-12-22_

- Improved: Copy Link in a page's right-click menu leaves out tracking parameters too.
- Fixed: The Settings sidebar no longer cuts off Keyboard Shortcuts; it says Keyboard, as System Settings does.

## 292
_2026-12-22_

- Improved: Copy Link in a page's right-click menu leaves out tracking parameters too.

## 291
_2026-12-22_

- Improved: An agent's requests run side by side, so a slow page doesn't hold up its next step, and an agent can cancel one.
- Improved: The question to allow a new agent app shows on the window instead of blocking all of Koru, and names the profile it will work in.

## 290
_2026-12-22_

## 289
_2026-12-22_

- Improved: Settings, profiles, bookmarks and site permissions save in the background, so changing them never holds up the window.
- Fixed: A damaged profile list no longer starts over with one empty profile; Koru keeps the file and brings back every profile's tabs and sign-ins.

## 288
_2026-12-22_

- New: Go back to the previous version when an update goes wrong, with your data: ⌘T "Go Back to Previous Version".

## 286
_2026-12-22_

## 284
_2026-12-22_

## 283
_2026-12-22_

## 282
_2026-12-22_

- Improved: Site icons load without slowing the window, and one arriving no longer redraws every icon.
- New: ⌘T Rename Profile… and Delete Profile…. Deleting asks first, and agents can never delete a profile.

## 281
_2026-12-22_

- New: View › Stop Loading and View › Site Information in the menu bar.
- New: ⌘T Rename Profile… and Delete Profile…. Deleting asks first, and agents can never delete a profile.

## 280
_2026-12-22_

- New: View › Stop Loading and View › Site Information in the menu bar.

## 279
_2026-12-22_

- Fixed: A page that keeps redirecting now offers Clear Site Data, which usually fixes the loop.
- Improved: Koru opens its first window without waiting to read your history.

## 278
_2026-12-22_

- Fixed: A page that keeps redirecting now offers Clear Site Data, which usually fixes the loop.

## 277
_2026-12-22_

- New: An "Add to Koru" button on Chrome Web Store extension pages installs the extension.

## 276
_2026-12-22_

## 275
_2026-12-22_

- New: Extensions from the Chrome Web Store update themselves once a day, keeping their data and settings; Check for Extension Updates runs it now.

## 274
_2026-12-22_

## 273
_2026-12-22_

- New: Extensions' keyboard shortcuts work, and each extension command is in ⌘T.
- New: Choose which sites an extension may use: all, on click, or only the sites you list.

## 272
_2026-12-22_

- New: Right-click a link › Open Link Beside shows it next to the page in split view, and Sync Scrolling keeps the split's pages scrolled together.

## 271
_2026-12-22_

- New: Extensions' keyboard shortcuts work, and each extension command is in ⌘T.

## 270
_2026-12-22_

- Improved: Dragging a tab onto the favorites, pinned tabs, a folder, another profile or the page gives a firmer trackpad tap.

## 269
_2026-12-22_

## 268
_2026-12-22_

- New: A proxy for each profile, HTTP or SOCKS5, in Settings › Profiles or ⌘T "Set Profile Proxy". HTTP/3 doesn't use it.

## 267
_2026-12-21_

- New: Extension developer mode in Settings › Extensions. Unsigned folders and .zip files install only while it's on.
- Improved: Permissions you allow an extension are remembered after Koru restarts.

## 266
_2026-12-21_

- New: A sleeping tab shows a copy of its page right away, where you left it, while it reloads. Click or press a key for the live page.

## 265
_2026-12-21_

- New: A small number by the address shows how many cookie banners Koru rejected or hid on the page.

## 264
_2026-12-21_

- Improved: The welcome tour's buttons, switches and choices are in Koru's green.
- New: Notes on tabs. Right-click a tab › Add Note… to remember why it's open; the note shows under its name.

## 263
_2026-12-21_

- New: Notes on tabs. Right-click a tab › Add Note… to remember why it's open; the note shows under its name.

## 262
_2026-12-21_

- New: Koru asks you before an agent sends a payment or sign-in form.
- New: Clear cookies and website data when Koru quits, except the sites you keep (Settings › Websites).

## 261
_2026-12-21_

- New: Clear cookies and website data when Koru quits, except the sites you keep (Settings › Websites).

## 260
_2026-12-21_

- New: Copy tabs as Markdown links, or save them as link files in a Finder folder (⌘T, or right-click picked tabs).

## 259
_2026-12-21_

## 258
_2026-12-21_

- New: Live folders. A sidebar folder that fills itself from your GitHub pull requests, review requests or issues, or from an RSS or Atom feed, and marks new items with a dot (⌘T › New Live Folder).

## 257
_2026-12-21_

- New: Ask Claude About This Page. ⌘T opens a new chat in the Claude app about the current tab, ready to send; a connected Claude can read the page itself.

## 256
_2026-12-21_

## 255
_2026-12-21_

- Improved: Search by meaning in ⌘T also finds your open tabs, even ones no longer in history.
- New: Settings › Websites lists your watched pages, with a button to stop watching each one.
- Improved: Watched pages that came due while Koru was closed are checked soon after it opens.

## 254
_2026-12-21_

- New: Settings › Websites lists your watched pages, with a button to stop watching each one.
- Improved: Watched pages that came due while Koru was closed are checked soon after it opens.

## 253
_2026-12-21_

- New: Fill a form with your own Contacts card: Edit › Fill Form from My Card. Nothing is stored.
- Improved: The sidebar shows profiles as icons only. Hover one to see its name and shortcut.

## 252
_2026-12-21_

- New: Fill a form with your own Contacts card: Edit › Fill Form from My Card. Nothing is stored.

## 251
_2026-12-21_

- New: ⌘-click Back or Forward to open that page in a new tab; ⌘-click Reload to duplicate the tab.
- New: Drag a favorite down into your tabs to remove it from Favorites.
- Improved: A favorite's title shows sooner when you rest the pointer on it.
- Fixed: The loading line sits on the top edge of the page again instead of across the site's header.
- New: Drag a tab onto another profile's icon at the bottom of the sidebar to move it to that profile.
- Fixed: In a private window, ⌃Tab's list and ⌘T's plan preview no longer save the sites' icons to disk.

## 249
_2026-12-21_

- Improved: Agents can tell a page's frames from text the page wrote to look like one, and every page tool's answer says the website wrote it.
- Fixed: The loading line sits on the top edge of the page again instead of across the site's header.
- Fixed: In a private window, ⌃Tab's list and ⌘T's plan preview no longer save the sites' icons to disk.

## 247
_2026-12-21_

- Improved: Agents can tell a page's frames from text the page wrote to look like one, and every page tool's answer says the website wrote it.
- Improved: The Library and Task Manager windows keep their controls in a Liquid Glass toolbar, like Apple's apps.

## 245
_2026-12-21_

- Improved: The Library and Task Manager windows keep their controls in a Liquid Glass toolbar, like Apple's apps.

## 244
_2026-12-21_

## 243
_2026-12-21_

## 242
_2026-12-21_

## 241
_2026-12-21_

## 240
_2026-12-21_

## 239
_2026-12-21_

## 238
_2026-12-21_

- Fixed: ⌘T no longer fills in an address you typed in full, like github.com, to a look-alike site you visited once.
- Fixed: importing from Firefox, Zen or Orion reads only folders inside the browser's own data, and very deep bookmark folders no longer slow it down.

## 237
_2026-12-21_

- Fixed: Pasting only a line break and invisible characters in the address bar no longer runs an empty search.
- Fixed: Locking a profile also closes the Library, the Task Manager and Settings, and agents can't reach a locked profile from another profile's window.
- Fixed: Agents' status commands describe the agent's own tab, never the page you're looking at, and no longer list sites where cookie banners were handled.

## 236
_2026-12-21_

- Fixed: Pasting only a line break and invisible characters in the address bar no longer runs an empty search.

## 235
_2026-12-21_

## 234
_2026-12-21_

- Fixed: Import from Arc still brings history, bookmarks and sign-ins when Arc's spaces file is gone; Arc doesn't need to open.

## 233
_2026-12-21_

- Fixed: Import from Arc still brings history, bookmarks and sign-ins when Arc's spaces file is gone; Arc doesn't need to open.

## 232
_2026-12-20_

## 231
_2026-12-20_

## 230
_2026-12-20_

## 229
_2026-12-19_

## 228
_2026-12-18_

## 227
_2026-12-18_

## 226
_2026-12-18_

## 225
_2026-12-18_

## 224
_2026-12-18_

## 223
_2026-12-18_

## 222
_2026-12-17_

- Improved: An alert from a tab in the background waits for you. A dot marks the tab, and the message shows when you open it.

## 221
_2026-12-17_

- Improved: An alert from a tab in the background waits for you. A dot marks the tab, and the message shows when you open it.
- New: Change a video's speed from the keyboard: ⌃⌘. faster, ⌃⌘, slower, ⌃⌘0 back to normal.

## 220
_2026-12-17_

- New: Change a video's speed from the keyboard: ⌃⌘. faster, ⌃⌘, slower, ⌃⌘0 back to normal.

## 219
_2026-12-17_

## 218
_2026-12-17_

- New: A setting to make full-screen videos fill only the page, keeping the window and sidebar (Settings › Features).

## 217
_2026-12-17_

- New: Task Manager shows which tab uses the most memory and processor, to put it to sleep or close it (Window menu or ⌘T).
- Fixed: The welcome tour's Calmer pages step fits its card again, with the right icon for each switch.

## 215
_2026-12-17_

- Improved: With Increase Contrast on, hovered and selected buttons, rows and the agent bar get a clear edge, not just a faint fill.
- Improved: More hints in Settings, tooltips and messages show your own keys for the command bar after you change them.
- Improved: Corners across the app follow one set of system-matched radii, a little rounder on macOS 26.

## 214
_2026-12-17_

- Improved: With Increase Contrast on, hovered and selected buttons, rows and the agent bar get a clear edge, not just a faint fill.
- Improved: More hints in Settings, tooltips and messages show your own keys for the command bar after you change them.
- Improved: Corners across the app follow one set of system-matched radii, a little rounder on macOS 26.

## 213
_2026-12-17_

## 212
_2026-12-17_

- New: Lock a profile or private windows with Touch ID: after a while away the window stays covered until you unlock it (Settings › Privacy).
- Fixed: Pages that ask for text with `prompt()` now show a field to type in, instead of getting no answer.

## 211
_2026-12-17_

- Fixed: Pages that ask for text with `prompt()` now show a field to type in, instead of getting no answer.

## 210
_2026-12-17_

- Fixed: An address Koru isn't allowed to open, such as one on a blocked port, shows Koru's error page instead of a blank tab.

## 209
_2026-12-17_

- Fixed: An address Koru isn't allowed to open, such as one on a blocked port, shows Koru's error page instead of a blank tab.

## 207
_2026-12-17_

- New: Click links without the mouse: ⌘J puts letters on every link and button, type them to click (⇧⌘J opens in a new tab).

## 206
_2026-12-17_

- New: Click links without the mouse: ⌘J puts letters on every link and button, type them to click (⇧⌘J opens in a new tab).

## 205
_2026-12-17_

- Fixed: a page in a background tab can no longer open a file picker or a question over the whole app.
- Improved: after you refuse to connect an app, Koru doesn't ask again for a minute.
- Fixed: In Arabic, Hebrew and other right-to-left languages, the sidebar starts on the right, and peeking, resizing it and split view follow the reading direction.
- Fixed: a damaged tab in a saved session no longer loses every other tab, and a damaged profile list brings back your profiles instead of starting over.
- New: The sidebar can take the color of the page in front (Settings › Appearance › "Sidebar in the page's color"). Off by default.

## 203
_2026-12-17_

- New: The sidebar can take the color of the page in front (Settings › Appearance › "Sidebar in the page's color"). Off by default.

## 202
_2026-12-17_

- New: Agents answer a page's alert, confirm and prompt in their background tabs (`page.dialog`) instead of the page getting a silent Cancel.
- Fixed: A file chooser opened in a background agent tab no longer shows a panel over the whole app.

## 201
_2026-12-17_

- New: Agents answer a page's alert, confirm and prompt in their background tabs (`page.dialog`) instead of the page getting a silent Cancel.
- Fixed: A file chooser opened in a background agent tab no longer shows a panel over the whole app.

## 200
_2026-12-17_

- Improved: A site asking for your camera, microphone, location or notifications asks in a popover by the address instead of blocking the whole window. Other tabs keep working; Esc and Return don't allow.

## 199
_2026-12-17_

- Fixed: Agents can no longer reach your tabs, downloads or watched pages through the AI, download and watch commands.
- Fixed: ⌘T finds a site even when "www." appears inside its address, like mail.www.example.com.
- New: Links from other apps can open in the profile you pick for each app, like Slack in Work (⌘T "Always Open Links from App in Profile" or Settings › Profiles).

## 197
_2026-12-17_

- Fixed: ⌘T finds a site even when "www." appears inside its address, like mail.www.example.com.
- Improved: Text across the sidebar, command bar, downloads and popovers uses the system text styles, and nothing is smaller than 10 points.

## 196
_2026-12-17_

- New: Import from Orion: history, bookmarks, Reading List and sign-ins.
- Fixed: Sites stop offering passkeys that can't work in Koru yet and show your password sign-in first. If one asks anyway, Koru says why.
- Fixed: Sites that ask for a certificate from your Mac (smart cards, some banks and company sign-ins) let you pick one from the Keychain.
- Improved: Text across the sidebar, command bar, downloads and popovers uses the system text styles, and nothing is smaller than 10 points.

## 195
_2026-12-17_

- New: Fingerprinting protection, off by default. Settings › Privacy turns on Safari's protection that adds noise to what sites read to tell your Mac apart. Some sites may break.
- New: Import from Orion: history, bookmarks, Reading List and sign-ins.
- Fixed: Sites stop offering passkeys that can't work in Koru yet and show your password sign-in first. If one asks anyway, Koru says why.
- Fixed: Sites that ask for a certificate from your Mac (smart cards, some banks and company sign-ins) let you pick one from the Keychain.
- Improved: Settings › Agents says that Cloudflare can see what ChatGPT reads in Koru while remote access is on.
- New: Brave Search, Kagi, Startpage and Ecosia as search engines, in Settings › General or with Search With in ⌘T.

## 193
_2026-12-17_

- Improved: Clear History… asks first and can clear just the last hour, today, or today and yesterday.
- Improved: Revoking or disconnecting an agent asks first; ⌘T › Revoke Agent revokes one app.
- Fixed: Adding a 13th favorite now says the grid is full instead of doing nothing.
- Fixed: Settings › Agents fits a narrow window: the Connect buttons become one menu.
- Improved: A page that reloads after it stopped working now says so.
- New: Downloads show the time left ("12 MB of 40 MB · 2 min left"), and a finished file drags out of the panel to Finder or any app.
- New: A small progress ring in the sidebar shows a running download while the panel is closed; click it to open the panel.
- Improved: A failed download has a Retry button, and retrying uses the profile it was downloaded in.
- New: Fingerprinting protection, off by default. Settings › Privacy turns on Safari's protection that adds noise to what sites read to tell your Mac apart. Some sites may break.
- Improved: Settings › Agents says that Cloudflare can see what ChatGPT reads in Koru while remote access is on.
- New: Brave Search, Kagi, Startpage and Ecosia as search engines, in Settings › General or with Search With in ⌘T.
- New: With the sidebar hidden, the site's name and lock show at the top of the page for a moment when you go to another site or switch tabs. Click it for the site's information.

## 192
_2026-12-17_

- Improved: Clear History… asks first and can clear just the last hour, today, or today and yesterday.
- Improved: Revoking or disconnecting an agent asks first; ⌘T › Revoke Agent revokes one app.
- Fixed: Adding a 13th favorite now says the grid is full instead of doing nothing.
- Fixed: Settings › Agents fits a narrow window: the Connect buttons become one menu.
- Improved: A page that reloads after it stopped working now says so.
- New: Downloads show the time left ("12 MB of 40 MB · 2 min left"), and a finished file drags out of the panel to Finder or any app.
- New: A small progress ring in the sidebar shows a running download while the panel is closed; click it to open the panel.
- Improved: A failed download has a Retry button, and retrying uses the profile it was downloaded in.
- Improved: The sidebar shows the active profile's name, and "+" asks for a name before making a new profile.
- Fixed: ⇧⌘T and Recently Closed in ⌘T remember your closed tabs after Koru restarts or updates.
- New: With the sidebar hidden, the site's name and lock show at the top of the page for a moment when you go to another site or switch tabs. Click it for the site's information.

## 188
_2026-12-17_

- Improved: The sidebar shows the active profile's name, and "+" asks for a name before making a new profile.
- Fixed: ⇧⌘T and Recently Closed in ⌘T remember your closed tabs after Koru restarts or updates.
- Improved: Split view shows a grip when you hover a divider, ticks on the trackpad when two tabs reach the same width, and slides into place when resized from the keyboard.

## 186
_2026-12-17_

- Improved: Split view shows a grip when you hover a divider, ticks on the trackpad when two tabs reach the same width, and slides into place when resized from the keyboard.

## 185
_2026-12-17_

- New: Import from Firefox and Zen: each profile with its history, bookmarks and sign-ins.

## 184
_2026-12-17_

- New: Import from Dia, Brave, Microsoft Edge and Vivaldi: each profile with its history, bookmarks and sign-ins.

## 183
_2026-12-17_

- New: Developer mode for localhost: pages served from your Mac get an orange border, their full address, a count of console errors, device sizes and a QR code to open them on your phone.
- New: Library (⌘Y): history grouped by day, part of the day and site, plus downloads, archived and recently closed tabs in one window.

## 182
_2026-12-17_

- New: Library (⌘Y): history grouped by day, part of the day and site, plus downloads, archived and recently closed tabs in one window.

## 181
_2026-12-17_

- New: Opening a page that's already open goes to its tab, and Close Duplicate Tabs in ⌘T keeps one tab of each page.
- New: Drag the sidebar narrow and it folds to a column of site icons; drag further and it hides. "Sidebar as Icons" in ⌘T does it too.

## 180
_2026-12-17_

- New: Opening a page that's already open goes to its tab, and Close Duplicate Tabs in ⌘T keeps one tab of each page.

## 179
_2026-12-17_

- New: ⌥⌘V pastes and opens: an address from the clipboard opens in a new tab, other text is searched. Double-click the empty space under your tabs for a new tab.

## 178
_2026-12-17_

- New: ⌥⌘V pastes and opens: an address from the clipboard opens in a new tab, other text is searched. Double-click the empty space under your tabs for a new tab.

## 177
_2026-12-17_

- New: A tab that keeps the processor busy in the background gets a notice, and goes to sleep 2 minutes later if it keeps on.
- New: ⌘T learns each site's search. Search once with a site's own search box, then type its name in ⌘T and press Tab to search it there: "amazon", Tab, "desk lamp".

## 175
_2026-12-17_

- New: Clean Up, at the end of the pinned tabs' line, closes every tab below it. ⌘Z brings them back.
- New: ⌘T learns each site's search. Search once with a site's own search box, then type its name in ⌘T and press Tab to search it there: "amazon", Tab, "desk lamp".

## 174
_2026-12-17_

- New: Clean Up, at the end of the pinned tabs' line, closes every tab below it. ⌘Z brings them back.

## 173
_2026-12-17_

- New: Put a tab to sleep now, or every other tab, from its right-click menu or ⌘T, to free memory right away.

## 172
_2026-12-17_

- New: ⌘T completes the address as you type, like Safari: "wiki" fills in wikipedia.org, selected, so Return opens it and typing on replaces it.
- Fixed: Opening a page from ⌘T no longer flashes "No Open Tabs" before it loads.
- Fixed: Agents can type into search fields that the page replaces when focused, like Wikipedia's.
- New: Pinned tabs, like Arc. Drag a tab above the line to keep it there; ⌘W takes it back to its page instead of closing it, and it's never archived.

## 170
_2026-12-17_

- New: ⌘T completes the address as you type, like Safari: "wiki" fills in wikipedia.org, selected, so Return opens it and typing on replaces it.
- New: ⌘T "Import Arc Spaces as Folders" keeps each Arc profile in one Koru profile, with a folder for each space.
- New: Pinned tabs, like Arc. Drag a tab above the line to keep it there; ⌘W takes it back to its page instead of closing it, and it's never archived.

## 167
_2026-12-17_

- New: ⌘T "Import Arc Spaces as Folders" keeps each Arc profile in one Koru profile, with a folder for each space.

## 166
_2026-12-17_

- Improved: Copy Link leaves out tracking parameters like utm_source, and you can keep them for a site that needs them.

## 165
_2026-12-17_

## 164
_2026-12-17_

## 162
_2026-12-16_

- New: Containers. Open a tab with sign-ins of its own, so two accounts of the same site sit side by side in one profile (⌘T › Open in New Container).
- New: When Koru blocks a pop-up, an icon by the address lets you open it or always allow pop-ups on that site.
- Improved: Choosing a file to upload shows only the kinds of files the site accepts.

## 161
_2026-12-16_

- New: Containers. Open a tab with sign-ins of its own, so two accounts of the same site sit side by side in one profile (⌘T › Open in New Container).

## 160
_2026-12-16_

- New: Folders inside folders. Drag a folder's header onto another to put it inside, at any depth; drop a tab on a folder's header to file it there.

## 159
_2026-12-16_

## 158
_2026-12-16_

- New: Hide an element. View › Hide an Element…, click a banner or box and it stays hidden on that site. Undo from the lock.

## 157
_2026-12-16_

- New: Handoff. The tab you're looking at shows up on your iPhone and iPad to open there, never from a private window.

## 156
_2026-12-16_

- New: Select several tabs. ⌘-click or ⇧-click them in the sidebar, then close them or move them to a folder or another profile together.

## 155
_2026-12-16_

## 154
_2026-12-16_

- New: Turn JavaScript off for one site, from the lock, Settings › Websites or ⌘T.
- New: Split view holds up to four tabs. Drag a tab from the sidebar to the edge of the page to add it.
- Improved: Resize a split from the keyboard with ⌃⌥⌘← and ⌃⌥⌘→; double-click a divider to even the tabs out.

## 153
_2026-12-16_

- New: Split view holds up to four tabs. Drag a tab from the sidebar to the edge of the page to add it.
- Improved: Resize a split from the keyboard with ⌃⌥⌘← and ⌃⌥⌘→; double-click a divider to even the tabs out.

## 152
_2026-12-16_

- New: Favorites go home. Wandered off from a favorite? Click it again, or use Go Back to Saved Page in ⌘T, to return to the page you saved.
- New: Folders in the sidebar. Right-click a tab › New Folder with Tab, drag tabs in and out, click a folder to collapse it.

## 151
_2026-12-16_

- New: Folders in the sidebar. Right-click a tab › New Folder with Tab, drag tabs in and out, click a folder to collapse it.

## 150
_2026-12-16_

- New: Sites that ask for your location or notifications before you click anything wait behind a small icon by the address instead of a prompt.

## 149
_2026-12-16_

- New: Picture in Picture. Press ⌃⌘P, or find it in ⌘T, to float the video you're watching in its own window. Press it again to put it back.
- New: Search shortcuts in ⌘T: type "yt cats" to search YouTube or "gh koru" for GitHub. Add your own in Settings › General.

## 148
_2026-12-16_

- New: Give each profile a color: the sidebar takes it on, so you always know which profile you're in. Settings › Profiles, or ⌘T › Profile Color.
- New: Search shortcuts in ⌘T: type "yt cats" to search YouTube or "gh koru" for GitHub. Add your own in Settings › General.

## 147
_2026-12-16_

- New: Give each profile a color: the sidebar takes it on, so you always know which profile you're in. Settings › Profiles, or ⌘T › Profile Color.

## 146
_2026-12-16_

- New: Tabs you haven't used for 12 hours move to an Archive at the bottom of the sidebar. ⌘T still finds them; change the time or turn it off in Settings › Performance.

## 145
_2026-12-16_

- Improved: With Full Keyboard Access, Tab now reaches favorites, profiles and Back and Forward; VoiceOver reads ⌘T's first result as you type and offers every tab menu action.
- New: WebRTC can't show your IP address, even with a VPN. If a call on a site doesn't connect, use Allow WebRTC on This Site.

## 144
_2026-12-16_

- New: WebRTC can't show your IP address, even with a VPN. If a call on a site doesn't connect, use Allow WebRTC on This Site.

## 143
_2026-12-16_

- Improved: When a site has no secure connection, Koru now asks before opening it over HTTP instead of switching silently.

## 142
_2026-12-16_

- New: Choose per site whether it may share your screen, open pop-ups and play sound by itself, in Settings › Websites or ⌘T. Sound no longer starts by itself unless you allow it.

## 141
_2026-12-16_

- New: Edit › Spelling and Grammar checks and corrects what you type, like in other Mac apps.

## 140
_2026-12-16_

- Improved: With hundreds of tabs, the sidebar only draws the tabs you can see, so it stays quick while pages load.
- New: Rename a tab: right-click it and choose Rename Tab…, or find Rename Tab in ⌘T. The name stays when the page changes.
- New: Visit Anyway on a certificate error, for that site until you quit. Never for sites that must use HTTPS.

## 138
_2026-12-16_

- New: Rename a tab: right-click it and choose Rename Tab…, or find Rename Tab in ⌘T. The name stays when the page changes.

## 137
_2026-12-16_

- New: ⌘T lists the tabs you closed recently, and "Recently Closed Tabs" finds any of them to reopen.
- New: File › Share… sends the page with Mail, Messages, AirDrop and more.

## 136
_2026-12-16_

- New: ⌘T lists the tabs you closed recently, and "Recently Closed Tabs" finds any of them to reopen.
- New: File › Share… sends the page with Mail, Messages, AirDrop and more.
- New: Drag the sidebar's edge to make it wider or narrower. Double-click the edge to reset it.
- New: Drop links, text or files on the sidebar to open them in new tabs.
- New: ⌥-click a tab to open it in split view beside the current one.

## 134
_2026-12-16_

- New: Drag the sidebar's edge to make it wider or narrower. Double-click the edge to reset it.
- New: Drop links, text or files on the sidebar to open them in new tabs.
- New: ⌥-click a tab to open it in split view beside the current one.

## 133
_2026-12-16_

- New: Responsive Design Mode (⌥⌘R) shows a page at iPhone and iPad sizes.
- New: Develop › Disable Caches loads every page fresh until you quit.
- New: Agents can read the network requests of their tabs (`page.network`).
- Fixed: A download whose name ends in a very long extension no longer closes Koru.
- Fixed: Downloads with long names are saved, and names like ". .profile" no longer become hidden files.
- Fixed: Plain HTTP sites at addresses like 127.0.0.1.example.com now show the Not Secure warning.
- Fixed: Typing "localhost:@example.com" searches for it instead of opening example.com.
- Improved: The sidebar redraws faster with hundreds of tabs.

## 131
_2026-12-16_

- Improved: Tabs agents opened stop running at full speed in the background once agents stop working, saving battery.
- Fixed: A download whose name ends in a very long extension no longer closes Koru.
- Fixed: Downloads with long names are saved, and names like ". .profile" no longer become hidden files.
- Fixed: Plain HTTP sites at addresses like 127.0.0.1.example.com now show the Not Secure warning.
- Fixed: Typing "localhost:@example.com" searches for it instead of opening example.com.

## 129
_2026-12-16_

- Improved: Tabs agents opened stop running at full speed in the background once agents stop working, saving battery.

## 128
_2026-12-16_

- Improved: In Light Mode, pages load faster: Dark pages only adds its script while a page can be dark, and it's a third of the size.
- Improved: Error pages offer a way out besides Try Again: Go Back, a search for a site that wasn't found, or the site's certificate.
- Improved: With no favorites yet, a dashed tile shows where to drag a tab, with the ⌘D key.
- Improved: ⌘T finds things from a few letters in order, like "nt" for New Tab or "rct" for Reopen Closed Tab, and with nothing typed also shows the sites you visit most.

## 126
_2026-12-16_

- Improved: In Light Mode, pages load faster: Dark pages only adds its script while a page can be dark, and it's a third of the size.

## 125
_2026-12-16_

- Fixed: A web page can no longer use its site icon to make Koru send requests to your router or other devices on your network.
- New: Mute a tab with the speaker in its row, or "Mute Tab" in ⌘T and the tab's menu.
- New: Each site remembers its zoom. Zoom in once and the site opens at that size in every tab.

## 124
_2026-12-16_

- Fixed: A web page can no longer use its site icon to make Koru send requests to your router or other devices on your network.

## 123
_2026-12-16_

- New: Settings › Privacy lists your crash reports, with Share and Delete All.
- Fixed: The first pages after launch now always load with the ad blocker's rules and Koru's page scripts in place.
- Fixed: A popup no longer shows another site's address while the page that opened it writes into it.
- Fixed: The address shows the port and writes look-alike letters from other scripts as punycode.
- Fixed: Background tabs can't show dialogs over the whole app, and a page that keeps showing them can be silenced.
- Fixed: A page can start only one download by itself; Koru asks before it starts more.
- Fixed: Download names can no longer hide that a file runs something, like "invoice.pdf.command".
- Fixed: Plain HTTP pages can't use what their HTTPS site was allowed, like notifications.
- Fixed: Private downloads no longer leave their address in macOS's download history.
- Improved: Websites can no longer look for Koru's page helpers by name to tell that you use Koru.
- Improved: Right-click a tab for Duplicate Tab, Open in Split View, Close Other Tabs and Close Tabs Below (⌘Z brings closed tabs back), and reach tab rows with Full Keyboard Access.

## 119
_2026-12-16_

- Fixed: Pressing Return on a website's permission question no longer allows it; click Allow instead.
- Fixed: Websites that aren't secure (HTTP) can no longer show notifications.
- Fixed: A website can no longer bring Koru in front of the app you're using by starting to print.
- Fixed: A website flooding its console can no longer slow Koru down or fill its memory.
- Improved: Websites can no longer look for Koru's page helpers by name to tell that you use Koru.

## 118
_2026-12-16_

- Fixed: Pressing Return on a website's permission question no longer allows it; click Allow instead.
- Fixed: Websites that aren't secure (HTTP) can no longer show notifications.
- Fixed: A website can no longer bring Koru in front of the app you're using by starting to print.
- Fixed: A website flooding its console can no longer slow Koru down or fill its memory.

## 117
_2026-12-16_

- Fixed: Tabs that wake up from sleep stay signed in on sites like Microsoft 365, and a tab with text you haven't sent never goes to sleep.
- Improved: ⌘T scrolls long result lists and shows site icons, Esc first clears what you typed, the Downloads panel slides in and out, and toasts stay longer for longer messages.
- Improved: The sidebar feels more polished: buttons respond when pressed, Reload turns into Stop, middle-click closes a tab, favorites show when their tab is open, the hidden sidebar peeks only when you rest at the edge, and the loading line finishes before it fades.

## 116
_2026-12-16_

- Improved: Heavy pages use less battery on ProMotion displays: they draw at 60 fps while scrolling stays smooth at 120 Hz.
- Improved: ⌘T scrolls long result lists and shows site icons, Esc first clears what you typed, the Downloads panel slides in and out, and toasts stay longer for longer messages.
- Improved: The sidebar feels more polished: buttons respond when pressed, Reload turns into Stop, middle-click closes a tab, favorites show when their tab is open, the hidden sidebar peeks only when you rest at the edge, and the loading line finishes before it fades.

## 115
_2026-12-16_

- Improved: Heavy pages use less battery on ProMotion displays: they draw at 60 fps while scrolling stays smooth at 120 Hz.

## 114
_2026-12-16_

- Improved: Freezes show up in Crash Reports right away, with what you did just before, so they're easier to report and fix.
- Fixed: Agents can no longer set up a keyboard shortcut that opens files on your Mac, or take a shortcut you already use.
- Fixed: A web page sending junk to Koru's agent connection can no longer slow Koru down.
- Fixed: A PDF an agent saves never replaces a file already in your Downloads folder.
- Improved: Site icons are decoded in a separate sandboxed process with no network or file access, so a malicious icon can't reach your data.
- New: ⌃Tab switches to the tab you used before; hold ⌃ to see recent tabs and go further back. ⌥⌘↓ and ⌥⌘↑ go to the next and previous tab.

## 112
_2026-12-16_

- Improved: Freezes show up in Crash Reports right away, with what you did just before, so they're easier to report and fix.
- Improved: Site icons are decoded in a separate sandboxed process with no network or file access, so a malicious icon can't reach your data.

## 110
_2026-12-16_

## 109
_2026-12-16_

- New: Every download comes with a Sigstore signature, so you can check it was built by Koru's release workflow (see SECURITY.md).

## 107
_2026-12-16_

## 106
_2026-12-16_

- Fixed: Homebrew now checks the download of Koru against the checksum of the stable build it installs.

## 102
_2026-12-16_

## 101
_2026-12-16_

- Fixed: Agents can no longer give a keyboard shortcut to a command only you may run.
- Fixed: Agents working in their own profile search that profile's history, not yours.
- Fixed: The address bar keeps showing the page on screen until a new one actually arrives.
- Improved: Koru asks before a page opens another app, like Zoom or VS Code.
- Fixed: A page can no longer make a link to another site count as one you opened yourself.
- Improved: Downloads are marked as coming from the internet, so macOS checks them before they open.
- Improved: Koru ignores web pages that try to start an agent connection, and asks about one app at a time.

## 100
_2026-12-16_

## 99
_2026-12-16_

- Improved: Once a month the benchmarks also cover 18 more browsers, AI browsers such as Comet and privacy forks such as LibreWolf among them.

## 97
_2026-12-16_

- Improved: The weekly benchmarks add nine small Mac browsers, among them Nook, Zigzag, Crest and Ardia.
- New: Chrome extensions. Install them from the Chrome Web Store, a folder, a .zip or a .crx, and use them from ⌘T. Settings › Extensions lists them.
- Improved: Popular extensions (uBlock Origin Lite, 1Password, Bitwarden, Dark Reader, Grammarly and more) are checked on every build. docs/EXTENSIONS.md lists them.

## 96
_2026-12-16_

- Improved: The weekly benchmarks add nine small Mac browsers, among them Nook, Zigzag, Crest and Ardia.
- New: Chrome extensions. Install them from the Chrome Web Store, a folder, a .zip or a .crx, and use them from ⌘T. Settings › Extensions lists them.
- Improved: Popular extensions (uBlock Origin Lite, 1Password, Bitwarden, Dark Reader, Grammarly and more) are checked on every build. docs/EXTENSIONS.md lists them.

## 95
_2026-12-16_

- Improved: The weekly benchmarks also time how fast each browser starts.
- New: Koru speaks your Mac's language: Spanish, Portuguese, French, German, Italian, Japanese, Chinese, Korean, Russian and Dutch, besides English.

## 93
_2026-12-16_

- New: Koru speaks your Mac's language: Spanish, Portuguese, French, German, Italian, Japanese, Chinese, Korean, Russian and Dutch, besides English.

## 91
_2026-12-16_

- New: Tell ⌘T what to do in your own words, like "close all YouTube tabs". Apple Intelligence works it out on your Mac and shows you first when something can't be undone.
- New: ⌘T finds pages by what they're about, not just their words, with Apple's on-device models. Turn it off in Settings › General.

## 89
_2026-12-16_

- New: Tell ⌘T what to do in your own words, like "close all YouTube tabs". Apple Intelligence works it out on your Mac and shows you first when something can't be undone.
- New: ⌘T finds pages by what they're about, not just their words, with Apple's on-device models. Turn it off in Settings › General.

## 88
_2026-12-16_

- New: The address shows about how many ads and trackers were blocked on the page.
- New: Resume failed or cancelled downloads, choose the download folder, and optionally pick where to save each file.
- New: Reader mode. ⇧⌘R shows an article without clutter, in a clean layout that follows light and dark mode.
- New: Screenshots. ⇧⌘2 copies an area, an element or the full page to the clipboard.

## 87
_2026-12-16_

- New: The address shows about how many ads and trackers were blocked on the page.
- Improved: The weekly benchmarks now compare Koru with 13 browsers, Firefox, Edge, Brave, Arc, Orion and more.
- New: Resume failed or cancelled downloads, choose the download folder, and optionally pick where to save each file.
- New: Reader mode. ⇧⌘R shows an article without clutter, in a clean layout that follows light and dark mode.
- New: Screenshots. ⇧⌘2 copies an area, an element or the full page to the clipboard.

## 81
_2026-12-16_

- Improved: The weekly benchmarks now compare Koru with 13 browsers, Firefox, Edge, Brave, Arc, Orion and more.
- Improved: Commands from ⌘T say what they did, errors explain themselves instead of beeping, and error pages look like the rest of macOS.
- Improved: Menus show only what you can do now and profiles by name, Help searches the menus, and the Dock menu opens a new tab or switches profile.
- New: Summarize, translate and ask about any page with Apple Intelligence, on your Mac. Nothing is sent anywhere. Try ⌘T › Summarize Page.
- New: Type a question in ⌘T, like "what does it cost?", to ask the page.
- Improved: Settings look and read more like System Settings, with clearer labels, shortcuts grouped by area and a VoiceOver name for every button.

## 79
_2026-12-16_

- Improved: Commands from ⌘T say what they did, errors explain themselves instead of beeping, and error pages look like the rest of macOS.
- Improved: Menus show only what you can do now and profiles by name, Help searches the menus, and the Dock menu opens a new tab or switches profile.
- New: Summarize, translate and ask about any page with Apple Intelligence, on your Mac. Nothing is sent anywhere. Try ⌘T › Summarize Page.
- New: Type a question in ⌘T, like "what does it cost?", to ask the page.
- Improved: The welcome screen says what Koru is: a quiet browser for Mac.
- Improved: Settings look and read more like System Settings, with clearer labels, shortcuts grouped by area and a VoiceOver name for every button.
- New: Stable releases come with a video tour of the app on their release page.

## 77
_2026-12-16_

- New: Hold or right-click Back and Forward to jump to any earlier or later page of the tab. ⌘T "Back to…" does the same.
- New: Point at a link and its address shows at the bottom of the page, after a moment and without flicker.
- New: ⌘T "Play or Pause Media" and "Go to Tab Playing Sound" act on the tab you hear, not the one in front, like the media keys.
- Improved: The welcome screen says what Koru is: a quiet browser for Mac.
- Improved: Saving open tabs no longer pauses the browser with many tabs open: each tab's back and forward history is saved on its own, in the background.
- New: Stable releases come with a video tour of the app on their release page.

## 75
_2026-12-16_

- New: Hold or right-click Back and Forward to jump to any earlier or later page of the tab. ⌘T "Back to…" does the same.
- New: Point at a link and its address shows at the bottom of the page, after a moment and without flicker.
- New: ⌘T "Play or Pause Media" and "Go to Tab Playing Sound" act on the tab you hear, not the one in front, like the media keys.
- Improved: Saving open tabs no longer pauses the browser with many tabs open: each tab's back and forward history is saved on its own, in the background.
- Improved: Smoother motion everywhere: tabs grow in and fade out, the selection glides between tabs and profiles, ⌘T rises into place, and cards slide in at the bottom of the sidebar. With Reduce Motion on, things fade instead.
- New: A thin progress line at the top of the page while it loads, also with the sidebar hidden.
- New: With no tabs open, the page says how to start instead of staying blank.
- Improved: VoiceOver names every button, reads a tab's state (loading, asleep, opened by an agent) and each ⌘T result as you move through them.
- Fixed: The selected tab no longer looks darker than the sidebar in Dark Mode.
- Fixed: ⌘T fits in narrow windows.
- Improved: Downloads is a Liquid Glass card like the others, and tooltips show your own keyboard shortcuts.
- New: A short welcome tour on first launch: pick where the sidebar goes, which pages get calmer, and your search engine. "Welcome to Koru" in ⌘T shows it again.

## 71
_2026-12-16_

- Improved: Pages that change a lot, like web apps, run faster with the ad blocker on.
- Improved: Nightly builds are for Apple silicon Macs only, so they ship faster. Stable builds still run on Intel Macs.
- New: Swipe sideways with two fingers on the sidebar to switch profile; the sidebar follows your fingers. ⌥⌘→ and ⌥⌘← work too.
- New: Drag a tab up onto your favorites to add it there.
- Improved: When your Mac runs low on memory, or more than 30 tabs are awake, Koru puts the least recently used tabs to sleep, and loading pages uses less battery.
- Improved: Smoother motion everywhere: tabs grow in and fade out, the selection glides between tabs and profiles, ⌘T rises into place, and cards slide in at the bottom of the sidebar. With Reduce Motion on, things fade instead.
- New: A thin progress line at the top of the page while it loads, also with the sidebar hidden.
- New: With no tabs open, the page says how to start instead of staying blank.
- Improved: VoiceOver names every button, reads a tab's state (loading, asleep, opened by an agent) and each ⌘T result as you move through them.
- Fixed: The selected tab no longer looks darker than the sidebar in Dark Mode.
- Fixed: ⌘T fits in narrow windows.
- Improved: Downloads is a Liquid Glass card like the others, and tooltips show your own keyboard shortcuts.
- New: A short welcome tour on first launch: pick where the sidebar goes, which pages get calmer, and your search engine. "Welcome to Koru" in ⌘T shows it again.

## 67
_2026-12-16_

- Improved: Pages that change a lot, like web apps, run faster with the ad blocker on.
- Improved: Nightly builds are for Apple silicon Macs only, so they ship faster. Stable builds still run on Intel Macs.
- New: Swipe sideways with two fingers on the sidebar to switch profile; the sidebar follows your fingers. ⌥⌘→ and ⌥⌘← work too.
- New: Drag a tab up onto your favorites to add it there.
- Improved: Pages load faster with cookie banner rejection on: each page gets only the rules for its own site.
- Improved: When your Mac runs low on memory, or more than 30 tabs are awake, Koru puts the least recently used tabs to sleep, and loading pages uses less battery.
- Improved: Pages opened in a new tab start loading right away, instead of after the window redraws.
- Improved: Clearing downloads can be undone: Undo shows for 5 seconds, and ⌘Z works too.
- Fixed: A sign-in popup that closes itself no longer closes the whole window; Koru goes back to the page that opened it.
- Fixed: Screen sharing works in Meet, Zoom, Teams and Discord, with macOS's own picker.
- New: Sites that ask for a user name and password before the page (routers, intranets) show a sign-in sheet.
- Improved: Google, Microsoft and Apple sign-in pages stay Safari when Koru presents as Chrome, so they don't call it unsafe.
- Fixed: The Print button on web pages (tickets, boarding passes) opens the print panel.

## 63
_2026-12-16_

- Improved: Pages load faster with cookie banner rejection on: each page gets only the rules for its own site.
- Improved: Pages opened in a new tab start loading right away, instead of after the window redraws.
- Fixed: Links opened with ⌘-click now line up below the page in the order you opened them.
- Improved: Closing a tab you just opened from a link takes you back to the page that opened it.
- Improved: ⌘⇧T, or ⌘Z, puts a closed tab back where it was.
- Improved: Addresses pasted from an email open even when wrapped over lines or in quotes.
- Improved: Closed ⌘T by mistake? Open it again within a minute and what you typed is still there.
- Improved: Downloads show progress on the Dock icon, and Finder shows where each file came from.
- Improved: Clearing downloads can be undone: Undo shows for 5 seconds, and ⌘Z works too.
- Fixed: A sign-in popup that closes itself no longer closes the whole window; Koru goes back to the page that opened it.
- Fixed: Screen sharing works in Meet, Zoom, Teams and Discord, with macOS's own picker.
- New: Sites that ask for a user name and password before the page (routers, intranets) show a sign-in sheet.
- Improved: Google, Microsoft and Apple sign-in pages stay Safari when Koru presents as Chrome, so they don't call it unsafe.
- Fixed: The Print button on web pages (tickets, boarding passes) opens the print panel.

## 60
_2026-12-16_

- New: Agents see a page as a short outline with buttons and fields to act on, using far fewer tokens than a screenshot.
- Improved: Agents read long pages a slice at a time, skip text hidden from you, and are told the page's words are the website's, not yours.
- New: Agents can press keys (Enter, Tab, arrows, shortcuts) and wait for something to show on a page.
- New: Koru is measured every week against Safari, Chrome, Zen and Dia (speed, memory, energy). Results on the benchmarks page.
- Fixed: A link opened while Koru is closed now opens once Koru starts.
- New: Watch a page. In ⌘T, type "watch price below 80" or "watch back in stock", and Koru tells you with a notification when it happens.
- Fixed: Links opened with ⌘-click now line up below the page in the order you opened them.
- Improved: Closing a tab you just opened from a link takes you back to the page that opened it.
- Improved: ⌘⇧T, or ⌘Z, puts a closed tab back where it was.
- Improved: Addresses pasted from an email open even when wrapped over lines or in quotes.
- Improved: Closed ⌘T by mistake? Open it again within a minute and what you typed is still there.
- Improved: Downloads show progress on the Dock icon, and Finder shows where each file came from.
- Improved: Several agents can work at once, each in its own tab, without moving each other.
- New: Confetti the first time Koru opens after an update.
- Improved: What's New is easier to read: the build and its date, then lines under New, Improved and Fixed in full width.
- New: Release Notes shows every build's notes in one place. Open it from What's New or ⌘T "Release Notes".

## 59
_2026-12-16_

- New: Agents see a page as a short outline with buttons and fields to act on, using far fewer tokens than a screenshot.
- Improved: Agents read long pages a slice at a time, skip text hidden from you, and are told the page's words are the website's, not yours.
- New: Agents can press keys (Enter, Tab, arrows, shortcuts) and wait for something to show on a page.
- New: Koru is measured every week against Safari, Chrome, Zen and Dia (speed, memory, energy). Results on the benchmarks page.
- Fixed: A link opened while Koru is closed now opens once Koru starts.
- New: Watch a page. In ⌘T, type "watch price below 80" or "watch back in stock", and Koru tells you with a notification when it happens.
- Improved: Several agents can work at once, each in its own tab, without moving each other.
- New: Confetti the first time Koru opens after an update.
- Improved: What's New is easier to read: the build and its date, then lines under New, Improved and Fixed in full width.
- New: Release Notes shows every build's notes in one place. Open it from What's New or ⌘T "Release Notes".

## 52
_2026-12-16_

## 49

- New: Make Koru the default browser from Settings › General or ⌘T.
- New: Inspect Element (⌥⌘I or right-click) opens the Web Inspector.
- New: Develop menu. Show JavaScript Console (⌥⌘C), user agent for this site, Empty Caches (⌥⌘E).
- New: Agents can read a page's console and its errors.
- New: Find in page. ⌘F shows the find bar, ⌘G and ⌘⇧G go to the next and previous match.
- New: Print (⌘P) and Save as PDF… in the File menu.
- New: HTTPS first. http:// addresses load securely when the site supports it.
- New: Private browsing, like a temporary profile. Hover the profile icons and click the eye, or press ⌘⇧N: no history, no saved tabs or cookies, gone when you close it, and agents can't see it.

## 48

- Fixed: ⇧⌘D works on a page that was already open when Koru started or when Dark pages was turned on.

## 47

- Improved: Typing in the command bar (⌘T) is about five times faster with many tabs open.
- New: Dark pages only darkens pages that are light, and you can turn that off in Settings › Features. ⇧⌘D makes the site you're on dark, or not, and remembers it.
- New: Send Feedback. ⌘T "Send Feedback" or Help › Send Feedback… reports a bug or suggests an idea on GitHub, with a screenshot if you want.
- New: Import from Arc. Your spaces, pinned tabs and folders, favorites, history and sign-ins come over in one click, from the sidebar or ⌘T.
- New: Import from Chrome and Safari: history, bookmarks and sign-ins.
- New: Tracking parameters like fbclid, gclid and utm_ are removed from links before they load.
- New: Clear Cookies and Website Data, for one site or all, in ⌘T and Settings › Websites.
- New: Koru sends Global Privacy Control on macOS 27, asking sites not to sell or share your data.
- Improved: Site icons load without cookies or a shared cache, and Clear History forgets them.
- New: Koru has a website with downloads, full documentation for every feature and command, release notes and a Journal: saissaken.github.io/koru

## 41

- New: Crash reports stay on your Mac. ⌘T Report a Crash opens one as a GitHub issue for you to read and send.

## 39

- Improved: Agents' background tabs load and respond faster.

## 38

- New: Koru has its own icon: a fern frond unfolding, in Liquid Glass on macOS 26 and later.

## 37

- New: ⇧⌘C copies the page address and shows "Link Copied".
- New: Settings › Keyboard Shortcuts. Give any command the keys you like, remove keys, or reset them. ⌘T shows each command's key.

## 36

- Fixed: Agents' screenshots of background tabs no longer time out now and then.
- New: Cookie banners are rejected for you. If a site breaks, ⌘T "Reject or Allow Cookie Banners on This Site".

## 33

- New: Share sign-ins with agents. Pick sites in Settings › Agents, and agents use those sign-ins in their own profile without seeing anything else.
- New: Connect ChatGPT. Koru gives ChatGPT a secret address through a Cloudflare tunnel, for an hour at a time.
- Improved: Agents can click and type inside iframes, like cookie banners, and inside web components, with real clicks and typing where the page allows.
- New: Click the lock to see if a site is secure, its certificate and its cookies. HTTP sites say "Not Secure".

## 31

- New: Drag tabs, favorites and profiles in the sidebar to reorder them, with a light tap on the trackpad.
- Fixed: Clicking a favorite no longer shows its tab twice; the tab lives in the favorite.

## 30

## 29

- Improved: The sidebar uses Liquid Glass too: address, favorites, profiles and What's New.

## 28

- New: Site permissions. Sites ask before using your camera, microphone or location, and Koru remembers your answer. Change it in Settings › Websites or ⌘T "Allow Camera on…".
- New: Web notifications. Sites you allow, like mail or chat, can show macOS notifications while their tab is open.

## 27

- New: Sites that always open in a profile. On the site, ⌘T "Always Open Site in Profile", or Settings › Profiles.

## 25

- New: Downloads. Files go to your Downloads folder; ⌥⌘L or ⌘T "Downloads" shows them.
- Improved: No title bar. The window buttons share the sidebar's top row with back, forward, reload and a sidebar button, on either side.
- Improved: New Tab sits above the tab list, always in reach.
- Fixed: Dragging in the sidebar no longer moves the whole window.
- New: With the sidebar hidden (⌘S), push the pointer to the edge and it slides in over the page.
- New: ⌘Q asks before quitting. Turn it off in Settings › General.
- New: Settings › General can turn off swiping between pages.
- Improved: What's New now appears at the bottom of the sidebar and stays until you close it.
- Improved: Updates download quietly. "Restart to Update" appears in the sidebar; Koru never restarts on its own.
- Fixed: ⌘T puts the cursor in the search field right away.
- New: History. ⌘T finds pages you visited; ⌘T "Clear History" forgets them.
- New: Ad blocker, on by default. If a site breaks, ⌘T "Block or Allow Ads on This Site".
- Improved: Settings look like System Settings, with a sidebar and search, and fit on any screen.
- Fixed: Koru 0.1.0 could fail to open on some Macs.
- New: Release notes. After an update Koru shows what changed; ⌘T "What's New" shows it again.
- New: Split view. Two tabs side by side: ⌘\ or ⌘T "Split View"; drag the gap to resize.
- New: Agents can find, click, type, scroll and take screenshots on pages, in their own background tabs, without taking your focus.
- New: Agent profile. Give agents a profile of their own in Settings › Agents, so they never touch your tabs or sign-ins.
- Improved: Koru now uses Liquid Glass on macOS 26 and later. Settings get back and forward buttons (⌘[ and ⌘]) like System Settings.
- Improved: One number per version: Koru 21, Koru 22… Stable is a build we picked after testing it.
- Improved: Koru presents as the Safari on your Mac, so sites no longer call it outdated.
- New: Present as Chrome, Firefox or Edge, everywhere or on one site, for sites that only accept those: ⌘T "Present as".
- New: Native error pages when a site can't load, instead of a blank tab. Offline pages retry when you're back online.
- Fixed: Back and Forward keep working after Koru restarts or a tab sleeps.
- Fixed: A page that kept crashing in the background reloaded without end, so sites like GitHub could block Koru for too many requests.

## 0.1.0

- New: Agents. Connect Claude, Claude Code or Codex in Settings › Agents; they work in their own background tabs.
- New: Follow and Stop. Watch what an agent does, live, or pause it.
- New: The `koru` command line, inside the app.
- New: Everything runs from ⌘T: type "sidebar", "reload", "dark" or "nightly".
- New: Dark pages for light sites, on by default.
- New: Profiles with separate sign-ins, favorites, sleeping tabs and the command bar.
- Fixed: Koru no longer crashes at launch, and updates no longer repeat.
