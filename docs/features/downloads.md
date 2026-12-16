## Downloads

- Links with `download`, attachments and files a page can't show are saved to the Downloads
  folder. A name that's taken gets a number, like Finder: `report 2.pdf`. Names can't escape the
  folder or start with a dot.
- A small panel in the page's top corner shows the last downloads with progress. It opens when a
  download starts and hides a few seconds after the last one ends. ⌥⌘L or ⌘T "Downloads"
  (`downloads.show`) shows it again. It drops in from the top like the other cards; its close
  button and Esc run `downloads.hide`. A download in progress reads "12 MB of 40 MB" when its size
  is known. Toasts show below the panel while it's open.
- Click a finished download to open it; the magnifier shows it in Finder; the ✕ cancels one in
  progress. From ⌘T: "Open Download", "Show Download in Finder", "Cancel Download", "Clear
  Downloads", and "Download This Page" (`downloads.start`).
- The list (up to 50) is kept between launches. Downloads running when Koru quit show as
  interrupted. Clearing the list never deletes files, and it doesn't ask: a toast says how many
  were cleared, with Undo for 5 seconds. ⌘Z (Edit › Undo Clear Downloads) works after it fades,
  and ⌘T "Undo" (`toast.undo`) while it shows. Undo puts them back in their places, below
  downloads that started since.
- Agents can start, list and cancel downloads (`downloads.start` uses the profile's sign-ins).
  Their downloads don't open the panel. Opening or revealing files is user-only.
- A failed or cancelled download shows a Resume button (⌘T "Resume Download", `downloads.resume`).
  It continues where it stopped when WebKit kept the partial download in this launch, and
  otherwise starts again from its address.
- Settings › General › Download folder chooses where files go (`settings.downloadFolder`).
  The folder picked in the panel stays allowed across launches (a security-scoped bookmark); a
  path given by command works only where the sandbox already lets Koru write, and is refused
  with an explanation otherwise. If the folder goes away, files go to Downloads.
- "Ask where to save each file" (`settings.askWhereToSave`) opens a save panel for every download,
  starting in the download folder. Agents' downloads never ask.
- Only the page itself can download: a hidden frame can't drop files on you. Koru marks every
  finished download as coming from the internet (the quarantine flag, with the site it came
  from), so Gatekeeper checks apps, scripts and installers before they first open.
- Like Safari: Finder shows where a finished file came from (Get Info › Where from; the web
  address without any user name or password; never for private browsing), the Dock's Downloads stack bounces, and the Koru
  icon in the Dock shows a progress bar while files download.
