# frozen_string_literal: true

require "spec_helper"
require "yaml"

RSpec.describe "Binary distribution" do
  it "covers five platforms and packages only complete Ruby ABI sets" do
    require_relative "../script/native"
    workflow = YAML.safe_load_file(".github/workflows/native.yml")
    jobs = workflow.fetch("jobs")
    targets = jobs.fetch("compile").fetch("strategy").fetch("matrix")
    expect(targets.fetch("ruby")).to eq(Native::ABIS)
    expect(targets.fetch("target").map { |t| t.fetch("platform") }).to match_array(Native::PLATFORMS)
    expect(jobs.fetch("package").fetch("needs")).to eq("compile")
    expect(jobs.fetch("verify").fetch("needs")).to eq("package")
    expect { Native.package("arm64-darwin", "missing") }.to raise_error(ArgumentError, /missing/)
  end

  it "types event records rather than returning an untyped hash" do
    expect(File.read("sig/ratatui.rbs")).to include("def self.read: () -> event", "type: :key", "type: :mouse")
  end
end

RSpec.describe "GitHub release" do
  it "publishes verified tag builds only, with symbols and hashes" do
    release = YAML.safe_load_file(".github/workflows/native.yml").fetch("jobs").fetch("release")
    expect(release.fetch("needs")).to match_array(%w[compile package verify])
    expect(release.fetch("if")).to include("github.event_name == 'push'", "refs/tags/v")
    expect(release.fetch("permissions")).to eq("contents" => "write")
    commands = release.fetch("steps").filter_map { |step| step["run"] }.join
    expect(commands).to include("gh release create", "--verify-tag", "symbols", "SHA256SUMS")
  end
end
