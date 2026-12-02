class HerdrCore < Formula
  desc "Persistent terminal runtime for Herdr"
  homepage "https://herdr.dev/core/"
  url "https://releases.herdr.dev/core/0.1.23/herdr-core-macos-aarch64.tar.gz"
  version "0.1.23"
  sha256 "42627cb9328d181b80aaa82f64e4f404fd7df12f9f8c723269d7208d5ea76d09"
  license "Apache-2.0"

  depends_on arch: :arm64
  depends_on :macos

  deny_network_access! :test

  def install
    libexec.install "Herdr Core.app"
    executable = libexec/"Herdr Core.app/Contents/MacOS/herdr-core"
    bin.install_symlink executable
    bin.install_symlink executable => "hc"
    doc.install "LICENSE", "THIRD-PARTY-NOTICES"
  end


  test do
    ENV.keys.grep(/\A(?:HC_|XDG_)/).each { |key| ENV.delete(key) }
    ENV["HC_SOCKET"] = (testpath/"unused.sock").to_s
    ENV["XDG_CONFIG_HOME"] = (testpath/"config").to_s
    ENV["XDG_DATA_HOME"] = (testpath/"data").to_s
    ENV["XDG_STATE_HOME"] = (testpath/"state").to_s

    assert_equal "hc #{version}", shell_output("\"#{bin}/herdr-core\" --version").strip
    assert_equal "hc #{version}", shell_output("\"#{bin}/hc\" --version").strip
    assert_equal (doc/"THIRD-PARTY-NOTICES").read, shell_output("\"#{bin}/hc\" --licenses")
  end
end
