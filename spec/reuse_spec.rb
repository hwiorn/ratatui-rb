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

RSpec.describe "Test terminal snapshots" do
  it "matches cell symbols including wide text and survives redraws" do
    terminal = Ratatui::Terminal.test(12, 2)
    terminal.draw { |frame| frame.render_widget("한글 é", frame.area) }
    expected = terminal.buffer.lines
    expect(terminal).not_to receive(:buffer)
    rows = terminal.lines
    terminal.draw { |frame| frame.render_widget("changed", frame.area) }
    expect(rows).to eq(expected)
    expect(terminal.lines).not_to eq(rows)
    expect { terminal.draw { terminal.lines } }.to raise_error(RuntimeError, /draw block/)
    terminal.close
    expect { terminal.lines }.to raise_error(RuntimeError, /closed/)
  ensure
    terminal&.close
  end
end

RSpec.describe "Shared paragraph views" do
  it "keeps offsets independent across sibling, chained and styled views" do
    area = Ratatui::Rect.new(0, 0, 8, 1)
    buffer = Ratatui::Buffer.empty(area)
    terminal = Ratatui::Terminal.test(8, 1)
    base = Ratatui::Widgets::Paragraph.new("zero\none\ntwo")
    first = base.scroll(1, 0)
    second = first.scroll(2, 1)
    second.render(area, buffer)
    centered = first.centered
    [[first, "one"], [base, "zero"], [second, "wo"], [centered, "   one"], [first, "one"]].each do |view, text|
      buffer.reset
      view.render(area, buffer)
      terminal.draw { |frame| frame.render_widget(view, frame.area) }
      expect(buffer.lines).to eq(terminal.lines)
      expect(buffer.lines.first.rstrip).to eq(text)
    end
  ensure
    terminal&.close
  end

  it "scrolls by visual lines after wrapping and retains the text after GC" do
    view = Ratatui::Widgets::Paragraph.new("one two three").wrap(true).scroll(1, 0)
    GC.start
    area = Ratatui::Rect.new(0, 0, 5, 2)
    buffer = Ratatui::Buffer.empty(area)
    view.render(area, buffer)
    expect(buffer.lines.map(&:rstrip)).to eq(%w[two three])
  end
end
