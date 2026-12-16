cask "mac-browser" do
  version :latest
  sha256 :no_check

  url "https://github.com/Saissaken/mac-browser/releases/latest/download/MacBrowser.zip"
  name "Mac Browser"
  desc "Fast, minimal browser for Mac built on WebKit"
  homepage "https://github.com/Saissaken/mac-browser"

  conflicts_with cask: "mac-browser@nightly"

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
