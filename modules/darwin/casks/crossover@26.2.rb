
cask "crossover@26.2" do
  version "26.2.0"
  sha256 :no_check

  url "https://media.codeweavers.com/pub/crossover/cxmac/demo/crossover-#{version}.zip"

  name "CrossOver"
  desc "Tool to run Windows software"
  homepage "https://www.codeweavers.com/products/crossover-mac/"

  auto_updates true
  depends_on :macos

  app "CrossOver.app"
end

