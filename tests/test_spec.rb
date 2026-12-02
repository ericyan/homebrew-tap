#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "pathname"
require "tmpdir"

load File.expand_path("../scripts/test", __dir__)

describe TestFormulae do
  it "rejects changed paths outside supported formulae" do
    runner = TestFormulae
    runner.stub(:run, "Formula/new-formula.rb\0") do
      proc do
        runner.changed_packages(Pathname("."), "base", "head")
      end.must_raise RuntimeError
    end
  end

  it "detects formula changes in a real Git repository" do
    Dir.mktmpdir("changed-packages-") do |directory|
      root = Pathname(directory)
      (root / "Formula").mkpath
      system("git", "-C", directory, "init", "-q")
      system("git", "-C", directory, "config", "user.email", "test@example.com")
      system("git", "-C", directory, "config", "user.name", "Test")
      (root / "Formula/mise.rb").write("initial")
      system("git", "-C", directory, "add", ".")
      system("git", "-C", directory, "commit", "-q", "-m", "initial")
      base = `git -C #{directory.dump} rev-parse HEAD`.strip
      (root / "Formula/mise.rb").write("changed")
      system("git", "-C", directory, "add", ".")
      system("git", "-C", directory, "commit", "-q", "-m", "changed")

      TestFormulae.changed_packages(root, base, "HEAD").must_equal ["mise"]
    end
  end

  it "captures successful command output without a working directory" do
    TestFormulae.run(["ruby", "-e", "print 'ok'"], capture_output: true).must_equal "ok"
  end

  it "includes stdout and stderr when a command fails" do
    error = begin
      command = [
        "ruby", "-e",
        "STDOUT.print 'stdout detail'; STDERR.print 'stderr detail'; exit 1"
      ]
      TestFormulae.run(command, capture_output: true)
    rescue RuntimeError => caught
      caught
    end

    error.message.must_include "stdout detail"
    error.message.must_include "stderr detail"
  end

  it "derives tap identity from GitHub repository metadata" do
    env = {"GITHUB_REPOSITORY" => "Example/homebrew-tap"}
    owner, repo_name, tap_name = TestFormulae.tap_identity(Pathname("."), env: env)

    [owner, repo_name, tap_name].must_equal ["example", "homebrew-tap", "example/tap"]
  end

  it "tests formulae with their fully qualified tap name" do
    Dir.mktmpdir("formula-tap-") do |directory|
      tap_dir = Pathname(directory)
      (tap_dir / "Formula").mkpath
      (tap_dir / "Formula" / "mise.rb").write("class Mise < Formula; end")
      commands = []
      runner = TestFormulae
      runner.stub(:ensure_local_tap, ["example/tap", tap_dir, false]) do
        runner.stub(:run, lambda { |command, **_kwargs|
          commands << command
          ""
        }) do
          runner.test_formulae(tap_dir, ["mise"])
        end
      end

      commands.must_include ["brew", "trust", "--formula", "example/tap/mise"]
      commands.must_include ["brew", "style", "--formula", "example/tap/mise"]
    end
  end

  it "untrusts and removes a local tap during cleanup" do
    Dir.mktmpdir("cleanup-tap-") do |directory|
      tap_location = Pathname(directory) / "tap"
      target = Pathname(directory) / "target"
      target.mkpath
      FileUtils.ln_s(target, tap_location)
      commands = []
      runner = TestFormulae
      runner.stub(:run, lambda { |command, **_kwargs|
        commands << command
        ""
      }) do
        runner.cleanup_local_tap(tap_location, ["example/tap/mise"])
      end

      commands.must_include ["brew", "untrust", "--formula", "example/tap/mise"]
      tap_location.exist?.must_equal false
      tap_location.symlink?.must_equal false
    end
  end

  it "requires a formula file before testing it" do
    Dir.mktmpdir("formula-test-") do |directory|
      missing = Pathname(directory) / "missing.rb"
      proc do
        TestFormulae.require_regular_file(missing, "The formula")
      end.must_raise RuntimeError
    end
  end

  it "skips changed formula tests when no formulae changed" do
    runner = TestFormulae
    runner.stub(:changed_packages, []) do
      runner.main(["--changed-only", "--base", "base"]).must_equal 0
    end
  end

  it "requires a base revision for changed-only mode" do
    TestFormulae.main(["--changed-only"]).must_equal 1
  end
end
