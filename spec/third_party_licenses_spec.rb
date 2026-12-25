# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "tmpdir"
require_relative "../script/native"
require_relative "../script/third_party_licenses"

RSpec.describe "third-party licence notices" do
  let(:notices) { File.read("THIRD_PARTY_LICENSES", encoding: "UTF-8") }

  it "names every crate that is linked into a native gem" do
    linked = ThirdPartyLicenses.linked.map { |name, version| "#{name} #{version}" }
    listed = notices.scan(/^(\S+ \d\S*)\n  licence: /).flatten

    expect(linked.map { |crate| crate.split.first }).to include("ratatui", "image", "crossterm")
    expect(linked - listed).to eq([])
  end

  it "has a text for every entry" do
    references = notices.scan(/^  texts: (.+)$/).flatten
    numbers = notices.scan(/^---- \[(\d+)\] ----$/).flatten

    expect(references.size).to eq(notices.scan(/^  licence: /).size)
    expect(references.join(" ").scan(/\d+/).uniq - numbers).to eq([])
  end

  it "carries the notice of the code adapted from Pi" do
    expect(notices).to include("Copyright (c) 2026 Earendil Inc.")
  end

  it "is packaged in the source gem and in a native gem" do
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    expect(spec.files).to include("THIRD_PARTY_LICENSES")

    Dir.mktmpdir do |dir|
      platform = "x86_64-linux-gnu"
      binaries = Native.abis(platform).map { |abi| "native/#{abi}/ratatui_rb.so" }
      (spec.files + %w[ratatui-rb.gemspec script/native.rb] + binaries).each do |file|
        FileUtils.mkdir_p(File.dirname("#{dir}/#{file}"))
        binaries.include?(file) ? File.write("#{dir}/#{file}", "binary") : FileUtils.cp(file, "#{dir}/#{file}")
      end
      system(RbConfig.ruby, "script/native.rb", "package", platform, chdir: dir, out: File::NULL, exception: true)

      packaged = Gem::Package.new(Dir["#{dir}/*.gem"].fetch(0)).contents
      expect(packaged).to include("THIRD_PARTY_LICENSES", "LICENSE")
    end
  end
end
