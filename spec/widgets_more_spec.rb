# frozen_string_literal: true

require "spec_helper"

def row_text(buffer, y, width)
  (0...width).map { |x| buffer.cell(x, y).symbol }.join
end

RSpec.describe Ratatui::Widgets::List do
  let(:items) { [Ratatui::Widgets::ListItem.new("one"), Ratatui::Widgets::ListItem.new("two")] }

  it "reports its length" do
    expect(described_class.new(items).len).to eq(2)
  end

  it "renders items into a buffer" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 5, 2))
    described_class.new(items).render(Ratatui::Rect.new(0, 0, 5, 2), buffer)
    expect(row_text(buffer, 0, 3)).to eq("one")
    expect(row_text(buffer, 1, 3)).to eq("two")
  end

  it "renders with a state and highlight symbol" do
    state = Ratatui::Widgets::ListState.new
    state.select(1)
    expect(state.selected).to eq(1)
    list = described_class.new(items).highlight_symbol(">")
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 5, 2))
    list.render_stateful(Ratatui::Rect.new(0, 0, 5, 2), buffer, state)
    expect(buffer.cell(0, 1).symbol).to eq(">")
  end

  it "moves the selection via state helpers" do
    state = Ratatui::Widgets::ListState.new
    state.select_first
    expect(state.selected).to eq(0)
    state.select_next
    expect(state.selected).to eq(1)
  end

  it "renders statefully through a frame" do
    terminal = Ratatui::Terminal.test(5, 2)
    state = Ratatui::Widgets::ListState.new
    state.select(0)
    terminal.draw do |frame|
      frame.render_stateful_widget(described_class.new(items).highlight_symbol(">"), frame.area, state)
    end
    expect(terminal.buffer.cell(0, 0).symbol).to eq(">")
  end
end

RSpec.describe Ratatui::Widgets::Tabs do
  it "renders titles with a divider" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 12, 1))
    described_class.new(%w[a b]).select(0).divider("|").render(Ratatui::Rect.new(0, 0, 12, 1), buffer)
    expect(row_text(buffer, 0, 5)).to include("a")
    expect(row_text(buffer, 0, 12)).to include("b")
  end
end

RSpec.describe Ratatui::Widgets::Gauge do
  it "renders a percentage with a label" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 10, 1))
    described_class.new.percent(50).label("50%").render(Ratatui::Rect.new(0, 0, 10, 1), buffer)
    expect(row_text(buffer, 0, 10)).to include("50%")
  end

  it "accepts a ratio and styles" do
    gauge = described_class.new.ratio(0.5).gauge_style(Ratatui::Style.new.fg(:green)).use_unicode(true)
    expect(gauge).to be_a(described_class)
  end
end

RSpec.describe Ratatui::Widgets::LineGauge do
  it "renders a ratio" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 10, 1))
    described_class.new.ratio(0.5).label("hp").render(Ratatui::Rect.new(0, 0, 10, 1), buffer)
    expect(row_text(buffer, 0, 10)).to include("hp")
  end
end

RSpec.describe Ratatui::Widgets::Clear do
  it "blanks the area it covers" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 1))
    buffer.set_string(0, 0, "abc", Ratatui::Style.new)
    described_class.new.render(Ratatui::Rect.new(0, 0, 3, 1), buffer)
    expect(row_text(buffer, 0, 3)).to eq("   ")
  end
end
