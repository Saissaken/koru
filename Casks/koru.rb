cask "koru" do
  version "25"
  sha256 "98d9f0165cd5f76379b98e8f549ef79cf1c85ed553bf23ec6214cff0ed244fcc"

  url "https://github.com/Saissaken/koru/releases/download/v#{version}/Koru.zip"
  name "Koru"
  desc "Fast, minimal browser for Mac built on WebKit"
  homepage "https://github.com/Saissaken/koru"

  # Koru updates itself with Sparkle, on the channel chosen in Settings › Updates
  # (Stable or Nightly). brew upgrade leaves it alone.
  auto_updates true

  depends_on macos: :sequoia

  app "Koru.app"

  # Builds are signed ad hoc until there is an Apple Developer ID.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Koru.app"]
  end

  zap trash: [
    "~/Library/Containers/com.saissaken.koru",
  ]
end
