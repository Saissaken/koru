cask "koru" do
  version "331"
  sha256 "189986ba3f321baf921cc532a2647d783123b5d2ecb4b27193ee2246fe7a30a2"

  url "https://github.com/Saissaken/koru/releases/download/v#{version}/Koru.zip"
  name "Koru"
  desc "Quiet browser built on WebKit"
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
