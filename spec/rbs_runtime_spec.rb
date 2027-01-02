# frozen_string_literal: true

require "spec_helper"
require "rbconfig"
require "rbs"
require "tmpdir"
require_relative "support/pty"

# The public methods of Ratatui's modules and classes that the signatures in a
# directory do not declare.
module RbsCoverage
  def self.unsigned(directory)
    loader = RBS::EnvironmentLoader.new
    loader.add(path: Pathname(directory))
    env = RBS::Environment.from_loader(loader).resolve_type_names
    builder = RBS::DefinitionBuilder.new(env: env)
    modules(Ratatui).flat_map { |owner| missing(owner, env, builder) }.sort
  end

  # Optional gems add constants under Ratatui; a core-only signature check
  # must ignore their namespaces without silently ignoring new core APIs.
  OPTIONAL_NAMESPACES = ["Ratatui::TextArea", "Ratatui::Interact", "Ratatui::Spinner",
                         "Ratatui::Image", "Ratatui::Tachyonfx", "Ratatui::Widgets::TuiWidgets",
                         "Ratatui::Widgets::Card", "Ratatui::Widgets::Popup",
                         "Ratatui::Widgets::Equalizer", "Ratatui::Widgets::BoxChar",
                         "Ratatui::Widgets::BigText", "Ratatui::Widgets::BigTextFonts",
                         "Ratatui::Widgets::DisplayWidth", "Ratatui::Widgets::QRCode",
                         "Ratatui::Widgets::ScrollView", "Ratatui::Widgets::ScrollViewState",
                         "Ratatui::Widgets::TextPrompt"].freeze

  def self.modules(owner)
    nested = owner.constants(false).map { |name| owner.const_get(name) }.grep(Module)
    nested.reject! { |inner| OPTIONAL_NAMESPACES.include?(inner.name) }
    [owner, *nested.select { |inner| inner.name&.start_with?("#{owner.name}::") }.flat_map { |inner| modules(inner) }]
  end

  def self.missing(owner, env, builder)
    *path, name = owner.name.split("::").map(&:to_sym)
    type = RBS::TypeName.new(name: name, namespace: RBS::Namespace.new(path: path, absolute: true))
    return [owner.name] unless env.class_decls.key?(type)

    instance = builder.build_instance(type).methods
    singleton = builder.build_singleton(type).methods
    owner.public_instance_methods(false).reject { |method| instance.key?(method) }
         .map { |method| "#{owner.name}##{method}" } +
      owner.singleton_methods(false).reject { |method| singleton.key?(method) }
           .map { |method| "#{owner.name}.#{method}" }
  end
end

