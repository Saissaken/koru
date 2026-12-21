## WebRTC IP protection

- Calls and other WebRTC connections can't show your IP address, even with a VPN. Every
  connection a page makes is relay-only: it goes through the site's TURN servers, so no STUN
  request and no local or other-network address reaches the site. Frames the page makes get the
  same protection before the page can use them.
- Calls on sites with TURN servers, like Google Meet and Microsoft Teams, keep working. A site
  without them can't connect: a badge by the address says a connection was stopped.
- ⌘T › Allow WebRTC on This Site (`webRTC.allowForSite`) lets the site and its subdomains make
  direct connections again; run it again to protect the site. People only: agents can't change it.
  `webRTC.status` says whether the current site is protected and lists the allowed sites.
- On by default. Settings › Features › WebRTC IP protection turns it off everywhere.
