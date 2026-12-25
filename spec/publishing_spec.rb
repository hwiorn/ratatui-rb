# frozen_string_literal: true

require "yaml"
require "digest"
require "tmpdir"

RSpec.describe "RubyGems publication" do
  it "isolates OIDC to the tag-only post-release job" do
    jobs = YAML.safe_load_file(".github/workflows/native.yml").fetch("jobs")
    publish = jobs.fetch("publish")
    expect(publish.fetch("needs")).to eq("release")
    expect(publish.fetch("environment")).to eq("release")
    expect(publish.fetch("permissions")).to eq("contents" => "read", "id-token" => "write")
    expect(publish.fetch("if")).to include("github.event_name == 'push'", "refs/tags/v")
    expect(publish.fetch("steps").map { |s| s["uses"] }.compact.join).to include("rubygems/configure-rubygems-credentials@")
  end

  it "installs and checks the source gem before anything is released" do
    jobs = YAML.safe_load_file(".github/workflows/native.yml").fetch("jobs")
    steps = jobs.fetch("source").fetch("steps")
    script = steps.filter_map { |s| s["run"] }.join("\n")
    expect(script).to include("gem build ratatui-rb.gemspec --strict", "gem install ./ratatui-rb-",
                              "script/verify_native.rb")
    upload = steps.find { |s| s["uses"]&.start_with?("actions/upload-artifact@") }
    expect(upload.dig("with", "name")).to eq("gem-source")

    # What is released is the file that was installed, not another build of it.
    release = jobs.fetch("release")
    expect(release.fetch("needs")).to include("source")
    expect(release.fetch("steps").filter_map { |s| s["run"] }.join).not_to include("gem build")
  end

  it "skips exact uploads and rejects remote conflicts or local tampering" do
    require_relative "../script/publish"
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        files = Publisher.names("1.2.3")
        expect(files.size).to eq(10)
        files.each { |name| File.write(name, name) }
        sums = files.to_h { |f| [f, Digest::SHA256.file(f).hexdigest] }
        expect(Publisher.pending("1.2.3", sums, {})).to eq(files)
        expect(Publisher.pending("1.2.3", sums, sums)).to be_empty
        expect(Publisher.pending("1.2.3", sums, sums.slice(files.first))).to eq(files.drop(1))
        expect { Publisher.pending("1.2.3", sums, { files.last => "invalid" }) }.to raise_error(/conflict/)
        File.write(files.first, "changed")
        expect { Publisher.pending("1.2.3", sums, {}) }.to raise_error(/checksum/)
      end
    end
  end
end
