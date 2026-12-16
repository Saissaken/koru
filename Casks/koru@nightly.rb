cask "koru@nightly" do
  version :latest
  sha256 :no_check

  url "https://github.com/Saissaken/koru/releases/download/nightly/Koru.zip"
  name "Koru Nightly"
  desc "Nightly build of Koru, from every change on main"
  homepage "https://github.com/Saissaken/koru"

  conflicts_with cask: "koru"

  # Koru updates itself with Sparkle; brew upgrade leaves it alone.
  auto_updates true

  depends_on macos: ">= :sequoia"

  app "Koru.app"

  # Builds are signed ad hoc until there is an Apple Developer ID.
  postflight do
    system_command "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "#{appdir}/Koru.app"]
  end

  zap trash: [
    "~/Library/Containers/com.saissaken.koru",
  ]
end
