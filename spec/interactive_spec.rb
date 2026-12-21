# frozen_string_literal: true

require "spec_helper"
require_relative "../examples/example_helper"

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
end
