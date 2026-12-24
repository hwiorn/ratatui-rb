# frozen_string_literal: true

require "spec_helper"
require_relative "../examples/example_helper"
require_relative "support/pty"

RSpec.describe "interactive example runner" do
  it "skips idle redraws but reacts to resize and input, then restores the terminal" do
    terminal = Ratatui::Terminal.test(8, 2)
    allow(Ratatui::Terminal).to receive(:new).and_return(terminal)
    allow(Ratatui::Events).to receive(:poll).and_return(false, false, true, true, true)
    allow(Ratatui::Events).to receive(:read).and_return(
      { type: :resize, width: 8, height: 2 }, { type: :key, key: "l" }, { type: :key, key: "q" }
    )
    draws = []
    label = "abc"
    ExampleHelper.run(
      view: ->(frame) { frame.render_full(label); draws << label },
      handle: ->(event) { label = "xyz" if event[:key] == "l" }
    )
    expect(draws).to eq(%w[abc abc xyz])
    expect(terminal.closed?).to be(true)
  end

  # REQ-RTUI-7: a program written for 0.3.0 gets none of the new terminal modes.
  it "writes none of the new control sequences unless a program asks",
     skip: (Gem.win_platform? && "needs a Unix PTY") do
    script = <<~RUBY
      require #{File.expand_path("../examples/example_helper", __dir__).inspect}
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      ExampleHelper.run(view: ->(frame) { frame.render_full("abc") })
    RUBY
    output = pty_session(script, keyboard: :supported, input: "q")
    expect(output).to include("abc", "\e[?1049h", "\e[?1049l")
    # Bracketed paste, the keyboard query and flags, and synchronized output.
    ["\e[?2004", "\e[?u", "\e[>", "\e[?2026"].each { |sequence| expect(output).not_to include(sequence) }
  end
end
