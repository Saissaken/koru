## Spoofing and drive-by protection

What Koru does so a page can't pass itself off as another site, or act on your Mac without you.
The rest of each area (downloads, site information, permissions) is in [FEATURES.md](../FEATURES.md).

### Address bar

- The address shows the site the way no other site can copy: hosts in other scripts as punycode
  (`xn--pple-43d.com`), a port other than the usual one (`bank.com:8443`), only "data:" for a
  data address, and the end of a long host, which is the part a site can't choose.
- A popup shows no address until its page arrives, so the page that opened it can't write into it
  under another site's name.
- A page that another page wrote (`about:blank`, `data:`, `blob:`) says so in the site popover,
  instead of "doesn't come from the internet".

### Downloads

- Names lose direction marks and invisible characters, and can't hide their extension behind a
  row of spaces. A file that runs something dressed as a document loses the disguise:
  `invoice.pdf.command` is saved as `invoice_pdf.command`.
- A page may start one download by itself. For more, Koru asks "Allow … to download several
  files?" once; a tab that isn't on screen gets no more. The count stays while the tab stays on
  the same site, so reloading doesn't reset it. Downloads you start yourself never count.

### Permissions and dialogs

- Only HTTPS pages (and plain HTTP on this Mac) can ask or use a permission, so a plain HTTP copy
  of a site, which anyone on the network can rewrite, never gets what its HTTPS site was allowed.
- JavaScript dialogs (`alert`, `confirm`, `prompt`) show only for the tab on screen; others are
  answered at once. From a page's second dialog on, the sheet has "Don't show more dialogs from
  this page", which lasts while the tab stays on that site.
- `prompt()` shows the site, the page's question and a text field with the page's suggested
  text, selected. Return answers the text; Esc or Cancel answers nothing (`null`).

### Site icons

- Only PNG, ICO, GIF, JPEG, WebP and SVG icons up to 512 KB are decoded; anything else a site
  sends as its icon is dropped unread.
