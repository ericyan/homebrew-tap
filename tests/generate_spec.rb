#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "minitest/autorun"
require "pathname"
require "tmpdir"

load File.expand_path("../scripts/generate", __dir__)

ROOT = Pathname(__dir__).parent

describe GenerateFormula do
  let(:archive_hash) { Digest::SHA256.hexdigest("an archive, never executed or extracted") }

  before do
    @tmpdir = Dir.mktmpdir("generator-spec-")
  end

  after do
    FileUtils.remove_entry(@tmpdir) if File.exist?(@tmpdir)
  end

  def herdr_manifest(version = "1.2.4", checksum = archive_hash)
    metadata = GenerateFormula::HerdrMetadata.new
    {
      "version" => version,
      "generation" => 1,
      "targets" => {
        "macos-aarch64" => {
          "url" => metadata.herdr_url(version),
          "sha256" => checksum
        }
      }
    }
  end

  def mise_manifest(version = "1.2.4")
    metadata = GenerateFormula::MiseMetadata.new
    names = [metadata.mise_name(version), "SHASUMS256.txt", "SHASUMS256.txt.minisig"]
    {
      "tag_name" => "v#{version}",
      "draft" => false,
      "prerelease" => false,
      "published_at" => "2020-01-01T00:00:00Z",
      "assets" => names.map do |name|
        {
          "name" => name,
          "state" => "uploaded",
          "browser_download_url" => metadata.mise_url(version, name)
        }
      end
    }
  end

  it "gets Herdr release details from the latest manifest" do
    latest = herdr_manifest
    metadata = GenerateFormula::HerdrMetadata.new
    metadata.define_singleton_method(:load_json) { |_url, _hosts| latest }

    release = metadata.fetch

    release[:version].must_equal "1.2.4"
    release[:url].must_equal metadata.herdr_url("1.2.4")
    release[:sha256].must_equal archive_hash
  end

  it "rejects invalid Herdr release manifests" do
    latest = herdr_manifest
    latest["targets"]["macos-aarch64"]["sha256"] = "not-a-checksum"
    metadata = GenerateFormula::HerdrMetadata.new
    metadata.define_singleton_method(:load_json) { |_url, _hosts| latest }

    proc { metadata.fetch }.must_raise RuntimeError

    latest = herdr_manifest
    latest["generation"] = true
    metadata.define_singleton_method(:load_json) { |_url, _hosts| latest }
    proc { metadata.fetch }.must_raise RuntimeError

    latest = herdr_manifest
    versioned = latest.merge("generation" => 2)
    metadata.define_singleton_method(:load_json) do |url, _hosts|
      url.end_with?("latest.json") ? latest : versioned
    end
    proc { metadata.fetch }.must_raise RuntimeError
  end

  it "gets mise release details and verifies a signed checksum manifest" do
    latest = mise_manifest
    metadata = GenerateFormula::MiseMetadata.new
    metadata.define_singleton_method(:load_json) { |_url, _hosts| latest }

    checksums = "#{archive_hash}  ./#{metadata.mise_name("1.2.4")}\n"
    metadata.define_singleton_method(:download) do |url, _hosts, _limit, _timeout|
      url.end_with?("SHASUMS256.txt") ? checksums : "signature"
    end
    metadata.define_singleton_method(:verify_minisign) { |_checksums, _signature| nil }

    release = metadata.fetch

    release[:version].must_equal "1.2.4"
    release[:sha256].must_equal archive_hash
  end

  it "rejects draft mise releases" do
    latest = mise_manifest
    latest["draft"] = true
    metadata = GenerateFormula::MiseMetadata.new
    metadata.define_singleton_method(:load_json) { |_url, _hosts| latest }

    proc { metadata.fetch }.must_raise RuntimeError
  end

  it "generates a formula from verified release information" do
    root = Pathname(@tmpdir)
    (root / "templates").mkpath
    (root / "Formula").mkpath
    FileUtils.cp(ROOT / "templates/herdr-core.rb.erb", root / "templates/herdr-core.rb.erb")

    release = {
      version: "1.2.4",
      url: GenerateFormula::HerdrMetadata.new.herdr_url("1.2.4"),
      sha256: archive_hash
    }
    metadata = GenerateFormula::HerdrMetadata.new
    metadata.define_singleton_method(:fetch) { release }
    expected_hash = archive_hash
    metadata.define_singleton_method(:download) do |_url, _hosts, _limit, _timeout, digest_only: false|
      digest_only ? expected_hash : "an archive, never executed or extracted"
    end

    GenerateFormula::HerdrMetadata.stub(:new, metadata) do
      GenerateFormula.main(["herdr-core"], root).must_equal 0
    end

    text = (root / "Formula/herdr-core.rb").read
    text.must_include 'version "1.2.4"'
    text.must_include archive_hash
  end

  it "does not write a formula when the archive checksum differs" do
    release = {
      version: "1.2.4",
      url: GenerateFormula::HerdrMetadata.new.herdr_url("1.2.4"),
      sha256: archive_hash
    }
    metadata = GenerateFormula::HerdrMetadata.new
    metadata.define_singleton_method(:fetch) { release }
    metadata.define_singleton_method(:download) do |_url, _hosts, _limit, _timeout, digest_only: false|
      digest_only ? "0" * 64 : "archive"
    end

    GenerateFormula::HerdrMetadata.stub(:new, metadata) do
      GenerateFormula.main(["herdr-core"], Pathname(@tmpdir)).must_equal 1
    end

    (Pathname(@tmpdir) / "Formula/herdr-core.rb").exist?.must_equal false
  end

  it "renders formulas in the project's Homebrew style" do
    herdr = (ROOT / "templates/herdr-core.rb.erb").read
    mise = (ROOT / "templates/mise.rb.erb").read

    herdr.must_include "depends_on arch: :arm64"
    herdr.must_include "depends_on :macos"
    mise.must_include "depends_on arch: :arm64"
    mise.must_include "depends_on macos: :monterey"
    mise.must_include 'version "<%= version %>"'
    mise.wont_include "shells:"
  end

  it "rejects oversized redirect response bodies" do
    response = Net::HTTPRedirection.new("1.1", "302", "Found")
    response["location"] = "https://github.com/x"
    response.define_singleton_method(:read_body) do |&block|
      block.call("x" * (65 * 1024))
    end

    http = Object.new
    http.define_singleton_method(:use_ssl=) { |_value| nil }
    http.define_singleton_method(:open_timeout=) { |_value| nil }
    http.define_singleton_method(:read_timeout=) { |_value| nil }
    http.define_singleton_method(:max_retries=) { |_value| nil }
    http.define_singleton_method(:request) { |_request, &block| block.call(response) }

    Net::HTTP.stub(:new, http) do
      proc do
        GenerateFormula::Metadata.new.download("https://github.com/a", ["github.com"], 100, 1)
      end.must_raise RuntimeError
    end
  end

  it "streams successful downloads without executing archives" do
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response["content-length"] = "3"
    response["content-encoding"] = "identity"
    response.define_singleton_method(:read_body) do |&block|
      block.call("abc")
    end

    http = Object.new
    http.define_singleton_method(:use_ssl=) { |_value| nil }
    http.define_singleton_method(:open_timeout=) { |_value| nil }
    http.define_singleton_method(:read_timeout=) { |_value| nil }
    http.define_singleton_method(:max_retries=) { |_value| nil }
    http.define_singleton_method(:request) { |_request, &block| block.call(response) }

    Net::HTTP.stub(:new, http) do
      GenerateFormula::Metadata.new.download("https://github.com/x", ["github.com"], 100, 1).must_equal "abc"
    end
  end

  it "rejects duplicate JSON fields and non-JSON values" do
    metadata = GenerateFormula::Metadata.new
    metadata.define_singleton_method(:download) { |_url, _hosts, _limit, _timeout| '{"version":"1","version":"2"}' }
    proc { metadata.load_json("https://api.github.com/x", ["api.github.com"]) }.must_raise RuntimeError

    metadata.define_singleton_method(:download) { |_url, _hosts, _limit, _timeout| '{"x":NaN}' }
    proc { metadata.load_json("https://api.github.com/x", ["api.github.com"]) }.must_raise RuntimeError
  end

  it "shows usage and fails for an invalid package argument" do
    GenerateFormula.main([]).must_equal 1
  end
end
