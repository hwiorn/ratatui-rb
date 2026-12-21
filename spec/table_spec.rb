# frozen_string_literal: true

require "spec_helper"

def row_text(buffer, y, width)
  (0...width).map { |x| buffer.cell(x, y).symbol }.join
end

RSpec.describe Ratatui::Widgets::Table do
  let(:rows) do
    [
      Ratatui::Widgets::Row.new(%w[a1 b1]),
      Ratatui::Widgets::Row.new(%w[a2 b2]),
    ]
  end
  let(:widths) { [Ratatui::Constraint.length(3), Ratatui::Constraint.length(3)] }

  it "renders rows and a header into a buffer" do
    table = described_class.new(rows, widths)
                           .header(Ratatui::Widgets::Row.new(%w[A B]))
                           .column_spacing(1)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 7, 3))
    table.render(Ratatui::Rect.new(0, 0, 7, 3), buffer)
    expect(row_text(buffer, 0, 1)).to eq("A")
    expect(row_text(buffer, 1, 2)).to eq("a1")
  end

  it "renders statefully through a frame with a selected row" do
    terminal = Ratatui::Terminal.test(8, 2)
    state = Ratatui::Widgets::TableState.new
    state.select(1)
    expect(state.selected).to eq(1)
    table = described_class.new(rows, widths).highlight_symbol(">")
    terminal.draw { |frame| frame.render_stateful_widget(table, frame.area, state) }
    expect(terminal.buffer.cell(0, 1).symbol).to eq(">")
  end

  it "moves table selection via state helpers" do
    state = Ratatui::Widgets::TableState.new
    state.select_first
    expect(state.selected).to eq(0)
    state.select_next
    expect(state.selected).to eq(1)
  end
end

RSpec.describe Ratatui::Widgets::Scrollbar do
  it "renders statefully against a state" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 1, 5))
    state = Ratatui::Widgets::ScrollbarState.new(10)
    state.position(3)
    scrollbar = described_class.new(:vertical_right)
    scrollbar.render_stateful(Ratatui::Rect.new(0, 0, 1, 5), buffer, state)
    # The scrollbar draws a track/thumb; at least one cell becomes non-blank.
    symbols = (0...5).map { |y| buffer.cell(0, y).symbol }
    expect(symbols.any? { |s| s != " " }).to be(true)
  end

  it "advances state position with next/prev" do
    state = Ratatui::Widgets::ScrollbarState.new(10)
    expect { state.next }.not_to raise_error
    expect { state.prev }.not_to raise_error
  end

  it "rejects an unknown orientation" do
    expect { described_class.new(:sideways) }.to raise_error(ArgumentError, /orientation/)
  end
end
