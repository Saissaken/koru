## Reset Koru

- Settings › General › Reset Koru…, or ⌘T › Reset Koru (`app.reset`), starts over like a new
  install, welcome tour included. It asks first, and Return doesn't confirm. Agents and the `koru`
  command line can't run it.
- Goes: every profile with its tabs, history, favorites, containers, cookies and website data,
  extensions and what they store, connected agents, site rules, shortcuts, settings, caches, the
  copy kept to go back a version, and the proxy passwords Koru saved in the Keychain.
- Stays: files you downloaded, other browsers' data, and your update channel (Nightly stays
  Nightly). What macOS keeps about Koru stays too: the default browser and the camera, microphone
  and notification permissions, in System Settings. An agent you had connected needs connecting again.
- Koru quits and opens again. The new one waits for the old one to quit, then deletes everything
  before it reads any of it. If it doesn't open by itself, the reset happens the next time you open
  Koru. If the old one never quits, nothing is deleted and Koru says so. With an update ready, the
  update installs first.
- On a Mac, CI checks a real reset with `-SmokeOnly appReset`.
