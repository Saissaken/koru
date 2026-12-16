cask "mac-browser@nightly" do
  version :latest
  sha256 :no_check

  url "https://github.com/Saissaken/mac-browser/releases/download/nightly/MacBrowser.zip"
  name "Mac Browser Nightly"
  desc "Nightly build of Mac Browser, from every change on main"
  homepage "https://github.com/Saissaken/mac-browser"

  conflicts_with cask: "mac-browser"

  depends_on macos: ">= :sequoia"

  app "MacBrowser.app"

  # Builds are signed ad hoc until there is an Apple Developer ID.
  postflight do
    system_command "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "#{appdir}/MacBrowser.app"]
  end

  zap trash: [
    "~/Library/Containers/com.saissaken.macbrowser",
  ]
end
