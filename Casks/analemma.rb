cask "analemma" do
  version "1.0"
  sha256 "96500a25836834f8489a955f8b370ae9522a2afb72fcb2545da357458cabd21d"

  url "https://github.com/rosenbjerg/analemma/releases/download/v#{version}/Analemma-#{version}-arm64.zip"
  name "Analemma"
  desc "Dims and brightens external monitors with the sun"
  homepage "https://github.com/rosenbjerg/analemma"

  depends_on arch: :arm64
  depends_on macos: ">= :tahoe"

  app "Analemma.app"

  uninstall quit: "dk.analemma"

  zap trash: "~/Library/Application Support/Analemma"
end
