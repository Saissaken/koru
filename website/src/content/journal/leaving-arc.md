---
title: "Arc shuts down December 22: how to move to Koru"
description: Arc stops working on December 22, 2026. How to bring your spaces, pinned tabs, favorites, history, bookmarks and sign-ins into Koru, and what stays behind.
date: 2026-12-16
updated: 2026-12-22
author: The Koru team
tags: [arc, import, migration, guide]
draft: false
---

Arc stops working on Mac and Windows on December 22, 2026. The Browser Company announced it on
October 22 and points Arc users to Dia, its newer browser. If you would rather move to a native
Mac browser with no account, Koru can import your Arc spaces, pinned tabs and folders,
favorites, history, bookmarks and sign-ins in one step. This guide shows how, and says plainly
what doesn't come over.

## What happens to Arc

According to The Browser Company's announcement, as reported by TechCrunch and 9to5Mac:

- New Arc accounts can no longer be created.
- On December 22, 2026, Arc stops working entirely on Mac and Windows.
- Accounts are deactivated, and personal data is deleted within 30 days.

Koru reads the files Arc keeps on your Mac. We don't know what Arc will do with those files on
December 22, so **import before then**, while Arc still works.

## What comes over from Arc

- **Each space becomes a profile** in Koru, with its own cookies, sign-ins and tabs. If you
  prefer, Koru can instead make one profile per Arc profile, with a folder for each space
  (press ⌘T and choose **Import Arc Spaces as Folders**).
- **Pinned tabs**, with their nested folders. Folders show as headers in the tab list.
- **Tabs in a split view** stay together.
- **Open tabs** (Arc's Today tabs) come after the pinned ones.
- **Favorites** from Arc's top grid go into every profile made from that Arc profile.
- **History**, the latest 5,000 pages.
- **Bookmarks.** They are also added to history, so ⌘T finds them as you type.
- **Sign-ins.** Cookies come over, so you stay signed in to most sites. Expired cookies are
  skipped.

If Koru still has only its first, untouched profile, the first imported profile replaces it.
A name that's already taken gets " (Arc)" added, like "Work (Arc)".

## How to import

1. **Install Koru** with Homebrew, or download it from GitHub. The
   [install guide](/koru/docs/install/) has both, and the first-open step for downloads.
   Then choose **Nightly** in Settings › Updates and let Koru restart: the current stable build,
   Koru 25, doesn't have the import yet. Nightly needs an Apple silicon Mac.
2. **Open Koru.** A card at the bottom of the sidebar offers to import. You can also press ⌘T
   and choose **Import from Arc**.
3. **Allow the Keychain prompt.** Arc keeps the key to its cookies in your login Keychain, under
   "Arc Safe Storage". macOS asks you once whether Koru may read it. That key stays in memory for
   that one import and is never saved.
4. **Check your profiles.** Switch between them with ⌃1 to ⌃9, or in the profile switcher at the
   bottom of the sidebar.

Arc can stay open while you import. Koru copies Arc's files to a temporary folder before it
reads them and never changes the originals.

Only you can start an import. Agents and the `koru` command line can't, because an import reads
your sign-ins. Results give counts only, never cookie values.

## What doesn't come over

- **Saved passwords.** Koru doesn't import passwords, and it can't fill from Apple Passwords or
  use passkeys yet: that needs an Apple Developer ID the project doesn't have yet. Move your
  passwords to the Passwords app or your password manager before December 22.
- **Extensions.** Arc's extensions don't come over, so install them again. Koru runs Chrome
  extensions from the Chrome Web Store, but not all of them yet: links to a desktop app (native
  messaging, which some password managers use) and automatic updates are still missing.
- **Arc-only features.** Anything that exists only in Arc stays behind.
- **Sync.** Koru has no sync. Each Mac imports on its own.

## Honest caveats

- **The Keychain prompt is the one step we couldn't test in CI**, because our build machines
  don't have Arc. If macOS refuses Koru's request, the import still brings over everything else,
  and the result tells you why sign-ins were skipped.
- **Some sites keep sign-ins outside cookies.** A few store them in the page's own storage, which
  isn't imported. Sign in to those again.
- **Koru is young.** Some basics, like find in page and printing, are still in progress. Read
  [what works today and what doesn't](/koru/journal/introducing-koru/) before you switch.

## If you want a backup

Before December 22, consider exporting your spaces and tabs from Arc's own settings, as
WindowsForum's migration guide describes. A backup costs nothing and keeps your options open,
whichever browser you move to.

## Also importing from Chrome or Safari

The same import reads Chrome (each profile, with history, bookmarks and sign-ins) and Safari
(history, bookmarks, Reading List and sign-ins). Safari needs Full Disk Access; Koru opens that
page of System Settings when it's missing. Press ⌘T and choose **Import from Chrome** or
**Import from Safari**.

## Sources

- [TechCrunch: Arc browser sunsets December 22 as The Browser Company doubles down on Dia](https://techcrunch.com/2026/10/22/arc-browser-sunsets-december-22-as-the-browser-company-doubles-down-on-dia/)
- [9to5Mac: Arc browser gets a sunset date and users have two months to move on](https://9to5mac.com/2026/10/22/arc-browser-gets-a-sunset-date-and-users-have-two-months-to-move-on/)
- [WindowsForum: Dia 1.3 for Windows adds Mac sync as Arc shutdown nears, with migration guide](https://windowsforum.com/news/dia-1-3-for-windows-adds-mac-sync-as-arc-shutdown-nears-migration-guide.449711/)
