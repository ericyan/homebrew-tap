class Mise < Formula
  desc "Development environment and tool version manager"
  homepage "https://mise.jdx.dev/"
  url "https://github.com/jdx/mise/releases/download/v2026.12.12/mise-v2026.12.12-macos-arm64.tar.gz"
  sha256 "18c6c6064fad8fb9c5c76f9c03f76c78e57aecbfd35d58cf1115bc5b69177188"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :monterey

  deny_network_access! :test

  def install
    bin.install "bin/mise"
    doc.install "LICENSE"
    man1.install "man/man1/mise.1"
    lib.mkpath
    (lib/"mise-self-update-instructions.toml").write <<~EOS
      message = "To update mise, run: brew upgrade ericyan/tap/mise"
    EOS

    # Generate completions without loading the installing user's mise configuration.
    ENV.keys.grep(/\A(?:MISE_|XDG_)/).each { |key| ENV.delete(key) }
    (buildpath/"completion-home").mkpath
    ENV["HOME"] = (buildpath/"completion-home").to_s
    ENV["MISE_NO_CONFIG"] = "1"
    ENV["MISE_OFFLINE"] = "1"
    generate_completions_from_executable(bin/"mise", "completion")
  end

  def caveats
    <<~EOS
      Shell activation is not enabled automatically. Configure it for your shell
      after installing.
    EOS
  end

  test do
    ENV.keys.grep(/\A(?:MISE_|XDG_)/).each { |key| ENV.delete(key) }
    ENV["MISE_NO_CONFIG"] = "1"
    ENV["MISE_OFFLINE"] = "1"
    ENV["XDG_CONFIG_HOME"] = (testpath/"config").to_s
    ENV["XDG_DATA_HOME"] = (testpath/"data").to_s
    ENV["XDG_STATE_HOME"] = (testpath/"state").to_s

    ln_s bin/"mise", testpath/"mise"
    assert_match version.to_s, shell_output("\"#{testpath}/mise\" --version")
    assert_match "#compdef mise", shell_output("\"#{testpath}/mise\" completion zsh")
    output = shell_output("\"#{testpath}/mise\" self-update #{version} --no-plugins 2>&1", 1)
    assert_match "brew upgrade ericyan/tap/mise", output
    assert_match "installed via a package manager, cannot update", output
  end
end