# REQ-RTUI-8: a method without a signature, or one whose signature does not match
# what it returns, fails.
RSpec.describe "RBS signatures" do
  let(:signature_file) { File.expand_path("../sig/ratatui.rbs", __dir__) }

  # Yields a signature directory in which `from` reads `to`.
  def changed_signatures(from, to)
    text = File.read(signature_file)
    expect(text.scan(from).size).to eq(1)
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "ratatui.rbs"), text.sub(from, to))
      yield directory
    end
  end

  # What the runtime check says about Frame#cell when its return type is wrong.
  def wrong_return_report
    # Terminal and Buffer have a cell method too: this is the first one in Frame.
    frame_cell = /(^  class Frame\n.*?def cell: \(Integer x, Integer y\) -> )Cell\?/m
    changed_signatures(frame_cell, "\\1Integer") do |directory|
      script = <<~'RUBY'
        require "rbs"
        require "rbs/test"
        require "ratatui"
        loader = RBS::EnvironmentLoader.new
        loader.add(path: Pathname(ARGV[0]))
        env = RBS::Environment.from_loader(loader).resolve_type_names
        RBS::Test::Tester.new(env: env).install!(Ratatui::Frame, sample_size: 100, unchecked_classes: [])
        Ratatui::Terminal.test(2, 1).draw do |frame|
          frame.cell(0, 0)
          print "accepted"
        rescue RBS::Test::Tester::TypeError => e
          print e.message
        end
      RUBY
      lib = File.expand_path("../lib", __dir__)
      IO.popen([RbConfig.ruby, "-I", lib, "-e", script, directory], &:read)
    end
  end

  it "keeps core signature coverage when optional gems are already loaded" do
    paths = %w[ratatui-textarea ratatui-tui-widgets ratatui-interact ratatui-spinner].map { |name| File.expand_path("../gems/#{name}/lib", __dir__) }
    $LOAD_PATH.unshift(*paths)
    begin
      require "ratatui/textarea"
      require "ratatui/tui_widgets"
      require "ratatui/interact"
      require "ratatui/spinner"
      expect(RbsCoverage.unsigned(File.dirname(signature_file))).to be_empty
    ensure
      paths.each { |path| $LOAD_PATH.delete(path) }
    end
  end

  it "has a signature for every public method" do
    unsigned = RbsCoverage.unsigned(File.dirname(signature_file))
    expect(unsigned).to be_empty, "new methods without RBS: #{unsigned.join(', ')}"
  end

  it "reports a new method whose signature is missing" do
    changed_signatures(/^ *def set_cell_style:.*\n/, "") do |directory|
      expect(RbsCoverage.unsigned(directory)).to include("Ratatui::Frame#set_cell_style")
    end
  end

  it "fails on a signature with the wrong return type" do
    expect(wrong_return_report).to include("ReturnTypeError")
  end

  it "names the method and the expected type when a signature is wrong" do
    expect(wrong_return_report).to include("Ratatui::Frame#cell", "::Integer")
  end
end

