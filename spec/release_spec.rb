# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"
require "yaml"
require "zlib"
require_relative "support/pty"

RSpec.describe "Source gem release" do
  it "runs the README headless example against the extension" do
    example = File.read("README.md")[/## Headless example\s+```ruby\n(.*?)```/m, 1]
    expect(example).not_to be_nil
    output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-e", example)
    expect(status.success?).to be(true), output
    expect(output.strip).to eq("Hello")
  end

  # REQ-RTUI-7
  it "passes the existing performance spec" do
    command = [RbConfig.ruby, Gem.bin_path("rspec-core", "rspec"), "spec/performance_spec.rb"]
    output, status = Open3.capture2e(*command)
    expect(status.success?).to be(true), output
    expect(output).to include(" 0 failures")
  end

  it "describes every new feature in the README or a CHANGELOG" do
    text = ["README.md", "CHANGELOG.md"].select { |name| File.exist?(name) }.map { |name| File.read(name) }.join
    features = %w[enable_bracketed_paste disable_bracketed_paste enable_keyboard_enhancement
                  disable_keyboard_enhancement :paste :release synchronized: frame.cell set_cell_style
                  ImageData.fit formats: enable_mouse(motion: disable_mouse]
    expect(features.reject { |feature| text.include?(feature) }).to eq([])
  end

  it "explains the new features on the concept pages they extend" do
    pages = {
      "docs/concepts/event-handling.md" => %w[enable_bracketed_paste enable_keyboard_enhancement :paste :release
                                              enable_mouse(motion:],
      "docs/concepts/backends.md" => %w[disable_bracketed_paste disable_keyboard_enhancement synchronized:
                                        set_cell_style disable_mouse]
    }
    missing = pages.to_h { |page, features| [page, features.reject { |feature| File.read(page).include?(feature) }] }
    expect(missing).to eq(pages.to_h { |page, _| [page, []] })
  end

  it "runs the README examples that restyle cells" do
    examples = File.read("README.md").scan(/```ruby\n(.*?)```/m).flatten.grep(/set_cell_style/)
    expect(examples).not_to be_empty
    examples.each do |example|
      output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-e", example)
      expect(status.success?).to be(true), output
    end
  end

  # A PNG of one colour, for the example that reads "photo.png".
  def flat_png(width, height)
    chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
    pixels = Zlib::Deflate.deflate(("\0".b + ([220, 30, 30].pack("C*") * width)) * height)
    "\x89PNG\r\n\x1a\n".b + chunk.call("IHDR".b, [width, height, 8, 2, 0, 0, 0].pack("NNC5")) +
      chunk.call("IDAT".b, pixels) + chunk.call("IEND".b, "".b)
  end

  # Runs a documentation example in `directory`. One that opens the real terminal
  # runs in a PTY, where a paste, Shift+Enter and then q are typed into it.
  def run_example(example, directory)
    setup = "$LOAD_PATH.unshift(#{File.expand_path('lib').inspect}); Dir.chdir(#{directory.inspect})\n"
    unless example.include?("Terminal.new")
      output, status = Open3.capture2e(RbConfig.ruby, "-e", setup + example)
      return expect(status.success?).to(be(true), output)
    end

    ready = "$stdout.write(#{PtyHelpers::READY.inspect}); $stdout.flush\n"
    pty_session(setup + ready + example, keyboard: :supported, input: "\e[200~pasted\e[201~\e[13;2uq")
  end

  it "runs every example of the new features as written",
     skip: (Gem.win_platform? && "needs a Unix PTY") do
    pages = ["README.md", "docs/concepts/event-handling.md", "docs/concepts/backends.md"]
    calls = /enable_bracketed_paste|enable_keyboard_enhancement|enable_mouse\(motion|Thread\.new|synchronized:|set_cell_style|ImageData/
    examples = pages.map { |page| File.read(page).scan(/```ruby\n(.*?)```/m).flatten.grep(calls) }
    expect(examples.map(&:size)).to all(be_positive)
    Dir.mktmpdir do |directory|
      File.binwrite(File.join(directory, "photo.png"), flat_png(2400, 1200))
      examples.flatten.each { |example| run_example(example, directory) }
    end
  end

  # A shared runner's speed says nothing about the extension. Emulation also
  # changes what peak memory reads.
  it "leaves the speed examples out of every job, and the memory ones out of the emulated ARM job too" do
    test = YAML.load_file(".github/workflows/ci.yml").fetch("jobs").fetch("test")
    compile = YAML.load_file(".github/workflows/native.yml").fetch("jobs").fetch("compile")
    emulated = "matrix.target.platform == 'arm-linux-gnueabihf'"
    expect(test.fetch("env")).to include("SPEC_OPTS" => "--tag ~native_speed")
    expect(compile.fetch("env")).to include(
      "SPEC_OPTS" => "${{ #{emulated} && '--tag ~native_speed --tag ~native_memory' || '--tag ~native_speed' }}"
    )
    # A step's own value would take the place of its job's.
    steps = test.fetch("steps") + compile.fetch("steps")
    expect(steps.filter_map { |step| step.dig("env", "SPEC_OPTS") }).to be_empty
    expect(File.read("script/container.sh")).to include("-e SPEC_OPTS")
  end

  it "checks the signatures against the extension in CI" do
    steps = YAML.load_file(".github/workflows/ci.yml").fetch("jobs").fetch("test").fetch("steps")
    expect(steps.filter_map { |step| step["run"] }).to include("script/check-types")
  end

  it "packages the patched crate that the workspace builds with" do
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    sources = Dir["crates/crossterm/src/**/*.rs"]
    expect(sources).not_to be_empty
    notes = ["crates/crossterm/RATATUI_RB.md", "crates/crossterm/ratatui-rb.patch"]
    expect(spec.files).to include("crates/crossterm/Cargo.toml", "crates/crossterm/LICENSE", *notes, *sources)
  end

  it "compares the patched crate with the published one in CI" do
    steps = YAML.load_file(".github/workflows/ci.yml").fetch("jobs").fetch("test").fetch("steps")
    expect(steps.filter_map { |step| step["run"] }).to include("ruby script/check_crossterm.rb")
  end

  it "names the files of the crate folder that the published crate does not have" do
    require_relative "../script/check_crossterm"
    Dir.mktmpdir do |folder|
      FileUtils.mkdir_p("#{folder}/src")
      %w[LICENSE RATATUI_RB.md ratatui-rb.patch src/lib.rs src/extra.rs .hidden README.md].each do |name|
        File.write("#{folder}/#{name}", name)
      end
      expect(CrosstermCheck.strays(folder, %w[LICENSE src/lib.rs])).to eq(%w[.hidden README.md src/extra.rs])
    end
  end

  it "links the packaged documentation and includes native build inputs" do
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    expect(spec.metadata["documentation_uri"]).to eq("#{spec.homepage}/tree/main/docs")
    expect(spec.files).to include("Cargo.lock", "Cargo.toml", "ext/ratatui_rb/src/lib.rs",
                                  "ext/ratatui_rb/Cargo.toml", *spec.extensions, "LICENSE")
  end
end
