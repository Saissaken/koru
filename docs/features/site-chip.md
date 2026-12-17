## Site chip

- With the sidebar hidden, nothing else on screen names the site. When the page moves to another
  site, or another tab comes to the front, a small glass chip at the page's top edge shows the host
  and the same lock or warning as the address pill, then fades after 2 seconds. Pages of the same
  site don't bring it back, unless its connection turns unsafe (HTTPS to plain HTTP).
- Clicking it runs `site.info`: the sidebar comes back with the site's information.
- It never shows with the sidebar visible, over a video playing full screen, or while a toast
  is at the top of the page. VoiceOver reads the host, and says when the connection isn't secure.
- One timer per showing, cancelled by the next; nothing runs while it's away. With Reduce Motion
  it only fades. The rules live in `SiteChip` (BrowserCore).
