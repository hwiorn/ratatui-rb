# frozen_string_literal: true
require "spec_helper"
require "tmpdir"
require "fileutils"
require "rubygems/package"

RSpec.describe "Optional native binary packages" do
  it "requires every ABI and preserves runtime dependencies without installer compilation" do
    require_relative "../script/extension_native"
    %w[image tachyonfx].each do |name|
      Dir.mktmpdir do |dir|
        root = File.expand_path("gems/ratatui-#{name}")
        FileUtils.cp_r("#{root}/.", dir)
        Dir.chdir(dir) do
          expect { ExtensionNative.package(name, "x86_64-linux-gnu", "native") }.to raise_error(ArgumentError, /missing/)
          Native.abis("x86_64-linux-gnu").each do |abi|
            FileUtils.mkdir_p("native/#{abi}")
            File.write("native/#{abi}/#{ExtensionNative.binary_name(name)}.so", "binary")
          end
          file = ExtensionNative.package(name, "x86_64-linux-gnu", "native")
          package = Gem::Package.new(file)
          spec = package.spec
          expect(spec.platform).to eq(Gem::Platform.new("x86_64-linux-gnu"))
          expect(spec.extensions).to eq([])
          expect(spec.dependencies.map(&:name)).to include("ratatui-rb")
          expect(spec.dependencies.map(&:name)).not_to include("rb_sys")
          expect(package.contents).to include("LICENSE", "THIRD_PARTY_LICENSES", "sig/ratatui-#{name}.rbs", "lib/ratatui/#{ExtensionNative.binary_name(name)}.rb")
          expect(package.contents.grep(%r{\Aext/})).to be_empty
          Native.abis("x86_64-linux-gnu").each do |abi|
            expect(package.contents).to include("lib/ratatui/#{abi}/#{ExtensionNative.binary_name(name)}.so")
          end
        end
      end
    end
  end
  it "builds and verifies the exact same platform/ABI roster as core before release" do
    require "yaml"
    core = YAML.safe_load_file(".github/workflows/native.yml").fetch("jobs")
    jobs = YAML.safe_load_file(".github/workflows/extension-native.yml").fetch("jobs")
    expect(jobs.fetch("compile").dig("strategy", "matrix")).to eq(core.fetch("compile").dig("strategy", "matrix"))
    expect(jobs.fetch("verify").dig("strategy", "matrix")).to eq(core.fetch("verify").dig("strategy", "matrix"))
    expect(jobs.fetch("package").dig("strategy", "matrix")).to eq(core.fetch("package").dig("strategy", "matrix"))
    expect(jobs.fetch("verify").fetch("steps").filter_map { |step| step["run"] }.join).to include("verify_extension_native.rb")
    expect(jobs.fetch("release").fetch("needs")).to match_array(%w[compile package verify])
  end

  it "ships notices for the actual linked upstream crates, without core-only Pi attribution" do
    %w[image tachyonfx].each do |name|
      text = File.read("gems/ratatui-#{name}/THIRD_PARTY_LICENSES")
      expect(text).to start_with("Third-party notices for ratatui-#{name}")
      expect(text).to include(name == "image" ? "ratatui-image " : "tachyonfx ")
      expect(text).not_to include("Pi, whose image resizing")
    end
  end

  it "uses explicit gem roots so artifact extraction preserves each package namespace" do
    require "yaml"
    jobs = YAML.safe_load_file(".github/workflows/extension-native.yml").fetch("jobs")
    upload = jobs.fetch("compile").fetch("steps").find { |step| step["uses"].to_s.start_with?("actions/upload-artifact@") }
    expect(upload.dig("with", "path")).to include("gems/ratatui-image/native", "gems/ratatui-tachyonfx/native")
    expect(upload.dig("with", "path")).not_to include("ratatui-*")
    expect(jobs.fetch("release").fetch("steps").none? { |step| step["run"].to_s.include?("gem push") }).to be(true)
  end

  it "uses Ruby's configured make command on every build platform" do
    %w[image tachyonfx].each do |name|
      source = File.read("gems/ratatui-#{name}/Rakefile")
      expect(source).to include('RbConfig::CONFIG.fetch("MAKE", "make")')
      expect(source).not_to include('sh "make"')
    end
  end

  it "keeps symbols in a distinct directory for each Ruby ABI" do
    source = File.read("script/native.rb")
    expect(source).to include('"symbols/#{abi}"')
    expect(source).to include('"symbols/#{abi}/#{name}.debug"')
  end

  it "builds optional libraries without resolving the root development bundle" do
    require "yaml"
    steps = YAML.safe_load_file(".github/workflows/extension-native.yml").dig("jobs", "compile", "steps")
    commands = steps.filter_map { |step| step["run"] }.join("\n")
    expect(commands).not_to include("bundle install", "bundle exec rake")
    expect(commands).to include("gem install rb_sys", "ruby -S rake compile")
  end

  it "budgets both emulated native builds without removing ARM verification" do
    require "yaml"
    job = YAML.safe_load_file(".github/workflows/extension-native.yml").dig("jobs", "compile")
    expect(job.fetch("timeout-minutes").to_s).to include("arm-linux-gnueabihf", "120")
  end

  it "keeps next release versions distinct from existing published artifacts" do
    plan = File.read("docs/requirements/post-release-release-plan.md")
    expect(plan).to include("core0.6.3", "0.1.1", "not by relabeling 0.1.0")
  end

  it "pins the follow-up core and changed extension release versions" do
    require_relative "../lib/ratatui/version"
    expect(Ratatui::VERSION).to eq("0.6.5")
    { "image" => "0.1.3", "tachyonfx" => "0.1.3", "interact" => "0.1.1", "textarea" => "0.1.2", "tui-widgets" => "0.1.2" }.each do |name, version|
      expect(Gem::Specification.load("gems/ratatui-#{name}/ratatui-#{name}.gemspec").version.to_s).to eq(version)
    end
  end

  it "names the released core wherever it is installed or checked" do
    require_relative "../lib/ratatui/version"
    named = {
      ".github/workflows/extension-native.yml" => /ratatui-rb --version (\d[\d.]*\d)/,
      "script/extension_container.sh" => /ratatui-rb --version (\d[\d.]*\d)/,
      "script/verify_extension_native.rb" => /== "(\d+\.\d+\.\d+)"/,
      "README.md" => /gem "ratatui-rb", "~> (\d[\d.]*\d)"/
    }
    found = named.to_h { |path, pattern| [path, File.read(path).scan(pattern).flatten.uniq] }
    expect(found).to eq(named.transform_values { [Ratatui::VERSION] })
  end

  it "names the same author in every gem" do
    gemspecs = Dir["*.gemspec"] + Dir["gems/*/*.gemspec"]
    expect(gemspecs.size).to eq(7)
    gemspecs.each do |path|
      spec = Dir.chdir(File.dirname(path)) { Gem::Specification.load(File.basename(path)) }
      expect([spec.authors, Array(spec.email)]).to eq([["Tim Lee"], ["hwiorn@gmail.com"]]), path
    end
  end

  # A release container has no git, so this reads the patterns themselves. One
  # without a slash before its end matches in every directory.
  it "ignores what installing and building any of the gems leaves behind" do
    patterns = File.readlines(".gitignore", chomp: true)
    expect(patterns).to include("Gemfile.lock", "tmp/", "vendor/", ".bundle/", "*.dSYM/", "*.bundle", "*.so",
                                "target/", "pkg/", "mkmf.log", ".sitearchdir.*", "**/ext/*/Makefile")
  end

  it "gives emulated ARM builds of the core as long as those of the extensions" do
    require "yaml"
    limits = %w[native extension-native].map do |name|
      YAML.safe_load_file(".github/workflows/#{name}.yml").dig("jobs", "compile", "timeout-minutes").to_s
    end
    expect(limits).to all(include("arm-linux-gnueabihf", "120"))
  end

  it "binds tagged optional binaries to the exact released core" do
    require "yaml"
    workflow = YAML.safe_load_file(".github/workflows/extension-native.yml")
    expect(workflow.fetch("on").fetch("push").fetch("tags")).to include("optional-native-v*")
    jobs = workflow.fetch("jobs")
    commands = jobs.values.flat_map { |job| job.fetch("steps").filter_map { |step| step["run"] } }.join("\n")
    expect(commands).to include('GITHUB_REF_NAME', 'ratatui-rb', '0.6.5', 'verify_extension_native.rb')
    expect(commands).not_to include('gem install ratatui-rb --version "~> 0.6"')
  end

  it "runs the tagged-source gate in Bash after Ruby setup on both matrix jobs" do
    require "yaml"
    jobs = YAML.safe_load_file(".github/workflows/extension-native.yml").fetch("jobs")
    %w[compile verify].each do |job|
      steps = jobs.fetch(job).fetch("steps")
      gate_index = steps.index { |step| step["run"].to_s.include?("GITHUB_REF_NAME") }
      setup_index = steps.index { |step| step["uses"].to_s.start_with?("ruby/setup-ruby@") }
      expect(gate_index).to be > setup_index
      expect(steps.fetch(gate_index).fetch("shell")).to eq("bash")
    end
  end

end
