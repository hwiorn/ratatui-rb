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

  # Calls each mode method on a checked terminal; a return value that does not
  # match its signature ends the child and fails the example.
  def checked_calls(terminal, keyboard:)
    pty_eval(<<~RUBY, keyboard: keyboard)
      require "rbs"
      require "rbs/test"
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(#{File.expand_path("../sig", __dir__).inspect}))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      RBS::Test::Tester.new(env: env).install!(Ratatui::Terminal, sample_size: 100, unchecked_classes: [])

      terminal = #{terminal}
      methods = #{mode_methods.inspect}
      results = methods.to_h { |name| [name, terminal.public_send(name)] }
      # A method of the C extension has no source location until a hook wraps it.
      unhooked = methods.select { |name| Ratatui::Terminal.instance_method(name).source_location.nil? }
      # A wrong argument on purpose: the check must be the one to reject it.
      violation = begin
        Ratatui::Terminal.test(2, 1).line(0.0)
        nil
      rescue RBS::Test::Tester::TypeError => e
        e.class.name
      end
      terminal.close
      { unhooked: unhooked, supported: results[:enable_keyboard_enhancement], violation: violation }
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

  [
    ["a supporting terminal", "Ratatui::Terminal.new", :supported, true],
    ["an unsupporting terminal", "Ratatui::Terminal.new", :unsupported, false],
    ["a test terminal", "Ratatui::Terminal.test(8, 2)", :supported, false]
  ].each do |name, terminal, keyboard, supported|
    it "accepts what the mode methods return on #{name}" do
      checked = checked_calls(terminal, keyboard: keyboard)
      expect(checked).to eq(unhooked: [], supported: supported, violation: "RBS::Test::Tester::TypeError")
    end
  end
end
