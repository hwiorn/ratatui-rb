# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# RBS's runtime checker installs its hooks on Ruby's `end`, which classes defined
# by a C extension never reach. So the class is installed by hand, in a child
# process that keeps the hooks away from the other specs.
RSpec.describe "RBS runtime check", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:mode_methods) do
    %i[enable_bracketed_paste disable_bracketed_paste
       enable_keyboard_enhancement disable_keyboard_enhancement]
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
      methods = #{mode_methods.inspect}
      results = methods.to_h { |name| [name, terminal.public_send(name)] }
      # A method of the C extension has no source location until a hook wraps it.
      unhooked = [:draw, *methods].select { |name| Ratatui::Terminal.instance_method(name).source_location.nil? }
      # A wrong argument on purpose: the check must be the one to reject it.
      wrong = Ratatui::Terminal.test(2, 1)
      violations = [-> { wrong.line(0.0) }, -> { wrong.draw(synchronized: 1) { |frame| frame.area } }].map do |call|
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
    checked = pty_eval(<<~RUBY, input: "\e[200~text\e[201~")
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
    expect(checked).to eq(unhooked: false, event: { type: :paste, text: "text" })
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
      expect(checked).to eq(unhooked: [], supported: supported, violations: ["RBS::Test::Tester::TypeError"] * 2)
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
