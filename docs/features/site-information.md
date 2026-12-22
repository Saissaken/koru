## Site information (the lock)

- The lock before the address shows the site's information; a click no longer opens the
  address for editing. ⌘T "Site Information" (`site.info`) does the same.
- The lock tells the connection apart: secure (HTTPS), partly secure (HTTPS page with HTTP
  parts), **Not Secure** (plain HTTP, in orange) and **Not Private** (a certificate WebKit
  refused, in red). Pages on this Mac or the local network show no warning.
- The popover shows who the certificate was issued to and by, and until when; "Show
  Certificate" opens the system certificate viewer (`site.certificate`).
- It counts the site's cookies in this profile and clears its cookies and data after asking
  (`site.clearData`). It switches the ad blocker for the site and shows when the site uses the
  camera or microphone.
- Invalid certificates are always refused; there's no way to continue anyway.
- Agents get the same facts from `site.info`, and can only open `http` and `https` addresses.
- The popover lists its sections plainly, separated by lines, and shows the site's permissions
  (Ask, Allow or Block), like Settings › Websites. Clearing data says what it cleared.
