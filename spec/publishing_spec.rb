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

  describe "of the extension gems" do
    let(:jobs) { YAML.safe_load_file(".github/workflows/extension-publish.yml").fetch("jobs") }

    it "gives OIDC only to the job that pushes prepared files" do
      publish = jobs.fetch("publish")
      expect(publish.fetch("needs")).to eq("prepare")
      expect(publish.fetch("environment")).to eq("release")
      expect(publish.fetch("permissions")).to eq("contents" => "read", "id-token" => "write")
      expect(publish.fetch("steps").filter_map { |step| step["run"] }.join).not_to include("gem build", "prepare")
      prepare = jobs.fetch("prepare")
      expect(prepare.fetch("if")).to include("refs/tags/optional-native-v")
      expect(prepare.fetch("permissions")).to eq("contents" => "read", "actions" => "read")
    end

    it "takes binaries only from a successful tag run of the same commit and installs the source gems" do
      script = jobs.fetch("prepare").fetch("steps").filter_map { |step| step["run"] }.join("\n")
      expect(script).to include("headSha", "$GITHUB_SHA|success|push|Optional native binary gems", "sha256sum -c SHA256SUMS",
                                "gem install ratatui-rb --version \"$(ruby -r ./lib/ratatui/version", "rustup default stable",
                                "verify_extension_native.rb source", "publish_extensions.rb prepare dist \"$GITHUB_REF_NAME\"")
      expect(script).not_to include("${{")
    end

    it "lists one source gem for each extension and every platform of the native ones" do
      require_relative "../script/publish_extensions"
      versions = ExtensionPublisher.versions
      expect(versions.keys).to match_array(Dir["gems/*/"].map { |path| File.basename(path) })
      pure = ExtensionPublisher.files(versions, native: false)
      expect(pure).to contain_exactly(*%w[interact spinner textarea tui-widgets].map do |name|
        "ratatui-#{name}-#{versions.fetch("ratatui-#{name}")}.gem"
      end)
      all = ExtensionPublisher.files(versions, native: true)
      expect(all.size).to eq(4 + 2 * 10)
      image = versions.fetch("ratatui-image")
      expect(all).to include("ratatui-image-#{image}.gem", "ratatui-image-#{image}-arm64-darwin.gem")
      expect(all.index("ratatui-image-#{image}.gem")).to be > all.index("ratatui-image-#{image}-arm64-darwin.gem")
    end

    it "prepares nothing for another tag or without one of the binaries" do
      require_relative "../script/publish_extensions"
      version = ExtensionPublisher.versions.fetch("ratatui-image")
      tag = "optional-native-v#{version}"
      Dir.mktmpdir do |dir|
        expect { ExtensionPublisher.prepare(dir, "optional-native-v0.0.1") }.to raise_error(/tag does not match/)
        File.write("#{dir}/ratatui-image-#{version}-arm64-darwin.gem", "x")
        expect { ExtensionPublisher.prepare(dir, tag) }.to raise_error(/missing binaries: .*ratatui-tachyonfx/)
        expect(Dir["#{dir}/*"].size).to eq(1)
      end
    end

    it "takes binaries, and not source gems, as a sign of a native release" do
      require_relative "../script/publish_extensions"
      Dir.mktmpdir do |dir|
        expect(ExtensionPublisher.native?(dir)).to be(false)
        File.write("#{dir}/ratatui-spinner-0.1.0.gem", "")
        expect(ExtensionPublisher.native?(dir)).to be(false)
        File.write("#{dir}/ratatui-image-0.1.2-x86_64-darwin.gem", "")
        expect(ExtensionPublisher.native?(dir)).to be(true)
      end
    end

    it "checks a source install without the demands on a binary" do
      script = File.read("script/verify_extension_native.rb")
      expect(script.index('ARGV == ["source"]')).to be < script.index("source fallback instead of binary")
      expect(script).to include("FadeTo", "ProtocolImage")
    end

    it "skips what is published and rejects a changed binary, a wrong sum and a wrong set" do
      require_relative "../script/publish_extensions"
      files = ["ratatui-image-1.2.3-arm64-darwin.gem", "ratatui-image-1.2.3.gem"]
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          files.each { |name| File.write(name, name) }
          sums = files.to_h { |file| [file, Digest::SHA256.file(file).hexdigest] }
          pending = ->(remote, expected = files, given = sums) { ExtensionPublisher.pending(expected, given, remote) }
          expect(pending.call({})).to eq(files)
          expect(pending.call(sums)).to be_empty
          # Each run packs the source gem anew, so its bytes may differ.
          expect(pending.call({ files.last => "other" })).to eq([files.first])
          expect { pending.call({ files.first => "other" }) }.to raise_error(/conflict/)
          expect { pending.call({}, files + ["x.gem"]) }.to raise_error(/package set/)
          expect { pending.call({}, files, sums.slice(files.first)) }.to raise_error(/package set/)
          File.write(files.last, "changed")
          expect { pending.call({}) }.to raise_error(/checksum/)
        end
      end
    end
  end
end