# RBS's runtime checker installs its hooks on Ruby's `end`, which classes defined
# by a C extension never reach. So the class is installed by hand, in a child
# process that keeps the hooks away from the other specs.
RSpec.describe "RBS runtime check", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:mode_methods) do
    %i[enable_bracketed_paste disable_bracketed_paste
       enable_keyboard_enhancement disable_keyboard_enhancement
       enable_mouse disable_mouse]
  end

  # Calls draw, with and without its keyword, and each mode method on a checked
  # terminal; a call that does not match its signature ends the child and fails the
  # example.
  def checked_calls(terminal, keyboard:)
    pty_eval(<<~RUBY, keyboard: keyboard)
      require "rbs"
      require "rbs/test"
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(#{File.expand_path("../sig", __dir__).inspect}))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      RBS::Test::Tester.new(env: env).install!(Ratatui::Terminal, sample_size: 100, unchecked_classes: [])

      terminal = #{terminal}
      terminal.draw { |frame| frame.area }
      terminal.draw(synchronized: true) { |frame| frame.area }
      terminal.enable_mouse(motion: :all)
      methods = #{mode_methods.inspect}
      results = methods.to_h { |name| [name, terminal.public_send(name)] }
      # A method of the C extension has no source location until a hook wraps it.
      unhooked = [:draw, *methods].select { |name| Ratatui::Terminal.instance_method(name).source_location.nil? }
      # A wrong argument on purpose: the check must be the one to reject it.
      wrong = Ratatui::Terminal.test(2, 1)
      violations = [-> { wrong.line(0.0) }, -> { wrong.draw(synchronized: 1) { |frame| frame.area } },
                    -> { wrong.enable_mouse(motion: :wheel) }].map do |call|
        call.call
        nil
      rescue RBS::Test::Tester::TypeError => e
        e.class.name
      end
      terminal.close
      { unhooked: unhooked, supported: results[:enable_keyboard_enhancement], violations: violations }
    RUBY
  end

  it "accepts the paste event Events.read returns" do
    checked = read_checked("\e[200~text\e[201~")
    expect(checked).to eq(unhooked: false, event: { type: :paste, text: "text" })
  end

  it "accepts the colour scheme event Events.read returns" do
    checked = read_checked("\e[?997;2n")
    expect(checked).to eq(unhooked: false, event: { type: :color_scheme_changed, scheme: :light })
  end

  # The event Events.read returns for `input`, with the check on the module.
  def read_checked(input)
    pty_eval(<<~RUBY, input: input)
      require "rbs"
      require "rbs/test"
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(#{File.expand_path("../sig", __dir__).inspect}))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      RBS::Test::Tester.new(env: env).install!(Ratatui::Events, sample_size: 100, unchecked_classes: [])

      terminal = Ratatui::Terminal.new
      terminal.enable_bracketed_paste
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      event = Ratatui::Events.read
      terminal.close
      { unhooked: Ratatui::Events.method(:read).source_location.nil?, event: event }
    RUBY
  end

  it "accepts the frame cell methods and rejects a style that is not one" do
    checked = pty_eval(<<~RUBY)
      require "rbs"
      require "rbs/test"
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(#{File.expand_path("../sig", __dir__).inspect}))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      RBS::Test::Tester.new(env: env).install!(Ratatui::Frame, sample_size: 100, unchecked_classes: [])

      found = {}
      Ratatui::Terminal.test(2, 1).draw do |frame|
        found[:inside] = frame.cell(0, 0).class.name
        found[:outside] = frame.cell(2, 0)
        frame.set_cell_style(0, 0, Ratatui::Style.new)
        found[:violation] = begin
          frame.set_cell_style(0, 0, "red")
          nil
        rescue RBS::Test::Tester::TypeError => e
          e.class.name
        end
      end
      found[:unhooked] = %i[cell set_cell_style].select do |name|
        Ratatui::Frame.instance_method(name).source_location.nil?
      end
      found
    RUBY
    expect(checked).to eq(inside: "Ratatui::Cell", outside: nil,
                          violation: "RBS::Test::Tester::TypeError", unhooked: [])
  end

  [
    ["a supporting terminal", "Ratatui::Terminal.new", :supported, true],
    ["an unsupporting terminal", "Ratatui::Terminal.new", :unsupported, false],
    ["a test terminal", "Ratatui::Terminal.test(8, 2)", :supported, false]
  ].each do |name, terminal, keyboard, supported|
    it "accepts draw and what the mode methods return on #{name}" do
      checked = checked_calls(terminal, keyboard: keyboard)
      expect(checked).to eq(unhooked: [], supported: supported, violations: ["RBS::Test::Tester::TypeError"] * 3)
    end
  end

  it "accepts ImageData.fit and rejects a limit that is not an Integer" do
    checked = pty_eval(<<~'RUBY'.sub("SIG", File.expand_path("../sig", __dir__).inspect))
      require "rbs"
      require "rbs/test"
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(SIG))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      RBS::Test::Tester.new(env: env).install!(Ratatui::ImageData, sample_size: 100, unchecked_classes: [])

      # A 1x1 24 bit BMP.
      header = [58, 0, 54, 40, 1, 1, 1, 24, 0, 4, 0, 0, 0, 0].pack("VVVVl<l<vvVVVVVV")
      bytes = "BM".b + header + "\0\0\xff\0".b
      result = Ratatui::ImageData.fit(bytes, max_width: 1, max_height: 1, max_bytes: 100)
      converted = Ratatui::ImageData.fit(bytes, max_width: 1, max_height: 1, max_bytes: 200,
                                         formats: ["image/png"])
      wrong = [{ max_width: "1" }, { formats: "image/png" }].map do |argument|
        Ratatui::ImageData.fit(bytes, max_width: 1, max_height: 1, max_bytes: 100, **argument)
        nil
      rescue RBS::Test::Tester::TypeError => e
        e.class.name
      end
      { mime_types: [result.mime_type, converted.mime_type], violations: wrong,
        unhooked: Ratatui::ImageData.method(:fit).source_location.nil? }
    RUBY
    expect(checked).to eq(mime_types: ["image/bmp", "image/png"],
                          violations: ["RBS::Test::Tester::TypeError"] * 2, unhooked: false)
  end
end
