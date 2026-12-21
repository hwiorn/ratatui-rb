# frozen_string_literal: true

require "spec_helper"
require_relative "../examples/example_helper"

RSpec.describe "Repeated rendering" do
  it "reads a snapshot in one batch without allocating a Cell per symbol" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 2))
    buffer.set_string(0, 0, "abc ", Ratatui::Style.new)
    expect(buffer).to receive(:lines).once.and_call_original
    expect(buffer).not_to receive(:cell)
    expect(ExampleHelper.buffer_to_s(buffer)).to eq("abc\n")
  end

  it "keeps selection and text across repeated direct and frame renders" do
    widgets = Ratatui::Widgets
    list = widgets::List.new(%w[one two].map { |s| widgets::ListItem.new(s) }).highlight_symbol(">")
    state = widgets::ListState.new
    state.select(1)
    area = Ratatui::Rect.new(0, 0, 8, 2)
    buffer = Ratatui::Buffer.empty(area)
    terminal = Ratatui::Terminal.test(8, 2)
    3.times do
      buffer.reset
      list.render_stateful(area, buffer, state)
      terminal.draw { |frame| frame.render_stateful_widget(list, frame.area, state) }
      expect(buffer.lines).to eq(terminal.buffer.lines)
      expect(buffer.lines.last.rstrip).to eq(">two")
      expect(state.selected).to eq(1)
    end
  ensure
    terminal&.close
  end
end
