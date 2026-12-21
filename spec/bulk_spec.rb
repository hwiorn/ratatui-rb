# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Bulk collection input" do
  let(:widgets) { Ratatui::Widgets }
  let(:widths) { [Ratatui::Constraint.length(8), Ratatui::Constraint.length(5)] }

  def snapshot(widget)
    area = Ratatui::Rect.new(0, 0, 16, 3)
    buffer = Ratatui::Buffer.empty(area)
    widget.render(area, buffer)
    buffer.content.map { |cell| [cell.symbol, cell.style] }
  end

  it "keeps strings and styled list items independent of their source" do
    text = +"서울"
    styled = widgets::ListItem.new("two").style(Ratatui::Style.new.fg(:red))
    list = widgets::List.new([text, styled])
    text.clear
    expect(snapshot(list)).to eq(snapshot(widgets::List.new([widgets::ListItem.new("서울"), styled])))
  end

  it "mixes rows and plain cell arrays, including styled spans" do
    row = widgets::Row.new(%w[first 1])
    cells = [Ratatui::Span.styled("second", Ratatui::Style.new.fg(:blue)), "2"]
    table = widgets::Table.new([row, cells], widths)
    expected = widgets::Table.new([row, widgets::Row.new(cells)], widths)
    cells.clear
    GC.start
    expect(snapshot(table)).to eq(snapshot(expected))
  end

  it "rejects invalid elements rather than dropping them" do
    expect { widgets::List.new(["item", 1]) }.to raise_error(TypeError)
    expect { widgets::Table.new([["x"], nil], widths) }.to raise_error(TypeError)
    expect { widgets::Table.new([["x", 1]], widths) }.to raise_error(TypeError)
  end
end

RSpec.describe "Collection viewport" do
  %i[List Table].each do |kind|
    it "supports explicit #{kind} jumps without changing the selected item" do
      values = Array.new(100) { |i| "row #{i}" }
      widget = if kind == :List
                 Ratatui::Widgets::List.new(values)
               else
                 Ratatui::Widgets::Table.new(values.map { |s| [s] }, [Ratatui::Constraint.length(8)])
               end
      state = Ratatui::Widgets.const_get("#{kind}State").new
      area = Ratatui::Rect.new(0, 0, 8, 4)
      buffer = Ratatui::Buffer.empty(area)
      state.select(99)
      state.offset = 96
      expect(state.selected).to eq(99)
      expect { state.offset = -1 }.to raise_error(RangeError)
      expect(state.offset).to eq(96)
      widget.render_stateful(area, buffer, state)
      expect(buffer.lines.map(&:rstrip)).to eq(values.last(4))
      state.select(0)
      state.offset = 0
      buffer.reset
      widget.render_stateful(area, buffer, state)
      expect(buffer.lines.map(&:rstrip)).to eq(values.first(4))
    end
  end
end
